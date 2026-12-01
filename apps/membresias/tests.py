from datetime import timedelta
from decimal import Decimal

from django.test import TestCase, override_settings
from django.urls import reverse
from django.utils import timezone
from rest_framework.authtoken.models import Token
from rest_framework.test import APIClient

from apps.catalogo.models import Categoria, Material
from apps.centros.models import CentroAcopio
from apps.marketplace.models import Publicacion

from apps.cuentas.models import BitacoraAdmin, Rol, Usuario

from . import servicios
from .models import PagoMembresia


def crear_usuario(username, *roles):
    u = Usuario.objects.create_user(username=username, email=f"{username}@t.test", password="Clave-Segura-123")
    u.roles.add(*Rol.objects.filter(codigo__in=roles))
    return u


@override_settings(MEMBRESIA_OBLIGATORIA=True, MEMBRESIA_PRECIO_MXN="120.00", MEMBRESIA_DIAS=30)
class MembresiaTests(TestCase):
    def setUp(self):
        self.user = crear_usuario("part", Rol.PARTICULAR)
        self.fin = crear_usuario("fin", Rol.ADMIN_FINANCIERO)

    # ------------------------------------------------------------- reglas
    def test_admin_no_requiere(self):
        self.assertFalse(servicios.requiere(self.fin))
        self.assertTrue(servicios.requiere(self.user))

    def test_pago_tarjeta_guarda_solo_ultimos4(self):
        p = servicios.registrar_pago(self.user, "tarjeta", "Ana Pérez", "4242 4242 4242 4242", 12, timezone.localdate().year + 1)
        self.assertEqual(p.ultimos4, "4242")
        self.assertEqual(p.estado, PagoMembresia.PENDIENTE)
        self.assertFalse(servicios.activa(self.user))
        with self.assertRaises(servicios.ErrorMembresia):  # no dos pendientes
            servicios.registrar_pago(self.user, "oxxo")

    def test_tarjeta_invalida(self):
        with self.assertRaises(servicios.ErrorMembresia):
            servicios.registrar_pago(self.user, "tarjeta", "Ana", "123", 12, timezone.localdate().year + 1)

    def test_tarjeta_vencida_o_sin_fecha(self):
        hoy = timezone.localdate()
        for mes, anio in ((None, None), ("1234", ""), (13, hoy.year + 1), (12, hoy.year - 1)):
            with self.assertRaises(servicios.ErrorMembresia):
                servicios.registrar_pago(self.user, "tarjeta", "Ana Pérez", "4242424242424242", mes, anio)

    def test_aprobar_activa_y_renovar_suma(self):
        p = servicios.registrar_pago(self.user, "oxxo")
        servicios.aprobar(p, self.fin)
        p.refresh_from_db()
        hoy = timezone.localdate()
        self.assertTrue(servicios.activa(self.user))
        self.assertEqual(p.vigente_hasta, hoy + timedelta(days=29))
        p2 = servicios.registrar_pago(self.user, "transferencia")
        servicios.aprobar(p2, self.fin)
        p2.refresh_from_db()
        self.assertEqual(p2.vigente_desde, p.vigente_hasta + timedelta(days=1))

    def test_rechazo_requiere_motivo(self):
        p = servicios.registrar_pago(self.user, "oxxo")
        with self.assertRaises(servicios.ErrorMembresia):
            servicios.rechazar(p, self.fin, "")
        servicios.rechazar(p, self.fin, "Folio no encontrado")
        self.assertEqual(servicios.resumen(self.user)["rechazo"].pk, p.pk)

    # ------------------------------------------------------------- web
    def test_web_plan_gratuito(self):
        self.client.force_login(self.user)
        # El historial con IA es de la membresía; el mapa y la pantalla de membresía son libres.
        r = self.client.get(reverse("portal:historial"))
        self.assertRedirects(r, reverse("membresias:estado"), fetch_redirect_response=False)
        self.assertEqual(self.client.get(reverse("membresias:estado")).status_code, 200)
        self.assertEqual(self.client.get(reverse("centros:mapa")).status_code, 200)

    def test_web_pagar_y_panel_aprobar(self):
        self.client.force_login(self.user)
        self.client.post(reverse("membresias:estado"), {"metodo": "oxxo"})
        pago = PagoMembresia.objects.get(usuario=self.user)
        self.client.force_login(self.fin)
        self.assertContains(self.client.get(reverse("panel:membresias")), pago.referencia)
        self.client.post(reverse("panel:membresia_revisar", args=[pago.pk]), {"accion": "aprobar"})
        self.assertTrue(servicios.activa(self.user))
        self.assertTrue(BitacoraAdmin.objects.filter(accion="Membresía aprobada").exists())

    def test_panel_solo_admins(self):
        self.client.force_login(self.user)
        self.assertNotEqual(self.client.get(reverse("panel:membresias")).status_code, 200)

    def test_cortesia(self):
        self.client.force_login(self.fin)
        self.client.post(reverse("panel:membresia_cortesia"), {"usuario": self.user.pk})
        self.assertTrue(servicios.activa(self.user))

    # ------------------------------------------------------------- API
    def test_api_bloquea_y_permite_pagar(self):
        api = APIClient()
        api.credentials(HTTP_AUTHORIZATION=f"Token {Token.objects.create(user=self.user).key}")
        r = api.get(reverse("api:yo"))
        self.assertEqual(r.status_code, 200)
        self.assertFalse(r.json()["membresia"]["activa"])
        self.assertEqual(r.json()["membresia"]["plan"], "gratuito")
        # Plan gratuito: notificaciones y centros sí; estadísticas no.
        self.assertEqual(api.get(reverse("api:notificaciones")).status_code, 200)
        self.assertEqual(api.get(reverse("api:centros")).status_code, 200)
        r = api.get(reverse("api:estadisticas"))
        self.assertEqual(r.status_code, 403)
        self.assertEqual(r.json()["codigo"], "membresia_inactiva")
        r = api.post(reverse("api:membresia_pagar"), {"metodo": "tarjeta", "titular": "Ana", "numero": "4242424242424242",
                                                      "vence_mes": 12, "vence_anio": timezone.localdate().year + 1})
        self.assertEqual(r.status_code, 201)
        self.assertEqual(r.json()["pendiente"]["monto"], "120.00")
        servicios.aprobar(PagoMembresia.objects.get(usuario=self.user), self.fin)
        self.assertEqual(api.get(reverse("api:estadisticas")).status_code, 200)


@override_settings(MEMBRESIA_OBLIGATORIA=True)
class PlanGratuitoTests(TestCase):
    """Sin membresía solo se opera con donaciones."""

    def setUp(self):
        self.yo = crear_usuario("libre", Rol.PARTICULAR)
        self.otro = crear_usuario("otro", Rol.PARTICULAR)
        cat = Categoria.objects.get_or_create(nombre="Plásticos", defaults={"tipo": "comercializable"})[0]
        self.mat = Material.objects.create(categoria=cat, nombre="PET de prueba", unidad="kg")
        base = dict(usuario=self.otro, material=self.mat, cantidad=Decimal("100"), unidad="kg", estado=Publicacion.PUBLICADA)
        self.venta = Publicacion.objects.create(titulo="Venta", modalidad="venta", precio_unitario=Decimal("5"), **base)
        self.donacion = Publicacion.objects.create(titulo="Donación", modalidad="donacion", **base)
        self.api = APIClient()
        self.api.credentials(HTTP_AUTHORIZATION=f"Token {Token.objects.create(user=self.yo).key}")

    def test_solo_ve_y_solicita_donaciones(self):
        r = self.api.get(reverse("api:publicacion-list"))
        self.assertEqual(r.status_code, 200)
        self.assertEqual([p["titulo"] for p in r.json()["results"]], ["Donación"])
        r = self.api.post(reverse("api:publicacion-solicitar", args=[self.venta.pk]), {"cantidad": "10"}, format="json")
        self.assertEqual(r.status_code, 403)
        r = self.api.post(reverse("api:publicacion-solicitar", args=[self.donacion.pk]), {"cantidad": "10"}, format="json")
        self.assertEqual(r.status_code, 201, r.content)

    def test_solo_publica_donaciones(self):
        datos = {"titulo": "Botellas", "material": self.mat.pk, "cantidad": "20", "unidad": "kg",
                 "municipio": "Pachuca", "estado_geo": "Hidalgo"}
        r = self.api.post(reverse("api:mi-publicacion-list"), {**datos, "modalidad": "venta", "precio_unitario": "5"}, format="json")
        self.assertEqual(r.status_code, 403)
        r = self.api.post(reverse("api:mi-publicacion-list"), {**datos, "modalidad": "donacion"}, format="json")
        self.assertEqual(r.status_code, 201, r.content)


class CentrosTests(TestCase):
    def test_panel_alta_mapa_y_api(self):
        self.client.force_login(crear_usuario("oper", Rol.ADMIN_OPERATIVO))
        r = self.client.post(reverse("panel:centro_nuevo"), {
            "nombre": "Centro de prueba", "tipo": "acopio", "direccion": "Calle 1", "municipio": "Pachuca",
            "estado_geo": "Hidalgo", "latitud": "20.1011", "longitud": "-98.7591", "activo": "on",
        })
        self.assertRedirects(r, reverse("panel:centros"), fetch_redirect_response=False)
        self.assertContains(self.client.get(reverse("centros:mapa")), "Centro de prueba")

        api = APIClient()
        api.credentials(HTTP_AUTHORIZATION=f"Token {Token.objects.create(user=crear_usuario('p', Rol.PARTICULAR)).key}")
        datos = api.get(reverse("api:centros"), {"estado": "Hidalgo"}).json()
        self.assertEqual([c["nombre"] for c in datos["centros"]], ["Centro de prueba"])
        self.assertEqual(datos["entidades"][:2], ["Hidalgo", "Ciudad de México"])
        self.assertTrue(CentroAcopio.objects.exists())
