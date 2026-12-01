from decimal import ROUND_HALF_UP, Decimal

from django.conf import settings
from django.db import models

CENTAVOS = Decimal("0.01")


def redondear(valor):
    return Decimal(valor).quantize(CENTAVOS, rounding=ROUND_HALF_UP)


class Operacion(models.Model):
    SOLICITADA, EN_NEGOCIACION, ACEPTADA, PENDIENTE_PAGO, PROGRAMADA, EN_TRANSITO = (
        "solicitada", "en_negociacion", "aceptada", "pendiente_pago", "programada", "en_transito",
    )
    ENTREGADA, EN_CONFIRMACION, CONCILIADA, FINALIZADA, CANCELADA, EN_DISPUTA = (
        "entregada", "en_confirmacion", "conciliada", "finalizada", "cancelada", "en_disputa",
    )
    ESTADOS = [
        (SOLICITADA, "Solicitada"),
        (EN_NEGOCIACION, "En negociación"),
        (ACEPTADA, "Aceptada"),
        (PENDIENTE_PAGO, "Pendiente de pago"),
        (PROGRAMADA, "Programada"),
        (EN_TRANSITO, "En tránsito"),
        (ENTREGADA, "Entregada"),
        (EN_CONFIRMACION, "En confirmación"),
        (CONCILIADA, "Conciliada"),
        (FINALIZADA, "Finalizada"),
        (CANCELADA, "Cancelada"),
        (EN_DISPUTA, "En disputa"),
    ]
    ESTADOS_ABIERTOS = [ACEPTADA, PENDIENTE_PAGO, PROGRAMADA, EN_TRANSITO, ENTREGADA, EN_CONFIRMACION]
    ESTADOS_CANCELABLES = [SOLICITADA, EN_NEGOCIACION, ACEPTADA, PENDIENTE_PAGO, PROGRAMADA, EN_TRANSITO]

    DIRECTO, PLATAFORMA = "directo", "plataforma"
    MODALIDADES_COBRO = [(DIRECTO, "Pago directo entre participantes"), (PLATAFORMA, "Pago mediante LÜMA")]

    folio = models.CharField(max_length=20, unique=True, blank=True)
    publicacion = models.ForeignKey("marketplace.Publicacion", on_delete=models.PROTECT, related_name="operaciones")
    solicitud = models.OneToOneField("marketplace.Solicitud", null=True, blank=True, on_delete=models.SET_NULL, related_name="operacion")
    tipo = models.CharField(max_length=12, choices=[("venta", "Venta"), ("donacion", "Donación"), ("intercambio", "Intercambio")], default="venta")

    generador = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="operaciones_como_generador")
    generador_empresa = models.ForeignKey("cuentas.Empresa", null=True, blank=True, on_delete=models.PROTECT, related_name="operaciones_como_generador")
    comprador = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="operaciones_como_comprador")
    comprador_empresa = models.ForeignKey("cuentas.Empresa", null=True, blank=True, on_delete=models.PROTECT, related_name="operaciones_como_comprador")

    # Las seis cantidades del sistema estadístico (sección 8.1). Publicada y solicitada viven en Publicacion/Solicitud.
    cantidad_acordada = models.DecimalField(max_digits=12, decimal_places=2)
    cantidad_entregada = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    cantidad_aceptada = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    cantidad_aprovechada = models.DecimalField(max_digits=12, decimal_places=2, null=True, blank=True)
    precio_unitario = models.DecimalField(max_digits=12, decimal_places=2)

    # Porcentajes congelados al aceptar (sección 3.1)
    pct_generador = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    pct_comprador = models.DecimalField(max_digits=5, decimal_places=2, default=0)

    modalidad_cobro = models.CharField(max_length=12, choices=MODALIDADES_COBRO, default=DIRECTO)
    estado = models.CharField(max_length=20, choices=ESTADOS, default=ACEPTADA)
    estado_previo_disputa = models.CharField(max_length=20, blank=True)
    fecha_programada = models.DateField(null=True, blank=True)
    notas = models.TextField(blank=True)
    creada = models.DateTimeField(auto_now_add=True)
    actualizada = models.DateTimeField(auto_now=True)
    finalizada_en = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-creada"]
        verbose_name = "operación"
        verbose_name_plural = "operaciones"

    def __str__(self):
        return self.folio or f"Operación {self.pk}"

    def save(self, *args, **kwargs):
        super().save(*args, **kwargs)
        if not self.folio:
            self.folio = f"EC-{self.creada:%Y}-{self.pk:06d}"
            super().save(update_fields=["folio"])

    # --- cálculos (3.2) ---
    @property
    def cantidad_base(self):
        """Q: cantidad efectivamente aceptada; mientras no exista, la acordada (proyección)."""
        return self.cantidad_aceptada if self.cantidad_aceptada is not None else self.cantidad_acordada

    @property
    def valor_comercial(self):
        return redondear(self.cantidad_base * self.precio_unitario)

    @property
    def comision_generador_calculada(self):
        return redondear(self.valor_comercial * self.pct_generador / 100)

    @property
    def comision_comprador_calculada(self):
        return redondear(self.valor_comercial * self.pct_comprador / 100)

    @property
    def ingreso_intermediacion(self):
        return self.comision_generador_calculada + self.comision_comprador_calculada

    @property
    def genera_comision(self):
        # RN-006 y RN-007: donaciones e intercambios no generan comisión automática
        return self.tipo == "venta"

    @property
    def unidad(self):
        return self.publicacion.unidad

    @property
    def abierta(self):
        return self.estado in self.ESTADOS_ABIERTOS

    def nombre_generador(self):
        return self.generador_empresa.nombre if self.generador_empresa_id else self.generador.nombre_visible

    def nombre_comprador(self):
        return self.comprador_empresa.nombre if self.comprador_empresa_id else self.comprador.nombre_visible

    def participa(self, user):
        if not user.is_authenticated:
            return False
        if user.id in (self.generador_id, self.comprador_id):
            return True
        ids = set(user.empresas_activas().values_list("id", flat=True))
        return bool(ids & {self.generador_empresa_id, self.comprador_empresa_id})

    def rol_de(self, user):
        ids = set(user.empresas_activas().values_list("id", flat=True))
        if user.id == self.generador_id or (self.generador_empresa_id and self.generador_empresa_id in ids):
            return "generador"
        if user.id == self.comprador_id or (self.comprador_empresa_id and self.comprador_empresa_id in ids):
            return "comprador"
        return None

    # --- comisiones ---
    def recalcular_comisiones(self, usuario=None, motivo="Cálculo inicial"):
        """Crea o ajusta las dos comisiones independientes. Conserva historial (RN-009)."""
        if not self.genera_comision:
            return
        for parte, pct in (("generador", self.pct_generador), ("comprador", self.pct_comprador)):
            monto = redondear(self.valor_comercial * pct / 100)
            com, creada = Comision.objects.get_or_create(
                operacion=self, parte=parte,
                defaults={"porcentaje": pct, "base": self.valor_comercial, "monto": monto},
            )
            if not creada and (com.monto != monto or com.base != self.valor_comercial) and com.estado in (Comision.CALCULADA, Comision.EXIGIBLE):
                AjusteComision.objects.create(
                    comision=com, monto_anterior=com.monto, monto_nuevo=monto, base_anterior=com.base,
                    base_nueva=self.valor_comercial, motivo=motivo, usuario=usuario,
                )
                com.base, com.monto, com.porcentaje = self.valor_comercial, monto, pct
                com.save()
            elif creada:
                AjusteComision.objects.create(
                    comision=com, monto_anterior=0, monto_nuevo=monto, base_anterior=0,
                    base_nueva=self.valor_comercial, motivo=motivo, usuario=usuario,
                )


class HistorialOperacion(models.Model):
    operacion = models.ForeignKey(Operacion, on_delete=models.CASCADE, related_name="historial")
    estado_anterior = models.CharField(max_length=20, blank=True)
    estado_nuevo = models.CharField(max_length=20)
    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL)
    nota = models.CharField(max_length=300, blank=True)
    fecha = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["fecha", "id"]

    @property
    def estado_nuevo_legible(self):
        return dict(Operacion.ESTADOS).get(self.estado_nuevo, self.estado_nuevo)


class Comision(models.Model):
    CALCULADA, EXIGIBLE, COBRADA, FACTURADA, CANCELADA = "calculada", "exigible", "cobrada", "facturada", "cancelada"
    ESTADOS = [
        (CALCULADA, "Calculada"),
        (EXIGIBLE, "Exigible"),
        (COBRADA, "Cobrada"),
        (FACTURADA, "Facturada"),
        (CANCELADA, "Cancelada"),
    ]
    operacion = models.ForeignKey(Operacion, on_delete=models.CASCADE, related_name="comisiones")
    parte = models.CharField(max_length=10, choices=[("generador", "Generador"), ("comprador", "Comprador")])
    porcentaje = models.DecimalField(max_digits=5, decimal_places=2)
    base = models.DecimalField("valor comercial base", max_digits=14, decimal_places=2)
    monto = models.DecimalField(max_digits=14, decimal_places=2)
    estado = models.CharField(max_length=10, choices=ESTADOS, default=CALCULADA)
    actualizada = models.DateTimeField(auto_now=True)

    class Meta:
        unique_together = ("operacion", "parte")
        ordering = ["operacion_id", "parte"]

    def __str__(self):
        return f"Comisión {self.parte} {self.operacion.folio}: ${self.monto}"


class AjusteComision(models.Model):
    comision = models.ForeignKey(Comision, on_delete=models.CASCADE, related_name="ajustes")
    base_anterior = models.DecimalField(max_digits=14, decimal_places=2)
    base_nueva = models.DecimalField(max_digits=14, decimal_places=2)
    monto_anterior = models.DecimalField(max_digits=14, decimal_places=2)
    monto_nuevo = models.DecimalField(max_digits=14, decimal_places=2)
    motivo = models.CharField(max_length=200)
    usuario = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL)
    fecha = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["fecha"]


class Incidencia(models.Model):
    """Disputas y casos especiales."""

    ABIERTA, EN_REVISION, RESUELTA, RECHAZADA = "abierta", "en_revision", "resuelta", "rechazada"
    ESTADOS = [(ABIERTA, "Abierta"), (EN_REVISION, "En revisión"), (RESUELTA, "Resuelta"), (RECHAZADA, "Rechazada")]
    TIPOS = [("cantidad", "Diferencia de cantidad"), ("calidad", "Calidad del material"), ("pago", "Pago o comisión"), ("entrega", "Entrega"), ("otro", "Otro")]

    operacion = models.ForeignKey(Operacion, on_delete=models.CASCADE, related_name="incidencias")
    abierta_por = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="incidencias")
    tipo = models.CharField(max_length=10, choices=TIPOS, default="otro")
    descripcion = models.TextField()
    estado = models.CharField(max_length=12, choices=ESTADOS, default=ABIERTA)
    resolucion = models.TextField(blank=True)
    resuelta_por = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="incidencias_resueltas")
    creada = models.DateTimeField(auto_now_add=True)
    cerrada = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-creada"]

    def __str__(self):
        return f"Incidencia #{self.pk} · {self.operacion.folio}"
