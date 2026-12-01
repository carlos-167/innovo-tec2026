"""Endpoints de la API v1 para las apps móviles (iOS y Android).

Las reglas de negocio NO se duplican aquí: se reutilizan los servicios de
apps.operaciones.services (aceptar, programar, entregar, confirmar, cancelar,
disputas). Esta capa solo autentica, decide quién puede hacer qué y da formato.
"""
import re
from datetime import date
from decimal import Decimal

from django.contrib.auth import authenticate
from django.db import connection, transaction
from django.db.models import DecimalField, Q, Sum, Value
from django.db.models.functions import Coalesce
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import mixins, status, viewsets
from rest_framework.authtoken.models import Token
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied, ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from apps.alimentos.models import PublicacionAlimento
from apps.catalogo.models import Categoria
from apps.contenido.models import Articulo
from apps.cuentas.forms import RegistroParticularForm
from apps.cuentas.models import Usuario
from apps.estadisticas.servicios import _suma_kg
from apps.marketplace.models import Favorito, HistorialPublicacion, Publicacion, Solicitud
from apps.operaciones import services as ops
from apps.membresias import servicios as membresias
from apps.membresias.permisos import MENSAJE_DONACION
from apps.membresias.permisos import negar as negar_membresia
from apps.operaciones.models import HistorialOperacion, Operacion
from apps.operaciones.services import ErrorNegocio

from . import permisos
from . import serializers as s

CERO = Decimal("0")
DEC = DecimalField(max_digits=16, decimal_places=2)


# --- Salud y sesión ------------------------------------------------------------

class SaludView(APIView):
    """GET /api/v1/salud/ · comprueba que el servidor responde y llega a la base de datos."""

    permission_classes = [AllowAny]
    authentication_classes = []

    def get(self, request):
        try:
            connection.ensure_connection()
            return Response({"estado": "ok", "base_de_datos": "ok"})
        except Exception:  # noqa: BLE001 — cualquier fallo de conexión se reporta igual
            return Response({"estado": "error", "base_de_datos": "sin conexión"},
                            status=status.HTTP_503_SERVICE_UNAVAILABLE)


class LoginView(APIView):
    """POST /api/v1/auth/login/ {usuario, contrasena} → {token, usuario}. Acepta correo o nombre de usuario."""

    permission_classes = [AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "login"

    def post(self, request):
        usuario = (request.data.get("usuario") or request.data.get("email") or "").strip()
        contrasena = request.data.get("contrasena") or request.data.get("password") or ""
        user = authenticate(request, username=usuario, password=contrasena)
        if user is None:
            return Response({"detalle": "Usuario o contraseña incorrectos."}, status=status.HTTP_400_BAD_REQUEST)
        token, _ = Token.objects.get_or_create(user=user)
        return Response({"token": token.key, "usuario": s.UsuarioSerializer(user).data})


class LogoutView(APIView):
    """POST /api/v1/auth/logout/ · invalida el token del dispositivo."""

    sin_membresia = True

    def post(self, request):
        Token.objects.filter(user=request.user).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


def _usuario_desde_correo(email):
    """Nombre de usuario válido (4-30: letras, números, . _ -) y único, a partir del correo."""
    base = re.sub(r"[^A-Za-z0-9._-]", "", email.split("@")[0])[:24] or "usuario"
    base = base.ljust(4, "0")
    candidato, n = base, 1
    while Usuario.objects.filter(username__iexact=candidato).exists():
        n += 1
        candidato = f"{base}{n}"
    return candidato


class RegistroView(APIView):
    """POST /api/v1/auth/registro/ · crea un usuario particular (R08) y devuelve su token.

    Las empresas se registran en la web porque requieren RFC y verificación.
    """

    permission_classes = [AllowAny]
    authentication_classes = []
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "login"

    def post(self, request):
        entrada = s.RegistroSerializer(data=request.data)
        entrada.is_valid(raise_exception=True)
        d = entrada.validated_data
        form = RegistroParticularForm(data={
            "username": _usuario_desde_correo(d["email"].lower()), "first_name": d["first_name"], "last_name": d["last_name"],
            "email": d["email"], "telefono": d.get("telefono", ""),
            "password1": d["password"], "password2": d["password"],
        })
        if not form.is_valid():
            errores = {("password" if k in ("password1", "password2") else k): [str(e) for e in v]
                       for k, v in form.errors.items()}
            return Response(errores, status=status.HTTP_400_BAD_REQUEST)
        user = form.save()
        token, _ = Token.objects.get_or_create(user=user)
        return Response({"token": token.key, "usuario": s.UsuarioSerializer(user).data}, status=status.HTTP_201_CREATED)


class YoView(APIView):
    """GET/PATCH /api/v1/yo/ · perfil de quien inició sesión."""

    sin_membresia = True

    def get(self, request):
        return Response(s.UsuarioSerializer(request.user).data)

    def patch(self, request):
        perfil = s.PerfilSerializer(request.user, data=request.data, partial=True)
        perfil.is_valid(raise_exception=True)
        perfil.save()
        return Response(s.UsuarioSerializer(request.user).data)


class CatalogoView(APIView):
    """GET /api/v1/catalogo/ · categorías activas con sus materiales."""

    plan_gratuito = True  # también sin membresía (solo donaciones)

    def get(self, request):
        categorias = Categoria.objects.filter(activa=True).prefetch_related("materiales")
        return Response(s.CategoriaSerializer(categorias, many=True).data)


# --- Publicaciones (explorar) --------------------------------------------------

class NotificacionesView(APIView):
    """GET /notificaciones/: avisos de los últimos 30 días, armados con datos reales
    (solicitudes, cambios de estado de operaciones y moderación). Lo leído lo guarda la app."""

    plan_gratuito = True  # también sin membresía (solo donaciones)

    TIPO_POR_ESTADO = {
        Operacion.PROGRAMADA: "recoleccion", Operacion.EN_TRANSITO: "recoleccion",
        Operacion.ENTREGADA: "entrega_confirmada", Operacion.EN_CONFIRMACION: "entrega_confirmada",
        Operacion.CONCILIADA: "entrega_confirmada", Operacion.FINALIZADA: "entrega_confirmada",
        Operacion.PENDIENTE_PAGO: "pago_pendiente",
    }

    def get(self, request):
        from datetime import timedelta

        u = request.user
        ids = list(u.empresas_activas().values_list("id", flat=True))
        desde = timezone.now() - timedelta(days=30)
        mias_pub = Q(publicacion__usuario=u) | Q(publicacion__empresa__in=ids)
        mias_op = (Q(operacion__generador=u) | Q(operacion__generador_empresa__in=ids)
                   | Q(operacion__comprador=u) | Q(operacion__comprador_empresa__in=ids))
        avisos = []

        for sol in (Solicitud.objects.filter(mias_pub, estado=Solicitud.PENDIENTE, creada__gte=desde)
                    .exclude(solicitante=u).select_related("publicacion", "empresa", "solicitante")[:50]):
            quien = sol.empresa.nombre if sol.empresa_id else sol.solicitante.nombre_visible
            avisos.append({"id": sol.pk * 10 + 1, "tipo": "nueva_solicitud", "titulo": "Nueva solicitud",
                           "mensaje": f"{quien} solicita {sol.cantidad.normalize():f} {sol.publicacion.unidad} de «{sol.publicacion.titulo}».",
                           "operacion_id": None, "publicacion_id": sol.publicacion_id, "creada_en": sol.creada})

        for sol in (Solicitud.objects.filter(solicitante=u, estado__in=[Solicitud.ACEPTADA, Solicitud.RECHAZADA], creada__gte=desde)
                    .select_related("publicacion")[:50]):
            avisos.append({"id": sol.pk * 10 + 4, "tipo": "oferta_resuelta",
                           "titulo": "Solicitud aceptada" if sol.estado == Solicitud.ACEPTADA else "Solicitud rechazada",
                           "mensaje": f"Tu solicitud de «{sol.publicacion.titulo}» fue {sol.get_estado_display().lower()}.",
                           "operacion_id": None, "publicacion_id": sol.publicacion_id, "creada_en": sol.creada})

        for h in (HistorialOperacion.objects.filter(mias_op, fecha__gte=desde).exclude(usuario=u)
                  .select_related("operacion__publicacion").order_by("-fecha")[:50]):
            op = h.operacion
            estado = dict(Operacion.ESTADOS).get(h.estado_nuevo, h.estado_nuevo)
            avisos.append({"id": h.pk * 10 + 2, "tipo": self.TIPO_POR_ESTADO.get(h.estado_nuevo, "oferta_resuelta"),
                           "titulo": f"Operación {op.folio}: {estado.lower()}",
                           "mensaje": h.nota or f"«{op.publicacion.titulo}» pasó a {estado.lower()}.",
                           "operacion_id": op.pk, "publicacion_id": op.publicacion_id, "creada_en": h.fecha})

        for h in (HistorialPublicacion.objects.filter(mias_pub, fecha__gte=desde).exclude(usuario=u)
                  .select_related("publicacion").order_by("-fecha")[:50]):
            avisos.append({"id": h.pk * 10 + 3, "tipo": "publicacion_revisada", "titulo": "Publicación revisada",
                           "mensaje": f"«{h.publicacion.titulo}»: {h.descripcion}",
                           "operacion_id": None, "publicacion_id": h.publicacion_id, "creada_en": h.fecha})

        avisos.sort(key=lambda a: a["creada_en"], reverse=True)
        for a in avisos:
            a["creada_en"] = timezone.localtime(a["creada_en"]).isoformat()
        return Response(avisos[:60])


class DetectarMaterialView(APIView):
    """POST /ia/detectar-material/ (multipart, campo «foto»): la IA sugiere material, categoría,
    unidad, estado físico, título y descripción para una publicación nueva (app móvil)."""

    plan_gratuito = True  # también sin membresía (solo donaciones)

    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        from django.conf import settings

        from apps.portal import ia

        foto = request.FILES.get("foto")
        if not foto:
            return Response({"detalle": "Adjunta una foto."}, status=status.HTTP_400_BAD_REQUEST)
        if foto.size > settings.MAX_UPLOAD_BYTES:
            return Response({"detalle": "La foto supera el tamaño máximo de 5 MB."}, status=status.HTTP_400_BAD_REQUEST)
        try:
            return Response(ia.clasificar_foto(request.user.pk, foto))
        except ia.ErrorIA as e:
            return Response({"detalle": str(e)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)


def _solo_donacion(user, modalidad):
    """Plan gratuito: solo se publican donaciones."""
    if modalidad != "donacion" and not membresias.plan_completo(user):
        negar_membresia(MENSAJE_DONACION)


class PublicacionViewSet(viewsets.ReadOnlyModelViewSet):
    """Marketplace: lo que se puede solicitar.

    GET  /publicaciones/?q=&categoria=&material=&modalidad=&municipio=&estado_geo=&excluir_mias=1
    GET  /publicaciones/{id}/
    POST /publicaciones/{id}/solicitar/        {cantidad, precio_propuesto?, mensaje?, empresa?}
    POST /publicaciones/{id}/favorito/  ·  DELETE /publicaciones/{id}/favorito/
    GET  /publicaciones/favoritas/
    """

    plan_gratuito = True  # también sin membresía (solo donaciones)

    serializer_class = s.PublicacionSerializer

    def get_queryset(self):
        user = self.request.user
        base = Publicacion.objects.select_related("material__categoria", "empresa", "usuario")
        if self.action != "list":
            # El detalle también muestra las propias aunque estén en revisión o pausadas.
            return base.filter(Q(estado__in=Publicacion.ESTADOS_VISIBLES) | permisos.q_mias(user, "usuario", "empresa"))

        qs = base.filter(estado__in=Publicacion.ESTADOS_VISIBLES)
        if not membresias.plan_completo(user):
            qs = qs.filter(modalidad=Publicacion.DONACION)  # plan gratuito: solo donaciones
        p = self.request.query_params
        if p.get("q"):
            q = p["q"].strip()
            qs = qs.filter(Q(titulo__icontains=q) | Q(descripcion__icontains=q) | Q(material__nombre__icontains=q))
        if p.get("categoria"):
            qs = qs.filter(material__categoria_id=p["categoria"])
        if p.get("material"):
            qs = qs.filter(material_id=p["material"])
        if p.get("modalidad"):
            qs = qs.filter(modalidad=p["modalidad"])
        if p.get("municipio"):
            qs = qs.filter(municipio__icontains=p["municipio"].strip())
        if p.get("estado_geo"):
            qs = qs.filter(estado_geo__icontains=p["estado_geo"].strip())
        if p.get("excluir_mias") in ("1", "true"):
            qs = qs.exclude(permisos.q_mias(user, "usuario", "empresa"))
        return qs

    @action(detail=True, methods=["post"])
    def solicitar(self, request, pk=None):
        user = request.user
        if not permisos.puede_solicitar(user):
            raise PermissionDenied("Tu cuenta no puede solicitar materiales.")
        entrada = s.SolicitudCrearSerializer(data=request.data)
        entrada.is_valid(raise_exception=True)
        d = entrada.validated_data

        # RNF-011: si la app reintenta con la misma clave, no se duplica la solicitud.
        clave = (request.headers.get("Idempotency-Key") or "").strip()[:64] or None
        if clave:
            previa = Solicitud.objects.filter(token=clave, solicitante=user).first()
            if previa:
                return Response(s.SolicitudSerializer(previa, context=self.get_serializer_context()).data)

        empresa = None
        if d.get("empresa"):
            empresa = user.empresas_activas().filter(pk=d["empresa"]).first()
            if empresa is None:
                raise ValidationError({"empresa": "No perteneces a esa empresa."})

        with transaction.atomic():
            pub = get_object_or_404(Publicacion.objects.select_for_update(), pk=pk)
            if not membresias.plan_completo(user) and pub.modalidad != Publicacion.DONACION:
                negar_membresia(MENSAJE_DONACION)
            if permisos.es_dueno(user, pub):
                raise ErrorNegocio("No puedes solicitar tu propia publicación.")
            if pub.estado not in Publicacion.ESTADOS_VISIBLES:
                raise ErrorNegocio("Esta publicación ya no recibe solicitudes.")
            if d["cantidad"] > pub.disponible:
                raise ErrorNegocio(f"Solo hay {pub.disponible} {pub.unidad} disponibles.")

            if pub.modalidad == Publicacion.VENTA:
                precio = d.get("precio_propuesto") or pub.precio_unitario
                if precio <= 0:
                    raise ErrorNegocio("Una venta requiere un precio mayor que cero.")
            elif pub.modalidad == Publicacion.DONACION:
                precio = CERO
            else:
                precio = d.get("precio_propuesto") or CERO

            sol = Solicitud.objects.create(
                publicacion=pub, solicitante=user, empresa=empresa, cantidad=d["cantidad"],
                precio_propuesto=precio, mensaje=d.get("mensaje", ""), token=clave,
            )
            HistorialPublicacion.objects.create(
                publicacion=pub, usuario=user, descripcion=f"Solicitud #{sol.pk} por {sol.cantidad} {pub.unidad}"
            )
        return Response(s.SolicitudSerializer(sol, context=self.get_serializer_context()).data,
                        status=status.HTTP_201_CREATED)

    @action(detail=True, methods=["post", "delete"])
    def favorito(self, request, pk=None):
        pub = self.get_object()
        if request.method == "POST":
            Favorito.objects.get_or_create(usuario=request.user, publicacion=pub)
            return Response({"es_favorita": True})
        Favorito.objects.filter(usuario=request.user, publicacion=pub).delete()
        return Response({"es_favorita": False})

    @action(detail=False)
    def favoritas(self, request):
        qs = self.get_queryset().filter(favoritos__usuario=request.user)
        pagina = self.paginate_queryset(qs)
        return self.get_paginated_response(self.get_serializer(pagina, many=True).data)


# --- Mis publicaciones ---------------------------------------------------------

class MisPublicacionesViewSet(mixins.CreateModelMixin, mixins.UpdateModelMixin, viewsets.ReadOnlyModelViewSet):
    """Lo que publiqué yo o mis empresas.

    GET   /mis-publicaciones/?estado=
    POST  /mis-publicaciones/                 (JSON o multipart si lleva foto) → queda «pendiente» de moderación
    PATCH /mis-publicaciones/{id}/            (cambios sustanciales regresan a moderación)
    POST  /mis-publicaciones/{id}/pausar/ · /reanudar/ · /finalizar/
    GET   /mis-publicaciones/{id}/solicitudes/
    """

    plan_gratuito = True  # también sin membresía (solo donaciones)

    def get_queryset(self):
        qs = (Publicacion.objects.filter(permisos.q_mias(self.request.user, "usuario", "empresa"))
              .select_related("material__categoria", "empresa", "usuario"))
        if self.request.query_params.get("estado"):
            qs = qs.filter(estado=self.request.query_params["estado"])
        return qs

    def get_serializer_class(self):
        if self.action in ("create", "update", "partial_update"):
            return s.PublicacionEscrituraSerializer
        return s.PublicacionSerializer

    def _leer(self, pub):
        return s.PublicacionSerializer(pub, context=self.get_serializer_context()).data

    def create(self, request, *args, **kwargs):
        if not permisos.puede_publicar(request.user):
            raise PermissionDenied("Para publicar necesitas una cuenta de particular o una empresa verificada.")
        entrada = self.get_serializer(data=request.data)
        entrada.is_valid(raise_exception=True)
        _solo_donacion(request.user, entrada.validated_data.get("modalidad", Publicacion.VENTA))
        pub = entrada.save(usuario=request.user, estado=Publicacion.PENDIENTE)
        HistorialPublicacion.objects.create(publicacion=pub, usuario=request.user,
                                            descripcion="Publicación creada desde la app y enviada a revisión")
        return Response(self._leer(pub), status=status.HTTP_201_CREATED)

    def update(self, request, *args, **kwargs):
        pub = self.get_object()
        entrada = self.get_serializer(pub, data=request.data, partial=kwargs.get("partial", False))
        entrada.is_valid(raise_exception=True)
        _solo_donacion(request.user, entrada.validated_data.get("modalidad", pub.modalidad))

        cambiados = [c for c, v in entrada.validated_data.items() if getattr(pub, c) != v]
        extra = {}
        # Igual que en el portal: los cambios sustanciales vuelven a moderación.
        if (pub.estado in (Publicacion.PUBLICADA, Publicacion.RECHAZADA, Publicacion.PAUSADA, Publicacion.RESERVADA_PARCIAL)
                and set(cambiados) - {"disponibilidad", "descripcion", "foto"}):
            extra = {"estado": Publicacion.PENDIENTE, "motivo_rechazo": ""}
        pub = entrada.save(**extra)
        pub.actualizar_estado_por_reserva()
        pub.save()
        HistorialPublicacion.objects.create(publicacion=pub, usuario=request.user,
                                            descripcion=f"Editada desde la app ({', '.join(cambiados) or 'sin cambios'})")
        return Response(self._leer(pub))

    def _cambiar_estado(self, request, permitido, nuevo):
        pub = self.get_object()
        if pub.estado not in permitido:
            raise ErrorNegocio(f"Esa acción no aplica a una publicación «{pub.get_estado_display()}».")
        pub.estado = nuevo
        if nuevo == Publicacion.PUBLICADA:
            pub.actualizar_estado_por_reserva()
        pub.save()
        HistorialPublicacion.objects.create(publicacion=pub, usuario=request.user,
                                            descripcion=f"Estado → {pub.get_estado_display()}")
        return Response(self._leer(pub))

    @action(detail=True, methods=["post"])
    def pausar(self, request, pk=None):
        return self._cambiar_estado(request, Publicacion.ESTADOS_VISIBLES, Publicacion.PAUSADA)

    @action(detail=True, methods=["post"])
    def reanudar(self, request, pk=None):
        return self._cambiar_estado(request, [Publicacion.PAUSADA], Publicacion.PUBLICADA)

    @action(detail=True, methods=["post"])
    def finalizar(self, request, pk=None):
        return self._cambiar_estado(
            request,
            [Publicacion.PUBLICADA, Publicacion.PAUSADA, Publicacion.RESERVADA_PARCIAL, Publicacion.AGOTADA, Publicacion.RESERVADA],
            Publicacion.FINALIZADA,
        )

    @action(detail=True)
    def solicitudes(self, request, pk=None):
        pub = self.get_object()
        qs = pub.solicitudes.select_related("publicacion", "solicitante", "empresa")
        return Response(s.SolicitudSerializer(qs, many=True, context=self.get_serializer_context()).data)


# --- Solicitudes ---------------------------------------------------------------

class SolicitudViewSet(viewsets.ReadOnlyModelViewSet):
    """GET  /solicitudes/?tipo=enviadas|recibidas&estado=
    POST /solicitudes/{id}/aceptar/   {modalidad_cobro: directo|plataforma}  (quien publicó) → operación
    POST /solicitudes/{id}/rechazar/                                        (quien publicó)
    POST /solicitudes/{id}/cancelar/                                        (quien solicitó)
    """

    plan_gratuito = True  # también sin membresía (solo donaciones)

    serializer_class = s.SolicitudSerializer

    def get_queryset(self):
        user = self.request.user
        enviadas = permisos.q_mias(user, "solicitante", "empresa")
        recibidas = permisos.q_mias(user, "publicacion__usuario", "publicacion__empresa")
        tipo = self.request.query_params.get("tipo")
        filtro = enviadas if tipo == "enviadas" else recibidas if tipo == "recibidas" else (enviadas | recibidas)
        qs = Solicitud.objects.filter(filtro).select_related("publicacion", "solicitante", "empresa", "operacion")
        if self.request.query_params.get("estado"):
            qs = qs.filter(estado=self.request.query_params["estado"])
        return qs

    def _bloquear(self, pk):
        return Solicitud.objects.select_for_update().select_related("publicacion").get(pk=self.get_object().pk)

    @action(detail=True, methods=["post"])
    def aceptar(self, request, pk=None):
        sol = self.get_object()
        if not permisos.es_dueno(request.user, sol.publicacion):
            raise PermissionDenied("Solo quien publicó puede aceptar la solicitud.")
        entrada = s.AceptarSolicitudSerializer(data=request.data)
        entrada.is_valid(raise_exception=True)
        op = ops.aceptar_solicitud(sol, request.user, entrada.validated_data["modalidad_cobro"])
        op.refresh_from_db()
        return Response(s.OperacionSerializer(op, context=self.get_serializer_context()).data,
                        status=status.HTTP_201_CREATED)

    @action(detail=True, methods=["post"])
    def rechazar(self, request, pk=None):
        with transaction.atomic():
            sol = self._bloquear(pk)
            if not permisos.es_dueno(request.user, sol.publicacion):
                raise PermissionDenied("Solo quien publicó puede rechazar la solicitud.")
            if sol.estado != Solicitud.PENDIENTE:
                raise ErrorNegocio("Esta solicitud ya fue atendida.")
            sol.estado = Solicitud.RECHAZADA
            sol.save(update_fields=["estado"])
            HistorialPublicacion.objects.create(publicacion=sol.publicacion, usuario=request.user,
                                                descripcion=f"Solicitud #{sol.pk} rechazada")
        return Response(self.get_serializer(sol).data)

    @action(detail=True, methods=["post"])
    def cancelar(self, request, pk=None):
        with transaction.atomic():
            sol = self._bloquear(pk)
            if not permisos.es_dueno(request.user, sol, "solicitante", "empresa"):
                raise PermissionDenied("Solo quien solicitó puede cancelar.")
            if sol.estado != Solicitud.PENDIENTE:
                raise ErrorNegocio("Solo se cancelan solicitudes pendientes.")
            sol.estado = Solicitud.CANCELADA
            sol.save(update_fields=["estado"])
        return Response(self.get_serializer(sol).data)


# --- Operaciones ---------------------------------------------------------------

class OperacionViewSet(viewsets.ReadOnlyModelViewSet):
    """Operaciones donde participo (como generador o comprador).

    GET  /operaciones/?estado=&activas=1
    POST /operaciones/{id}/programar/            {fecha: "AAAA-MM-DD"}
    POST /operaciones/{id}/en-transito/
    POST /operaciones/{id}/registrar-entrega/    {cantidad_entregada}
    POST /operaciones/{id}/confirmar-recepcion/  {cantidad_aceptada, cantidad_aprovechada?}   (solo comprador)
    POST /operaciones/{id}/aprovechamiento/      {cantidad_aprovechada}   (después de confirmar la recepción)
    POST /operaciones/{id}/cancelar/             {motivo?}
    POST /operaciones/{id}/disputa/              {tipo, descripcion}
    """

    plan_gratuito = True  # también sin membresía (solo donaciones)

    serializer_class = s.OperacionSerializer

    def get_queryset(self):
        user = self.request.user
        qs = (Operacion.objects
              .filter(permisos.q_mias(user, "generador", "generador_empresa") | permisos.q_mias(user, "comprador", "comprador_empresa"))
              .select_related("publicacion", "generador", "comprador", "generador_empresa", "comprador_empresa")
              .prefetch_related("historial"))
        p = self.request.query_params
        if p.get("estado"):
            qs = qs.filter(estado=p["estado"])
        if p.get("activas") in ("1", "true"):
            qs = qs.filter(estado__in=Operacion.ESTADOS_ABIERTOS)
        return qs

    def _responder(self, op):
        op = self.get_queryset().get(pk=op.pk)  # recarga el historial
        return Response(self.get_serializer(op).data)

    def _datos(self, serializer_class):
        entrada = serializer_class(data=self.request.data)
        entrada.is_valid(raise_exception=True)
        return entrada.validated_data

    @action(detail=True, methods=["post"])
    def programar(self, request, pk=None):
        op = self.get_object()
        ops.programar(op, self._datos(s.ProgramarSerializer)["fecha"], request.user)
        return self._responder(op)

    @action(detail=True, methods=["post"], url_path="en-transito")
    def en_transito(self, request, pk=None):
        op = self.get_object()
        ops.marcar_en_transito(op, request.user)
        return self._responder(op)

    @action(detail=True, methods=["post"], url_path="registrar-entrega")
    def registrar_entrega(self, request, pk=None):
        op = self.get_object()
        ops.registrar_entrega(op, self._datos(s.EntregaSerializer)["cantidad_entregada"], request.user)
        return self._responder(op)

    @action(detail=True, methods=["post"], url_path="confirmar-recepcion")
    def confirmar_recepcion(self, request, pk=None):
        op = self.get_object()
        if op.rol_de(request.user) != "comprador":
            raise PermissionDenied("Solo quien recibe el material confirma la recepción.")
        d = self._datos(s.RecepcionSerializer)
        ops.confirmar_recepcion(op, d["cantidad_aceptada"], d.get("cantidad_aprovechada"), request.user)
        return self._responder(op)

    @action(detail=True, methods=["post"])
    def aprovechamiento(self, request, pk=None):
        """Registra (o corrige) lo que realmente se aprovechó; nunca más que lo aceptado."""
        op = self.get_object()
        cantidad = self._datos(s.AprovechamientoSerializer)["cantidad_aprovechada"]
        if op.cantidad_aceptada is None:
            raise ErrorNegocio("Primero se confirma la recepción con la cantidad aceptada.")
        if op.estado == Operacion.CANCELADA:
            raise ErrorNegocio("La operación está cancelada.")
        if cantidad > op.cantidad_aceptada:
            raise ErrorNegocio("Lo aprovechado no puede superar la cantidad aceptada.")
        op.cantidad_aprovechada = cantidad
        op.save(update_fields=["cantidad_aprovechada", "actualizada"])
        return self._responder(op)

    @action(detail=True, methods=["post"])
    def cancelar(self, request, pk=None):
        op = self.get_object()
        ops.cancelar(op, request.user, self._datos(s.CancelarSerializer)["motivo"])
        return self._responder(op)

    @action(detail=True, methods=["post"])
    def disputa(self, request, pk=None):
        op = self.get_object()
        d = self._datos(s.DisputaSerializer)
        ops.abrir_disputa(op, request.user, d["tipo"], d["descripcion"])
        return self._responder(op)


# --- Alimentos -----------------------------------------------------------------

class AlimentoViewSet(viewsets.ReadOnlyModelViewSet):
    """Rescate de alimentos.

    GET  /alimentos/?q=&tipo=&modalidad=&municipio=&incluir_vencidos=1
    GET  /alimentos/{id}/
    POST /alimentos/{id}/solicitar/    {cantidad?}
    GET  /alimentos/solicitados/       (los que yo pedí)
    """

    plan_gratuito = True  # también sin membresía (solo donaciones)

    serializer_class = s.AlimentoSerializer

    def _base(self):
        return PublicacionAlimento.objects.select_related("establecimiento", "empresa")

    def get_queryset(self):
        user = self.request.user
        if self.action == "solicitados":
            return self._base().filter(receptor=user)
        if self.action != "list":
            return self._base().filter(Q(estado=PublicacionAlimento.PUBLICADA) | Q(receptor=user)
                                       | permisos.q_mias(user, "establecimiento", "empresa"))
        qs = self._base().filter(estado=PublicacionAlimento.PUBLICADA)
        if not membresias.plan_completo(user):
            qs = qs.filter(modalidad=PublicacionAlimento.DONACION)  # plan gratuito: solo donaciones
        p = self.request.query_params
        if p.get("incluir_vencidos") not in ("1", "true"):
            qs = qs.exclude(fecha_caducidad__lt=date.today())
        if p.get("q"):
            qs = qs.filter(nombre__icontains=p["q"].strip())
        if p.get("tipo"):
            qs = qs.filter(tipo_alimento=p["tipo"])
        if p.get("modalidad"):
            qs = qs.filter(modalidad=p["modalidad"])
        if p.get("municipio"):
            qs = qs.filter(municipio__icontains=p["municipio"].strip())
        return qs

    @action(detail=True, methods=["post"])
    def solicitar(self, request, pk=None):
        user = request.user
        if not permisos.puede_solicitar(user):
            raise PermissionDenied("Tu cuenta no puede solicitar alimentos.")
        d = s.AlimentoSolicitarSerializer(data=request.data)
        d.is_valid(raise_exception=True)
        with transaction.atomic():
            a = get_object_or_404(PublicacionAlimento.objects.select_for_update(), pk=pk)
            if not membresias.plan_completo(user) and a.modalidad != PublicacionAlimento.DONACION:
                negar_membresia(MENSAJE_DONACION)
            if permisos.es_dueno(user, a, "establecimiento", "empresa"):
                raise ErrorNegocio("No puedes solicitar tu propio alimento.")
            if a.vencido:
                raise ErrorNegocio("Este alimento está vencido: no puede entregarse como apto para consumo.")
            if a.estado != PublicacionAlimento.PUBLICADA:
                raise ErrorNegocio("Este alimento ya no está disponible.")
            cantidad = d.validated_data.get("cantidad") or a.cantidad_kg
            if cantidad > a.cantidad_kg:
                raise ErrorNegocio(f"Solo hay {a.cantidad_kg} kg publicados.")
            a.receptor, a.cantidad_solicitada = user, cantidad
            a.estado, a.solicitada_en = PublicacionAlimento.SOLICITADA, timezone.now()
            a.save(update_fields=["receptor", "cantidad_solicitada", "estado", "solicitada_en"])
        return Response(self.get_serializer(a).data)

    @action(detail=False)
    def solicitados(self, request):
        pagina = self.paginate_queryset(self.get_queryset())
        return self.get_paginated_response(self.get_serializer(pagina, many=True).data)


class MisAlimentosViewSet(mixins.CreateModelMixin, viewsets.ReadOnlyModelViewSet):
    """Alimentos que publiqué (yo o mis empresas).

    POST /mis-alimentos/                      → queda «pendiente» de moderación
    POST /mis-alimentos/{id}/entregar/        {cantidad_entregada, cantidad_recuperada?}
    POST /mis-alimentos/{id}/no-aprovechado/
    POST /mis-alimentos/{id}/cancelar/
    """

    plan_gratuito = True  # también sin membresía (solo donaciones)

    def get_queryset(self):
        return (PublicacionAlimento.objects.filter(permisos.q_mias(self.request.user, "establecimiento", "empresa"))
                .select_related("establecimiento", "empresa"))

    def get_serializer_class(self):
        return s.AlimentoEscrituraSerializer if self.action == "create" else s.AlimentoSerializer

    def create(self, request, *args, **kwargs):
        if not permisos.puede_publicar(request.user):
            raise PermissionDenied("Para publicar necesitas una cuenta de particular o una empresa verificada.")
        entrada = self.get_serializer(data=request.data)
        entrada.is_valid(raise_exception=True)
        _solo_donacion(request.user, entrada.validated_data.get("modalidad", PublicacionAlimento.DONACION))
        a = entrada.save(establecimiento=request.user, estado=PublicacionAlimento.PENDIENTE)
        return Response(s.AlimentoSerializer(a, context=self.get_serializer_context()).data, status=status.HTTP_201_CREATED)

    def _cambiar(self, permitidos, nuevo):
        with transaction.atomic():
            a = PublicacionAlimento.objects.select_for_update().get(pk=self.get_object().pk)
            if a.estado not in permitidos:
                raise ErrorNegocio(f"Esa acción no aplica a un alimento «{a.get_estado_display()}».")
            a.estado = nuevo
            a.save(update_fields=["estado"])
        return Response(s.AlimentoSerializer(a, context=self.get_serializer_context()).data)

    @action(detail=True, methods=["post"])
    def entregar(self, request, pk=None):
        d = s.AlimentoEntregaSerializer(data=request.data)
        d.is_valid(raise_exception=True)
        entregada, recuperada = d.validated_data["cantidad_entregada"], d.validated_data.get("cantidad_recuperada")
        with transaction.atomic():
            a = PublicacionAlimento.objects.select_for_update().get(pk=self.get_object().pk)
            if a.estado != PublicacionAlimento.SOLICITADA:
                raise ErrorNegocio("Solo se entregan alimentos que alguien solicitó.")
            if entregada > (a.cantidad_solicitada or a.cantidad_kg):
                raise ErrorNegocio("Lo entregado no puede superar lo solicitado.")
            if recuperada is not None and recuperada > entregada:
                raise ErrorNegocio("Lo aprovechado no puede superar lo entregado.")
            a.cantidad_entregada, a.cantidad_recuperada = entregada, recuperada
            a.estado, a.entregada_en = PublicacionAlimento.ENTREGADA, timezone.now()
            a.save(update_fields=["cantidad_entregada", "cantidad_recuperada", "estado", "entregada_en"])
        return Response(s.AlimentoSerializer(a, context=self.get_serializer_context()).data)

    @action(detail=True, methods=["post"], url_path="no-aprovechado")
    def no_aprovechado(self, request, pk=None):
        return self._cambiar([PublicacionAlimento.PUBLICADA, PublicacionAlimento.SOLICITADA],
                             PublicacionAlimento.NO_APROVECHADA)

    @action(detail=True, methods=["post"])
    def cancelar(self, request, pk=None):
        return self._cambiar([PublicacionAlimento.PENDIENTE, PublicacionAlimento.PUBLICADA],
                             PublicacionAlimento.CANCELADA)


# --- Contenido y estadísticas --------------------------------------------------

class ArticuloViewSet(viewsets.ReadOnlyModelViewSet):
    """GET /articulos/ · /articulos/{slug}/ · contenido «Aprende» publicado."""

    serializer_class = s.ArticuloSerializer
    permission_classes = [AllowAny]
    lookup_field = "slug"

    def get_queryset(self):
        qs = Articulo.visibles()
        if self.request.query_params.get("tipo"):
            qs = qs.filter(tipo=self.request.query_params["tipo"])
        return qs


class EstadisticasView(APIView):
    """GET /api/v1/estadisticas/ · resumen personal (yo y mis empresas).

    Las seis cantidades van separadas: publicado ≠ solicitado ≠ acordado ≠ entregado ≠ aceptado ≠ aprovechado.
    Solo se suman unidades de masa (kg y ton) como kg.
    """

    def get(self, request):
        user = request.user
        q_gen = permisos.q_mias(user, "generador", "generador_empresa")
        q_com = permisos.q_mias(user, "comprador", "comprador_empresa")
        ops_ids = Operacion.objects.filter(q_gen | q_com).values("pk")
        operaciones = Operacion.objects.filter(pk__in=ops_ids)
        vigentes = operaciones.exclude(estado=Operacion.CANCELADA)
        pubs = Publicacion.objects.filter(permisos.q_mias(user, "usuario", "empresa"))
        sols = Solicitud.objects.filter(permisos.q_mias(user, "solicitante", "empresa") | Q(publicacion__in=pubs)).distinct()
        sols = Solicitud.objects.filter(pk__in=sols.values("pk"))

        cantidades_kg = {
            "publicada": _suma_kg(pubs.exclude(estado__in=[Publicacion.BORRADOR, Publicacion.PENDIENTE, Publicacion.RECHAZADA]), "cantidad"),
            "solicitada": _suma_kg(sols.exclude(estado=Solicitud.CANCELADA), "cantidad", "publicacion__"),
            "acordada": _suma_kg(vigentes, "cantidad_acordada", "publicacion__"),
            "entregada": _suma_kg(vigentes, "cantidad_entregada", "publicacion__"),
            "aceptada": _suma_kg(vigentes, "cantidad_aceptada", "publicacion__"),
            "aprovechada": _suma_kg(vigentes, "cantidad_aprovechada", "publicacion__"),
        }

        mis_alimentos = PublicacionAlimento.objects.filter(
            permisos.q_mias(user, "establecimiento", "empresa") | Q(receptor=user)
        ).filter(estado=PublicacionAlimento.ENTREGADA)
        alimentos_kg = mis_alimentos.aggregate(t=Coalesce(Sum("cantidad_recuperada"), Value(CERO), output_field=DEC))["t"]

        return Response({
            "cantidades_kg": {k: str(v) for k, v in cantidades_kg.items()},
            "operaciones": {
                "total": operaciones.count(),
                "activas": operaciones.filter(estado__in=Operacion.ESTADOS_ABIERTOS).count(),
                "completadas": operaciones.filter(estado__in=[Operacion.CONCILIADA, Operacion.FINALIZADA]).count(),
                "canceladas": operaciones.filter(estado=Operacion.CANCELADA).count(),
            },
            "alimentos_rescatados_kg": str(alimentos_kg),
        })
