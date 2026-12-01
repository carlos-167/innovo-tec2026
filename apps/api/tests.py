"""Pruebas de la API móvil. Ejecutar sin tocar Supabase:

    USE_SQLITE=1 python manage.py test apps.api
"""
from datetime import date, timedelta
from decimal import Decimal

from django.core.cache import cache
from rest_framework.test import APITestCase

from apps.alimentos.models import PublicacionAlimento
from apps.catalogo.models import Categoria, Material
from apps.cuentas.models import Empresa, EmpresaUsuario, Rol, Usuario
from apps.marketplace.models import Publicacion, Solicitud
from apps.operaciones.models import Operacion

CLAVE = "Clave-Segura-123"


def usuario(nombre, *roles):
    u = Usuario.objects.create_user(username=nombre, email=f"{nombre}@t.test", password=CLAVE)
    u.roles.add(*Rol.objects.filter(codigo__in=roles))
    return u


def empresa(nombre, rfc, dueno, verificada=True):
    e = Empresa.objects.create(razon_social=nombre, rfc=rfc,
                               estado_verificacion=Empresa.APROBADA if verificada else Empresa.PENDIENTE)
    EmpresaUsuario.objects.create(empresa=e, usuario=dueno, es_propietario=True)
    return e


class Base(APITestCase):
    def setUp(self):
        cache.clear()  # reinicia el límite de intentos de login entre pruebas
        self.gen = usuario("gen", Rol.GENERADOR)
        self.com = usuario("com", Rol.COMPRADOR)
        self.otro = usuario("otro", Rol.COMPRADOR)
        self.emp = empresa("Generadora SA", "GEN010101AAA", self.gen)
        self.pet = Material.objects.create(categoria=Categoria.objects.get(nombre="Plásticos"), nombre="PET prueba")
        self.pub = Publicacion.objects.create(
            usuario=self.gen, empresa=self.emp, material=self.pet, titulo="1,000 kg de PET",
            cantidad=Decimal("1000"), unidad="kg", modalidad="venta", precio_unitario=Decimal("8.50"),
            estado=Publicacion.PUBLICADA,
        )

    def entrar(self, user):
        r = self.client.post("/api/v1/auth/login/", {"usuario": user.email, "contrasena": CLAVE}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {r.data['token']}")
        return r.data


class AutenticacionTests(Base):
    def test_login_y_perfil(self):
        datos = self.entrar(self.gen)
        self.assertIn("R04", datos["usuario"]["roles"])
        self.assertTrue(datos["usuario"]["puede_publicar"])
        r = self.client.get("/api/v1/yo/")
        self.assertEqual(r.data["email"], "gen@t.test")

    def test_login_incorrecto_y_sin_token(self):
        r = self.client.post("/api/v1/auth/login/", {"usuario": "gen@t.test", "contrasena": "mala"}, format="json")
        self.assertEqual(r.status_code, 400)
        self.assertIn("detalle", r.data)
        self.assertEqual(self.client.get("/api/v1/yo/").status_code, 401)

    def test_registro_de_particular(self):
        r = self.client.post("/api/v1/auth/registro/", {
            "first_name": "Paola", "last_name": "Particular", "email": "paola@t.test", "password": CLAVE,
        }, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(r.data["usuario"]["roles"], ["R08"])


class FlujoCompletoTests(Base):
    def test_publicar_solicitar_aceptar_entregar_confirmar(self):
        # 1. El generador publica: queda pendiente de moderación y no aparece en Explorar.
        self.entrar(self.gen)
        r = self.client.post("/api/v1/mis-publicaciones/", {
            "titulo": "Cartón limpio", "material": self.pet.id, "cantidad": "500", "unidad": "kg",
            "modalidad": "venta", "precio_unitario": "3.00", "empresa": self.emp.id,
        }, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(r.data["estado"], "pendiente")

        # 2. El comprador solicita 400 kg de la publicación visible.
        self.entrar(self.com)
        ids = [p["id"] for p in self.client.get("/api/v1/publicaciones/").data["results"]]
        self.assertEqual(ids, [self.pub.id])
        r = self.client.post(f"/api/v1/publicaciones/{self.pub.id}/solicitar/", {"cantidad": "400"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        self.assertEqual(r.data["precio_propuesto"], "8.50")
        sol_id = r.data["id"]

        # 3. El generador acepta: se crea la operación y se reserva la cantidad.
        self.entrar(self.gen)
        r = self.client.post(f"/api/v1/solicitudes/{sol_id}/aceptar/", {"modalidad_cobro": "directo"}, format="json")
        self.assertEqual(r.status_code, 201, r.data)
        op_id = r.data["id"]
        self.assertEqual(r.data["estado"], "aceptada")
        self.assertEqual(r.data["mi_rol"], "generador")
        self.pub.refresh_from_db()
        self.assertEqual(self.pub.disponible, Decimal("600"))

        # 4. Programa y registra la entrega real (380 kg).
        manana = (date.today() + timedelta(days=1)).isoformat()
        self.assertEqual(self.client.post(f"/api/v1/operaciones/{op_id}/programar/", {"fecha": manana}, format="json").status_code, 200)
        r = self.client.post(f"/api/v1/operaciones/{op_id}/registrar-entrega/", {"cantidad_entregada": "380"}, format="json")
        self.assertEqual(r.data["estado"], "entregada")
        self.assertNotIn("confirmar_recepcion", r.data["acciones"])  # eso le toca al comprador

        # El generador no puede confirmar lo que recibe el comprador.
        r = self.client.post(f"/api/v1/operaciones/{op_id}/confirmar-recepcion/", {"cantidad_aceptada": "370"}, format="json")
        self.assertEqual(r.status_code, 403)

        # 5. El comprador acepta 370 kg: la comisión se calcula sobre lo aceptado.
        self.entrar(self.com)
        r = self.client.post(f"/api/v1/operaciones/{op_id}/confirmar-recepcion/",
                             {"cantidad_aceptada": "370", "cantidad_aprovechada": "370"}, format="json")
        self.assertEqual(r.status_code, 200, r.data)
        self.assertEqual(r.data["estado"], "en_confirmacion")
        self.assertEqual(r.data["valor_comercial"], "3145.00")
        self.assertEqual(r.data["mi_rol"], "comprador")
        self.assertEqual(r.data["mi_comision"]["monto"], "157.25")  # 5 % de 3,145
        self.assertNotIn("comisiones", r.data)  # solo ve la suya

        # 6. Las estadísticas separan las seis cantidades.
        est = self.client.get("/api/v1/estadisticas/").data["cantidades_kg"]
        self.assertEqual([Decimal(est[k]) for k in ("acordada", "entregada", "aceptada", "aprovechada")],
                         [Decimal("400"), Decimal("380"), Decimal("370"), Decimal("370")])

    def test_un_tercero_no_ve_la_operacion(self):
        self.entrar(self.com)
        sol = self.client.post(f"/api/v1/publicaciones/{self.pub.id}/solicitar/", {"cantidad": "10"}, format="json").data
        self.entrar(self.gen)
        op_id = self.client.post(f"/api/v1/solicitudes/{sol['id']}/aceptar/", {}, format="json").data["id"]
        self.entrar(self.otro)
        self.assertEqual(self.client.get(f"/api/v1/operaciones/{op_id}/").status_code, 404)


class ReglasTests(Base):
    def test_no_se_solicita_mas_de_lo_disponible_ni_lo_propio(self):
        self.entrar(self.com)
        r = self.client.post(f"/api/v1/publicaciones/{self.pub.id}/solicitar/", {"cantidad": "1001"}, format="json")
        self.assertEqual(r.status_code, 400)
        self.assertIn("disponibles", r.data["detalle"])
        self.entrar(self.gen)
        self.gen.roles.add(Rol.objects.get(codigo=Rol.COMPRADOR))
        r = self.client.post(f"/api/v1/publicaciones/{self.pub.id}/solicitar/", {"cantidad": "1"}, format="json")
        self.assertEqual(r.status_code, 400)

    def test_reintento_con_la_misma_clave_no_duplica(self):
        self.entrar(self.com)
        url = f"/api/v1/publicaciones/{self.pub.id}/solicitar/"
        a = self.client.post(url, {"cantidad": "5"}, format="json", HTTP_IDEMPOTENCY_KEY="abc-123")
        b = self.client.post(url, {"cantidad": "5"}, format="json", HTTP_IDEMPOTENCY_KEY="abc-123")
        self.assertEqual(a.data["id"], b.data["id"])
        self.assertEqual(Solicitud.objects.count(), 1)

    def test_empresa_sin_verificar_no_publica(self):
        pendiente = empresa("Nueva SA", "NUE010101AAA", self.com, verificada=False)
        self.entrar(self.com)
        r = self.client.post("/api/v1/mis-publicaciones/", {
            "titulo": "X", "material": self.pet.id, "cantidad": "5", "unidad": "kg",
            "modalidad": "donacion", "empresa": pendiente.id,
        }, format="json")
        self.assertEqual(r.status_code, 403)

    def test_cancelar_libera_la_reserva(self):
        self.entrar(self.com)
        sol = self.client.post(f"/api/v1/publicaciones/{self.pub.id}/solicitar/", {"cantidad": "100"}, format="json").data
        self.entrar(self.gen)
        op_id = self.client.post(f"/api/v1/solicitudes/{sol['id']}/aceptar/", {}, format="json").data["id"]
        r = self.client.post(f"/api/v1/operaciones/{op_id}/cancelar/", {"motivo": "Prueba"}, format="json")
        self.assertEqual(r.data["estado"], Operacion.CANCELADA)
        self.pub.refresh_from_db()
        self.assertEqual(self.pub.disponible, Decimal("1000"))


class AlimentosTests(Base):
    def test_publicar_vencido_se_rechaza(self):
        self.entrar(self.gen)
        r = self.client.post("/api/v1/mis-alimentos/", {
            "nombre": "Yogur", "cantidad_kg": "5", "fecha_caducidad": (date.today() - timedelta(days=1)).isoformat(),
            "conservacion": "refrigerado", "indicaciones_conservacion": "1 a 4 °C", "empresa": self.emp.id,
        }, format="json")
        self.assertEqual(r.status_code, 400)
        self.assertIn("vencidos", str(r.data["detalle"]))

    def test_no_se_solicita_alimento_vencido(self):
        a = PublicacionAlimento.objects.create(
            establecimiento=self.gen, empresa=self.emp, nombre="Pan", cantidad_kg=Decimal("10"),
            fecha_caducidad=date.today() - timedelta(days=1), estado=PublicacionAlimento.PUBLICADA,
        )
        self.entrar(self.com)
        self.assertEqual(self.client.get("/api/v1/alimentos/").data["count"], 0)
        r = self.client.post(f"/api/v1/alimentos/{a.id}/solicitar/", {}, format="json")
        self.assertEqual(r.status_code, 400)
        self.assertIn("vencido", r.data["detalle"])
