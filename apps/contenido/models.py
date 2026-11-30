from django.conf import settings
from django.db import models
from django.utils import timezone
from django.utils.text import slugify


class Articulo(models.Model):
    TIPOS = [("articulo", "Artículo"), ("recomendacion", "Recomendación"), ("campana", "Campaña"), ("evento", "Evento"), ("reto", "Reto")]
    titulo = models.CharField(max_length=200)
    slug = models.SlugField(max_length=220, unique=True, blank=True)
    tipo = models.CharField(max_length=15, choices=TIPOS, default="articulo")
    resumen = models.CharField(max_length=300, blank=True)
    cuerpo = models.TextField()
    publicado = models.BooleanField(default=False)
    fecha_publicacion = models.DateTimeField(null=True, blank=True, help_text="Si es futura, se programa su aparición")
    autor = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL)
    creado = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-fecha_publicacion", "-creado"]
        verbose_name = "artículo"

    def __str__(self):
        return self.titulo

    def save(self, *args, **kwargs):
        if not self.slug:
            base = slugify(self.titulo)[:200] or "articulo"
            slug, n = base, 1
            while Articulo.objects.filter(slug=slug).exclude(pk=self.pk).exists():
                n += 1
                slug = f"{base}-{n}"
            self.slug = slug
        if self.publicado and not self.fecha_publicacion:
            self.fecha_publicacion = timezone.now()
        super().save(*args, **kwargs)

    @classmethod
    def visibles(cls):
        return cls.objects.filter(publicado=True, fecha_publicacion__lte=timezone.now())


class ParticipacionContenido(models.Model):
    articulo = models.ForeignKey(Articulo, on_delete=models.CASCADE, related_name="participaciones")
    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    fecha = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = ("articulo", "usuario")
