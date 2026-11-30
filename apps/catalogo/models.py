from decimal import Decimal

from django.core.validators import MaxValueValidator, MinValueValidator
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


class TarifaComision(models.Model):
    """Porcentajes de comisión configurables por categoría y/o tipo de usuario (RN-003, RN-004).

    Se elige la tarifa activa más específica. Sin categoría ni tipo de usuario = tarifa general.
    """

    TIPOS_USUARIO = [("", "Todos"), ("particular", "Particular"), ("empresa", "Empresa")]
    nombre = models.CharField(max_length=100)
    categoria = models.ForeignKey(Categoria, null=True, blank=True, on_delete=models.CASCADE, related_name="tarifas")
    tipo_usuario = models.CharField(max_length=12, choices=TIPOS_USUARIO, blank=True)
    pct_generador = models.DecimalField("% comisión generador", max_digits=5, decimal_places=2, default=Decimal("5.00"),
                                        validators=[MinValueValidator(0), MaxValueValidator(100)])
    pct_comprador = models.DecimalField("% comisión comprador", max_digits=5, decimal_places=2, default=Decimal("5.00"),
                                        validators=[MinValueValidator(0), MaxValueValidator(100)])
    activa = models.BooleanField(default=True)
    actualizada = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-activa", "categoria__nombre", "tipo_usuario"]
        verbose_name = "tarifa de comisión"
        verbose_name_plural = "tarifas de comisión"

    def __str__(self):
        return f"{self.nombre} (G {self.pct_generador}% / C {self.pct_comprador}%)"

    @classmethod
    def resolver(cls, categoria, tipo_generador="", tipo_comprador=""):
        """Devuelve (pct_generador, pct_comprador) vigentes para una operación."""

        def mejor(tipo_usuario):
            candidatas = []
            for t in cls.objects.filter(activa=True):
                if t.categoria_id and t.categoria_id != getattr(categoria, "id", None):
                    continue
                if t.tipo_usuario and t.tipo_usuario != tipo_usuario:
                    continue
                candidatas.append((2 * bool(t.categoria_id) + bool(t.tipo_usuario), t))
            candidatas.sort(key=lambda x: x[0], reverse=True)
            return candidatas[0][1] if candidatas else None

        tg = mejor(tipo_generador)
        tc = mejor(tipo_comprador)
        return (tg.pct_generador if tg else Decimal("0.00"), tc.pct_comprador if tc else Decimal("0.00"))
