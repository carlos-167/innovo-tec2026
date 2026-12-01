from django.contrib import admin

from .models import CentroAcopio


@admin.register(CentroAcopio)
class CentroAcopioAdmin(admin.ModelAdmin):
    list_display = ("nombre", "tipo", "municipio", "estado_geo", "activo")
    list_filter = ("estado_geo", "tipo", "activo")
    search_fields = ("nombre", "municipio", "direccion")
