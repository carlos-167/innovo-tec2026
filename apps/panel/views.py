from django import forms
from django.contrib import messages
from django.contrib.auth.forms import UserCreationForm
from django.core.paginator import Paginator
from django.db.models import Count, ProtectedError, Q
from django.http import Http404
from django.shortcuts import get_object_or_404, redirect, render
from django.utils import timezone
from django.views.decorators.http import require_POST

from apps.alimentos.models import PublicacionAlimento
from apps.catalogo.models import Categoria, Material, TarifaComision
from apps.contenido.models import Articulo
from apps.cuentas.forms import EstiloMixin
from apps.cuentas.models import BitacoraAdmin, Empresa, Rol, Usuario
from apps.cuentas.validadores import REFERENCIA, campo_post, uuid_cfdi
from apps.cuentas.views import requiere_roles
from django.core.exceptions import ValidationError
from django.utils.http import url_has_allowed_host_and_scheme
from apps.estadisticas import exportes
from apps.estadisticas.models import FactorAmbiental, Reporte
from apps.estadisticas.servicios import Filtros, calcular
from apps.finanzas import services as fin
from apps.finanzas.models import Factura, Pago
from apps.marketplace.models import HistorialPublicacion, Publicacion
from apps.operaciones import services as ops
from apps.operaciones.models import Comision, Incidencia, Operacion
from apps.operaciones.services import ErrorNegocio
from apps.portal.forms import ConfirmarForm, DisputaForm, EntregaForm, ProgramarForm
from apps.marketplace.models import Solicitud
from django.core.exceptions import PermissionDenied

R = Rol
MODERA = (R.SUPERADMIN, R.ADMIN_OPERATIVO)
FINANZAS = (R.SUPERADMIN, R.ADMIN_FINANCIERO)
ESTADISTICAS = (R.SUPERADMIN, R.ADMIN_OPERATIVO, R.ADMIN_FINANCIERO)
CONTENIDO = (R.SUPERADMIN, R.EDITOR)
OPERACIONES = (R.SUPERADMIN, R.ADMIN_OPERATIVO, R.ADMIN_FINANCIERO)
ACCIONES_OPERATIVAS = {"programar", "transito", "entregar", "confirmar", "cancelar", "disputa"}
CUALQUIER_ADMIN = (R.SUPERADMIN, R.ADMIN_OPERATIVO, R.ADMIN_FINANCIERO, R.EDITOR)


def _pag(request, qs, n=20):
    return Paginator(qs, n).get_page(request.GET.get("pagina"))


# ------------------------------------------------------------ dashboard y reportes
@requiere_roles(*CUALQUIER_ADMIN)
def inicio(request):
    if not request.user.tiene_rol(*ESTADISTICAS):
        return redirect("panel:crud_lista", "contenido")
    f = Filtros(request.GET)
    datos = calcular(f)
    ctx = {
        "d": datos, "f": request.GET, "empresas": Empresa.objects.all(), "categorias": Categoria.objects.all(),
        "tipos": [("venta", "Venta"), ("donacion", "Donación"), ("intercambio", "Intercambio")],
        "estados": Operacion.ESTADOS, "modalidades": Operacion.MODALIDADES_COBRO,
        "pendientes": {
            "publicaciones": Publicacion.objects.filter(estado=Publicacion.PENDIENTE).count(),
            "alimentos": PublicacionAlimento.objects.filter(estado=PublicacionAlimento.PENDIENTE).count(),
            "empresas": Empresa.objects.filter(estado_verificacion__in=[Empresa.PENDIENTE, Empresa.EN_REVISION]).count(),
            "disputas": Incidencia.objects.filter(estado__in=[Incidencia.ABIERTA, Incidencia.EN_REVISION]).count(),
        },
        "querystring": request.GET.urlencode(),
    }
    return render(request, "panel/inicio.html", ctx)


@requiere_roles(*ESTADISTICAS)
def exportar(request, formato):
    f = Filtros(request.GET)
    funciones = {"csv": exportes.exportar_csv, "xlsx": exportes.exportar_excel, "pdf": exportes.exportar_pdf}
    if formato not in funciones:
        raise Http404
    Reporte.objects.create(usuario=request.user, formato=formato, filtros=f.como_dict())
    return funciones[formato](f)


# ------------------------------------------------------------ moderación
@requiere_roles(*MODERA)
def moderacion(request):
    return render(request, "panel/moderacion.html", {
        "publicaciones": Publicacion.objects.filter(estado=Publicacion.PENDIENTE).select_related("material__categoria", "usuario", "empresa"),
        "alimentos": PublicacionAlimento.objects.filter(estado=PublicacionAlimento.PENDIENTE).select_related("establecimiento", "empresa"),
        "empresas": Empresa.objects.filter(estado_verificacion__in=[Empresa.PENDIENTE, Empresa.EN_REVISION]).prefetch_related("documentos"),
    })


@requiere_roles(*MODERA)
@require_POST
def moderar_publicacion(request, pk):
    pub = get_object_or_404(Publicacion, pk=pk)
    if request.POST.get("accion") == "aprobar":
        pub.estado, pub.motivo_rechazo = Publicacion.PUBLICADA, ""
        desc = "Aprobada por moderación"
    else:
        try:
            motivo = campo_post(request, "motivo", 250, "Motivo del rechazo", requerido=True)
        except ValidationError as e:
            messages.error(request, e.messages[0])
            return redirect("panel:moderacion")
        pub.estado, pub.motivo_rechazo = Publicacion.RECHAZADA, motivo
        desc = f"Rechazada: {motivo}"
    pub.save()
    HistorialPublicacion.objects.create(publicacion=pub, usuario=request.user, descripcion=desc)
    BitacoraAdmin.registrar(request.user, "Moderación de publicación", pub, desc)
    messages.success(request, f"«{pub.titulo}»: {desc.lower()}.")
    return redirect("panel:moderacion")


@requiere_roles(*MODERA)
@require_POST
def moderar_alimento(request, pk):
    a = get_object_or_404(PublicacionAlimento, pk=pk)
    if request.POST.get("accion") == "aprobar":
        if a.vencido:
            messages.error(request, "El alimento está vencido: no puede presentarse como apto para consumo.")
            return redirect("panel:moderacion")
        a.estado, a.motivo_rechazo = PublicacionAlimento.PUBLICADA, ""
        desc = "aprobado"
    else:
        try:
            motivo = campo_post(request, "motivo", 250, "Motivo del rechazo") or "No cumple los controles de seguridad"
        except ValidationError as e:
            messages.error(request, e.messages[0])
            return redirect("panel:moderacion")
        a.estado, a.motivo_rechazo = PublicacionAlimento.RECHAZADA, motivo
        desc = "rechazado"
    a.save()
    BitacoraAdmin.registrar(request.user, "Moderación de alimento", a, desc)
    messages.success(request, f"Alimento {desc}.")
    return redirect("panel:moderacion")


@requiere_roles(*MODERA)
def empresas(request):
    qs = Empresa.objects.annotate(n_miembros=Count("miembros")).order_by("-creada")
    estado = request.GET.get("estado", "")
    if estado:
        qs = qs.filter(estado_verificacion=estado)
    q = request.GET.get("q", "").strip()
    if q:
        qs = qs.filter(Q(razon_social__icontains=q) | Q(nombre_comercial__icontains=q) | Q(rfc__icontains=q))
    return render(request, "panel/empresas.html", {"pagina": _pag(request, qs), "estados": Empresa.ESTADOS, "estado": estado, "q": q})


@requiere_roles(*MODERA)
def empresa_detalle(request, pk):
    emp = get_object_or_404(Empresa.objects.prefetch_related("documentos", "miembros__usuario"), pk=pk)
    return render(request, "panel/empresa_detalle.html", {"emp": emp, "estados": Empresa.ESTADOS,
                                                         "publicaciones": emp.publicaciones.all()[:10], "operaciones": Operacion.objects.filter(Q(generador_empresa=emp) | Q(comprador_empresa=emp))[:10]})


@requiere_roles(*MODERA)
@require_POST
def verificar_empresa(request, pk):
    emp = get_object_or_404(Empresa, pk=pk)
    nuevo = request.POST.get("estado")
    if nuevo not in dict(Empresa.ESTADOS):
        raise Http404
    destino = request.POST.get("next") or ""
    if not url_has_allowed_host_and_scheme(destino, allowed_hosts={request.get_host()}, require_https=request.is_secure()):
        destino = ""
    try:
        motivo = campo_post(request, "motivo", 250, "Motivo", requerido=nuevo in (Empresa.RECHAZADA, Empresa.SUSPENDIDA))
    except ValidationError as e:
        messages.error(request, e.messages[0])
        return redirect(destino or "panel:empresas")
    emp.estado_verificacion = nuevo
    emp.motivo_rechazo = motivo if nuevo in (Empresa.RECHAZADA, Empresa.SUSPENDIDA) else ""
    emp.save()
    BitacoraAdmin.registrar(request.user, "Verificación de empresa", emp, f"→ {emp.get_estado_verificacion_display()}")
    messages.success(request, f"{emp.nombre}: {emp.get_estado_verificacion_display().lower()}.")
    return redirect(destino or "panel:empresas")


# ------------------------------------------------------------ usuarios y roles
class UsuarioAdminForm(EstiloMixin, forms.ModelForm):
    roles = forms.ModelMultipleChoiceField(queryset=Rol.objects.all(), widget=forms.CheckboxSelectMultiple, required=False)

    class Meta:
        model = Usuario
        fields = ("first_name", "last_name", "email", "telefono", "roles", "contacto_verificado", "is_active", "suspendido_motivo")
        labels = {"is_active": "Cuenta activa", "suspendido_motivo": "Motivo de suspensión"}

    def clean(self):
        d = super().clean()
        if d.get("is_active") is False and not (d.get("suspendido_motivo") or "").strip():
            self.add_error("suspendido_motivo", "Indica el motivo para suspender la cuenta.")
        return d


class UsuarioNuevoForm(EstiloMixin, UserCreationForm):
    roles = forms.ModelMultipleChoiceField(queryset=Rol.objects.all(), widget=forms.CheckboxSelectMultiple, required=False)

    class Meta:
        model = Usuario
        fields = ("username", "first_name", "last_name", "email", "telefono")

    def clean_email(self):
        email = self.cleaned_data["email"].lower()
        if Usuario.objects.filter(email__iexact=email).exists():
            raise forms.ValidationError("Ya existe una cuenta con este correo.")
        return email

    def save(self, commit=True):
        user = super().save(commit=True)
        user.roles.set(self.cleaned_data["roles"])
        return user


@requiere_roles(R.SUPERADMIN)
def usuario_crear(request):
    form = UsuarioNuevoForm(request.POST or None)
    if request.method == "POST" and form.is_valid():
        u = form.save()
        BitacoraAdmin.registrar(request.user, "Alta de usuario", u, f"Roles: {', '.join(r.codigo for r in form.cleaned_data['roles'])}")
        messages.success(request, f"Usuario «{u.username}» creado.")
        return redirect("panel:usuarios")
    return render(request, "panel/usuario_form.html", {"form": form, "u": None})


@requiere_roles(R.SUPERADMIN)
def usuarios(request):
    qs = Usuario.objects.prefetch_related("roles").order_by("-date_joined")
    q, rol = request.GET.get("q", "").strip(), request.GET.get("rol", "")
    if q:
        qs = qs.filter(Q(username__icontains=q) | Q(email__icontains=q) | Q(first_name__icontains=q) | Q(last_name__icontains=q))
    if rol:
        qs = qs.filter(roles__codigo=rol)
    return render(request, "panel/usuarios.html", {"pagina": _pag(request, qs), "roles": Rol.objects.all(), "q": q, "rol": rol})


@requiere_roles(R.SUPERADMIN)
def usuario_editar(request, pk):
    u = get_object_or_404(Usuario, pk=pk)
    form = UsuarioAdminForm(request.POST or None, instance=u)
    if request.method == "POST" and form.is_valid():
        if u.pk == request.user.pk and not form.cleaned_data["is_active"]:
            messages.error(request, "No puedes suspender tu propia cuenta.")
        else:
            form.save()
            BitacoraAdmin.registrar(request.user, "Edición de usuario/roles", u, f"Roles: {', '.join(r.codigo for r in form.cleaned_data['roles'])}; activo={u.is_active}")
            messages.success(request, "Usuario actualizado.")
            return redirect("panel:usuarios")
    return render(request, "panel/usuario_form.html", {"form": form, "u": u})


# ------------------------------------------------------------ CRUD genérico (catálogo, tarifas, contenido)
CRUDS = {
    "categorias": dict(model=Categoria, roles=MODERA, titulo="Categorías", columnas=["nombre", "tipo", "activa"], campos=["nombre", "tipo", "descripcion", "activa"]),
    "materiales": dict(model=Material, roles=MODERA, titulo="Materiales", columnas=["nombre", "categoria", "unidad", "activo"],
                       campos=["categoria", "nombre", "descripcion", "unidad", "condiciones_almacenamiento", "requisitos_manejo", "restricciones", "activo"]),
    "tarifas": dict(model=TarifaComision, roles=FINANZAS, titulo="Tarifas de comisión", columnas=["nombre", "categoria", "tipo_usuario", "pct_generador", "pct_comprador", "activa"],
                    campos=["nombre", "categoria", "tipo_usuario", "pct_generador", "pct_comprador", "activa"]),
    "factores": dict(model=FactorAmbiental, roles=MODERA, titulo="Factores ambientales (CO₂)", columnas=["categoria", "kg_co2e_por_kg", "version", "vigente"],
                     campos=["categoria", "kg_co2e_por_kg", "version", "fuente", "vigente"]),
    "contenido": dict(model=Articulo, roles=CONTENIDO, titulo="Contenido «Aprende»", columnas=["titulo", "tipo", "publicado", "fecha_publicacion"],
                      campos=["titulo", "tipo", "resumen", "cuerpo", "publicado", "fecha_publicacion"]),
}


def _cfg(clave, user):
    cfg = CRUDS.get(clave)
    if not cfg:
        raise Http404
    if not user.tiene_rol(*cfg["roles"]):
        from django.core.exceptions import PermissionDenied
        raise PermissionDenied
    return cfg


def _valor(obj, campo):
    v = getattr(obj, f"get_{campo}_display", None)
    v = v() if v else getattr(obj, campo)
    if v is True:
        return "Sí"
    if v is False:
        return "No"
    return "—" if v in (None, "") else v


@requiere_roles(*CUALQUIER_ADMIN)
def crud_lista(request, clave):
    cfg = _cfg(clave, request.user)
    objetos = cfg["model"].objects.all()
    modelo = cfg["model"]
    etiquetas = [modelo._meta.get_field(c).verbose_name.capitalize() for c in cfg["columnas"]]
    pagina = _pag(request, objetos, 30)
    filas = [(o.pk, [_valor(o, c) for c in cfg["columnas"]]) for o in pagina]
    return render(request, "panel/crud_lista.html", {"cfg": cfg, "clave": clave, "etiquetas": etiquetas, "filas": filas, "pagina": pagina})


@requiere_roles(*CUALQUIER_ADMIN)
def crud_editar(request, clave, pk=None):
    cfg = _cfg(clave, request.user)
    obj = get_object_or_404(cfg["model"], pk=pk) if pk else None
    base =type("F", (EstiloMixin, forms.ModelForm), {"Meta": type("Meta", (), {"model": cfg["model"], "fields": cfg["campos"]})})
    form = base(request.POST or None, instance=obj)
    if request.method == "POST" and form.is_valid():
        nuevo = form.save(commit=False)
        if clave == "contenido" and not nuevo.autor_id:
            nuevo.autor = request.user
        nuevo.save()
        BitacoraAdmin.registrar(request.user, f"{'Edición' if pk else 'Alta'} en {cfg['titulo']}", nuevo)
        messages.success(request, "Guardado.")
        return redirect("panel:crud_lista", clave=clave)
    return render(request, "panel/crud_form.html", {"cfg": cfg, "clave": clave, "form": form, "obj": obj})


@requiere_roles(*CUALQUIER_ADMIN)
@require_POST
def crud_borrar(request, clave, pk):
    cfg = _cfg(clave, request.user)
    obj = get_object_or_404(cfg["model"], pk=pk)
    try:
        BitacoraAdmin.registrar(request.user, f"Baja en {cfg['titulo']}", obj)
        obj.delete()
        messages.success(request, "Eliminado.")
    except ProtectedError:
        messages.error(request, "No se puede eliminar: tiene registros relacionados. Desactívalo en su lugar.")
    return redirect("panel:crud_lista", clave=clave)


# ------------------------------------------------------------ finanzas
@requiere_roles(*OPERACIONES)
def finanzas(request):
    qs = Operacion.objects.select_related("publicacion__material__categoria", "generador", "comprador", "generador_empresa", "comprador_empresa").prefetch_related("comisiones")
    estado, cobro, q = request.GET.get("estado", ""), request.GET.get("cobro", ""), request.GET.get("q", "").strip()
    pend = request.GET.get("pendiente_cobro")
    if estado:
        qs = qs.filter(estado=estado)
    if cobro:
        qs = qs.filter(modalidad_cobro=cobro)
    if q:
        qs = qs.filter(Q(folio__icontains=q) | Q(publicacion__titulo__icontains=q))
    if pend:
        qs = qs.filter(comisiones__estado__in=[Comision.CALCULADA, Comision.EXIGIBLE]).distinct()
    d = calcular(Filtros({}))
    return render(request, "panel/finanzas.html", {"pagina": _pag(request, qs), "estados": Operacion.ESTADOS, "modalidades": Operacion.MODALIDADES_COBRO,
                                                    "estado": estado, "cobro": cobro, "q": q, "pend": pend, "comisiones": d["comisiones"]})


@requiere_roles(*OPERACIONES)
def finanzas_operacion(request, pk):
    op = get_object_or_404(Operacion.objects.select_related("publicacion__material__categoria", "generador", "comprador", "generador_empresa", "comprador_empresa"), pk=pk)
    return render(request, "panel/finanzas_operacion.html", {
        "op": op, "comisiones": op.comisiones.prefetch_related("ajustes").select_related("factura"), "pagos": op.pagos.all(),
        "liquidacion": getattr(op, "liquidacion", None), "facturas": op.facturas.all(), "historial": op.historial.select_related("usuario"),
        "metodos": Pago.METODOS, "clave": timezone.now().timestamp(), "puede_finanzas": request.user.tiene_rol(*FINANZAS),
        "form_programar": ProgramarForm(), "form_entrega": EntregaForm(initial={"cantidad_entregada": op.cantidad_acordada}),
        "form_confirmar": ConfirmarForm(initial={"cantidad_aceptada": op.cantidad_entregada}), "form_disputa": DisputaForm(),
    })


@requiere_roles(*OPERACIONES)
@require_POST
def finanzas_accion(request, pk):
    op = get_object_or_404(Operacion, pk=pk)
    a, u = request.POST.get("accion"), request.user
    if a not in ACCIONES_OPERATIVAS and not u.tiene_rol(*FINANZAS):
        raise PermissionDenied
    try:
        metodo = request.POST.get("metodo", "transferencia")
        if metodo not in dict(Pago.METODOS):
            raise ErrorNegocio("Método de pago no válido.")
        try:
            ref = campo_post(request, "referencia", 120, "Referencia", validadores=(REFERENCIA,))
            notas = campo_post(request, "notas", 250, "Notas")
        except ValidationError as e:
            raise ErrorNegocio(e.messages[0])
        if a == "pago_material":
            fin.registrar_pago_material(op, metodo, ref, u, request.POST.get("clave", ""))
        elif a == "cobrar":
            fin.registrar_cobro_comision(op, request.POST.get("parte"), metodo, ref, u)
        elif a == "liquidar":
            fin.liquidar_generador(op, ref, u)
        elif a == "facturar":
            com = get_object_or_404(Comision, pk=request.POST.get("comision"), operacion=op)
            fin.solicitar_factura(com, u)
        elif a == "conciliar":
            fin.conciliar(op, u, notas)
        elif a == "finalizar":
            fin.finalizar(op, u)
        elif a in ACCIONES_OPERATIVAS:
            _avance_operacion(request, op, a)
        else:
            raise ErrorNegocio("Acción desconocida.")
        BitacoraAdmin.registrar(u, f"Finanzas: {a}", op)
        messages.success(request, "Registrado correctamente.")
    except ErrorNegocio as e:
        messages.error(request, str(e))
    return redirect("panel:finanzas_operacion", pk=op.pk)


@requiere_roles(*FINANZAS)
def facturas(request):
    qs = Factura.objects.select_related("operacion")
    estado = request.GET.get("estado", "")
    if estado:
        qs = qs.filter(estado=estado)
    return render(request, "panel/facturas.html", {"pagina": _pag(request, qs), "estados": Factura.ESTADOS, "estado": estado})


@requiere_roles(*FINANZAS)
@require_POST
def factura_cfdi(request, pk):
    fac = get_object_or_404(Factura, pk=pk)
    uuid = request.POST.get("uuid", "").strip()
    try:
        campo_post(request, "uuid", 36, "UUID del CFDI", requerido=True, validadores=(uuid_cfdi,))
        errores = []
    except ValidationError as e:
        errores = e.messages
    if errores:
        messages.error(request, errores[0])
    else:
        try:
            fin.registrar_cfdi(fac, uuid, request.user, request.FILES.get("xml"), request.FILES.get("pdf"))
            BitacoraAdmin.registrar(request.user, "CFDI registrado", fac, uuid)
            messages.success(request, "CFDI registrado. La comisión quedó como facturada.")
        except ErrorNegocio as e:
            messages.error(request, str(e))
    return redirect("panel:facturas")


# ------------------------------------------------------------ disputas y bitácora
@requiere_roles(*MODERA)
def disputas(request):
    qs = Incidencia.objects.select_related("operacion", "abierta_por")
    estado = request.GET.get("estado", "abierta")
    if estado:
        qs = qs.filter(estado=estado)
    return render(request, "panel/disputas.html", {"pagina": _pag(request, qs), "estado": estado, "estados": Incidencia.ESTADOS})


@requiere_roles(*MODERA)
@require_POST
def disputa_resolver(request, pk):
    inc = get_object_or_404(Incidencia, pk=pk)
    try:
        resol = campo_post(request, "resolucion", 1000, "Resolución")
    except ValidationError as e:
        messages.error(request, e.messages[0])
        return redirect("panel:disputas")
    if inc.estado in (Incidencia.RESUELTA, Incidencia.RECHAZADA):
        messages.info(request, "Esta incidencia ya está cerrada.")
    elif request.POST.get("accion") == "revision":
        inc.estado = Incidencia.EN_REVISION
        inc.save(update_fields=["estado"])
    elif not resol:
        messages.error(request, "Escribe la resolución.")
    else:
        try:
            ops.resolver_disputa(inc, request.user, resol, request.POST.get("accion", "reanudar"))
            BitacoraAdmin.registrar(request.user, "Disputa resuelta", inc.operacion, resol[:200])
            messages.success(request, "Disputa resuelta.")
        except ErrorNegocio as e:
            messages.error(request, str(e))
    return redirect("panel:disputas")


@requiere_roles(R.SUPERADMIN)
def bitacora(request):
    return render(request, "panel/bitacora.html", {"pagina": _pag(request, BitacoraAdmin.objects.select_related("usuario"), 40)})


# ------------------------------------------------------------ operaciones (avance registrado por administración)
def _avance_operacion(request, op, accion):
    u = request.user
    if accion == "programar":
        f = ProgramarForm(request.POST)
        if not f.is_valid():
            raise ErrorNegocio(f.errors.as_text())
        ops.programar(op, f.cleaned_data["fecha"], u)
    elif accion == "transito":
        ops.marcar_en_transito(op, u)
    elif accion == "entregar":
        f = EntregaForm(request.POST)
        if not f.is_valid():
            raise ErrorNegocio(f.errors.as_text())
        ops.registrar_entrega(op, f.cleaned_data["cantidad_entregada"], u)
    elif accion == "confirmar":
        f = ConfirmarForm(request.POST)
        if not f.is_valid():
            raise ErrorNegocio(f.errors.as_text())
        ops.confirmar_recepcion(op, f.cleaned_data["cantidad_aceptada"], f.cleaned_data["cantidad_aprovechada"], u)
    elif accion == "cancelar":
        try:
            motivo = campo_post(request, "motivo", 250, "Motivo de cancelación", requerido=True)
        except ValidationError as e:
            raise ErrorNegocio(e.messages[0])
        ops.cancelar(op, u, motivo)
    elif accion == "disputa":
        f = DisputaForm(request.POST)
        if not f.is_valid():
            raise ErrorNegocio(f.errors.as_text())
        ops.abrir_disputa(op, u, f.cleaned_data["tipo"], f.cleaned_data["descripcion"])


class OperacionNuevaForm(EstiloMixin, forms.Form):
    publicacion = forms.ModelChoiceField(queryset=Publicacion.objects.none(), label="Publicación")
    comprador = forms.ModelChoiceField(queryset=Usuario.objects.filter(is_active=True), label="Usuario comprador")
    empresa_compradora = forms.ModelChoiceField(queryset=Empresa.objects.filter(estado_verificacion=Empresa.APROBADA), required=False, label="Empresa compradora (opcional)")
    cantidad = forms.DecimalField(min_value=0.01, decimal_places=2)
    precio = forms.DecimalField(min_value=0, decimal_places=2, label="Precio unitario acordado (MXN; 0 en donaciones)")
    modalidad_cobro = forms.ChoiceField(choices=Operacion.MODALIDADES_COBRO, label="Modalidad de cobro")

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.fields["publicacion"].queryset = Publicacion.objects.filter(estado__in=Publicacion.ESTADOS_VISIBLES)
        for f in ("publicacion", "comprador", "empresa_compradora", "modalidad_cobro"):
            self.fields[f].widget.attrs["class"] = self.fields["cantidad"].widget.attrs["class"]

    def clean(self):
        d = super().clean()
        pub, comp = d.get("publicacion"), d.get("comprador")
        if pub and comp and comp.id == pub.usuario_id:
            raise forms.ValidationError("El comprador no puede ser quien publica.")
        if pub and d.get("cantidad") and d["cantidad"] > pub.disponible:
            self.add_error("cantidad", f"Solo hay {pub.disponible} {pub.unidad} disponibles.")
        return d


@requiere_roles(*OPERACIONES)
def operacion_nueva(request):
    """La administración registra una operación acordada (hasta que exista el canal de solicitudes de la PWA)."""
    form = OperacionNuevaForm(request.POST or None)
    if request.method == "POST" and form.is_valid():
        d = form.cleaned_data
        try:
            sol = Solicitud.objects.create(publicacion=d["publicacion"], solicitante=d["comprador"], empresa=d["empresa_compradora"],
                                           cantidad=d["cantidad"], precio_propuesto=d["precio"], mensaje="Registrada por administración")
            op = ops.aceptar_solicitud(sol, request.user, d["modalidad_cobro"])
            BitacoraAdmin.registrar(request.user, "Operación registrada", op)
            messages.success(request, f"Operación {op.folio} creada con sus dos comisiones.")
            return redirect("panel:finanzas_operacion", pk=op.pk)
        except ErrorNegocio as e:
            sol.delete()
            messages.error(request, str(e))
    return render(request, "panel/operacion_nueva.html", {"form": form})
