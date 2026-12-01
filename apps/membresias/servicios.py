"""Reglas de la membresía: quién la necesita, si está activa, registrar y validar pagos simulados."""
import secrets
from datetime import timedelta
from decimal import Decimal

from django.conf import settings
from django.db import transaction
from django.utils import timezone

from .models import PagoMembresia


class ErrorMembresia(Exception):
    pass


def precio():
    return Decimal(str(getattr(settings, "MEMBRESIA_PRECIO_MXN", "499.00")))


def dias_periodo():
    return int(getattr(settings, "MEMBRESIA_DIAS", 30))


def requiere(user):
    """Toda cuenta necesita membresía, salvo el personal de administración."""
    if not getattr(settings, "MEMBRESIA_OBLIGATORIA", True):
        return False
    if not (user and user.is_authenticated):
        return False
    return not (user.is_superuser or user.es_personal_admin)


def _aprobados(user):
    return PagoMembresia.objects.filter(usuario=user, estado=PagoMembresia.APROBADO, vigente_hasta__isnull=False)


def vigente_hasta(user):
    """Último día cubierto por los pagos aprobados (None si nunca ha pagado)."""
    ultimo = _aprobados(user).order_by("-vigente_hasta").values_list("vigente_hasta", flat=True).first()
    return ultimo


def activa(user):
    if not requiere(user):
        return True
    hasta = vigente_hasta(user)
    return bool(hasta and hasta >= timezone.localdate())


def pendiente(user):
    return PagoMembresia.objects.filter(usuario=user, estado=PagoMembresia.PENDIENTE).first()


def resumen(user):
    """Estado listo para la web y la API."""
    hoy = timezone.localdate()
    hasta = vigente_hasta(user)
    esta_activa = activa(user)
    pend = pendiente(user)
    # El rechazo solo se muestra si es el pago más reciente (después la persona puede volver a pagar).
    ultimo = PagoMembresia.objects.filter(usuario=user).order_by("-creado").first()
    ultimo_rechazo = ultimo if ultimo and ultimo.estado == PagoMembresia.RECHAZADO else None
    return {
        "requerida": requiere(user),
        "activa": esta_activa,
        "vigente_hasta": hasta,
        "dias_restantes": max((hasta - hoy).days + 1, 0) if (hasta and hasta >= hoy) else 0,
        "precio": precio(),
        "moneda": "MXN",
        "periodo": "mensual",
        "dias_periodo": dias_periodo(),
        "pendiente": pend,
        "rechazo": ultimo_rechazo,
    }


def _referencia():
    return f"SIM-{timezone.localdate():%y%m%d}-{secrets.token_hex(3).upper()}"


def registrar_pago(user, metodo, titular="", numero_tarjeta=""):
    """Pago SIMULADO: no se cobra nada; queda pendiente de validación por administración."""
    if not requiere(user):
        raise ErrorMembresia("Tu cuenta no necesita membresía.")
    if metodo not in (PagoMembresia.TARJETA, PagoMembresia.TRANSFERENCIA, PagoMembresia.OXXO):
        raise ErrorMembresia("Elige un método de pago válido.")
    if pendiente(user):
        raise ErrorMembresia("Ya tienes un pago en revisión. Espera a que un administrador lo valide.")
    ultimos4 = ""
    titular = (titular or "").strip()[:120]
    if metodo == PagoMembresia.TARJETA:
        digitos = "".join(c for c in (numero_tarjeta or "") if c.isdigit())
        if not 13 <= len(digitos) <= 19:
            raise ErrorMembresia("El número de tarjeta debe tener entre 13 y 19 dígitos (es una simulación: no se cobra).")
        if len(titular) < 3:
            raise ErrorMembresia("Escribe el nombre del titular.")
        ultimos4 = digitos[-4:]
    return PagoMembresia.objects.create(usuario=user, monto=precio(), metodo=metodo, referencia=_referencia(),
                                        titular=titular, ultimos4=ultimos4)


@transaction.atomic
def aprobar(pago, admin):
    """Valida el pago: el nuevo periodo empieza hoy o al terminar el vigente, lo que sea más tarde."""
    pago = PagoMembresia.objects.select_for_update().get(pk=pago.pk)
    if pago.estado != PagoMembresia.PENDIENTE:
        raise ErrorMembresia("Ese pago ya fue revisado.")
    hoy = timezone.localdate()
    hasta_actual = vigente_hasta(pago.usuario)
    desde = max(hoy, hasta_actual + timedelta(days=1)) if hasta_actual else hoy
    pago.estado = PagoMembresia.APROBADO
    pago.vigente_desde = desde
    pago.vigente_hasta = desde + timedelta(days=dias_periodo() - 1)
    pago.revisado_en = timezone.now()
    pago.revisado_por = admin
    pago.save()
    return pago


def rechazar(pago, admin, motivo):
    motivo = (motivo or "").strip()[:250]
    if not motivo:
        raise ErrorMembresia("Indica el motivo del rechazo.")
    if pago.estado != PagoMembresia.PENDIENTE:
        raise ErrorMembresia("Ese pago ya fue revisado.")
    pago.estado = PagoMembresia.RECHAZADO
    pago.motivo_rechazo = motivo
    pago.revisado_en = timezone.now()
    pago.revisado_por = admin
    pago.save()
    return pago


def activar_cortesia(user, admin):
    """El administrador activa un mes sin que la persona registre pago."""
    pago = PagoMembresia.objects.create(usuario=user, monto=Decimal("0"), metodo=PagoMembresia.CORTESIA,
                                        referencia=_referencia(), titular="Administración")
    return aprobar(pago, admin)
