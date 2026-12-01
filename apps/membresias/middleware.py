"""Web: sin membresía activa, la cuenta solo puede ver la pantalla de membresía (y cerrar sesión)."""
from django.shortcuts import redirect

from . import servicios

LIBRES = ("/membresia/", "/cuentas/salir/", "/cuentas/entrar/", "/static/", "/media/", "/api/", "/admin/", "/panel/")


class MembresiaMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        user = getattr(request, "user", None)
        if (user is not None and user.is_authenticated and not request.path.startswith(LIBRES)
                and servicios.requiere(user) and not servicios.activa(user)):
            return redirect("membresias:estado")
        return self.get_response(request)
