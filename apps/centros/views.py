"""Mapa de centros de acopio (todas las cuentas, también el plan gratuito) y su alta en el panel."""
from django.contrib import messages
from django.contrib.auth.decorators import login_required
from django.core.paginator import Paginator
from django.db.models import ProtectedError, Q
from django.shortcuts import get_object_or_404, redirect, render
from django.views.decorators.http import require_POST

from apps.catalogo.models import Categoria
from apps.cuentas.models import BitacoraAdmin, Rol
from apps.cuentas.views import requiere_roles

from .forms import CentroForm
from .models import ENTIDADES_PRINCIPALES, CentroAcopio

EDITAN = (Rol.SUPERADMIN, Rol.ADMIN_OPERATIVO)


def centros_activos():
    return CentroAcopio.objects.filter(activo=True).prefetch_related("categorias")


def entidades_con_centros(centros):
    """Hidalgo y CDMX siempre; después, cualquier otro estado que ya tenga centros."""
    otras = sorted({c["estado_geo"] for c in centros} - set(ENTIDADES_PRINCIPALES))
    return ENTIDADES_PRINCIPALES + otras


@login_required
def mapa(request):
    centros = [c.como_dict() for c in centros_activos()]
    u = request.user
    if u.es_personal_admin:
        base = "panel/base_panel.html"
    elif u.empresas_activas().exists():
        base = "portal/base_cuenta.html"
    else:
        base = "base_publica.html"
    return render(request, "centros/mapa.html", {
        "base_plantilla": base, "centros": centros, "entidades": entidades_con_centros(centros),
        "estado_inicial": request.GET.get("estado") or ENTIDADES_PRINCIPALES[0],
        "categorias": Categoria.objects.filter(activa=True).values_list("nombre", flat=True),
        "tipos": CentroAcopio.TIPOS,
    })


# ------------------------------------------------------------ panel
@requiere_roles(*EDITAN)
def panel_lista(request):
    q, estado = request.GET.get("q", "").strip(), request.GET.get("estado", "")
    qs = CentroAcopio.objects.prefetch_related("categorias")
    if q:
        qs = qs.filter(Q(nombre__icontains=q) | Q(municipio__icontains=q) | Q(direccion__icontains=q))
    if estado:
        qs = qs.filter(estado_geo=estado)
    return render(request, "panel/centros.html", {
        "pagina": Paginator(qs, 25).get_page(request.GET.get("pagina")), "q": q, "estado": estado,
        "entidades": sorted(set(CentroAcopio.objects.values_list("estado_geo", flat=True)) | set(ENTIDADES_PRINCIPALES)),
    })


@requiere_roles(*EDITAN)
def panel_editar(request, pk=None):
    centro = get_object_or_404(CentroAcopio, pk=pk) if pk else None
    form = CentroForm(request.POST or None, instance=centro)
    if request.method == "POST" and form.is_valid():
        centro = form.save()
        BitacoraAdmin.registrar(request.user, f"Centro de acopio {'editado' if pk else 'creado'}", centro)
        messages.success(request, f"«{centro.nombre}» guardado.")
        return redirect("panel:centros")
    return render(request, "panel/centro_form.html", {"form": form, "centro": centro})


@requiere_roles(*EDITAN)
@require_POST
def panel_borrar(request, pk):
    centro = get_object_or_404(CentroAcopio, pk=pk)
    try:
        BitacoraAdmin.registrar(request.user, "Centro de acopio eliminado", centro)
        centro.delete()
        messages.success(request, "Centro eliminado.")
    except ProtectedError:
        messages.error(request, "No se puede eliminar; desactívalo en su lugar.")
    return redirect("panel:centros")
