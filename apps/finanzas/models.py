from django.conf import settings
from django.db import models


class Pago(models.Model):
    MATERIAL, COM_GEN, COM_COMP = "material", "comision_generador", "comision_comprador"
    CONCEPTOS = [(MATERIAL, "Pago del material"), (COM_GEN, "Comisión del generador"), (COM_COMP, "Comisión del comprador")]
    PENDIENTE, CONFIRMADO, REEMBOLSADO = "pendiente", "confirmado", "reembolsado"
    ESTADOS = [(PENDIENTE, "Pendiente"), (CONFIRMADO, "Confirmado"), (REEMBOLSADO, "Reembolsado")]
    METODOS = [("transferencia", "Transferencia"), ("efectivo", "Efectivo"), ("tarjeta", "Tarjeta"), ("proveedor", "Proveedor de pagos")]

    operacion = models.ForeignKey("operaciones.Operacion", on_delete=models.PROTECT, related_name="pagos")
    concepto = models.CharField(max_length=20, choices=CONCEPTOS)
    monto = models.DecimalField(max_digits=14, decimal_places=2)
    metodo = models.CharField(max_length=15, choices=METODOS, default="transferencia")
    referencia = models.CharField(max_length=120, blank=True)
    estado = models.CharField(max_length=12, choices=ESTADOS, default=CONFIRMADO)
    # RNF-005 / RNF-011: idempotencia para no registrar dos veces el mismo cobro
    clave_idempotencia = models.CharField(max_length=120, unique=True)
    registrado_por = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL)
    fecha = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-fecha"]

    def __str__(self):
        return f"{self.get_concepto_display()} ${self.monto} · {self.operacion.folio}"


class Liquidacion(models.Model):
    """Modalidad B: lo que se entrega al generador tras descontar sus comisiones (decisión 3, opción base)."""

    PENDIENTE, LIQUIDADA = "pendiente", "liquidada"
    operacion = models.OneToOneField("operaciones.Operacion", on_delete=models.PROTECT, related_name="liquidacion")
    monto_recibido = models.DecimalField(max_digits=14, decimal_places=2)
    comision_generador = models.DecimalField(max_digits=14, decimal_places=2, default=0)
    monto_a_liquidar = models.DecimalField(max_digits=14, decimal_places=2, default=0)
    reembolso_pendiente = models.DecimalField("reembolso pendiente al comprador", max_digits=14, decimal_places=2, default=0)
    estado = models.CharField(max_length=10, choices=[(PENDIENTE, "Pendiente"), (LIQUIDADA, "Liquidada")], default=PENDIENTE)
    referencia = models.CharField(max_length=120, blank=True)
    fecha = models.DateTimeField(null=True, blank=True)


class Factura(models.Model):
    PENDIENTE, EN_PROCESO, EMITIDA, PAGADA, PARCIAL, PEND_PAGO, CANCELADA, SUSTITUIDA, ERROR = (
        "pendiente_facturacion", "en_proceso", "emitida", "pagada", "parcialmente_pagada",
        "pendiente_pago", "cancelada", "sustituida", "error",
    )
    ESTADOS = [
        (PENDIENTE, "Pendiente de facturación"),
        (EN_PROCESO, "En proceso de emisión"),
        (EMITIDA, "Emitida"),
        (PAGADA, "Pagada"),
        (PARCIAL, "Parcialmente pagada"),
        (PEND_PAGO, "Pendiente de pago"),
        (CANCELADA, "Cancelada"),
        (SUSTITUIDA, "Sustituida"),
        (ERROR, "Con error de emisión"),
    ]
    operacion = models.ForeignKey("operaciones.Operacion", on_delete=models.PROTECT, related_name="facturas")
    comision = models.OneToOneField("operaciones.Comision", null=True, blank=True, on_delete=models.PROTECT, related_name="factura")
    concepto = models.CharField(max_length=120)
    emisor = models.CharField(max_length=200, default="EcoCircular")
    receptor_usuario = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.PROTECT, related_name="facturas_recibidas")
    receptor_empresa = models.ForeignKey("cuentas.Empresa", null=True, blank=True, on_delete=models.PROTECT, related_name="facturas_recibidas")
    receptor_nombre = models.CharField(max_length=200)
    receptor_rfc = models.CharField(max_length=13, blank=True)
    base = models.DecimalField(max_digits=14, decimal_places=2)
    iva = models.DecimalField(max_digits=14, decimal_places=2)
    total = models.DecimalField(max_digits=14, decimal_places=2)
    estado = models.CharField(max_length=25, choices=ESTADOS, default=PENDIENTE)
    uuid_cfdi = models.CharField("UUID del CFDI", max_length=40, blank=True)
    xml = models.FileField(upload_to="facturas/xml/", blank=True)
    pdf = models.FileField(upload_to="facturas/pdf/", blank=True)
    creada = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-creada"]

    def __str__(self):
        return f"Factura {self.concepto} · {self.operacion.folio}"


class Conciliacion(models.Model):
    operacion = models.OneToOneField("operaciones.Operacion", on_delete=models.PROTECT, related_name="conciliacion")
    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL)
    diferencia = models.DecimalField(max_digits=14, decimal_places=2, default=0)
    notas = models.CharField(max_length=250, blank=True)
    fecha = models.DateTimeField(auto_now_add=True)
