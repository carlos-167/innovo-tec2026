from django.conf import settings
from django.db import models


class FactorAmbiental(models.Model):
    """Factores de conversión documentados y versionados (sección 8.3). Sin factor, no se estima CO₂."""

    categoria = models.ForeignKey("catalogo.Categoria", on_delete=models.CASCADE, related_name="factores")
    kg_co2e_por_kg = models.DecimalField("kg CO₂e evitados por kg", max_digits=10, decimal_places=4)
    version = models.CharField(max_length=30)
    fuente = models.CharField(max_length=250, help_text="Metodología o documento fuente")
    vigente = models.BooleanField(default=True)
    creado = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["categoria__nombre", "-creado"]
        verbose_name = "factor ambiental"
        verbose_name_plural = "factores ambientales"

    def __str__(self):
        return f"{self.categoria} · {self.kg_co2e_por_kg} kg CO₂e/kg ({self.version})"


class Reporte(models.Model):
    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL)
    formato = models.CharField(max_length=10)
    filtros = models.JSONField(default=dict)
    generado = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-generado"]
