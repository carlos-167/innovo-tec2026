"""GET /api/v1/centros/?estado= · centros de acopio para el mapa de la app (incluido el plan gratuito)."""
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import ENTIDADES_PRINCIPALES
from .views import centros_activos, entidades_con_centros


class CentrosView(APIView):
    plan_gratuito = True

    def get(self, request):
        centros = [c.como_dict() for c in centros_activos()]
        estado = request.query_params.get("estado", "").strip()
        visibles = [c for c in centros if c["estado_geo"] == estado] if estado else centros
        return Response({"entidades": entidades_con_centros(centros), "principales": ENTIDADES_PRINCIPALES,
                         "centros": visibles})
