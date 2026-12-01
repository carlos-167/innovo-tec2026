from datetime import timedelta

from django.test import TestCase, override_settings
from django.urls import reverse
from django.utils import timezone
from rest_framework.authtoken.models import Token
from rest_framework.test import APIClient

from apps.cuentas.models import BitacoraAdmin, Rol, Usuario

from . import servicios
from .models import PagoMembresia


def crear_usuario(username, *roles):
    u = Usuario.objects.create_user(username=username, email=f"{username}@t.test", password="Clave-Segura-123")
    u.roles.add(*Rol.objects.filter(codigo__in=roles))
    return u


@override_settings(MEMBRESIA_OBLIGATORIA=True, MEMBRESIA_PRECIO_MXN="499.00", MEMBRESIA_DIAS=30)
class MembresiaTests(TestCase):
    def setUp(self):
        self.user = crear_usuario("part", Rol.PARTICULAR)
        self.fin = crear_usuario("fin", Rol.ADMIN_FINANCIERO)

    # ------------------------------------------------------------- reglas
    def test_admin_no_requiere(self):
        self.assertFalse(servicios.requiere(self.fin))
        self.assertTrue(servicios.requiere(self.user))

    def test_pago_tarjeta_guarda_solo_ultimos4(self):
        p = servicios.registrar_pago(self.user, "tarjeta", "Ana Pérez", "4242 4242 4242 4242")
        self.assertEqual(p.ultimos4, "4242")
        self.assertEqual(p.estado, PagoMembresia.PENDIENTE)
        self.assertFalse(servicios.activa(self.user))
        with self.assertRaises(servicios.ErrorMembresia):  # no dos pendientes
            servicios.registrar_pago(self.user, "oxxo")

    def test_tarjeta_invalida(self):
        with self.assertRaises(servicios.ErrorMembresia):
            servicios.registrar_pago(self.user, "tarjeta", "Ana", "123")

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
    def test_web_redirige_sin_membresia(self):
        self.client.force_login(self.user)
        r = self.client.get(reverse("portal:entrada"))
        self.assertRedirects(r, reverse("membresias:estado"), fetch_redirect_response=False)
        self.assertEqual(self.client.get(reverse("membresias:estado")).status_code, 200)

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
        r = api.get(reverse("api:notificaciones"))
        self.assertEqual(r.status_code, 403)
        self.assertEqual(r.json()["codigo"], "membresia_inactiva")
        r = api.post(reverse("api:membresia_pagar"), {"metodo": "tarjeta", "titular": "Ana", "numero": "4242424242424242"})
        self.assertEqual(r.status_code, 201)
        self.assertEqual(r.json()["pendiente"]["monto"], "499.00")
        servicios.aprobar(PagoMembresia.objects.get(usuario=self.user), self.fin)
        self.assertEqual(api.get(reverse("api:notificaciones")).status_code, 200)
