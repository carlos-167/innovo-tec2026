from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.urls import include, path, re_path
from django.views.static import serve

admin.site.site_header = "LÜMA · Administración técnica"
admin.site.site_title = "LÜMA"

urlpatterns = [
    path("admin/", admin.site.urls),
    path("cuentas/", include("apps.cuentas.urls")),
    path("panel/", include("apps.panel.urls")),
    path("membresia/", include("apps.membresias.urls")),
    path("centros/", include("apps.centros.urls")),
    path("api/v1/", include("apps.api.urls")),
    path("", include("apps.portal.urls")),
]

if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
elif settings.STORAGES["default"]["BACKEND"].endswith("FileSystemStorage"):
    # Sin Supabase Storage configurado, Django sirve las fotos también en producción
    # (en Render se pierden al volver a desplegar; para conservarlas configura SUPABASE_S3_*).
    urlpatterns += [re_path(r"^media/(?P<path>.*)$", serve, {"document_root": settings.MEDIA_ROOT})]
