from django.contrib.auth.views import LogoutView
from django.urls import path
from django.views.generic import RedirectView

from . import views

app_name = "cuentas"
urlpatterns = [
    path("entrar/", views.Login.as_view(), name="login"),
    path("salir/", LogoutView.as_view(), name="logout"),
    path("registro/", RedirectView.as_view(pattern_name="cuentas:registro_empresa"), name="registro"),
    path("registro/empresa/", views.registro, {"tipo": "empresa"}, name="registro_empresa"),
    path("perfil/", views.perfil, name="perfil"),
    path("empresa/<int:pk>/", views.empresa, name="empresa"),
]
