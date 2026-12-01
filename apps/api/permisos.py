"""Quién puede hacer qué desde las apps móviles.

Una persona actúa por sí misma o a nombre de las empresas a las que pertenece
(EmpresaUsuario), igual que en el portal web.
"""
from django.db.models import Q

from apps.cuentas.models import Empresa, Rol
from apps.operaciones.models import Operacion


def ids_empresas(user):
    if not hasattr(user, "_ids_empresas_api"):
        user._ids_empresas_api = list(user.empresas_activas().values_list("id", flat=True))
    return user._ids_empresas_api


def q_mias(user, campo_usuario, campo_empresa):
    """Registros del usuario o de cualquiera de sus empresas."""
    return Q(**{campo_usuario: user}) | Q(**{f"{campo_empresa}__in": ids_empresas(user)})


def es_dueno(user, obj, campo_usuario="usuario", campo_empresa="empresa"):
    if getattr(obj, f"{campo_usuario}_id") == user.id:
        return True
    empresa_id = getattr(obj, f"{campo_empresa}_id")
    return bool(empresa_id and empresa_id in ids_empresas(user))


def puede_publicar(user):
    """Particulares (R08) publican a su nombre; los demás, a nombre de una empresa verificada."""
    if user.tiene_rol(Rol.PARTICULAR):
        return True
    return user.empresas_activas().filter(estado_verificacion=Empresa.APROBADA).exists()


def puede_solicitar(user):
    return user.tiene_rol(Rol.COMPRADOR, Rol.GESTOR, Rol.PARTICULAR)


def acciones_operacion(op, rol):
    """Siguientes pasos que la app puede ofrecer, según el estado y el papel del usuario.

    Coinciden con las validaciones de apps.operaciones.services; el servidor vuelve a validar.
    """
    if rol is None:
        return []
    acciones = []
    if op.estado == Operacion.ACEPTADA:
        acciones.append("programar")
    if op.estado == Operacion.PROGRAMADA:
        acciones.append("en_transito")
    if op.estado in (Operacion.PROGRAMADA, Operacion.EN_TRANSITO):
        acciones.append("registrar_entrega")
    if op.estado == Operacion.ENTREGADA and rol == "comprador":
        acciones.append("confirmar_recepcion")
    if op.estado in Operacion.ESTADOS_CANCELABLES:
        acciones.append("cancelar")
    if op.estado not in (Operacion.CANCELADA, Operacion.FINALIZADA, Operacion.EN_DISPUTA):
        acciones.append("disputa")
    return acciones
