from django.urls import path

from . import views

app_name = "portal"
urlpatterns = [
    path("", views.entrada, name="entrada"),
    path("mi/publicaciones/", views.mis_publicaciones, name="mis_publicaciones"),
    path("mi/publicaciones/nueva/", views.publicacion_crear, name="publicacion_crear"),
    path("mi/publicaciones/<int:pk>/", views.publicacion_detalle, name="publicacion_detalle"),
    path("mi/publicaciones/<int:pk>/editar/", views.publicacion_editar, name="publicacion_editar"),
    path("mi/publicaciones/<int:pk>/accion/", views.publicacion_accion, name="publicacion_accion"),
    path("mi/historial/", views.historial, name="historial"),
    path("mi/historial/analisis/", views.historial_analisis, name="historial_analisis"),
    path("mi/operaciones/<int:pk>/", views.operacion_detalle, name="operacion_detalle"),
]
