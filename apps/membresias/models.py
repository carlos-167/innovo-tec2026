"""Membresía mensual con pago SIMULADO.

La persona «paga» (no se cobra nada: se registra una referencia simulada) y su pago queda pendiente.
Un administrador lo valida en el panel; al aprobarlo se abre (o se extiende) un periodo de vigencia.
"""
from django.conf import settings
from django.db import models


class PagoMembresia(models.Model):
    PENDIENTE, APROBADO, RECHAZADO = "pendiente", "aprobado", "rechazado"
    ESTADOS = [(PENDIENTE, "Pendiente de validación"), (APROBADO, "Aprobado"), (RECHAZADO, "Rechazado")]

    TARJETA, TRANSFERENCIA, OXXO, CORTESIA = "tarjeta", "transferencia", "oxxo", "cortesia"
    METODOS = [(TARJETA, "Tarjeta (simulado)"), (TRANSFERENCIA, "Transferencia (simulado)"),
               (OXXO, "Pago en OXXO (simulado)"), (CORTESIA, "Activación por administración")]

    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="pagos_membresia")
    monto = models.DecimalField(max_digits=10, decimal_places=2)
    metodo = models.CharField(max_length=15, choices=METODOS, default=TARJETA)
    referencia = models.CharField(max_length=40, help_text="Folio simulado del pago")
    titular = models.CharField(max_length=120, blank=True)
    ultimos4 = models.CharField("últimos 4 dígitos", max_length=4, blank=True, help_text="Nunca se guarda el número completo")
    estado = models.CharField(max_length=10, choices=ESTADOS, default=PENDIENTE)
    motivo_rechazo = models.CharField(max_length=250, blank=True)
    creado = models.DateTimeField(auto_now_add=True)
    revisado_en = models.DateTimeField(null=True, blank=True)
    revisado_por = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL,
                                     related_name="pagos_membresia_revisados")
    vigente_desde = models.DateField(null=True, blank=True)
    vigente_hasta = models.DateField(null=True, blank=True)

    class Meta:
        ordering = ["-creado"]
        verbose_name = "pago de membresía"
        verbose_name_plural = "pagos de membresía"

    def __str__(self):
        return f"{self.referencia} · {self.usuario} · {self.get_estado_display()}"
