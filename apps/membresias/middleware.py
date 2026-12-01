"""Web: sin membresía activa aplica el plan gratuito (donaciones y mapa de centros).

Lo exclusivo de la membresía (historial con analista IA) redirige a la pantalla de membresía.
Las donaciones se controlan en los formularios del portal (solo modalidad «donación»).
"""
from django.contrib import messages
from django.shortcuts import redirect

from . import servicios

SOLO_MEMBRESIA = ("/mi/historial/",)


class MembresiaMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        user = getattr(request, "user", None)
        if (user is not None and user.is_authenticated and request.path.startswith(SOLO_MEMBRESIA)
                and not servicios.plan_completo(user)):
            messages.info(request, "El historial completo con analista IA es parte de la membresía.")
            return redirect("membresias:estado")
        return self.get_response(request)
