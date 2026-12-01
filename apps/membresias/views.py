"""Pantalla de membresía (usuarios) y validación de pagos (panel de administración)."""
from django.contrib import messages
from django.contrib.auth.decorators import login_required
from django.core.paginator import Paginator
from django.db.models import Q
from django.shortcuts import get_object_or_404, redirect, render
from django.utils import timezone
from django.views.decorators.http import require_POST

from apps.cuentas.models import BitacoraAdmin, Rol, Usuario
from apps.cuentas.views import requiere_roles

from . import servicios
from .models import PagoMembresia

MESES = [(i, f"{i:02d} · {n}") for i, n in enumerate(
    ["Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"], start=1)]

VALIDAN = (Rol.SUPERADMIN, Rol.ADMIN_FINANCIERO, Rol.ADMIN_OPERATIVO)


@login_required
def estado(request):
    if not servicios.requiere(request.user):
        return redirect("portal:entrada")
    if request.method == "POST":
        try:
            pago = servicios.registrar_pago(request.user, request.POST.get("metodo", ""),
                                            request.POST.get("titular", ""), request.POST.get("numero", ""),
                                            request.POST.get("vence_mes"), request.POST.get("vence_anio"))
            messages.success(request, f"Pago simulado registrado (folio {pago.referencia}). Un administrador lo validará en breve.")
        except servicios.ErrorMembresia as e:
            messages.error(request, str(e))
        return redirect("membresias:estado")
    hoy = timezone.localdate()
    return render(request, "membresias/estado.html", {
        "m": servicios.resumen(request.user),
        "historial": request.user.pagos_membresia.all()[:12],
        "metodos": [m for m in PagoMembresia.METODOS if m[0] != PagoMembresia.CORTESIA],
        "meses": MESES, "anios": range(hoy.year, hoy.year + 13), "hoy": hoy,
    })


# ------------------------------------------------------------ panel de administración
@requiere_roles(*VALIDAN)
def panel_lista(request):
    estado = request.GET.get("estado", PagoMembresia.PENDIENTE)
    q = request.GET.get("q", "").strip()
    qs = PagoMembresia.objects.select_related("usuario", "revisado_por")
    if estado:
        qs = qs.filter(estado=estado)
    if q:
        qs = qs.filter(Q(referencia__icontains=q) | Q(usuario__username__icontains=q) | Q(usuario__email__icontains=q)
                       | Q(usuario__first_name__icontains=q) | Q(usuario__last_name__icontains=q))
    pagina = Paginator(qs, 20).get_page(request.GET.get("pagina"))
    # Cuentas sin membresía activa, para activarlas sin pago (cortesía).
    sin_membresia = [u for u in Usuario.objects.filter(is_active=True).order_by("username")[:300]
                     if servicios.requiere(u) and not servicios.activa(u)]
    return render(request, "panel/membresias.html", {
        "pagina": pagina, "estado": estado, "q": q, "estados": PagoMembresia.ESTADOS,
        "pendientes": PagoMembresia.objects.filter(estado=PagoMembresia.PENDIENTE).count(),
        "sin_membresia": sin_membresia, "precio": servicios.precio(), "dias": servicios.dias_periodo(),
    })


@requiere_roles(*VALIDAN)
@require_POST
def panel_revisar(request, pk):
    pago = get_object_or_404(PagoMembresia.objects.select_related("usuario"), pk=pk)
    try:
        if request.POST.get("accion") == "aprobar":
            servicios.aprobar(pago, request.user)
            pago.refresh_from_db()
            BitacoraAdmin.registrar(request.user, "Membresía aprobada", pago, f"Vigente hasta {pago.vigente_hasta:%d/%m/%Y}")
            messages.success(request, f"{pago.usuario}: membresía activa hasta {pago.vigente_hasta:%d/%m/%Y}.")
        else:
            servicios.rechazar(pago, request.user, request.POST.get("motivo", ""))
            BitacoraAdmin.registrar(request.user, "Membresía rechazada", pago, pago.motivo_rechazo)
            messages.success(request, f"Pago {pago.referencia} rechazado.")
    except servicios.ErrorMembresia as e:
        messages.error(request, str(e))
    return redirect("panel:membresias")


@requiere_roles(*VALIDAN)
@require_POST
def panel_cortesia(request):
    usuario = get_object_or_404(Usuario, pk=request.POST.get("usuario") or 0)
    if not servicios.requiere(usuario):
        messages.error(request, "Esa cuenta no necesita membresía.")
        return redirect("panel:membresias")
    pago = servicios.activar_cortesia(usuario, request.user)
    BitacoraAdmin.registrar(request.user, "Membresía activada sin pago", pago, f"Vigente hasta {pago.vigente_hasta:%d/%m/%Y}")
    messages.success(request, f"{usuario}: membresía activa hasta {pago.vigente_hasta:%d/%m/%Y}.")
    return redirect("panel:membresias")
