"""Cifras del panel de empresa: tablero principal, resumen del historial y datos para el analista IA.

Todo sale de consultas sobre la base de datos; la IA solo interpreta estas cifras, nunca las calcula.
"""
from datetime import date
from decimal import Decimal

from django.db.models import Case, Count, DecimalField, ExpressionWrapper, F, Q, Sum, Value, When
from django.db.models.functions import Coalesce, TruncMonth
from django.utils import timezone

from apps.alimentos.models import PublicacionAlimento
from apps.marketplace.models import Publicacion
from apps.operaciones.models import Operacion

CERO = Decimal("0")
DEC = DecimalField(max_digits=18, decimal_places=2)
MESES = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

# Operaciones que sí movieron material (aceptadas en adelante) y las ya entregadas.
ESTADOS_NO_MOVIDOS = [Operacion.CANCELADA, Operacion.SOLICITADA, Operacion.EN_NEGOCIACION]
ESTADOS_COMPLETADOS = [Operacion.ENTREGADA, Operacion.EN_CONFIRMACION, Operacion.CONCILIADA, Operacion.FINALIZADA]
ESTADOS_PUB_ACTIVOS = [Publicacion.PUBLICADA, Publicacion.RESERVADA_PARCIAL, Publicacion.RESERVADA]

CANTIDAD = Coalesce(F("cantidad_aceptada"), F("cantidad_acordada"), output_field=DEC)
VALOR = ExpressionWrapper(CANTIDAD * F("precio_unitario"), output_field=DEC)
FACTOR_KG = Case(
    When(publicacion__unidad="kg", then=Value(Decimal("1"))),
    When(publicacion__unidad="ton", then=Value(Decimal("1000"))),
    default=Value(CERO), output_field=DEC,
)
KG = ExpressionWrapper(CANTIDAD * FACTOR_KG, output_field=DEC)


def _ids(user):
    return list(user.empresas_activas().values_list("id", flat=True))


def _mias(campo_usuario, campo_empresa, user, ids):
    return Q(**{campo_usuario: user}) | Q(**{f"{campo_empresa}__in": ids})


def _suma(qs, expr):
    return qs.aggregate(t=Coalesce(Sum(expr), Value(CERO), output_field=DEC))["t"]


class Ambito:
    """Publicaciones, operaciones y alimentos de un usuario y sus empresas."""

    def __init__(self, user):
        self.user = user
        ids = _ids(user)
        self.publicaciones = Publicacion.objects.filter(_mias("usuario", "empresa", user, ids))
        self.vendidas = Operacion.objects.filter(_mias("generador", "generador_empresa", user, ids))
        self.compradas = Operacion.objects.filter(_mias("comprador", "comprador_empresa", user, ids))
        self.operaciones = Operacion.objects.filter(
            _mias("generador", "generador_empresa", user, ids) | _mias("comprador", "comprador_empresa", user, ids))
        self.alimentos = PublicacionAlimento.objects.filter(_mias("establecimiento", "empresa", user, ids))
        self.alimentos_recibidos = PublicacionAlimento.objects.filter(receptor=user)


def _ultimos_meses(n=6):
    hoy = timezone.localdate()
    meses, a, m = [], hoy.year, hoy.month
    for _ in range(n):
        meses.append(date(a, m, 1))
        m -= 1
        if m == 0:
            a, m = a - 1, 12
    return list(reversed(meses))


def _por_mes(qs, expr, n):
    meses = _ultimos_meses(n)
    filas = (qs.filter(creada__date__gte=meses[0]).annotate(mes=TruncMonth("creada"))
             .values("mes").annotate(t=Sum(expr)).order_by())
    totales = {}
    for f in filas:
        clave = f["mes"].date() if hasattr(f["mes"], "date") else f["mes"]
        totales[clave.replace(day=1)] = f["t"] or CERO
    return [(m, totales.get(m, CERO)) for m in meses]


def tablero(user):
    """Panel principal de «Mis publicaciones»: indicadores, ventas por mes y actividad reciente."""
    a = Ambito(user)
    entregadas = a.vendidas.filter(estado__in=ESTADOS_COMPLETADOS)
    ventas = _por_mes(a.vendidas.filter(tipo="venta").exclude(estado__in=ESTADOS_NO_MOVIDOS), VALOR, 6)
    maximo = max([v for _, v in ventas] + [CERO]) or Decimal("1")
    recientes = list(a.operaciones.select_related("publicacion", "generador_empresa", "comprador_empresa")
                     .order_by("-creada")[:6])
    ids = set(_ids(user))
    for o in recientes:
        o.mi_rol = "Vendí" if (o.generador_id == user.pk or o.generador_empresa_id in ids) else "Compré"
    return {
        "kpi_activas": a.publicaciones.filter(estado__in=ESTADOS_PUB_ACTIVOS).count(),
        "kpi_pendientes": a.publicaciones.filter(estado=Publicacion.PENDIENTE).count(),
        "kpi_vendido": _suma(entregadas.filter(tipo="venta"), VALOR),
        "kpi_kg": _suma(entregadas, KG),
        "kpi_en_curso": a.operaciones.filter(estado__in=Operacion.ESTADOS_ABIERTOS).count(),
        "ventas_mes": [{"mes": MESES[m.month - 1], "valor": v, "pct": int(v * 100 / maximo)} for m, v in ventas],
        "recientes": recientes,
    }


def _por_material(qs):
    filas = (qs.exclude(estado__in=ESTADOS_NO_MOVIDOS)
             .values("publicacion__material__categoria__nombre", "publicacion__material__nombre", "publicacion__unidad", "tipo")
             .annotate(operaciones=Count("id"), cantidad=Sum(CANTIDAD), aprovechada=Sum("cantidad_aprovechada"), valor=Sum(VALOR))
             .order_by("publicacion__material__categoria__nombre", "publicacion__material__nombre"))
    return [{
        "categoria": f["publicacion__material__categoria__nombre"], "material": f["publicacion__material__nombre"],
        "unidad": f["publicacion__unidad"], "tipo": f["tipo"], "operaciones": f["operaciones"],
        "cantidad": f["cantidad"] or CERO, "aprovechada": f["aprovechada"], "valor": f["valor"] or CERO,
    } for f in filas]


def _alimentos(qs):
    nombres = dict(PublicacionAlimento.TIPOS_ALIMENTO)
    filas = (qs.values("tipo_alimento")
             .annotate(publicaciones=Count("id"), publicado=Sum("cantidad_kg"), entregado=Sum("cantidad_entregada"),
                       aprovechado=Sum("cantidad_recuperada"), no_aprovechadas=Count("id", filter=Q(estado="no_aprovechada")))
             .order_by("tipo_alimento"))
    return [{"tipo": nombres.get(f["tipo_alimento"], f["tipo_alimento"]), "publicaciones": f["publicaciones"],
             "publicado_kg": f["publicado"] or CERO, "entregado_kg": f["entregado"] or CERO,
             "aprovechado_kg": f["aprovechado"] or CERO, "no_aprovechadas": f["no_aprovechadas"]} for f in filas]


def resumen_historial(user):
    """Cantidades por material (vendidas y compradas) y alimentos: base del historial y del analista IA."""
    a = Ambito(user)
    vendido = a.vendidas.exclude(estado__in=ESTADOS_NO_MOVIDOS)
    comprado = a.compradas.exclude(estado__in=ESTADOS_NO_MOVIDOS)
    alimentos = _alimentos(a.alimentos)
    vendidos, comprados = _por_material(a.vendidas), _por_material(a.compradas)
    return {
        "materiales_vendidos": vendidos,
        "materiales_comprados": comprados,
        "alimentos": alimentos,
        "totales": {
            "kg_vendidos": _suma(vendido, KG), "kg_comprados": _suma(comprado, KG),
            "valor_vendido": _suma(vendido.filter(tipo="venta"), VALOR), "valor_comprado": _suma(comprado.filter(tipo="venta"), VALOR),
            "kg_alimentos": sum((f["entregado_kg"] for f in alimentos), CERO),
            "operaciones": a.operaciones.count(),
            "materiales": len({f["material"] for f in vendidos + comprados}),
        },
        "_ambito": a,
    }


def _plano(v):
    if isinstance(v, Decimal):
        return float(round(v, 2))
    if isinstance(v, dict):
        return {k: _plano(x) for k, x in v.items() if not k.startswith("_")}
    if isinstance(v, (list, tuple)):
        return [_plano(x) for x in v]
    return v


def datos_para_ia(user, resumen=None):
    """Lo que ve el analista: cifras ya calculadas, sin datos personales de contrapartes."""
    r = resumen or resumen_historial(user)
    a = r["_ambito"]
    pubs = dict(a.publicaciones.values_list("estado").annotate(n=Count("id")).order_by())
    estados_pub = dict(Publicacion.ESTADOS)
    ops = dict(a.operaciones.values_list("estado").annotate(n=Count("id")).order_by())
    estados_op = dict(Operacion.ESTADOS)
    vendidas = a.vendidas.filter(tipo="venta").exclude(estado__in=ESTADOS_NO_MOVIDOS)
    compradas = a.compradas.filter(tipo="venta").exclude(estado__in=ESTADOS_NO_MOVIDOS)
    v_mes, c_mes, kg_mes = _por_mes(vendidas, VALOR, 12), _por_mes(compradas, VALOR, 12), _por_mes(
        a.vendidas.exclude(estado__in=ESTADOS_NO_MOVIDOS), KG, 12)
    primera = a.operaciones.order_by("creada").values_list("creada", flat=True).first()
    publicado = (a.publicaciones.values("material__categoria__nombre", "material__nombre", "unidad")
                 .annotate(publicaciones=Count("id"), cantidad=Sum("cantidad")).order_by("material__categoria__nombre"))
    return _plano({
        "fecha_de_hoy": timezone.localdate().isoformat(),
        "empresas": [e.nombre for e in user.empresas_activas()],
        "historial_desde": primera.date().isoformat() if primera else None,
        "moneda": "MXN",
        "publicaciones_por_estado": {estados_pub.get(k, k): n for k, n in pubs.items()},
        "operaciones_por_estado": {estados_op.get(k, k): n for k, n in ops.items()},
        "cantidad_publicada_por_material": [
            {"categoria": f["material__categoria__nombre"], "material": f["material__nombre"], "unidad": f["unidad"],
             "publicaciones": f["publicaciones"], "cantidad": f["cantidad"] or CERO} for f in publicado],
        "material_vendido_o_donado": r["materiales_vendidos"],
        "material_comprado_o_recibido": r["materiales_comprados"],
        "alimentos_publicados": r["alimentos"],
        "alimentos_recibidos_kg": _suma(a.alimentos_recibidos, Coalesce(F("cantidad_entregada"), Value(CERO), output_field=DEC)),
        "por_mes_ultimos_12": [
            {"mes": m.strftime("%Y-%m"), "vendido_mxn": v, "comprado_mxn": c, "kg_entregados": k}
            for (m, v), (_, c), (_, k) in zip(v_mes, c_mes, kg_mes)],
        "totales": r["totales"],
        "notas": ("Las cantidades usan la cantidad aceptada o, si aún no existe, la acordada. "
                  "Solo kg y ton se suman como peso; litros, m3 y piezas se reportan aparte. "
                  "Excluye operaciones canceladas o sin aceptar."),
    })
