from functools import wraps

from django.contrib import messages
from django.contrib.auth import login
from django.contrib.auth.decorators import login_required
from django.contrib.auth.views import LoginView
from django.core.exceptions import PermissionDenied
from django.shortcuts import get_object_or_404, redirect, render

from .forms import DocumentoEmpresaForm, EmpresaForm, PerfilForm, PreferenciasForm, RegistroEmpresaForm
from .models import Empresa


def requiere_roles(*codigos):
    """RNF-003: control de acceso por roles. El superusuario siempre pasa."""

    def deco(vista):
        @wraps(vista)
        @login_required
        def envoltura(request, *args, **kwargs):
            if not request.user.tiene_rol(*codigos):
                raise PermissionDenied
            return vista(request, *args, **kwargs)

        return envoltura

    return deco


class Login(LoginView):
    template_name = "cuentas/login.html"
    redirect_authenticated_user = True


def registro(request, tipo="empresa"):
    """Solo las empresas se registran por la web; verificarlas es una acción de administración."""
    form = RegistroEmpresaForm(request.POST or None)
    if request.method == "POST" and form.is_valid():
        user = form.save()
        login(request, user, backend="apps.cuentas.backends.EmailOUsernameBackend")
        messages.success(request, "Empresa registrada. Un administrador revisará tus datos para verificarla; mientras tanto puedes completar tus documentos.")
        return redirect("cuentas:empresa", pk=user.empresas_activas().first().pk)
    return render(request, "cuentas/registro.html", {"form": form, "tipo": tipo})


@login_required
def perfil(request):
    """Configuración: apariencia de la web, datos del perfil y empresas."""
    seccion = request.POST.get("seccion", "perfil") if request.method == "POST" else ""
    form = PerfilForm(request.POST if seccion == "perfil" else None, instance=request.user)
    pref = PreferenciasForm(request.POST if seccion == "apariencia" else None, instance=request.user)
    if seccion == "perfil" and form.is_valid():
        form.save()
        messages.success(request, "Perfil actualizado.")
        return redirect("cuentas:perfil")
    if seccion == "apariencia" and pref.is_valid():
        pref.save()
        messages.success(request, "Apariencia guardada.")
        return redirect("cuentas:perfil")
    base = "panel/base_panel.html" if request.user.es_personal_admin else "portal/base_cuenta.html"
    return render(request, "cuentas/perfil.html", {"form": form, "pref": pref, "base_plantilla": base})


@login_required
def empresa(request, pk):
    emp = get_object_or_404(Empresa, pk=pk, miembros__usuario=request.user)
    form = EmpresaForm(instance=emp)
    doc_form = DocumentoEmpresaForm()
    if request.method == "POST":
        if "subir_documento" in request.POST:
            doc_form = DocumentoEmpresaForm(request.POST, request.FILES)
            if doc_form.is_valid():
                d = doc_form.save(commit=False)
                d.empresa = emp
                d.save()
                if emp.estado_verificacion == Empresa.PENDIENTE:
                    emp.estado_verificacion = Empresa.EN_REVISION
                    emp.save(update_fields=["estado_verificacion"])
                messages.success(request, "Documento cargado. Tu empresa quedó en revisión.")
                return redirect("cuentas:empresa", pk=emp.pk)
        else:
            form = EmpresaForm(request.POST, instance=emp)
            if form.is_valid():
                form.save()
                messages.success(request, "Datos de la empresa actualizados.")
                return redirect("cuentas:empresa", pk=emp.pk)
    return render(request, "cuentas/empresa.html", {"empresa": emp, "form": form, "doc_form": doc_form})
