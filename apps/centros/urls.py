from django.urls import path

from . import views

app_name = "centros"
urlpatterns = [
    path("", views.mapa, name="mapa"),
]
