"""Zona de empresas: gestionar varias publicaciones y consultar su historial completo.

El resto de acciones (moderar, finanzas, usuarios, catálogo, estadísticas, contenido, disputas)
vive en el panel de administración (apps.panel).
"""
from functools import wraps

from django.contrib import messages
from django.contrib.auth.decorators import login_required
from django.core.paginator import Paginator
from django.db.models import Q
from django.http import Http404, JsonResponse
from django.shortcuts import get_object_or_404, redirect, render
from django.views.decorators.http import require_POST

from apps.membresias.servicios import plan_completo
from apps.marketplace.models import HistorialPublicacion, Publicacion
from apps.operaciones.models import Operacion

from . import ia, resumen
from .forms import PublicacionForm


def _ids_empresas(user):
    return list(user.empresas_activas().values_list("id", flat=True))


def _mias_q(user, campo_usuario, campo_empresa):
    return Q(**{campo_usuario: user}) | Q(**{f"{campo_empresa}__in": _ids_empresas(user)})


def _paginar(request, qs, por_pagina=12):
    return Paginator(qs, por_pagina).get_page(request.GET.get("pagina"))


def solo_empresas(vista):
    """Esta zona es para usuarios que pertenecen a una empresa."""

    @wraps(vista)
    @login_required
    def envoltura(request, *args, **kwargs):
        if not request.user.empresas_activas().exists():
            return redirect("portal:entrada")
        return vista(request, *args, **kwargs)

    return envoltura


def entrada(request):
    """Punto de entrada tras iniciar sesión: cada quien va a su zona."""
    u = request.user
    if not u.is_authenticated:
        return redirect("cuentas:login")
    if u.es_personal_admin:
        return redirect("panel:inicio")
    if u.empresas_activas().exists():
        return redirect("portal:mis_publicaciones")
    # Particulares: en la web tienen el mapa de centros; lo demás lo hacen en la app.
    return redirect("centros:mapa")


@solo_empresas
def mis_publicaciones(request):
    qs = Publicacion.objects.filter(_mias_q(request.user, "usuario", "empresa")).select_related("material__categoria", "empresa")
    estado, q = request.GET.get("estado", ""), request.GET.get("q", "").strip()
    if estado:
        qs = qs.filter(estado=estado)
    if q:
        qs = qs.filter(titulo__icontains=q)
    return render(request, "portal/mis_publicaciones.html", {
        "pagina": _paginar(request, qs.distinct()), "estados": Publicacion.ESTADOS, "estado": estado, "q": q,
        **resumen.tablero(request.user),
    })


@solo_empresas
def publicacion_detalle(request, pk):
    pub = get_object_or_404(Publicacion.objects.select_related("material__categoria", "empresa", "usuario").filter(_mias_q(request.user, "usuario", "empresa")).distinct(), pk=pk)
    return render(request, "portal/publicacion_detalle.html", {"pub": pub})


@solo_empresas
def publicacion_crear(request):
    form = PublicacionForm(request.POST or None, request.FILES or None, user=request.user,
                           solo_donacion=not plan_completo(request.user))
    if request.method == "POST" and form.is_valid():
        p = form.save(commit=False)
        p.usuario, p.empresa, p.estado = request.user, form.empresa, Publicacion.PENDIENTE
        p.save()
        HistorialPublicacion.objects.create(publicacion=p, usuario=request.user, descripcion="Publicación creada y enviada a revisión")
        messages.success(request, "Publicación enviada a revisión. Un administrador la aprobará o rechazará.")
        return redirect("portal:mis_publicaciones")
    return render(request, "portal/publicacion_form.html", {"form": form, "titulo": "Nueva publicación"})


@solo_empresas
def publicacion_editar(request, pk):
    pub = get_object_or_404(Publicacion.objects.filter(_mias_q(request.user, "usuario", "empresa")).distinct(), pk=pk)
    solo_donacion = not plan_completo(request.user)
    if solo_donacion and pub.modalidad != Publicacion.DONACION:
        messages.info(request, "Con el plan gratuito solo puedes editar donaciones. Activa tu membresía para vender o intercambiar.")
        return redirect("membresias:estado")
    form = PublicacionForm(request.POST or None, request.FILES or None, instance=pub, user=request.user,
                           solo_donacion=solo_donacion)
    if request.method == "POST" and form.is_valid():
        p = form.save(commit=False)
        p.empresa = form.empresa
        cambios = ", ".join(form.changed_data)
        if p.estado in (Publicacion.PUBLICADA, Publicacion.RECHAZADA, Publicacion.PAUSADA, Publicacion.RESERVADA_PARCIAL) and set(form.changed_data) - {"disponibilidad", "descripcion", "foto"}:
            p.estado = Publicacion.PENDIENTE  # los cambios sustanciales vuelven a moderación
            p.motivo_rechazo = ""
        p.actualizar_estado_por_reserva()
        p.save()
        HistorialPublicacion.objects.create(publicacion=p, usuario=request.user, descripcion=f"Editada ({cambios or 'sin cambios'})")
        messages.success(request, "Publicación actualizada.")
        return redirect("portal:publicacion_detalle", pk=p.pk)
    return render(request, "portal/publicacion_form.html", {"form": form, "titulo": f"Editar «{pub.titulo}»"})



@solo_empresas
@require_POST
def publicacion_accion(request, pk):
    pub = get_object_or_404(Publicacion.objects.filter(_mias_q(request.user, "usuario", "empresa")).distinct(), pk=pk)
    accion = request.POST.get("accion")
    if accion == "pausar" and pub.estado in Publicacion.ESTADOS_VISIBLES:
        pub.estado = Publicacion.PAUSADA
    elif accion == "reanudar" and pub.estado == Publicacion.PAUSADA:
        pub.estado = Publicacion.PUBLICADA
        pub.actualizar_estado_por_reserva()
    elif accion == "finalizar" and pub.estado in (Publicacion.PUBLICADA, Publicacion.PAUSADA, Publicacion.RESERVADA_PARCIAL, Publicacion.AGOTADA, Publicacion.RESERVADA):
        pub.estado = Publicacion.FINALIZADA
    else:
        messages.error(request, "Esa acción no aplica al estado actual.")
        return redirect("portal:mis_publicaciones")
    pub.save()
    HistorialPublicacion.objects.create(publicacion=pub, usuario=request.user, descripcion=f"Estado → {pub.get_estado_display()}")
    messages.success(request, f"Publicación: {pub.get_estado_display().lower()}.")
    return redirect("portal:mis_publicaciones")


def _operaciones_empresa(user):
    return (Operacion.objects.filter(_mias_q(user, "generador", "generador_empresa") | _mias_q(user, "comprador", "comprador_empresa"))
            .select_related("publicacion__material__categoria", "generador_empresa", "comprador_empresa", "generador", "comprador").distinct())


@solo_empresas
def historial(request):
    """Historial completo: todas las operaciones y publicaciones de la empresa."""
    q = request.GET.get("q", "").strip()
    ops_qs = _operaciones_empresa(request.user)
    pubs_qs = Publicacion.objects.filter(_mias_q(request.user, "usuario", "empresa")).select_related("material").distinct()
    if q:
        ops_qs = ops_qs.filter(Q(folio__icontains=q) | Q(publicacion__titulo__icontains=q))
        pubs_qs = pubs_qs.filter(titulo__icontains=q)
    return render(request, "portal/historial.html", {
        "operaciones": _paginar(request, ops_qs, 15), "publicaciones": pubs_qs[:50], "q": q,
        "resumen": resumen.resumen_historial(request.user), "ia_disponible": ia.disponible(),
    })


@solo_empresas
@require_POST
def historial_analisis(request):
    """Analista IA: interpreta el historial (o responde una pregunta) y devuelve JSON."""
    try:
        datos = resumen.datos_para_ia(request.user)
        return JsonResponse({"ok": True, **ia.analizar(request.user.pk, datos, request.POST.get("pregunta", ""))})
    except ia.ErrorIA as e:
        return JsonResponse({"ok": False, "error": str(e)}, status=503)


@solo_empresas
def operacion_detalle(request, pk):
    """Consulta (solo lectura) de una operación de la empresa."""
    op = get_object_or_404(_operaciones_empresa(request.user), pk=pk)
    return render(request, "portal/operacion_detalle.html", {
        "op": op, "historial": op.historial.select_related("usuario"), "incidencias": op.incidencias.all(),
    })
