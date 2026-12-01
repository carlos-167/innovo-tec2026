"""Permiso global de la API (va en DEFAULT_PERMISSION_CLASSES).

Vive aparte de api.py y no importa rest_framework.views: DRF carga este módulo
mientras inicializa sus propias vistas, y esa importación sería circular.
"""
from rest_framework import permissions
from rest_framework.exceptions import PermissionDenied


class MembresiaActiva(permissions.BasePermission):
    """Sin membresía activa solo se permiten las vistas marcadas con `sin_membresia = True`."""

    def has_permission(self, request, view):
        user = request.user
        if not (user and user.is_authenticated) or getattr(view, "sin_membresia", False):
            return True
        from . import servicios

        if servicios.requiere(user) and not servicios.activa(user):
            raise PermissionDenied({"detalle": "Tu membresía no está activa. Registra el pago para continuar.",
                                    "codigo": "membresia_inactiva"})
        return True
