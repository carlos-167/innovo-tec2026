"""Cobros, liquidaciones, facturación y conciliación (MF-07, MF-08)."""
from decimal import Decimal

from django.conf import settings
from django.db import IntegrityError, transaction
from django.utils import timezone

from apps.operaciones.models import Comision, Operacion, redondear
from apps.operaciones.services import ErrorNegocio, cambiar_estado

from .models import Conciliacion, Factura, Liquidacion, Pago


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
def registrar_cobro_comision(op, parte, metodo, referencia, usuario):
    op = Operacion.objects.select_for_update().get(pk=op.pk)
    com = Comision.objects.select_for_update().get(operacion=op, parte=parte)
    if com.estado != Comision.EXIGIBLE:
        raise ErrorNegocio(f"La comisión está «{com.get_estado_display()}»; solo se cobra cuando es exigible.")
    concepto = Pago.COM_GEN if parte == "generador" else Pago.COM_COMP
    _crear_pago(op, concepto, com.monto, metodo, referencia, f"com-{op.pk}-{parte}", usuario)
    com.estado = Comision.COBRADA
    com.save(update_fields=["estado"])
    return com


@transaction.atomic
def liquidar_generador(op, referencia, usuario):
    """Descuenta la comisión del generador y libera el resto (el dinero recibido no es ingreso de EcoCircular)."""
    op = Operacion.objects.select_for_update().get(pk=op.pk)
    liq = getattr(op, "liquidacion", None)
    if liq is None:
        raise ErrorNegocio("Primero registra el pago del material.")
    if liq.estado == Liquidacion.LIQUIDADA:
        raise ErrorNegocio("Ya se liquidó al generador.")
    if op.estado not in (Operacion.EN_CONFIRMACION, Operacion.CONCILIADA):
        raise ErrorNegocio("Solo se liquida después de que el comprador confirma la recepción.")
    com = Comision.objects.select_for_update().get(operacion=op, parte="generador")
    valor = op.valor_comercial
    liq.comision_generador = com.monto
    liq.monto_a_liquidar = valor - com.monto
    liq.reembolso_pendiente = max(Decimal("0"), liq.monto_recibido - valor)
    liq.estado = Liquidacion.LIQUIDADA
    liq.referencia = referencia
    liq.fecha = timezone.now()
    liq.save()
    if com.estado == Comision.EXIGIBLE:
        com.estado = Comision.COBRADA  # se descuenta del pago al generador
        com.save(update_fields=["estado"])
    return liq


def _datos_receptor(op, parte):
    if parte == "generador":
        user, emp = op.generador, op.generador_empresa
    else:
        user, emp = op.comprador, op.comprador_empresa
    return user, emp, (emp.nombre if emp else user.nombre_visible), (emp.rfc if emp else "")


@transaction.atomic
def solicitar_factura(com, usuario):
    """RF-033: crea la solicitud de facturación de una comisión ya cobrada."""
    if com.estado != Comision.COBRADA:
        raise ErrorNegocio("Solo se solicita factura de comisiones cobradas.")
    if Factura.objects.filter(comision=com).exists():
        raise ErrorNegocio("Esta comisión ya tiene una solicitud de factura.")
    user, emp, nombre, rfc = _datos_receptor(com.operacion, com.parte)
    base = com.monto
    iva = redondear(base * Decimal(settings.IVA_PORCENTAJE) / 100)
    return Factura.objects.create(
        operacion=com.operacion, comision=com, concepto=f"Comisión del {com.parte} · {com.operacion.folio}",
        receptor_usuario=user, receptor_empresa=emp, receptor_nombre=nombre, receptor_rfc=rfc,
        base=base, iva=iva, total=base + iva, estado=Factura.PENDIENTE,
    )


@transaction.atomic
def registrar_cfdi(factura, uuid, usuario, xml=None, pdf=None):
    """RF-035/036: se registra el UUID emitido por el PAC. Una factura emitida nunca se elimina."""
    if factura.estado in (Factura.CANCELADA, Factura.SUSTITUIDA):
        raise ErrorNegocio("Esta factura está cancelada o sustituida.")
    factura.uuid_cfdi = uuid
    factura.estado = Factura.EMITIDA
    if xml:
        factura.xml = xml
    if pdf:
        factura.pdf = pdf
    factura.save()
    if factura.comision_id:
        Comision.objects.filter(pk=factura.comision_id, estado=Comision.COBRADA).update(estado=Comision.FACTURADA)


@transaction.atomic
def conciliar(op, usuario, notas=""):
    op = Operacion.objects.select_for_update().get(pk=op.pk)
    if op.estado != Operacion.EN_CONFIRMACION:
        raise ErrorNegocio("Solo se concilian operaciones en confirmación.")
    if op.genera_comision:
        pendientes = op.comisiones.filter(estado__in=[Comision.CALCULADA, Comision.EXIGIBLE])
        if pendientes.exists():
            raise ErrorNegocio("Hay comisiones sin cobrar. Regístralas antes de conciliar.")
    diferencia = Decimal("0")
    if op.modalidad_cobro == Operacion.PLATAFORMA and op.genera_comision:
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
