from datetime import date
from decimal import Decimal

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import MinValueValidator
from django.db import models

from apps.marketplace.models import validar_tamano


class PublicacionAlimento(models.Model):
    DONACION, VENTA_DESCUENTO = "donacion", "venta_descuento"
    MODALIDADES = [(DONACION, "Donación"), (VENTA_DESCUENTO, "Venta con descuento")]
    CONSERVACION = [("ambiente", "Temperatura ambiente"), ("refrigerado", "Refrigerado"), ("congelado", "Congelado")]
    PENDIENTE, PUBLICADA, SOLICITADA, ENTREGADA, RECHAZADA, VENCIDA, NO_APROVECHADA, CANCELADA = (
        "pendiente", "publicada", "solicitada", "entregada", "rechazada", "vencida", "no_aprovechada", "cancelada",
    )
    ESTADOS = [
        (PENDIENTE, "Pendiente de revisión"),
        (PUBLICADA, "Publicada"),
        (SOLICITADA, "Solicitada"),
        (ENTREGADA, "Entregada"),
        (RECHAZADA, "Rechazada"),
        (VENCIDA, "Vencida"),
        (NO_APROVECHADA, "No aprovechada"),
        (CANCELADA, "Cancelada"),
    ]
    TIPOS_ALIMENTO = [("panaderia", "Panadería"), ("frutas_verduras", "Frutas y verduras"), ("preparados", "Alimentos preparados"),
                      ("lacteos", "Lácteos"), ("carnes", "Carnes"), ("abarrotes", "Abarrotes"), ("otro", "Otro")]

    establecimiento = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="alimentos_publicados")
    empresa = models.ForeignKey("cuentas.Empresa", null=True, blank=True, on_delete=models.PROTECT, related_name="alimentos")
    nombre = models.CharField(max_length=150)
    tipo_alimento = models.CharField(max_length=20, choices=TIPOS_ALIMENTO, default="otro")
    cantidad_kg = models.DecimalField("cantidad (kg)", max_digits=10, decimal_places=2, validators=[MinValueValidator(Decimal("0.01"))])
    fecha_preparacion = models.DateField(null=True, blank=True)
    fecha_caducidad = models.DateField(null=True, blank=True)
    fecha_consumo_preferente = models.DateField(null=True, blank=True)
    conservacion = models.CharField(max_length=12, choices=CONSERVACION, default="ambiente")
    indicaciones_conservacion = models.CharField(max_length=250, blank=True, help_text="Obligatorio para refrigerados y congelados")
    modalidad = models.CharField(max_length=15, choices=MODALIDADES, default=DONACION)
    precio_por_kg = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    municipio = models.CharField(max_length=100, blank=True)
    estado_geo = models.CharField("estado (entidad)", max_length=100, blank=True)
    horario_entrega = models.CharField(max_length=150, blank=True)
    foto = models.ImageField(upload_to="alimentos/", blank=True, validators=[validar_tamano])
    estado = models.CharField(max_length=16, choices=ESTADOS, default=PENDIENTE)
    motivo_rechazo = models.CharField(max_length=250, blank=True)

    receptor = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="alimentos_recibidos")
    cantidad_solicitada = models.DecimalField(max_digits=10, decimal_places=2, null=True, blank=True)
    cantidad_entregada = models.DecimalField(max_digits=10, decimal_places=2, null=True, blank=True)
    cantidad_recuperada = models.DecimalField("cantidad aprovechada (kg)", max_digits=10, decimal_places=2, null=True, blank=True)
    creada = models.DateTimeField(auto_now_add=True)
    solicitada_en = models.DateTimeField(null=True, blank=True)
    entregada_en = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-creada"]
        verbose_name = "publicación de alimento"
        verbose_name_plural = "publicaciones de alimentos"

    def __str__(self):
        return f"{self.nombre} ({self.cantidad_kg} kg)"

    @property
    def vencido(self):
        return bool(self.fecha_caducidad and self.fecha_caducidad < date.today())

    def clean(self):
        # Reglas de negocio de la sección 7
        if self.fecha_caducidad and self.fecha_caducidad < date.today() and self.estado in (self.PENDIENTE, self.PUBLICADA):
            raise ValidationError("No se pueden publicar alimentos vencidos como aptos para consumo.")
        if not self.fecha_caducidad and not self.fecha_consumo_preferente:
            raise ValidationError("Indica la fecha de caducidad o la de consumo preferente.")
        if self.conservacion in ("refrigerado", "congelado") and not self.indicaciones_conservacion:
            raise ValidationError("Los alimentos refrigerados o congelados requieren indicaciones de transporte y conservación.")
        if self.modalidad == self.VENTA_DESCUENTO and self.precio_por_kg <= 0:
            raise ValidationError("La venta con descuento requiere un precio por kg.")
