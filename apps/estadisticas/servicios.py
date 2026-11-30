"""Sistema estadístico central (MF-10).

Principio: todo se calcula con consultas sobre operaciones, pagos y comisiones; nada se captura a mano
y nunca se confunde lo publicado con lo recuperado (sección 8.1).
"""
from datetime import date, datetime
from decimal import Decimal

from django.db.models import Case, Count, DecimalField, ExpressionWrapper, F, Q, Sum, Value, When
from django.db.models.functions import Coalesce, TruncMonth

from apps.alimentos.models import PublicacionAlimento
from apps.catalogo.models import Categoria
from apps.cuentas.models import Empresa, Rol, Usuario
from apps.marketplace.models import Publicacion, Solicitud
from apps.operaciones.models import Comision, Operacion

CERO = Decimal("0")
DEC = DecimalField(max_digits=18, decimal_places=2)


def _fecha(valor):
    try:
        return datetime.strptime(valor, "%Y-%m-%d").date() if valor else None
    except ValueError:
        return None


class Filtros:
    CAMPOS = ["desde", "hasta", "empresa", "categoria", "tipo", "estado", "modalidad_cobro", "municipio", "estado_geo"]

    def __init__(self, params):
        self.desde = _fecha(params.get("desde"))
        self.hasta = _fecha(params.get("hasta"))
        self.empresa = params.get("empresa") or ""
        self.categoria = params.get("categoria") or ""
        self.tipo = params.get("tipo") or ""
        self.estado = params.get("estado") or ""
        self.modalidad_cobro = params.get("modalidad_cobro") or ""
        self.municipio = (params.get("municipio") or "").strip()
        self.estado_geo = (params.get("estado_geo") or "").strip()

    def como_dict(self):
        return {k: str(getattr(self, k)) for k in self.CAMPOS if getattr(self, k)}

    def descripcion(self):
        d = self.como_dict()
        if not d:
            return "Sin filtros (todo el histórico)"
        etiquetas = {"desde": "Desde", "hasta": "Hasta", "empresa": "Empresa", "categoria": "Categoría", "tipo": "Tipo",
                     "estado": "Estado de operación", "modalidad_cobro": "Modalidad de cobro", "municipio": "Municipio", "estado_geo": "Estado (entidad)"}
        partes = []
        for k, v in d.items():
            if k == "empresa":
                e = Empresa.objects.filter(pk=v).first()
                v = e.nombre if e else v
            elif k == "categoria":
                c = Categoria.objects.filter(pk=v).first()
                v = c.nombre if c else v
            partes.append(f"{etiquetas[k]}: {v}")
        return " · ".join(partes)

    def periodo(self):
        return f"{self.desde or 'inicio'} a {self.hasta or date.today()}"


# kg por unidad: kg=1, ton=1000; otras unidades no se suman como peso
def _factor_kg(prefijo=""):
    return Case(
        When(**{f"{prefijo}unidad": "kg"}, then=Value(Decimal("1"))),
        When(**{f"{prefijo}unidad": "ton"}, then=Value(Decimal("1000"))),
        default=Value(CERO), output_field=DEC,
    )


def operaciones_filtradas(f):
    qs = Operacion.objects.select_related("publicacion__material__categoria", "generador_empresa", "comprador_empresa", "generador", "comprador")
    if f.desde:
        qs = qs.filter(creada__date__gte=f.desde)
    if f.hasta:
        qs = qs.filter(creada__date__lte=f.hasta)
    if f.empresa:
        qs = qs.filter(Q(generador_empresa_id=f.empresa) | Q(comprador_empresa_id=f.empresa))
    if f.categoria:
        qs = qs.filter(publicacion__material__categoria_id=f.categoria)
    if f.tipo:
        qs = qs.filter(tipo=f.tipo)
    if f.estado:
        qs = qs.filter(estado=f.estado)
    if f.modalidad_cobro:
        qs = qs.filter(modalidad_cobro=f.modalidad_cobro)
    if f.municipio:
        qs = qs.filter(publicacion__municipio__icontains=f.municipio)
    if f.estado_geo:
        qs = qs.filter(publicacion__estado_geo__icontains=f.estado_geo)
    return qs


def publicaciones_filtradas(f):
    qs = Publicacion.objects.all()
    if f.desde:
        qs = qs.filter(creada__date__gte=f.desde)
    if f.hasta:
        qs = qs.filter(creada__date__lte=f.hasta)
    if f.empresa:
        qs = qs.filter(empresa_id=f.empresa)
    if f.categoria:
        qs = qs.filter(material__categoria_id=f.categoria)
    if f.tipo:
        qs = qs.filter(modalidad=f.tipo)
    if f.municipio:
        qs = qs.filter(municipio__icontains=f.municipio)
    if f.estado_geo:
        qs = qs.filter(estado_geo__icontains=f.estado_geo)
    return qs


def _suma_kg(qs, campo, prefijo_unidad=""):
    expr = ExpressionWrapper(F(campo) * _factor_kg(prefijo_unidad), output_field=DEC)
    return qs.aggregate(t=Coalesce(Sum(expr), Value(CERO), output_field=DEC))["t"]


def _valor_expr():
    return ExpressionWrapper(Coalesce(F("cantidad_aceptada"), F("cantidad_acordada")) * F("precio_unitario"), output_field=DEC)


def calcular(f):
    ops = operaciones_filtradas(f)
    pubs = publicaciones_filtradas(f)
    completadas = ops.filter(estado__in=[Operacion.CONCILIADA, Operacion.FINALIZADA])
    canceladas = ops.filter(estado=Operacion.CANCELADA)

    sols = Solicitud.objects.filter(publicacion__in=pubs)
    solicitudes_validas = sols.exclude(estado=Solicitud.CANCELADA).count()

    # Las seis cantidades (kg)
    cantidades = {
        "publicada": _suma_kg(pubs.exclude(estado__in=[Publicacion.BORRADOR, Publicacion.PENDIENTE, Publicacion.RECHAZADA]), "cantidad"),
        "solicitada": _suma_kg(sols.exclude(estado=Solicitud.CANCELADA), "cantidad", "publicacion__"),
        "acordada": _suma_kg(ops.exclude(estado=Operacion.CANCELADA), "cantidad_acordada", "publicacion__"),
        "entregada": _suma_kg(ops.exclude(estado=Operacion.CANCELADA), "cantidad_entregada", "publicacion__"),
        "aceptada": _suma_kg(ops.exclude(estado=Operacion.CANCELADA), "cantidad_aceptada", "publicacion__"),
        "aprovechada": _suma_kg(ops.exclude(estado=Operacion.CANCELADA), "cantidad_aprovechada", "publicacion__"),
    }

    n_ops = ops.count()
    n_comp = completadas.count()
    n_canc = canceladas.count()
    ventas_comp = completadas.filter(tipo="venta")
    valor_intermediado = ventas_comp.aggregate(t=Coalesce(Sum(_valor_expr()), Value(CERO), output_field=DEC))["t"]
    n_ventas_comp = ventas_comp.count()

    com_qs = Comision.objects.filter(operacion__in=ops)
    comisiones = {e: com_qs.filter(estado=e).aggregate(t=Coalesce(Sum("monto"), Value(CERO), output_field=DEC))["t"] for e, _ in Comision.ESTADOS}
    comisiones["ingreso_cobrado"] = comisiones["cobrada"] + comisiones["facturada"]
    comisiones["pendiente"] = comisiones["calculada"] + comisiones["exigible"]

    por_estado = {e: 0 for e, _ in Operacion.ESTADOS}
    for fila in ops.values("estado").annotate(n=Count("id")):
        por_estado[fila["estado"]] = fila["n"]

    por_categoria = []
    for fila in (ops.exclude(estado=Operacion.CANCELADA).values("publicacion__material__categoria__nombre")
                 .annotate(acordada=Sum(ExpressionWrapper(F("cantidad_acordada") * _factor_kg("publicacion__"), output_field=DEC)),
                           aceptada=Sum(ExpressionWrapper(F("cantidad_aceptada") * _factor_kg("publicacion__"), output_field=DEC)),
                           n=Count("id")).order_by("-acordada")):
        por_categoria.append({"categoria": fila["publicacion__material__categoria__nombre"], "acordada": fila["acordada"] or CERO,
                              "aceptada": fila["aceptada"] or CERO, "n": fila["n"]})

    por_geo = []
    for fila in (ops.exclude(estado=Operacion.CANCELADA).values("publicacion__estado_geo")
                 .annotate(aceptada=Sum(ExpressionWrapper(F("cantidad_aceptada") * _factor_kg("publicacion__"), output_field=DEC)), n=Count("id")).order_by("-aceptada")):
        por_geo.append({"estado": fila["publicacion__estado_geo"] or "Sin especificar", "aceptada": fila["aceptada"] or CERO, "n": fila["n"]})

    # Serie mensual: publicado vs recuperado
    meses = {}
    for fila in (pubs.exclude(estado__in=[Publicacion.BORRADOR, Publicacion.PENDIENTE, Publicacion.RECHAZADA]).annotate(m=TruncMonth("creada")).values("m")
                 .annotate(t=Sum(ExpressionWrapper(F("cantidad") * _factor_kg(), output_field=DEC))).order_by("m")):
        meses.setdefault(fila["m"].strftime("%Y-%m"), {})["publicado"] = fila["t"] or CERO
    for fila in (ops.exclude(estado=Operacion.CANCELADA).annotate(m=TruncMonth("creada")).values("m")
                 .annotate(t=Sum(ExpressionWrapper(F("cantidad_aceptada") * _factor_kg("publicacion__"), output_field=DEC))).order_by("m")):
        meses.setdefault(fila["m"].strftime("%Y-%m"), {})["recuperado"] = fila["t"] or CERO
    serie = [{"mes": m, "publicado": float(v.get("publicado", 0)), "recuperado": float(v.get("recuperado", 0))} for m, v in sorted(meses.items())]

    # Empresas participantes y top
    empresas_participantes = Empresa.objects.filter(Q(operaciones_como_generador__in=ops) | Q(operaciones_como_comprador__in=ops)).distinct().count()

    # CO2e: solo con factores documentados y versionados (8.3)
    co2 = None
    factores = {}
    from apps.estadisticas.models import FactorAmbiental
    for fa in FactorAmbiental.objects.filter(vigente=True).order_by("creado"):
        factores[fa.categoria_id] = fa
    if factores:
        total = CERO
        for cat_id, fa in factores.items():
            kg = _suma_kg(ops.exclude(estado=Operacion.CANCELADA).filter(publicacion__material__categoria_id=cat_id), "cantidad_aceptada", "publicacion__")
            total += kg * fa.kg_co2e_por_kg
        co2 = total

    # Alimentos
    al = PublicacionAlimento.objects.all()
    if f.desde:
        al = al.filter(creada__date__gte=f.desde)
    if f.hasta:
        al = al.filter(creada__date__lte=f.hasta)
    if f.empresa:
        al = al.filter(empresa_id=f.empresa)
    if f.municipio:
        al = al.filter(municipio__icontains=f.municipio)
    if f.estado_geo:
        al = al.filter(estado_geo__icontains=f.estado_geo)

    def kg(qs, campo):
        return qs.aggregate(t=Coalesce(Sum(campo), Value(CERO), output_field=DEC))["t"]

    alimentos = {
        "publicados": kg(al.exclude(estado__in=[PublicacionAlimento.PENDIENTE, PublicacionAlimento.RECHAZADA]), "cantidad_kg"),
        "solicitados": kg(al, "cantidad_solicitada"),
        "entregados": kg(al, "cantidad_entregada"),
        "aprovechados": kg(al, "cantidad_recuperada"),
        "vencidos": al.filter(estado__in=[PublicacionAlimento.VENCIDA, PublicacionAlimento.NO_APROVECHADA]).count(),
        "establecimientos": al.values("establecimiento").distinct().count(),
    }

    cuentas = {
        "particulares": Usuario.objects.filter(roles__codigo=Rol.PARTICULAR).distinct().count(),
        "empresas": Empresa.objects.count(),
        "empresas_verificadas": Empresa.objects.filter(estado_verificacion=Empresa.APROBADA).count(),
        "publicaciones_activas": Publicacion.objects.filter(estado__in=Publicacion.ESTADOS_VISIBLES).count(),
    }

    recuperado = cantidades["aceptada"]
    return {
        "filtros": f,
        "cantidades": cantidades,
        "porcentaje_recuperado": (float(recuperado / cantidades["publicada"] * 100) if cantidades["publicada"] else 0),
        "n_operaciones": n_ops,
        "n_completadas": n_comp,
        "n_canceladas": n_canc,
        "valor_intermediado": valor_intermediado,
        "ticket_promedio": (valor_intermediado / n_ventas_comp) if n_ventas_comp else CERO,
        "tasa_conversion": (n_comp / solicitudes_validas * 100) if solicitudes_validas else 0,
        "tasa_cancelacion": (n_canc / n_ops * 100) if n_ops else 0,
        "comisiones": comisiones,
        "por_estado": por_estado,
        "por_estado_lista": [(dict(Operacion.ESTADOS)[e], n) for e, n in por_estado.items() if n],
        "por_categoria": por_categoria,
        "por_geo": por_geo,
        "serie": serie,
        "empresas_participantes": empresas_participantes,
        "co2": co2,
        "alimentos": alimentos,
        "cuentas": cuentas,
    }
