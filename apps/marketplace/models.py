from decimal import Decimal

from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import MinValueValidator
from django.db import models

from apps.catalogo.models import Material


def validar_tamano(archivo):
    if archivo.size > settings.MAX_UPLOAD_BYTES:
        raise ValidationError("El archivo supera el tamaño máximo de 5 MB.")


class Publicacion(models.Model):
    VENTA, DONACION, INTERCAMBIO = "venta", "donacion", "intercambio"
    MODALIDADES = [(VENTA, "Venta"), (DONACION, "Donación"), (INTERCAMBIO, "Intercambio")]

    BORRADOR, PENDIENTE, PUBLICADA, RESERVADA_PARCIAL, RESERVADA, AGOTADA, PAUSADA, RECHAZADA, FINALIZADA = (
        "borrador", "pendiente", "publicada", "reservada_parcial", "reservada", "agotada", "pausada", "rechazada", "finalizada",
    )
    ESTADOS = [
        (BORRADOR, "Borrador"),
        (PENDIENTE, "Pendiente de revisión"),
        (PUBLICADA, "Publicada"),
        (RESERVADA_PARCIAL, "Reservada parcialmente"),
        (RESERVADA, "Reservada"),
        (AGOTADA, "Agotada"),
        (PAUSADA, "Pausada"),
        (RECHAZADA, "Rechazada"),
        (FINALIZADA, "Finalizada"),
    ]
    ESTADOS_VISIBLES = [PUBLICADA, RESERVADA_PARCIAL]

    ESTADOS_FISICOS = [("solido", "Sólido"), ("liquido", "Líquido"), ("granel", "A granel"), ("empacado", "Empacado")]
    RECOLECCION = [("recoge_comprador", "Lo recoge el comprador"), ("entrega_generador", "Lo entrega el generador"), ("operador", "Operador logístico")]
    FRECUENCIAS = [("", "Única"), ("semanal", "Semanal"), ("quincenal", "Quincenal"), ("mensual", "Mensual")]

    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="publicaciones")
    empresa = models.ForeignKey("cuentas.Empresa", null=True, blank=True, on_delete=models.PROTECT, related_name="publicaciones")
    material = models.ForeignKey(Material, on_delete=models.PROTECT, related_name="publicaciones")
    titulo = models.CharField(max_length=150)
    descripcion = models.TextField(blank=True)
    cantidad = models.DecimalField(max_digits=12, decimal_places=2, validators=[MinValueValidator(Decimal("0.01"))])
    cantidad_reservada = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    unidad = models.CharField(max_length=5, default="kg")
    estado_fisico = models.CharField(max_length=10, choices=ESTADOS_FISICOS, default="solido")
    modalidad = models.CharField(max_length=12, choices=MODALIDADES, default=VENTA)
    precio_unitario = models.DecimalField("precio por unidad (MXN)", max_digits=12, decimal_places=2, default=0, validators=[MinValueValidator(0)])
    municipio = models.CharField(max_length=100, blank=True)
    estado_geo = models.CharField("estado (entidad)", max_length=100, blank=True)
    tipo_recoleccion = models.CharField(max_length=20, choices=RECOLECCION, default="recoge_comprador")
    frecuencia = models.CharField(max_length=10, choices=FRECUENCIAS, blank=True)
    disponibilidad = models.CharField(max_length=200, blank=True, help_text="Horarios o fechas de disponibilidad")
    foto = models.ImageField(upload_to="publicaciones/", blank=True, validators=[validar_tamano])
    estado = models.CharField(max_length=20, choices=ESTADOS, default=PENDIENTE)
    motivo_rechazo = models.CharField(max_length=250, blank=True)
    creada = models.DateTimeField(auto_now_add=True)
    actualizada = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-creada"]
        verbose_name = "publicación"
        verbose_name_plural = "publicaciones"

    def __str__(self):
        return f"{self.titulo} ({self.cantidad} {self.unidad})"

    @property
    def disponible(self):
        return self.cantidad - self.cantidad_reservada

    @property
    def recurrente(self):
        return bool(self.frecuencia)

    @property
    def propietario_nombre(self):
        return self.empresa.nombre if self.empresa_id else self.usuario.nombre_visible

    def actualizar_estado_por_reserva(self):
        """El sistema nunca compromete más de lo disponible (MF-03)."""
        if self.estado in (self.PUBLICADA, self.RESERVADA_PARCIAL, self.RESERVADA, self.AGOTADA):
            if self.disponible <= 0:
                self.estado = self.AGOTADA
            elif self.cantidad_reservada > 0:
                self.estado = self.RESERVADA_PARCIAL
            else:
                self.estado = self.PUBLICADA


class HistorialPublicacion(models.Model):
    publicacion = models.ForeignKey(Publicacion, on_delete=models.CASCADE, related_name="historial")
    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL)
    descripcion = models.CharField(max_length=300)
    fecha = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-fecha"]


class Solicitud(models.Model):
    PENDIENTE, ACEPTADA, RECHAZADA, CANCELADA = "pendiente", "aceptada", "rechazada", "cancelada"
    ESTADOS = [(PENDIENTE, "Pendiente"), (ACEPTADA, "Aceptada"), (RECHAZADA, "Rechazada"), (CANCELADA, "Cancelada")]

    publicacion = models.ForeignKey(Publicacion, on_delete=models.CASCADE, related_name="solicitudes")
    solicitante = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="solicitudes")
    empresa = models.ForeignKey("cuentas.Empresa", null=True, blank=True, on_delete=models.PROTECT)
    cantidad = models.DecimalField(max_digits=12, decimal_places=2, validators=[MinValueValidator(Decimal("0.01"))])
    precio_propuesto = models.DecimalField(max_digits=12, decimal_places=2, validators=[MinValueValidator(0)])
    mensaje = models.TextField(blank=True)
    estado = models.CharField(max_length=12, choices=ESTADOS, default=PENDIENTE)
    token = models.CharField(max_length=64, unique=True, null=True, blank=True, help_text="Evita solicitudes duplicadas (RNF-011)")
    creada = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-creada"]

    def __str__(self):
        return f"Solicitud #{self.pk} de {self.solicitante} por {self.cantidad} {self.publicacion.unidad}"


class Favorito(models.Model):
    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="favoritos")
    publicacion = models.ForeignKey(Publicacion, on_delete=models.CASCADE, related_name="favoritos")

    class Meta:
        unique_together = ("usuario", "publicacion")
