from django.contrib import admin
from django.contrib.auth.admin import UserAdmin

from .models import BitacoraAdmin, DocumentoEmpresa, Empresa, EmpresaUsuario, Rol, Usuario


@admin.register(Usuario)
class UsuarioAdmin(UserAdmin):
    fieldsets = UserAdmin.fieldsets + (("EcoCircular", {"fields": ("telefono", "roles", "contacto_verificado", "suspendido_motivo")}),)
    list_display = ("username", "email", "is_active", "is_staff")
    filter_horizontal = ("roles", "groups", "user_permissions")


admin.site.register([Rol, Empresa, EmpresaUsuario, DocumentoEmpresa, BitacoraAdmin])
