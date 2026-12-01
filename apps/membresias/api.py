"""API de membresía para la app móvil (pago simulado)."""
from rest_framework.response import Response
from rest_framework.views import APIView

from . import servicios


def datos(user, request=None):
    """Resumen serializable (montos como texto, igual que el resto de la API)."""
    r = servicios.resumen(user)
    p, rech = r["pendiente"], r["rechazo"]
    return {
        "requerida": r["requerida"],
        "activa": r["activa"],
        "plan": r["plan"],
        "vigente_hasta": r["vigente_hasta"].isoformat() if r["vigente_hasta"] else None,
        "dias_restantes": r["dias_restantes"],
        "precio": f"{r['precio']:.2f}",
        "moneda": r["moneda"],
        "periodo": r["periodo"],
        "dias_periodo": r["dias_periodo"],
        "pendiente": None if not p else {
            "referencia": p.referencia, "monto": f"{p.monto:.2f}", "metodo": p.metodo, "creado": p.creado.isoformat(),
        },
        "rechazo": None if not rech else {"referencia": rech.referencia, "motivo": rech.motivo_rechazo},
    }


class MembresiaView(APIView):
    """GET /api/v1/membresia/ · estado de la membresía de quien inició sesión."""

    sin_membresia = True

    def get(self, request):
        return Response(datos(request.user))


class PagarMembresiaView(APIView):
    """POST /api/v1/membresia/pagar/ {metodo, titular?, numero?, vence_mes?, vence_anio?} · pago SIMULADO, queda pendiente de validación."""

    sin_membresia = True

    def post(self, request):
        try:
            servicios.registrar_pago(request.user, request.data.get("metodo", ""),
                                     request.data.get("titular", ""), request.data.get("numero", ""),
                                     request.data.get("vence_mes"), request.data.get("vence_anio"))
        except servicios.ErrorMembresia as e:
            return Response({"detalle": str(e)}, status=400)
        return Response(datos(request.user), status=201)
