from django.urls import path

from . import views

app_name = "panel"
urlpatterns = [
    path("", views.inicio, name="inicio"),
    path("exportar/<str:formato>/", views.exportar, name="exportar"),
    path("moderacion/", views.moderacion, name="moderacion"),
    path("moderacion/publicacion/<int:pk>/", views.moderar_publicacion, name="moderar_publicacion"),
    path("moderacion/alimento/<int:pk>/", views.moderar_alimento, name="moderar_alimento"),
    path("empresas/", views.empresas, name="empresas"),
    path("empresas/<int:pk>/", views.empresa_detalle, name="empresa_detalle"),
    path("empresas/<int:pk>/verificar/", views.verificar_empresa, name="verificar_empresa"),
    path("usuarios/", views.usuarios, name="usuarios"),
    path("usuarios/nuevo/", views.usuario_crear, name="usuario_crear"),
    path("usuarios/<int:pk>/", views.usuario_editar, name="usuario_editar"),
    path("catalogo/<str:clave>/", views.crud_lista, name="crud_lista"),
    path("catalogo/<str:clave>/nuevo/", views.crud_editar, name="crud_nuevo"),
    path("catalogo/<str:clave>/<int:pk>/", views.crud_editar, name="crud_editar"),
    path("catalogo/<str:clave>/<int:pk>/borrar/", views.crud_borrar, name="crud_borrar"),
    path("finanzas/", views.finanzas, name="finanzas"),
    path("finanzas/nueva/", views.operacion_nueva, name="operacion_nueva"),
    path("finanzas/<int:pk>/", views.finanzas_operacion, name="finanzas_operacion"),
    path("finanzas/<int:pk>/accion/", views.finanzas_accion, name="finanzas_accion"),
    path("facturas/", views.facturas, name="facturas"),
    path("facturas/<int:pk>/cfdi/", views.factura_cfdi, name="factura_cfdi"),
    path("disputas/", views.disputas, name="disputas"),
    path("disputas/<int:pk>/resolver/", views.disputa_resolver, name="disputa_resolver"),
    path("bitacora/", views.bitacora, name="bitacora"),
]
