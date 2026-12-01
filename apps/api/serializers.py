"""Representación JSON de los modelos para las apps móviles.

Convenciones:
- Montos y cantidades viajan como texto ("3145.00") para no perder precisión.
- Cada estado trae su código ("estado") y su texto para mostrar ("estado_display").
- Un participante solo ve SU comisión (RNF-013).
"""
from decimal import Decimal

from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers

from apps.alimentos.models import PublicacionAlimento
from apps.catalogo.models import Categoria, Material
from apps.contenido.models import Articulo
from apps.cuentas.models import Empresa, Rol, Usuario
from apps.marketplace.models import Favorito, Publicacion, Solicitud
from apps.operaciones.models import HistorialOperacion, Incidencia, Operacion

from . import permisos

CANTIDAD = {"max_digits": 12, "decimal_places": 2}


def _usuario(serializer):
    request = serializer.context.get("request")
    return getattr(request, "user", None)


def _validar_empresa_propia(user, empresa):
    """La empresa indicada debe ser del usuario y estar verificada."""
    if empresa is None:
        return
    if empresa.id not in permisos.ids_empresas(user):
        raise serializers.ValidationError({"empresa": "No perteneces a esa empresa."})
    if not empresa.verificada:
        raise serializers.ValidationError(
            {"empresa": "Tu empresa aún no está verificada; un administrador debe aprobarla antes de publicar."}
        )


# --- Cuentas -------------------------------------------------------------------

class EmpresaSerializer(serializers.ModelSerializer):
    nombre = serializers.CharField(read_only=True)
    verificada = serializers.BooleanField(read_only=True)
    estado_verificacion_display = serializers.CharField(source="get_estado_verificacion_display", read_only=True)

    class Meta:
        model = Empresa
        fields = ("id", "nombre", "razon_social", "rfc", "municipio", "estado_geo",
                  "estado_verificacion", "estado_verificacion_display", "verificada")


class UsuarioSerializer(serializers.ModelSerializer):
    nombre = serializers.CharField(source="nombre_visible", read_only=True)
    roles = serializers.SerializerMethodField()
    empresas = serializers.SerializerMethodField()
    puede_publicar = serializers.SerializerMethodField()
    puede_solicitar = serializers.SerializerMethodField()
    membresia = serializers.SerializerMethodField()

    class Meta:
        model = Usuario
        fields = ("id", "username", "email", "first_name", "last_name", "nombre", "telefono",
                  "roles", "empresas", "puede_publicar", "puede_solicitar", "membresia")
        read_only_fields = ("id", "username", "email")

    def get_roles(self, u):
        return sorted(u.codigos_rol())

    def get_empresas(self, u):
        return EmpresaSerializer(u.empresas_activas(), many=True).data

    def get_puede_publicar(self, u):
        return permisos.puede_publicar(u)

    def get_puede_solicitar(self, u):
        return permisos.puede_solicitar(u)

    def get_membresia(self, u):
        from apps.membresias.api import datos

        return datos(u)


class PerfilSerializer(serializers.ModelSerializer):
    class Meta:
        model = Usuario
        fields = ("first_name", "last_name", "telefono")


class RegistroSerializer(serializers.Serializer):
    """Alta de usuario particular (R08) desde la app."""

    first_name = serializers.CharField(max_length=60)
    last_name = serializers.CharField(max_length=80)
    email = serializers.EmailField()
    telefono = serializers.CharField(max_length=30, required=False, allow_blank=True)
    password = serializers.CharField(write_only=True, min_length=8, style={"input_type": "password"})


# --- Catálogo ------------------------------------------------------------------

class MaterialSerializer(serializers.ModelSerializer):
    categoria_nombre = serializers.CharField(source="categoria.nombre", read_only=True)

    class Meta:
        model = Material
        fields = ("id", "nombre", "descripcion", "unidad", "categoria", "categoria_nombre",
                  "condiciones_almacenamiento", "requisitos_manejo", "restricciones")


class CategoriaSerializer(serializers.ModelSerializer):
    tipo_display = serializers.CharField(source="get_tipo_display", read_only=True)
    materiales = serializers.SerializerMethodField()

    class Meta:
        model = Categoria
        fields = ("id", "nombre", "tipo", "tipo_display", "descripcion", "materiales")

    def get_materiales(self, categoria):
        activos = [m for m in categoria.materiales.all() if m.activo]
        return MaterialSerializer(activos, many=True).data


# --- Publicaciones -------------------------------------------------------------

class PublicacionSerializer(serializers.ModelSerializer):
    material = MaterialSerializer(read_only=True)
    disponible = serializers.DecimalField(**CANTIDAD, read_only=True)
    propietario_nombre = serializers.CharField(read_only=True)
    estado_display = serializers.CharField(source="get_estado_display", read_only=True)
    modalidad_display = serializers.CharField(source="get_modalidad_display", read_only=True)
    tipo_recoleccion_display = serializers.CharField(source="get_tipo_recoleccion_display", read_only=True)
    frecuencia_display = serializers.CharField(source="get_frecuencia_display", read_only=True)
    es_mia = serializers.SerializerMethodField()
    es_favorita = serializers.SerializerMethodField()

    class Meta:
        model = Publicacion
        fields = ("id", "titulo", "descripcion", "material", "cantidad", "cantidad_reservada", "disponible", "unidad",
                  "estado_fisico", "modalidad", "modalidad_display", "precio_unitario", "municipio", "estado_geo",
                  "tipo_recoleccion", "tipo_recoleccion_display", "frecuencia", "frecuencia_display", "disponibilidad",
                  "foto", "estado", "estado_display", "motivo_rechazo", "empresa", "propietario_nombre",
                  "es_mia", "es_favorita", "creada", "actualizada")

    def get_es_mia(self, pub):
        user = _usuario(self)
        return bool(user and user.is_authenticated and permisos.es_dueno(user, pub))

    def get_es_favorita(self, pub):
        user = _usuario(self)
        if not (user and user.is_authenticated):
            return False
        if not hasattr(self, "_favoritas"):
            self._favoritas = set(Favorito.objects.filter(usuario=user).values_list("publicacion_id", flat=True))
        return pub.id in self._favoritas

    def to_representation(self, pub):
        datos = super().to_representation(pub)
        # El motivo de rechazo solo le interesa a quien publicó.
        if not datos.get("es_mia"):
            datos.pop("motivo_rechazo", None)
        return datos


class PublicacionEscrituraSerializer(serializers.ModelSerializer):
    """Crear o editar una publicación. Siempre entra (o regresa) a moderación."""

    material = serializers.PrimaryKeyRelatedField(queryset=Material.objects.filter(activo=True, categoria__activa=True))
    unidad = serializers.ChoiceField(choices=Material.UNIDADES)
    empresa = serializers.PrimaryKeyRelatedField(queryset=Empresa.objects.all(), required=False, allow_null=True)

    class Meta:
        model = Publicacion
        fields = ("titulo", "material", "descripcion", "cantidad", "unidad", "estado_fisico", "modalidad",
                  "precio_unitario", "municipio", "estado_geo", "tipo_recoleccion", "frecuencia", "disponibilidad",
                  "foto", "empresa")

    def validate(self, data):
        user = _usuario(self)
        inst = self.instance

        def valor(campo, defecto=None):
            if campo in data:
                return data[campo]
            return getattr(inst, campo) if inst is not None else defecto

        empresa = valor("empresa")
        if empresa is not None:
            _validar_empresa_propia(user, empresa)
        elif not user.tiene_rol(Rol.PARTICULAR):
            raise serializers.ValidationError({"empresa": "Indica la empresa a nombre de la cual publicas."})

        modalidad = valor("modalidad", Publicacion.VENTA)
        precio = valor("precio_unitario", Decimal("0")) or Decimal("0")
        if modalidad == Publicacion.VENTA and precio <= 0:
            raise serializers.ValidationError({"precio_unitario": "Una venta requiere un precio mayor que cero."})
        if modalidad == Publicacion.DONACION:
            data["precio_unitario"] = Decimal("0")

        if inst is not None and "cantidad" in data and data["cantidad"] < inst.cantidad_reservada:
            raise serializers.ValidationError(
                {"cantidad": f"Ya hay {inst.cantidad_reservada} reservados; la cantidad no puede ser menor."}
            )
        return data


# --- Solicitudes ---------------------------------------------------------------

class SolicitudSerializer(serializers.ModelSerializer):
    publicacion_titulo = serializers.CharField(source="publicacion.titulo", read_only=True)
    modalidad = serializers.CharField(source="publicacion.modalidad", read_only=True)
    unidad = serializers.CharField(source="publicacion.unidad", read_only=True)
    solicitante_nombre = serializers.SerializerMethodField()
    estado_display = serializers.CharField(source="get_estado_display", read_only=True)
    operacion = serializers.SerializerMethodField()

    class Meta:
        model = Solicitud
        fields = ("id", "publicacion", "publicacion_titulo", "modalidad", "unidad", "solicitante_nombre", "empresa",
                  "cantidad", "precio_propuesto", "mensaje", "estado", "estado_display", "creada", "operacion")

    def get_solicitante_nombre(self, sol):
        return sol.empresa.nombre if sol.empresa_id else sol.solicitante.nombre_visible

    def get_operacion(self, sol):
        op = getattr(sol, "operacion", None)
        return op.id if op else None


class SolicitudCrearSerializer(serializers.Serializer):
    cantidad = serializers.DecimalField(**CANTIDAD, min_value=Decimal("0.01"))
    precio_propuesto = serializers.DecimalField(**CANTIDAD, min_value=Decimal("0"), required=False, allow_null=True)
    mensaje = serializers.CharField(max_length=1000, required=False, allow_blank=True, default="")
    empresa = serializers.IntegerField(required=False, allow_null=True,
                                       help_text="Empresa a nombre de la cual se solicita (opcional)")


class AceptarSolicitudSerializer(serializers.Serializer):
    modalidad_cobro = serializers.ChoiceField(choices=Operacion.MODALIDADES_COBRO, default=Operacion.DIRECTO)


# --- Operaciones ---------------------------------------------------------------

class HistorialOperacionSerializer(serializers.ModelSerializer):
    class Meta:
        model = HistorialOperacion
        fields = ("estado_anterior", "estado_nuevo", "nota", "fecha")


class OperacionSerializer(serializers.ModelSerializer):
    publicacion_titulo = serializers.CharField(source="publicacion.titulo", read_only=True)
    tipo_display = serializers.CharField(source="get_tipo_display", read_only=True)
    unidad = serializers.CharField(read_only=True)
    generador_nombre = serializers.CharField(source="nombre_generador", read_only=True)
    comprador_nombre = serializers.CharField(source="nombre_comprador", read_only=True)
    valor_comercial = serializers.DecimalField(max_digits=14, decimal_places=2, read_only=True)
    estado_display = serializers.CharField(source="get_estado_display", read_only=True)
    modalidad_cobro_display = serializers.CharField(source="get_modalidad_cobro_display", read_only=True)
    historial = HistorialOperacionSerializer(many=True, read_only=True)
    mi_rol = serializers.SerializerMethodField()
    mi_porcentaje = serializers.SerializerMethodField()
    mi_comision = serializers.SerializerMethodField()
    acciones = serializers.SerializerMethodField()

    class Meta:
        model = Operacion
        fields = ("id", "folio", "publicacion", "publicacion_titulo", "tipo", "tipo_display", "mi_rol",
                  "generador_nombre", "comprador_nombre", "unidad", "precio_unitario",
                  "cantidad_acordada", "cantidad_entregada", "cantidad_aceptada", "cantidad_aprovechada",
                  "valor_comercial", "mi_porcentaje", "mi_comision", "modalidad_cobro", "modalidad_cobro_display",
                  "estado", "estado_display", "fecha_programada", "creada", "actualizada", "historial", "acciones")

    def _rol(self, op):
        if not hasattr(self, "_roles"):
            self._roles = {}
        if op.pk not in self._roles:
            user = _usuario(self)
            self._roles[op.pk] = op.rol_de(user) if user and user.is_authenticated else None
        return self._roles[op.pk]

    def get_mi_rol(self, op):
        return self._rol(op)

    def get_mi_porcentaje(self, op):
        rol = self._rol(op)
        if rol is None:
            return None
        return str(op.pct_generador if rol == "generador" else op.pct_comprador)

    def get_mi_comision(self, op):
        rol = self._rol(op)
        if rol is None or not op.genera_comision:
            return None
        com = next((c for c in op.comisiones.all() if c.parte == rol), None)
        if com is None:
            return None
        return {"porcentaje": str(com.porcentaje), "base": str(com.base), "monto": str(com.monto),
                "estado": com.estado, "estado_display": com.get_estado_display()}

    def get_acciones(self, op):
        return permisos.acciones_operacion(op, self._rol(op))


class ProgramarSerializer(serializers.Serializer):
    fecha = serializers.DateField()

    def validate_fecha(self, fecha):
        from datetime import date

        if fecha < date.today():
            raise serializers.ValidationError("La fecha no puede ser pasada.")
        return fecha


class EntregaSerializer(serializers.Serializer):
    cantidad_entregada = serializers.DecimalField(**CANTIDAD, min_value=Decimal("0.01"))


class RecepcionSerializer(serializers.Serializer):
    cantidad_aceptada = serializers.DecimalField(**CANTIDAD, min_value=Decimal("0"))
    cantidad_aprovechada = serializers.DecimalField(**CANTIDAD, min_value=Decimal("0"), required=False, allow_null=True)


class AprovechamientoSerializer(serializers.Serializer):
    cantidad_aprovechada = serializers.DecimalField(**CANTIDAD, min_value=Decimal("0.01"))


class CancelarSerializer(serializers.Serializer):
    motivo = serializers.CharField(max_length=250, required=False, allow_blank=True, default="")


class DisputaSerializer(serializers.Serializer):
    tipo = serializers.ChoiceField(choices=Incidencia.TIPOS, default="otro")
    descripcion = serializers.CharField(max_length=2000)


# --- Alimentos -----------------------------------------------------------------

class AlimentoSerializer(serializers.ModelSerializer):
    tipo_alimento_display = serializers.CharField(source="get_tipo_alimento_display", read_only=True)
    conservacion_display = serializers.CharField(source="get_conservacion_display", read_only=True)
    modalidad_display = serializers.CharField(source="get_modalidad_display", read_only=True)
    estado_display = serializers.CharField(source="get_estado_display", read_only=True)
    establecimiento_nombre = serializers.SerializerMethodField()
    vencido = serializers.BooleanField(read_only=True)
    es_mio = serializers.SerializerMethodField()
    soy_receptor = serializers.SerializerMethodField()

    class Meta:
        model = PublicacionAlimento
        fields = ("id", "nombre", "tipo_alimento", "tipo_alimento_display", "cantidad_kg", "fecha_preparacion",
                  "fecha_caducidad", "fecha_consumo_preferente", "vencido", "conservacion", "conservacion_display",
                  "indicaciones_conservacion", "modalidad", "modalidad_display", "precio_por_kg", "municipio",
                  "estado_geo", "horario_entrega", "foto", "estado", "estado_display", "motivo_rechazo",
                  "establecimiento_nombre", "empresa", "es_mio", "soy_receptor", "cantidad_solicitada",
                  "cantidad_entregada", "cantidad_recuperada", "creada")

    def get_establecimiento_nombre(self, a):
        return a.empresa.nombre if a.empresa_id else a.establecimiento.nombre_visible

    def get_es_mio(self, a):
        user = _usuario(self)
        return bool(user and user.is_authenticated and permisos.es_dueno(user, a, "establecimiento", "empresa"))

    def get_soy_receptor(self, a):
        user = _usuario(self)
        return bool(user and user.is_authenticated and a.receptor_id == user.id)

    def to_representation(self, a):
        datos = super().to_representation(a)
        if not datos.get("es_mio"):
            datos.pop("motivo_rechazo", None)
        return datos


class AlimentoEscrituraSerializer(serializers.ModelSerializer):
    empresa = serializers.PrimaryKeyRelatedField(queryset=Empresa.objects.all(), required=False, allow_null=True)

    class Meta:
        model = PublicacionAlimento
        fields = ("nombre", "tipo_alimento", "cantidad_kg", "fecha_preparacion", "fecha_caducidad",
                  "fecha_consumo_preferente", "conservacion", "indicaciones_conservacion", "modalidad", "precio_por_kg",
                  "municipio", "estado_geo", "horario_entrega", "foto", "empresa")

    def validate(self, data):
        user = _usuario(self)
        _validar_empresa_propia(user, data.get("empresa"))
        if data.get("modalidad", PublicacionAlimento.DONACION) == PublicacionAlimento.DONACION:
            data["precio_por_kg"] = Decimal("0")
        # Reglas de seguridad alimentaria del modelo (sección 7): no vencidos, fechas y conservación.
        borrador = PublicacionAlimento(**{k: v for k, v in data.items() if k != "foto"},
                                       establecimiento=user, estado=PublicacionAlimento.PENDIENTE)
        try:
            borrador.clean()
        except DjangoValidationError as e:
            raise serializers.ValidationError({"detalle": " ".join(e.messages)})
        return data


class AlimentoSolicitarSerializer(serializers.Serializer):
    cantidad = serializers.DecimalField(max_digits=10, decimal_places=2, min_value=Decimal("0.01"),
                                        required=False, allow_null=True,
                                        help_text="kg que se solicitan; si se omite, todo lo publicado")


class AlimentoEntregaSerializer(serializers.Serializer):
    cantidad_entregada = serializers.DecimalField(max_digits=10, decimal_places=2, min_value=Decimal("0.01"))
    cantidad_recuperada = serializers.DecimalField(max_digits=10, decimal_places=2, min_value=Decimal("0"),
                                                   required=False, allow_null=True)


# --- Contenido -----------------------------------------------------------------

class ArticuloSerializer(serializers.ModelSerializer):
    tipo_display = serializers.CharField(source="get_tipo_display", read_only=True)

    class Meta:
        model = Articulo
        fields = ("id", "slug", "titulo", "tipo", "tipo_display", "resumen", "cuerpo", "fecha_publicacion")
