"""Centros de acopio que se muestran en el mapa (los captura la administración)."""
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models

ENTIDADES = [
    "Aguascalientes", "Baja California", "Baja California Sur", "Campeche", "Chiapas", "Chihuahua",
    "Ciudad de México", "Coahuila", "Colima", "Durango", "Estado de México", "Guanajuato", "Guerrero",
    "Hidalgo", "Jalisco", "Michoacán", "Morelos", "Nayarit", "Nuevo León", "Oaxaca", "Puebla", "Querétaro",
    "Quintana Roo", "San Luis Potosí", "Sinaloa", "Sonora", "Tabasco", "Tamaulipas", "Tlaxcala", "Veracruz",
    "Yucatán", "Zacatecas",
]
# Zonas en las que se enfoca LÜMA: aparecen primero en el selector del mapa.
ENTIDADES_PRINCIPALES = ["Hidalgo", "Ciudad de México"]


class CentroAcopio(models.Model):
    ACOPIO, RECICLADORA, PUNTO_LIMPIO, ALIMENTOS = "acopio", "recicladora", "punto_limpio", "alimentos"
    TIPOS = [
        (ACOPIO, "Centro de acopio"),
        (RECICLADORA, "Recicladora"),
        (PUNTO_LIMPIO, "Punto limpio / contenedor"),
        (ALIMENTOS, "Banco de alimentos"),
    ]

    nombre = models.CharField(max_length=150)
    tipo = models.CharField(max_length=15, choices=TIPOS, default=ACOPIO)
    descripcion = models.TextField("descripción", blank=True)
    direccion = models.CharField("dirección", max_length=250)
    municipio = models.CharField("municipio o alcaldía", max_length=100)
    estado_geo = models.CharField("estado", max_length=40, choices=[(e, e) for e in ENTIDADES], default="Hidalgo")
    latitud = models.DecimalField(max_digits=9, decimal_places=6,
                                  validators=[MinValueValidator(14), MaxValueValidator(33)])
    longitud = models.DecimalField(max_digits=9, decimal_places=6,
                                   validators=[MinValueValidator(-119), MaxValueValidator(-86)])
    categorias = models.ManyToManyField("catalogo.Categoria", blank=True, related_name="centros",
                                        verbose_name="materiales que recibe")
    horario = models.CharField(max_length=200, blank=True)
    telefono = models.CharField("teléfono", max_length=20, blank=True)
    sitio_web = models.URLField("sitio web", blank=True)
    activo = models.BooleanField(default=True)
    creado = models.DateTimeField(auto_now_add=True)
    actualizado = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["estado_geo", "municipio", "nombre"]
        verbose_name = "centro de acopio"
        verbose_name_plural = "centros de acopio"

    def __str__(self):
        return f"{self.nombre} ({self.municipio}, {self.estado_geo})"

    def como_dict(self):
        return {
            "id": self.pk, "nombre": self.nombre, "tipo": self.tipo, "tipo_display": self.get_tipo_display(),
            "descripcion": self.descripcion, "direccion": self.direccion, "municipio": self.municipio,
            "estado_geo": self.estado_geo, "latitud": float(self.latitud), "longitud": float(self.longitud),
            "categorias": [c.nombre for c in self.categorias.all()], "horario": self.horario,
            "telefono": self.telefono, "sitio_web": self.sitio_web,
        }
