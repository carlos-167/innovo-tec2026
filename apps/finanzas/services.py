"""Cobros, liquidaciones y conciliación (MF-07, MF-08)."""
from decimal import Decimal

from django.db import IntegrityError, transaction
from django.utils import timezone

from apps.operaciones.models import Operacion
from apps.operaciones.services import ErrorNegocio, cambiar_estado

from .models import Conciliacion, Liquidacion, Pago


def _crear_pago(op, concepto, monto, metodo, referencia, clave, usuario):
    try:
        with transaction.atomic():
            return Pago.objects.create(
                operacion=op, concepto=concepto, monto=monto, metodo=metodo, referencia=referencia,
                clave_idempotencia=clave, registrado_por=usuario,
            )
    except IntegrityError:
        raise ErrorNegocio("Este movimiento ya estaba registrado (protección contra duplicados).")


@transaction.atomic
def registrar_pago_material(op, metodo, referencia, usuario, clave):
    """Modalidad B: el comprador pagó el material a través de la plataforma."""
    op = Operacion.objects.select_for_update().get(pk=op.pk)
    if op.modalidad_cobro != Operacion.PLATAFORMA:
        raise ErrorNegocio("Esta operación usa pago directo; el material no se cobra por la plataforma.")
    if hasattr(op, "liquidacion"):
        raise ErrorNegocio("El pago del material ya fue registrado.")
    _crear_pago(op, Pago.MATERIAL, op.valor_comercial, metodo, referencia, f"mat-{op.pk}-{clave}", usuario)
    Liquidacion.objects.create(operacion=op, monto_recibido=op.valor_comercial)
    if op.estado == Operacion.PENDIENTE_PAGO:
        cambiar_estado(op, Operacion.ACEPTADA, usuario, "Pago del material recibido por la plataforma")


@transaction.atomic
def liquidar_generador(op, referencia, usuario):
    """Entrega al generador el valor del material (el dinero recibido no es ingreso de LÜMA)."""
    op = Operacion.objects.select_for_update().get(pk=op.pk)
    liq = getattr(op, "liquidacion", None)
    if liq is None:
        raise ErrorNegocio("Primero registra el pago del material.")
    if liq.estado == Liquidacion.LIQUIDADA:
        raise ErrorNegocio("Ya se liquidó al generador.")
    if op.estado not in (Operacion.EN_CONFIRMACION, Operacion.CONCILIADA):
        raise ErrorNegocio("Solo se liquida después de que el comprador confirma la recepción.")
    valor = op.valor_comercial
    liq.monto_a_liquidar = min(valor, liq.monto_recibido)
    liq.reembolso_pendiente = max(Decimal("0"), liq.monto_recibido - valor)
    liq.estado = Liquidacion.LIQUIDADA
    liq.referencia = referencia
    liq.fecha = timezone.now()
    liq.save()
    return liq


@transaction.atomic
def conciliar(op, usuario, notas=""):
    op = Operacion.objects.select_for_update().get(pk=op.pk)
    if op.estado != Operacion.EN_CONFIRMACION:
        raise ErrorNegocio("Solo se concilian operaciones en confirmación.")
    diferencia = Decimal("0")
    if op.modalidad_cobro == Operacion.PLATAFORMA and op.tipo == "venta":
        liq = getattr(op, "liquidacion", None)
        if liq is None or liq.estado != Liquidacion.LIQUIDADA:
            raise ErrorNegocio("Falta liquidar al generador antes de conciliar.")
        diferencia = liq.reembolso_pendiente
    Conciliacion.objects.update_or_create(operacion=op, defaults={"usuario": usuario, "diferencia": diferencia, "notas": notas})
    cambiar_estado(op, Operacion.CONCILIADA, usuario, "Conciliada" + (f" (reembolso pendiente ${diferencia})" if diferencia else ""))


@transaction.atomic
def finalizar(op, usuario):
    op = Operacion.objects.select_for_update().get(pk=op.pk)
    if op.estado != Operacion.CONCILIADA:
        raise ErrorNegocio("Solo se finalizan operaciones conciliadas.")
    op.finalizada_en = timezone.now()
    op.save(update_fields=["finalizada_en"])
    cambiar_estado(op, Operacion.FINALIZADA, usuario, "Operación cerrada")
