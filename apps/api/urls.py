from django.urls import include, path
from rest_framework.routers import DefaultRouter

from apps.centros.api import CentrosView
from apps.membresias.api import MembresiaView, PagarMembresiaView

from . import views

app_name = "api"

router = DefaultRouter()
router.register("publicaciones", views.PublicacionViewSet, basename="publicacion")
router.register("mis-publicaciones", views.MisPublicacionesViewSet, basename="mi-publicacion")
router.register("solicitudes", views.SolicitudViewSet, basename="solicitud")
router.register("operaciones", views.OperacionViewSet, basename="operacion")
router.register("alimentos", views.AlimentoViewSet, basename="alimento")
router.register("mis-alimentos", views.MisAlimentosViewSet, basename="mi-alimento")
router.register("articulos", views.ArticuloViewSet, basename="articulo")

urlpatterns = [
    path("salud/", views.SaludView.as_view(), name="salud"),
    path("auth/login/", views.LoginView.as_view(), name="login"),
    path("auth/logout/", views.LogoutView.as_view(), name="logout"),
    path("auth/registro/", views.RegistroView.as_view(), name="registro"),
    path("yo/", views.YoView.as_view(), name="yo"),
    path("catalogo/", views.CatalogoView.as_view(), name="catalogo"),
    path("estadisticas/", views.EstadisticasView.as_view(), name="estadisticas"),
    path("notificaciones/", views.NotificacionesView.as_view(), name="notificaciones"),
    path("membresia/", MembresiaView.as_view(), name="membresia"),
    path("centros/", CentrosView.as_view(), name="centros"),
    path("membresia/pagar/", PagarMembresiaView.as_view(), name="membresia_pagar"),
    path("ia/detectar-material/", views.DetectarMaterialView.as_view(), name="detectar_material"),
    path("", include(router.urls)),
]
