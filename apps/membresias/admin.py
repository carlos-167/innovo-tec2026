from django.contrib import admin

from .models import PagoMembresia


@admin.register(PagoMembresia)
class PagoMembresiaAdmin(admin.ModelAdmin):
    list_display = ("referencia", "usuario", "monto", "metodo", "estado", "vigente_desde", "vigente_hasta", "creado")
    list_filter = ("estado", "metodo")
    search_fields = ("referencia", "usuario__username", "usuario__email")
