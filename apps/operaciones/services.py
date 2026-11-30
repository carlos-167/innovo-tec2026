"""Reglas de negocio de la intermediación (MF-05, MF-06)."""
from decimal import Decimal

from django.db import transaction
from django.utils import timezone

from apps.catalogo.models import TarifaComision
from apps.marketplace.models import HistorialPublicacion, Publicacion, Solicitud

from .models import Comision, HistorialOperacion, Incidencia, Operacion


class ErrorNegocio(Exception):
    """Se muestra tal cual al usuario."""


def _log(op, anterior, nuevo, usuario, nota=""):
    HistorialOperacion.objects.create(operacion=op, estado_anterior=anterior, estado_nuevo=nuevo, usuario=usuario, nota=nota[:300])


def cambiar_estado(op, nuevo, usuario, nota=""):
    anterior = op.estado
    op.estado = nuevo
    op.save(update_fields=["estado", "actualizada"])
    _log(op, anterior, nuevo, usuario, nota)


@transaction.atomic
def aceptar_solicitud(solicitud, usuario, modalidad_cobro=Operacion.DIRECTO):
    """El generador acepta: se crea la operación con folio, se reservan cantidades,
    se congelan los porcentajes y se calculan las dos comisiones (pasos 4-5 de MF-05)."""
    pub = Publicacion.objects.select_for_update().select_related("material__categoria", "empresa", "usuario").get(pk=solicitud.publicacion_id)
    solicitud = Solicitud.objects.select_for_update().get(pk=solicitud.pk)
    if solicitud.estado != Solicitud.PENDIENTE:
        raise ErrorNegocio("Esta solicitud ya fue atendida.")
    if pub.estado not in Publicacion.ESTADOS_VISIBLES:
        raise ErrorNegocio("La publicación no está disponible para nuevas operaciones.")
    if solicitud.cantidad > pub.disponible:
        raise ErrorNegocio(f"Solo hay {pub.disponible} {pub.unidad} disponibles; no se puede comprometer más de lo disponible.")

    if pub.modalidad == Publicacion.VENTA:
        tipo_gen = "empresa" if pub.empresa_id else "particular"
        tipo_com = "empresa" if solicitud.empresa_id else "particular"
        pct_g, pct_c = TarifaComision.resolver(pub.material.categoria, tipo_gen, tipo_com)
        precio = solicitud.precio_propuesto
    else:
        pct_g = pct_c = Decimal("0")
        precio = Decimal("0") if pub.modalidad == Publicacion.DONACION else solicitud.precio_propuesto

    estado_inicial = Operacion.PENDIENTE_PAGO if (modalidad_cobro == Operacion.PLATAFORMA and pub.modalidad == Publicacion.VENTA) else Operacion.ACEPTADA
    op = Operacion.objects.create(
        publicacion=pub, solicitud=solicitud, tipo=pub.modalidad,
        generador=pub.usuario, generador_empresa=pub.empresa,
        comprador=solicitud.solicitante, comprador_empresa=solicitud.empresa,
        cantidad_acordada=solicitud.cantidad, precio_unitario=precio,
        pct_generador=pct_g, pct_comprador=pct_c,
        modalidad_cobro=modalidad_cobro, estado=estado_inicial,
    )
    _log(op, "", estado_inicial, usuario, "Oferta aceptada: compromiso comercial (no es entrega real)")
    op.recalcular_comisiones(usuario, "Cálculo al aceptar (porcentajes congelados)")

    pub.cantidad_reservada += solicitud.cantidad
    pub.actualizar_estado_por_reserva()
    pub.save()
    HistorialPublicacion.objects.create(publicacion=pub, usuario=usuario, descripcion=f"Reservadas {solicitud.cantidad} {pub.unidad} para {op.folio}")
    solicitud.estado = Solicitud.ACEPTADA
    solicitud.save(update_fields=["estado"])
    return op


def _exigir_estado(op, *validos):
    if op.estado not in validos:
        raise ErrorNegocio(f"La operación está en estado «{op.get_estado_display()}»; esta acción no aplica.")


@transaction.atomic
def programar(op, fecha, usuario):
    _exigir_estado(op, Operacion.ACEPTADA)
    op.fecha_programada = fecha
    op.save(update_fields=["fecha_programada"])
    cambiar_estado(op, Operacion.PROGRAMADA, usuario, f"Entrega/recolección programada para {fecha:%d/%m/%Y}")


@transaction.atomic
def marcar_en_transito(op, usuario):
    _exigir_estado(op, Operacion.PROGRAMADA)
    cambiar_estado(op, Operacion.EN_TRANSITO, usuario)


@transaction.atomic
def registrar_entrega(op, cantidad_entregada, usuario):
    _exigir_estado(op, Operacion.PROGRAMADA, Operacion.EN_TRANSITO)
    if cantidad_entregada <= 0:
        raise ErrorNegocio("La cantidad entregada debe ser mayor que cero.")
    op.cantidad_entregada = cantidad_entregada
    op.save(update_fields=["cantidad_entregada"])
    cambiar_estado(op, Operacion.ENTREGADA, usuario, f"Entregado: {cantidad_entregada} {op.unidad} (acordado {op.cantidad_acordada})")


@transaction.atomic
def confirmar_recepcion(op, cantidad_aceptada, cantidad_aprovechada, usuario):
    """El comprador valida lo recibido. La comisión se recalcula sobre lo aceptado (RN-005)."""
    _exigir_estado(op, Operacion.ENTREGADA)
    if cantidad_aceptada < 0 or cantidad_aceptada > (op.cantidad_entregada or 0):
        raise ErrorNegocio("La cantidad aceptada no puede superar la cantidad entregada.")
    if cantidad_aprovechada is not None and cantidad_aprovechada > cantidad_aceptada:
        raise ErrorNegocio("La cantidad aprovechada no puede superar la aceptada.")
    op.cantidad_aceptada = cantidad_aceptada
    op.cantidad_aprovechada = cantidad_aprovechada
    op.save(update_fields=["cantidad_aceptada", "cantidad_aprovechada"])
    if op.genera_comision:
        op.recalcular_comisiones(usuario, "Ajuste por cantidad aceptada")
        op.comisiones.filter(estado=Comision.CALCULADA).update(estado=Comision.EXIGIBLE)
    cambiar_estado(op, Operacion.EN_CONFIRMACION, usuario, f"Aceptado: {cantidad_aceptada} {op.unidad}")


@transaction.atomic
def cancelar(op, usuario, motivo=""):
    _exigir_estado(op, *Operacion.ESTADOS_CANCELABLES)
    pub = Publicacion.objects.select_for_update().get(pk=op.publicacion_id)
    pub.cantidad_reservada = max(Decimal("0"), pub.cantidad_reservada - op.cantidad_acordada)
    pub.actualizar_estado_por_reserva()
    pub.save()
    # RN-008: una operación cancelada no genera comisiones definitivas
    op.comisiones.exclude(estado__in=[Comision.COBRADA, Comision.FACTURADA]).update(estado=Comision.CANCELADA)
    cambiar_estado(op, Operacion.CANCELADA, usuario, motivo or "Cancelada")


@transaction.atomic
def abrir_disputa(op, usuario, tipo, descripcion):
    if op.estado in (Operacion.CANCELADA, Operacion.FINALIZADA, Operacion.EN_DISPUTA):
        raise ErrorNegocio("No se puede abrir una disputa en este estado.")
    inc = Incidencia.objects.create(operacion=op, abierta_por=usuario, tipo=tipo, descripcion=descripcion)
    op.estado_previo_disputa = op.estado
    op.save(update_fields=["estado_previo_disputa"])
    cambiar_estado(op, Operacion.EN_DISPUTA, usuario, f"Incidencia #{inc.pk}: {inc.get_tipo_display()}")
    return inc


@transaction.atomic
def resolver_disputa(inc, usuario, resolucion, accion):
    """accion: 'reanudar' (vuelve al estado previo) o 'cancelar' la operación."""
    op = inc.operacion
    inc.estado = Incidencia.RESUELTA
    inc.resolucion = resolucion
    inc.resuelta_por = usuario
    inc.cerrada = timezone.now()
    inc.save()
    if op.estado == Operacion.EN_DISPUTA:
        if accion == "cancelar":
            cancelar_desde_disputa(op, usuario, resolucion)
        else:
            previo = op.estado_previo_disputa or Operacion.ACEPTADA
            cambiar_estado(op, previo, usuario, f"Disputa resuelta: {resolucion[:200]}")


def cancelar_desde_disputa(op, usuario, motivo):
    op.estado = op.estado_previo_disputa
    op.save(update_fields=["estado"])
    cancelar(op, usuario, f"Cancelada por resolución de disputa: {motivo[:200]}")
