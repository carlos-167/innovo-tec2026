from django.db import models


class Categoria(models.Model):
    COMERCIALIZABLE, REUTILIZABLE, ESPECIALIZADA = "comercializable", "reutilizable", "especializada"
    TIPOS = [
        (COMERCIALIZABLE, "Residuo comercializable"),
        (REUTILIZABLE, "Producto reutilizable"),
        (ESPECIALIZADA, "Requiere gestión especializada"),
    ]
    nombre = models.CharField(max_length=80, unique=True)
    tipo = models.CharField(max_length=20, choices=TIPOS, default=COMERCIALIZABLE)
    descripcion = models.CharField(max_length=250, blank=True)
    activa = models.BooleanField(default=True)

    class Meta:
        ordering = ["nombre"]
        verbose_name = "categoría"

    def __str__(self):
        return self.nombre


class Material(models.Model):
    UNIDADES = [("kg", "Kilogramo"), ("ton", "Tonelada"), ("pza", "Pieza"), ("lt", "Litro"), ("m3", "Metro cúbico")]
    categoria = models.ForeignKey(Categoria, on_delete=models.PROTECT, related_name="materiales")
    nombre = models.CharField(max_length=100)
    descripcion = models.TextField(blank=True)
    unidad = models.CharField("unidad permitida", max_length=5, choices=UNIDADES, default="kg")
    condiciones_almacenamiento = models.CharField(max_length=250, blank=True)
    requisitos_manejo = models.CharField(max_length=250, blank=True)
    restricciones = models.CharField(max_length=250, blank=True)
    activo = models.BooleanField(default=True)

    class Meta:
        ordering = ["categoria__nombre", "nombre"]
        unique_together = ("categoria", "nombre")

    def __str__(self):
        return f"{self.nombre} ({self.categoria})"
