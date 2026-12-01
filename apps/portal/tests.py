"""Pruebas de aceptación basadas en la sección 16 del documento del proyecto."""
from datetime import date, timedelta
from decimal import Decimal

from django.test import TestCase, override_settings
from django.urls import reverse

from apps.alimentos.models import PublicacionAlimento
from apps.catalogo.models import Material
from apps.cuentas.models import Empresa, EmpresaUsuario, Rol, Usuario
from apps.estadisticas.servicios import Filtros, calcular
from apps.finanzas import services as fin
from apps.marketplace.models import Publicacion, Solicitud
from apps.operaciones import services as ops
from apps.operaciones.models import Comision, Operacion
from apps.operaciones.services import ErrorNegocio


def crear_usuario(username, *roles):
    u = Usuario.objects.create_user(username=username, email=f"{username}@t.test", password="Clave-Segura-123")
    u.roles.add(*Rol.objects.filter(codigo__in=roles))
    return u


def crear_empresa(nombre, rfc, dueno):
    e = Empresa.objects.create(razon_social=nombre, rfc=rfc, estado_verificacion=Empresa.APROBADA)
    EmpresaUsuario.objects.create(empresa=e, usuario=dueno, es_propietario=True)
    return e


class Base(TestCase):
    def setUp(self):
        self.gen = crear_usuario("gen", Rol.GENERADOR)
        self.c1 = crear_usuario("c1", Rol.COMPRADOR)
        self.c2 = crear_usuario("c2", Rol.COMPRADOR)
        self.admin = crear_usuario("adm", Rol.SUPERADMIN)
        self.fin = crear_usuario("fin", Rol.ADMIN_FINANCIERO)
        self.emp = crear_empresa("Generadora SA", "GEN010101AAA", self.gen)
        self.emp_c1 = crear_empresa("Compradora Uno SA", "CMP010101AAA", self.c1)
        self.pet = Material.objects.get(nombre="PET") if Material.objects.filter(nombre="PET").exists() else Material.objects.create(
            categoria=__import__("apps.catalogo.models", fromlist=["Categoria"]).Categoria.objects.get(nombre="Plásticos"), nombre="PET")
        self.pub = Publicacion.objects.create(usuario=self.gen, empresa=self.emp, material=self.pet, titulo="1,000 kg de PET", cantidad=Decimal("1000"),
                                              unidad="kg", modalidad="venta", precio_unitario=Decimal("5.00"), estado=Publicacion.PUBLICADA)

    def solicitar(self, user, cantidad, empresa=None):
        return Solicitud.objects.create(publicacion=self.pub, solicitante=user, empresa=empresa, cantidad=Decimal(cantidad), precio_propuesto=Decimal("5.00"))

    def operacion_completa(self, cant_entregada="950", cant_aceptada="950", modalidad=Operacion.DIRECTO, solicitante=None, cantidad="1000"):
        op = ops.aceptar_solicitud(self.solicitar(solicitante or self.c1, cantidad, self.emp_c1), self.gen, modalidad)
        if modalidad == Operacion.PLATAFORMA:
            fin.registrar_pago_material(op, "proveedor", "REF1", self.fin, "k1")
            op.refresh_from_db()
        ops.programar(op, date.today() + timedelta(days=1), self.gen)
        ops.registrar_entrega(op, Decimal(cant_entregada), self.gen)
        ops.confirmar_recepcion(op, Decimal(cant_aceptada), None, self.c1)
        op.refresh_from_db()
        return op


class ReglasDeNegocio(Base):
    def test_dos_compradores_parciales_no_superan_disponibilidad(self):
        ops.aceptar_solicitud(self.solicitar(self.c1, "600"), self.gen)
        with self.assertRaises(ErrorNegocio):
            ops.aceptar_solicitud(self.solicitar(self.c2, "600"), self.gen)
        ops.aceptar_solicitud(self.solicitar(self.c2, "400"), self.gen)
        self.pub.refresh_from_db()
        self.assertEqual(self.pub.estado, Publicacion.AGOTADA)
        self.assertEqual(self.pub.disponible, 0)

    def test_operacion_genera_dos_comisiones_independientes_y_congela_porcentajes(self):
        op = ops.aceptar_solicitud(self.solicitar(self.c1, "1000"), self.gen)
        self.assertTrue(op.folio.startswith("EC-"))
        self.assertEqual(op.comisiones.count(), 2)
        from apps.catalogo.models import TarifaComision
        TarifaComision.objects.update(pct_generador=Decimal("20"), pct_comprador=Decimal("20"))
        op.refresh_from_db()
        self.assertEqual(op.pct_generador, Decimal("5.00"))  # congelado al aceptar

    def test_ejemplo_1850_kg_comision_sobre_cantidad_aceptada(self):
        self.pub.cantidad = Decimal("2000")
        self.pub.save()
        op = self.operacion_completa("1900", "1850", cantidad="2000")
        coms = {c.parte: c for c in op.comisiones.all()}
        self.assertEqual(op.valor_comercial, Decimal("9250.00"))
        self.assertEqual(coms["generador"].monto, Decimal("462.50"))
        self.assertEqual(coms["comprador"].monto, Decimal("462.50"))
        self.assertEqual(coms["generador"].estado, Comision.EXIGIBLE)
        self.assertGreaterEqual(coms["generador"].ajustes.count(), 2)  # RN-009: historial de ajustes

    def test_donacion_no_genera_comision(self):
        self.pub.modalidad = "donacion"
        self.pub.save()
        op = ops.aceptar_solicitud(self.solicitar(self.c1, "100"), self.gen)
        self.assertEqual(op.comisiones.count(), 0)

    def test_entrega_950_no_cuenta_como_1000_recuperados(self):
        self.operacion_completa("950", "950")
        d = calcular(Filtros({}))
        self.assertEqual(d["cantidades"]["publicada"], Decimal("1000"))
        self.assertEqual(d["cantidades"]["aceptada"], Decimal("950"))

    def test_cancelar_libera_reserva_y_cancela_comisiones(self):
        op = ops.aceptar_solicitud(self.solicitar(self.c1, "500"), self.gen)
        ops.cancelar(op, self.gen, "ya no")
        self.pub.refresh_from_db()
        self.assertEqual(self.pub.cantidad_reservada, 0)
        self.assertFalse(op.comisiones.exclude(estado=Comision.CANCELADA).exists())

    def test_aceptada_no_puede_superar_entregada(self):
        op = ops.aceptar_solicitud(self.solicitar(self.c1, "100"), self.gen)
        ops.programar(op, date.today(), self.gen)
        ops.registrar_entrega(op, Decimal("90"), self.gen)
        with self.assertRaises(ErrorNegocio):
            ops.confirmar_recepcion(op, Decimal("95"), None, self.c1)


class Finanzas(Base):
    def test_pago_directo_cobro_factura_y_conciliacion(self):
        op = self.operacion_completa("950", "950")
        fin.registrar_cobro_comision(op, "generador", "transferencia", "R1", self.fin)
        with self.assertRaises(ErrorNegocio):
            fin.registrar_cobro_comision(op, "generador", "transferencia", "R1", self.fin)  # idempotencia
        with self.assertRaises(ErrorNegocio):
            fin.conciliar(op, self.fin)  # falta la comisión del comprador
        fin.registrar_cobro_comision(op, "comprador", "transferencia", "R2", self.fin)
        com = op.comisiones.get(parte="generador")
        f = fin.solicitar_factura(com, self.fin)
        self.assertEqual(f.total, f.base + f.iva)
        fin.registrar_cfdi(f, "12345678-1234-1234-1234-123456789012", self.fin)
        com.refresh_from_db()
        self.assertEqual(com.estado, Comision.FACTURADA)
        fin.conciliar(op, self.fin)
        fin.finalizar(op, self.fin)
        op.refresh_from_db()
        self.assertEqual(op.estado, Operacion.FINALIZADA)

    def test_pago_via_plataforma_separa_dinero_del_generador(self):
        op = self.operacion_completa("950", "950", modalidad=Operacion.PLATAFORMA)
        pagos = list(op.pagos.values_list("concepto", flat=True))
        self.assertEqual(pagos, ["material"])  # el pago del material se distingue de las comisiones
        liq = fin.liquidar_generador(op, "LIQ-1", self.fin)
        self.assertEqual(liq.monto_a_liquidar, Decimal("4750.00") - Decimal("237.50"))
        self.assertEqual(liq.reembolso_pendiente, Decimal("250.00"))  # el comprador pagó 1000 kg y aceptó 950


class Acceso(Base):
    def test_operacion_solo_la_ven_las_empresas_participantes(self):
        op = self.operacion_completa("950", "950")
        url = reverse("portal:operacion_detalle", args=[op.pk])
        self.client.force_login(self.c1)
        self.assertEqual(self.client.get(url).status_code, 200)
        self.client.force_login(self.gen)
        self.assertEqual(self.client.get(url).status_code, 200)
        otro = crear_usuario("otro", Rol.GENERADOR)
        crear_empresa("Ajena SA", "AJE010101AAA", otro)
        self.client.force_login(otro)
        self.assertEqual(self.client.get(url).status_code, 404)  # una empresa no ve operaciones de otra
        self.client.force_login(self.c2)  # sin empresa: no tiene acceso a la zona
        self.assertEqual(self.client.get(url).status_code, 302)

    def test_panel_requiere_rol(self):
        self.client.force_login(self.c1)
        self.assertEqual(self.client.get(reverse("panel:inicio")).status_code, 403)
        self.assertEqual(self.client.get(reverse("panel:finanzas")).status_code, 403)

    def test_rol_operativo_no_toca_dinero(self):
        op = self.operacion_completa("950", "950")
        oper = crear_usuario("oper", Rol.ADMIN_OPERATIVO)
        self.client.force_login(oper)
        self.assertEqual(self.client.get(reverse("panel:finanzas_operacion", args=[op.pk])).status_code, 200)
        r = self.client.post(reverse("panel:finanzas_accion", args=[op.pk]), {"accion": "cobrar", "parte": "generador"})
        self.assertEqual(r.status_code, 403)
        self.assertEqual(self.client.get(reverse("panel:facturas")).status_code, 403)

    def test_paginas_del_panel_y_exportaciones(self):
        self.operacion_completa("950", "950")
        self.client.force_login(self.admin)
        for nombre in ["inicio", "moderacion", "empresas", "usuarios", "usuario_crear", "finanzas", "operacion_nueva", "facturas", "disputas", "bitacora"]:
            self.assertEqual(self.client.get(reverse(f"panel:{nombre}")).status_code, 200, nombre)
        r = self.client.post(reverse("panel:usuario_crear"), {"username": "nuevo", "email": "nuevo@t.test", "password1": "Clave-Segura-123",
                                                              "password2": "Clave-Segura-123", "roles": [Rol.objects.get(codigo="R03").pk]})
        self.assertEqual(r.status_code, 302)
        self.assertTrue(Usuario.objects.get(username="nuevo").tiene_rol("R03"))
        for clave in ["categorias", "materiales", "tarifas", "factores", "contenido"]:
            self.assertEqual(self.client.get(reverse("panel:crud_lista", args=[clave])).status_code, 200, clave)
            self.assertEqual(self.client.get(reverse("panel:crud_nuevo", args=[clave])).status_code, 200, clave)
        op = Operacion.objects.first()
        self.assertEqual(self.client.get(reverse("panel:finanzas_operacion", args=[op.pk])).status_code, 200)
        for fmt, tipo in [("csv", "text/csv"), ("xlsx", "spreadsheetml"), ("pdf", "application/pdf")]:
            r = self.client.get(reverse("panel:exportar", args=[fmt]), {"desde": "2020-01-01"})
            self.assertEqual(r.status_code, 200, fmt)
            self.assertIn(tipo, r["Content-Type"])

    def test_admin_crea_operacion_y_la_avanza_hasta_cobrar_comisiones(self):
        nueva = Publicacion.objects.create(usuario=self.gen, empresa=self.emp, material=self.pet, titulo="Lote B", cantidad=Decimal("500"), unidad="kg",
                                           modalidad="venta", precio_unitario=Decimal("10.00"), estado=Publicacion.PUBLICADA)
        self.client.force_login(self.fin)
        r = self.client.post(reverse("panel:operacion_nueva"), {"publicacion": nueva.pk, "comprador": self.c1.pk, "empresa_compradora": self.emp_c1.pk,
                                                                "cantidad": "100", "precio": "10.00", "modalidad_cobro": "directo"})
        self.assertEqual(r.status_code, 302)
        op = Operacion.objects.get(publicacion=nueva)
        accion = reverse("panel:finanzas_accion", args=[op.pk])
        self.client.post(accion, {"accion": "programar", "fecha": (date.today() + timedelta(days=1)).isoformat()})
        self.client.post(accion, {"accion": "entregar", "cantidad_entregada": "100"})
        self.client.post(accion, {"accion": "confirmar", "cantidad_aceptada": "90"})
        op.refresh_from_db()
        self.assertEqual(op.estado, Operacion.EN_CONFIRMACION)
        self.assertEqual(op.valor_comercial, Decimal("900.00"))
        self.client.post(accion, {"accion": "cobrar", "parte": "generador", "metodo": "transferencia", "referencia": "R1"})
        self.client.post(accion, {"accion": "cobrar", "parte": "comprador", "metodo": "transferencia", "referencia": "R2"})
        self.client.post(accion, {"accion": "conciliar"})
        self.client.post(accion, {"accion": "finalizar"})
        op.refresh_from_db()
        self.assertEqual(op.estado, Operacion.FINALIZADA)

    def test_zona_de_empresas(self):
        op = self.operacion_completa("950", "950")
        self.client.force_login(self.gen)
        self.assertEqual(self.client.get(reverse("portal:entrada")).status_code, 302)
        for nombre in ["mis_publicaciones", "publicacion_crear", "historial"]:
            self.assertEqual(self.client.get(reverse(f"portal:{nombre}")).status_code, 200, nombre)
        self.assertEqual(self.client.get(reverse("portal:publicacion_detalle", args=[self.pub.pk])).status_code, 200)
        self.assertEqual(self.client.get(reverse("portal:operacion_detalle", args=[op.pk])).status_code, 200)
        # el administrador va directo al panel
        self.client.force_login(self.admin)
        self.assertEqual(self.client.get(reverse("portal:entrada"))["Location"], reverse("panel:inicio"))
        # las páginas de compradores/particulares ya no existen
        for ruta in ["/mercado/", "/alimentos/", "/mi/solicitudes/", "/mi/facturas/", "/aprende/"]:
            self.assertEqual(self.client.get(ruta).status_code, 404, ruta)

    def test_empresa_publica_y_la_ve_en_su_lista(self):
        self.client.force_login(self.gen)
        r = self.client.post(reverse("portal:publicacion_crear"), {
            "titulo": "Nueva tanda", "material": self.pet.pk, "cantidad": "50", "unidad": "kg", "estado_fisico": "solido", "modalidad": "donacion",
            "precio_unitario": "0", "tipo_recoleccion": "recoge_comprador", "publicar_como": str(self.emp.pk)})
        self.assertEqual(r.status_code, 302)
        p = Publicacion.objects.get(titulo="Nueva tanda")
        self.assertEqual(p.estado, Publicacion.PENDIENTE)
        self.assertContains(self.client.get(reverse("portal:mis_publicaciones")), "Nueva tanda")
        # el administrador la aprueba desde moderación
        self.client.force_login(self.admin)
        self.client.post(reverse("panel:moderar_publicacion", args=[p.pk]), {"accion": "aprobar"})
        p.refresh_from_db()
        self.assertEqual(p.estado, Publicacion.PUBLICADA)


class Alimentos(TestCase):
    def test_reglas_de_seguridad_alimentaria(self):
        from django.core.exceptions import ValidationError
        u = crear_usuario("al", Rol.GENERADOR)
        base = dict(establecimiento=u, nombre="Pan", cantidad_kg=Decimal("5"), modalidad="donacion")
        with self.assertRaises(ValidationError):  # vencido
            PublicacionAlimento(fecha_caducidad=date.today() - timedelta(days=1), **base).full_clean()
        with self.assertRaises(ValidationError):  # refrigerado sin indicaciones
            PublicacionAlimento(fecha_caducidad=date.today() + timedelta(days=2), conservacion="refrigerado", **base).full_clean()
        PublicacionAlimento(fecha_caducidad=date.today() + timedelta(days=2), conservacion="refrigerado", indicaciones_conservacion="2-5 °C", **base).full_clean()


class Registro(TestCase):
    def test_registro_de_empresa_queda_pendiente_y_no_puede_publicar(self):
        r = self.client.post(reverse("cuentas:registro_empresa"), {
            "username": "nueva", "first_name": "Nora", "last_name": "Ulloa", "email": "n@t.test", "password1": "Clave-Segura-123", "password2": "Clave-Segura-123",
            "razon_social": "Nueva SA", "rfc": "NUE010101AAA"})
        self.assertEqual(r.status_code, 302)
        emp = Empresa.objects.get(rfc="NUE010101AAA")
        self.assertEqual(emp.estado_verificacion, Empresa.PENDIENTE)
        mat = Material.objects.first() or Material.objects.create(categoria=__import__("apps.catalogo.models", fromlist=["Categoria"]).Categoria.objects.first(), nombre="X")
        r = self.client.post(reverse("portal:publicacion_crear"), {"titulo": "t", "material": mat.pk, "cantidad": "10", "unidad": "kg", "estado_fisico": "solido",
                                                                  "modalidad": "donacion", "precio_unitario": "0", "tipo_recoleccion": "recoge_comprador", "publicar_como": str(emp.pk)})
        self.assertEqual(r.status_code, 200)
        self.assertEqual(Publicacion.objects.count(), 0)

    def test_particular_sin_empresa_no_tiene_zona_web(self):
        crear_usuario("part", Rol.PARTICULAR)
        self.client.login(username="part", password="Clave-Segura-123")
        self.assertContains(self.client.get(reverse("portal:entrada")), "para administradores y empresas")
        self.assertEqual(self.client.get(reverse("portal:mis_publicaciones")).status_code, 302)

    def test_login_con_correo(self):
        crear_usuario("ana", Rol.PARTICULAR)
        self.assertTrue(self.client.login(username="ana@t.test", password="Clave-Segura-123"))


class Presentacion(Base):
    """El diseño es intercambiable: nada de emojis y el editor llega a su sección."""

    EMOJI = __import__("re").compile("[\U0001F000-\U0001FFFF\u2600-\u27BF]")

    def test_paginas_sin_emojis_y_con_capa_de_tema(self):
        self.client.login(username="adm", password="Clave-Segura-123")
        urls = [reverse("panel:inicio"), reverse("panel:moderacion"), reverse("panel:empresas"), reverse("panel:usuarios"),
                reverse("panel:crud_lista", args=["categorias"]), reverse("panel:finanzas"), reverse("cuentas:perfil")]
        for url in urls:
            r = self.client.get(url)
            self.assertEqual(r.status_code, 200, url)
            html = r.content.decode()
            self.assertIsNone(self.EMOJI.search(html), url)
            self.assertIn("css/tema.css", html, url)

    def test_editor_es_enviado_a_su_seccion(self):
        crear_usuario("edi", Rol.EDITOR)
        self.client.login(username="edi", password="Clave-Segura-123")
        r = self.client.get(reverse("panel:inicio"))
        self.assertRedirects(r, reverse("panel:crud_lista", args=["contenido"]), fetch_redirect_response=False)


class Validaciones(Base):
    """Letras donde van letras, números donde van números y longitudes máximas."""

    def datos_registro(self, **cambios):
        d = {"username": "nueva_emp", "first_name": "María José", "last_name": "O'Brien-Pérez", "email": "n@t.test",
             "telefono": "+52 (55) 1234-5678", "password1": "Clave-Segura-123", "password2": "Clave-Segura-123",
             "razon_social": "Nueva & Hijos, S.A. de C.V.", "rfc": "nue010101aaa", "municipio": "San Pedro", "estado_geo": "Nuevo León"}
        d.update(cambios)
        return d

    def test_registro_valido_acepta_acentos_y_formatos_comunes(self):
        r = self.client.post(reverse("cuentas:registro_empresa"), self.datos_registro())
        self.assertEqual(r.status_code, 302, getattr(r, "context", None) and r.context["form"].errors)
        self.assertTrue(Empresa.objects.filter(rfc="NUE010101AAA").exists())

    def test_registro_rechaza_caracteres_que_no_corresponden(self):
        malos = {
            "first_name": "Juan3", "last_name": "Pérez@", "telefono": "abc12345678", "rfc": "12345678901",
            "username": "con espacio", "razon_social": "<script>x</script>", "municipio": "Monterrey 2", "estado_geo": "N/L#",
        }
        for campo, valor in malos.items():
            r = self.client.post(reverse("cuentas:registro_empresa"), self.datos_registro(**{campo: valor}))
            self.assertEqual(r.status_code, 200, campo)
            self.assertIn(campo, r.context["form"].errors, campo)

    def test_registro_rechaza_longitudes_excesivas_y_telefono_corto(self):
        for campo, valor in {"first_name": "A" * 61, "telefono": "12345", "razon_social": "X" * 201, "username": "ab"}.items():
            r = self.client.post(reverse("cuentas:registro_empresa"), self.datos_registro(**{campo: valor}))
            self.assertIn(campo, r.context["form"].errors, campo)

    def test_campos_traen_maxlength_y_tipo_numerico(self):
        self.client.login(username="gen", password="Clave-Segura-123")
        html = self.client.get(reverse("portal:publicacion_crear")).content.decode()
        self.assertIn('maxlength="150"', html)  # título
        self.assertRegex(html, r'<input type="number" name="cantidad"[^>]*max="100000000"')
        self.assertRegex(html, r'name="precio_unitario"[^>]*inputmode="decimal"')

    def test_publicacion_rechaza_cantidades_y_precios_fuera_de_rango(self):
        self.client.login(username="gen", password="Clave-Segura-123")
        base = {"titulo": "Lote de PET limpio", "material": self.pet.pk, "cantidad": "10", "unidad": "kg", "estado_fisico": "solido",
                "modalidad": "venta", "precio_unitario": "5", "tipo_recoleccion": "recoge_comprador", "publicar_como": str(self.emp.pk)}
        for campo, valor in {"cantidad": "-1", "cantidad ": "0", "precio_unitario": "99999999", "titulo": "abc", "cantidad": "1000000000"}.items():
            datos = dict(base, **{campo.strip(): valor})
            r = self.client.post(reverse("portal:publicacion_crear"), datos)
            self.assertEqual(r.status_code, 200, campo)
            self.assertIn(campo.strip(), r.context["form"].errors, campo)
        self.assertEqual(Publicacion.objects.filter(titulo="Lote de PET limpio").count(), 0)

    def test_acciones_de_panel_validan_texto_y_no_fallan_por_longitud(self):
        self.client.login(username="adm", password="Clave-Segura-123")
        self.pub.estado = Publicacion.PENDIENTE
        self.pub.save()
        r = self.client.post(reverse("panel:moderar_publicacion", args=[self.pub.pk]), {"accion": "rechazar", "motivo": "x" * 300}, follow=True)
        self.assertContains(r, "máximo 250 caracteres")
        self.pub.refresh_from_db()
        self.assertEqual(self.pub.estado, Publicacion.PENDIENTE)
        r = self.client.post(reverse("panel:moderar_publicacion", args=[self.pub.pk]), {"accion": "rechazar", "motivo": "<b>mal</b>"}, follow=True)
        self.assertContains(r, "No se permiten")

    def test_validadores_sueltos(self):
        from django.core.exceptions import ValidationError
        from apps.cuentas.validadores import telefono, uuid_cfdi
        uuid_cfdi("123e4567-e89b-12d3-a456-426614174000")
        for malo in ("123", "123e4567e89b12d3a456426614174000", "zzze4567-e89b-12d3-a456-426614174000"):
            with self.assertRaises(ValidationError):
                uuid_cfdi(malo)
        telefono("5512345678")
        with self.assertRaises(ValidationError):
            telefono("55-ABC-1234")

    def test_redireccion_next_solo_a_rutas_propias(self):
        self.client.login(username="adm", password="Clave-Segura-123")
        e = Empresa.objects.create(razon_social="Otra SA", rfc="OTR010101AAA")
        r = self.client.post(reverse("panel:verificar_empresa", args=[e.pk]), {"estado": "aprobada", "next": "https://evil.example/x"})
        self.assertEqual(r.status_code, 302)
        self.assertEqual(r["Location"], reverse("panel:empresas"))


class PanelEmpresaEIA(Base):
    """Tablero principal, historial con analista IA, detección por foto y apariencia."""

    def setUp(self):
        super().setUp()
        self.client.login(username="gen", password="Clave-Segura-123")

    def test_tablero_muestra_indicadores_y_lo_vendido(self):
        self.operacion_completa()
        r = self.client.get(reverse("portal:mis_publicaciones"))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.context["kpi_kg"], Decimal("950"))
        self.assertEqual(r.context["kpi_vendido"], Decimal("4750.00"))
        self.assertEqual(len(r.context["ventas_mes"]), 6)
        self.assertContains(r, "Actividad reciente")

    def test_historial_resume_cantidades_por_material(self):
        self.operacion_completa()
        r = self.client.get(reverse("portal:historial"))
        self.assertEqual(r.status_code, 200)
        fila = r.context["resumen"]["materiales_vendidos"][0]
        self.assertEqual((fila["material"], fila["cantidad"], fila["unidad"]), ("PET", Decimal("950"), "kg"))

    @override_settings(GROQ_API_KEY="")
    def test_analista_sin_clave_responde_error_claro(self):
        r = self.client.post(reverse("portal:historial_analisis"))
        self.assertEqual(r.status_code, 503)
        self.assertIn("GROQ_API_KEY", r.json()["error"])

    @override_settings(GROQ_API_KEY="prueba")
    def test_analista_devuelve_json_limpio(self):
        from unittest import mock
        from apps.portal import ia
        respuesta = '{"resumen": "Vendiste PET.", "cantidades": [{"material": "PET", "cantidad": "950 kg", "detalle": "1 op"}], "hallazgos": ["x"], "recomendaciones": ["y"], "extra": 1}'
        with mock.patch.object(ia, "_llamar", return_value=respuesta) as llamada:
            r = self.client.post(reverse("portal:historial_analisis"))
        self.assertEqual(r.status_code, 200)
        d = r.json()
        self.assertEqual(d["cantidades"][0]["material"], "PET")
        self.assertNotIn("extra", d)
        self.assertIn("PET", llamada.call_args[0][0][1]["content"])  # los datos viajan a la IA

    @override_settings(GROQ_API_KEY="prueba")
    def test_foto_sugiere_material_del_catalogo(self):
        import io
        from unittest import mock
        from PIL import Image
        from django.core.files.uploadedfile import SimpleUploadedFile
        from apps.portal import ia
        buf = io.BytesIO(); Image.new("RGB", (50, 50), "white").save(buf, "PNG")
        foto = SimpleUploadedFile("pet.png", buf.getvalue(), content_type="image/png")
        respuesta = f'Aquí va: {{"material_id": {self.pet.pk}, "confianza": "alta", "titulo": "Botellas PET", "estado_fisico": "empacado"}}'
        with mock.patch.object(ia, "_llamar", return_value=respuesta):
            r = self.client.post(reverse("api:detectar_material"), {"foto": foto})
        self.assertEqual(r.status_code, 200)
        d = r.json()
        self.assertEqual((d["material_id"], d["material"], d["estado_fisico"]), (self.pet.pk, "PET", "empacado"))

    @override_settings(GROQ_API_KEY="prueba")
    def test_foto_con_material_inexistente_no_se_acepta(self):
        from unittest import mock
        from django.core.files.uploadedfile import SimpleUploadedFile
        from apps.portal import ia
        import io
        from PIL import Image
        buf = io.BytesIO(); Image.new("RGB", (20, 20)).save(buf, "JPEG")
        with mock.patch.object(ia, "_llamar", return_value='{"material_id": 999999, "categoria_sugerida": "Vidrio"}'):
            d = self.client.post(reverse("api:detectar_material"), {"foto": SimpleUploadedFile("x.jpg", buf.getvalue())}).json()
        self.assertIsNone(d["material_id"])
        self.assertEqual(d["categoria_sugerida"], "Vidrio")

    def test_configuracion_guarda_color_y_modo_oscuro(self):
        r = self.client.post(reverse("cuentas:perfil"), {"seccion": "apariencia", "color_interfaz": "oceano", "modo_interfaz": "oscuro"})
        self.assertEqual(r.status_code, 302)
        self.gen.refresh_from_db()
        self.assertEqual((self.gen.color_interfaz, self.gen.modo_interfaz), ("oceano", "oscuro"))
        html = self.client.get(reverse("portal:mis_publicaciones")).content.decode()
        self.assertIn('data-color="oceano"', html)
        self.assertIn('data-modo="oscuro"', html)

    def test_notificaciones_api_con_datos_reales(self):
        self.solicitar(self.c1, "100", self.emp_c1)
        r = self.client.get(reverse("api:notificaciones"))
        self.assertEqual(r.status_code, 200)
        tipos = [n["tipo"] for n in r.json()]
        self.assertIn("nueva_solicitud", tipos)
