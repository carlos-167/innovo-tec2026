from django.urls import path

from . import views

app_name = "membresias"
urlpatterns = [
    path("", views.estado, name="estado"),
]
