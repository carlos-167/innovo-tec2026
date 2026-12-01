"""Errores de la API con un formato único: {"detalle": "..."} o {"campo": ["..."]}."""
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import exception_handler

from apps.operaciones.services import ErrorNegocio


def manejar_excepcion(exc, context):
    # Reglas de negocio (no se puede reservar más de lo disponible, estado inválido, etc.)
    if isinstance(exc, ErrorNegocio):
        return Response({"detalle": str(exc)}, status=status.HTTP_400_BAD_REQUEST)

    # Validaciones de modelos (por ejemplo PublicacionAlimento.clean)
    if isinstance(exc, DjangoValidationError):
        datos = exc.message_dict if hasattr(exc, "error_dict") else {"detalle": " ".join(exc.messages)}
        return Response(datos, status=status.HTTP_400_BAD_REQUEST)

    respuesta = exception_handler(exc, context)
    if respuesta is not None and isinstance(respuesta.data, dict) and "detail" in respuesta.data:
        respuesta.data["detalle"] = respuesta.data.pop("detail")
    return respuesta
