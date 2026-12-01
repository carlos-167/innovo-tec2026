from django.contrib.auth.models import AbstractUser
from django.db import models


class Rol(models.Model):
    """Roles R01-R09 definidos en el documento del proyecto."""

    SUPERADMIN = "R01"
    ADMIN_OPERATIVO = "R02"
    ADMIN_FINANCIERO = "R03"
    GENERADOR = "R04"
    COMPRADOR = "R05"
    GESTOR = "R06"
    OPERADOR_LOGISTICO = "R07"
    PARTICULAR = "R08"
    EDITOR = "R09"

    CATALOGO = [
        (SUPERADMIN, "Superadministrador", "Control general de la plataforma"),
        (ADMIN_OPERATIVO, "Administrador operativo", "Publicaciones, participantes y operaciones"),
        (ADMIN_FINANCIERO, "Administrador financiero", "Cobros, comisiones, facturas y conciliaciones"),
        (GENERADOR, "Generador", "Publicar recursos disponibles"),
        (COMPRADOR, "Comprador", "Buscar, solicitar y adquirir materiales"),
        (GESTOR, "Gestor", "Recibir y gestionar solicitudes de materiales"),
        (OPERADOR_LOGISTICO, "Operador logístico", "Ejecutar recolecciones y entregas"),
        (PARTICULAR, "Usuario particular", "Publicar, comprar, donar e intercambiar"),
        (EDITOR, "Editor de contenido", "Campañas y contenido educativo"),
    ]

    codigo = models.CharField(max_length=3, unique=True)
    nombre = models.CharField(max_length=80)
    descripcion = models.CharField(max_length=200, blank=True)

    class Meta:
        ordering = ["codigo"]

    def __str__(self):
        return f"{self.codigo} · {self.nombre}"


class Usuario(AbstractUser):
    email = models.EmailField("correo", unique=True)
    telefono = models.CharField(max_length=30, blank=True)
    roles = models.ManyToManyField(Rol, blank=True, related_name="usuarios")
    contacto_verificado = models.BooleanField(default=False)
    suspendido_motivo = models.CharField(max_length=250, blank=True)

    # Apariencia de la web (Configuración). Los colores viven en static/css/tema.css.
    COLORES_INTERFAZ = [("bosque", "Bosque"), ("oceano", "Océano"), ("ciruela", "Ciruela"), ("terracota", "Terracota"), ("grafito", "Grafito")]
    MODOS_INTERFAZ = [("claro", "Claro"), ("oscuro", "Oscuro"), ("sistema", "Igual que el sistema")]
    color_interfaz = models.CharField("color de la interfaz", max_length=12, choices=COLORES_INTERFAZ, default="bosque")
    modo_interfaz = models.CharField("modo", max_length=8, choices=MODOS_INTERFAZ, default="claro")

    REQUIRED_FIELDS = ["email"]

    # --- helpers de permisos ---
    def codigos_rol(self):
        if not hasattr(self, "_codigos_rol"):
            self._codigos_rol = set(self.roles.values_list("codigo", flat=True))
        return self._codigos_rol

    def tiene_rol(self, *codigos):
        if self.is_superuser:
            return True
        return bool(self.codigos_rol() & set(codigos))

    @property
    def es_personal_admin(self):
        return self.tiene_rol(Rol.SUPERADMIN, Rol.ADMIN_OPERATIVO, Rol.ADMIN_FINANCIERO, Rol.EDITOR)

    @property
    def nombre_visible(self):
        return self.get_full_name() or self.username

    def empresas_activas(self):
        return Empresa.objects.filter(miembros__usuario=self)

    def __str__(self):
        return self.nombre_visible


class Empresa(models.Model):
    PENDIENTE, EN_REVISION, APROBADA, RECHAZADA, SUSPENDIDA = (
        "pendiente", "en_revision", "aprobada", "rechazada", "suspendida",
    )
    ESTADOS = [
        (PENDIENTE, "Pendiente"),
        (EN_REVISION, "En revisión"),
        (APROBADA, "Aprobada"),
        (RECHAZADA, "Rechazada"),
        (SUSPENDIDA, "Suspendida"),
    ]

    razon_social = models.CharField(max_length=200)
    nombre_comercial = models.CharField(max_length=200, blank=True)
    rfc = models.CharField("RFC", max_length=13, unique=True)
    regimen_fiscal = models.CharField(max_length=120, blank=True)
    domicilio_fiscal = models.CharField(max_length=250, blank=True)
    representante_legal = models.CharField(max_length=150, blank=True)
    actividad = models.CharField(max_length=200, blank=True)
    municipio = models.CharField(max_length=100, blank=True)
    estado_geo = models.CharField("estado (entidad)", max_length=100, blank=True)
    estado_verificacion = models.CharField(max_length=15, choices=ESTADOS, default=PENDIENTE)
    motivo_rechazo = models.CharField(max_length=250, blank=True)
    creada = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["razon_social"]

    @property
    def nombre(self):
        return self.nombre_comercial or self.razon_social

    @property
    def verificada(self):
        return self.estado_verificacion == self.APROBADA

    def __str__(self):
        return self.nombre


class EmpresaUsuario(models.Model):
    empresa = models.ForeignKey(Empresa, on_delete=models.CASCADE, related_name="miembros")
    usuario = models.ForeignKey(Usuario, on_delete=models.CASCADE, related_name="membresias")
    es_propietario = models.BooleanField(default=False)

    class Meta:
        unique_together = ("empresa", "usuario")

    def __str__(self):
        return f"{self.usuario} @ {self.empresa}"


class DocumentoEmpresa(models.Model):
    empresa = models.ForeignKey(Empresa, on_delete=models.CASCADE, related_name="documentos")
    tipo = models.CharField(max_length=80, help_text="Ej. Constancia de situación fiscal, Acta constitutiva")
    archivo = models.FileField(upload_to="empresas/documentos/")
    subido = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return f"{self.tipo} ({self.empresa})"


class BitacoraAdmin(models.Model):
    """RNF-004: registro de operaciones administrativas relevantes."""

    usuario = models.ForeignKey(Usuario, null=True, on_delete=models.SET_NULL, related_name="acciones_admin")
    accion = models.CharField(max_length=120)
    objeto = models.CharField(max_length=200, blank=True)
    detalle = models.TextField(blank=True)
    fecha = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-fecha"]

    @classmethod
    def registrar(cls, usuario, accion, objeto="", detalle=""):
        return cls.objects.create(usuario=usuario, accion=accion, objeto=str(objeto)[:200], detalle=detalle)

    def __str__(self):
        return f"{self.fecha:%Y-%m-%d %H:%M} {self.accion}"
