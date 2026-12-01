"""Permiso global de la API (va en DEFAULT_PERMISSION_CLASSES).

Vive aparte de api.py y no importa rest_framework.views: DRF carga este módulo
mientras inicializa sus propias vistas, y esa importación sería circular.

- Vistas con `sin_membresia = True`: siempre (perfil, cerrar sesión, pagar).
- Vistas con `plan_gratuito = True`: también sin membresía, pero solo para DONACIONES
  (los objetos que no son donación no se pueden modificar) y el mapa de centros.
- Todo lo demás (estadísticas, etc.) requiere membresía activa.
"""
from rest_framework import permissions
from rest_framework.exceptions import PermissionDenied

MENSAJE = "Tu membresía no está activa. Con el plan gratuito puedes donar, recibir donaciones y ver el mapa de centros."
MENSAJE_DONACION = "Con el plan gratuito solo puedes operar donaciones. Activa tu membresía para vender o intercambiar."


def negar(mensaje=MENSAJE):
    raise PermissionDenied({"detalle": mensaje, "codigo": "membresia_inactiva"})


class MembresiaActiva(permissions.BasePermission):

    def has_permission(self, request, view):
        user = request.user
        if not (user and user.is_authenticated) or getattr(view, "sin_membresia", False):
            return True
        from . import servicios

        if servicios.plan_completo(user) or getattr(view, "plan_gratuito", False):
            return True
        negar()

    def has_object_permission(self, request, view, obj):
        user = request.user
        if request.method in permissions.SAFE_METHODS or not (user and user.is_authenticated):
            return True
        from . import servicios

        if not servicios.plan_completo(user) and not servicios.es_donacion(obj):
            negar(MENSAJE_DONACION)
        return True
