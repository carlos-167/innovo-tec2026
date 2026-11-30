"""Carga datos de demostración: materiales, empresas verificadas, publicaciones y contenido.

Uso: python manage.py cargar_demo
Las contraseñas de las cuentas demo se generan al azar y se imprimen una sola vez.
"""
import secrets
from decimal import Decimal

from django.core.management.base import BaseCommand

from apps.catalogo.models import Categoria, Material
from apps.contenido.models import Articulo
from apps.cuentas.models import Empresa, EmpresaUsuario, Rol, Usuario
from apps.marketplace.models import Publicacion

MATERIALES = {
    "Plásticos": ["PET", "HDPE", "Película de polietileno"],
    "Papel y cartón": ["Cartón corrugado", "Papel de oficina"],
    "Metales": ["Aluminio", "Cobre", "Acero"],
    "Vidrio": ["Vidrio transparente"],
    "Textiles": ["Retazos de algodón"],
    "Madera": ["Tarimas"],
    "Electrónicos": ["Equipo de cómputo"],
    "Orgánicos": ["Composta"],
    "Construcción": ["Escombro limpio"],
    "Otros": ["Otros materiales"],
}


class Command(BaseCommand):
    help = "Carga datos de demostración"

    def handle(self, *args, **opts):
        for cat, nombres in MATERIALES.items():
            c = Categoria.objects.get(nombre=cat)
            for n in nombres:
                Material.objects.get_or_create(categoria=c, nombre=n, defaults={"unidad": "kg"})

        credenciales = []

        def usuario(username, nombre, apellido, roles):
            u = Usuario.objects.filter(username=username).first()
            if u:
                return u
            clave = secrets.token_urlsafe(9)
            u = Usuario.objects.create_user(username=username, email=f"{username}@demo.ecocircular.test", password=clave,
                                            first_name=nombre, last_name=apellido)
            u.roles.add(*Rol.objects.filter(codigo__in=roles))
            credenciales.append((username, clave))
            return u

        def empresa(rfc, razon, dueno, municipio, estado):
            e, creada = Empresa.objects.get_or_create(rfc=rfc, defaults={
                "razon_social": razon, "nombre_comercial": razon.split(" S.A.")[0], "estado_verificacion": Empresa.APROBADA,
                "municipio": municipio, "estado_geo": estado, "representante_legal": dueno.get_full_name()})
            EmpresaUsuario.objects.get_or_create(empresa=e, usuario=dueno, defaults={"es_propietario": True})
            return e

        usuario("operativo", "Olga", "Operativa", [Rol.ADMIN_OPERATIVO])
        usuario("financiero", "Fidel", "Finanzas", [Rol.ADMIN_FINANCIERO])
        usuario("editor", "Elena", "Editora", [Rol.EDITOR])
        gen = usuario("generadora", "Gabriela", "Generadora", [Rol.GENERADOR, Rol.COMPRADOR])
        com = usuario("compradora", "Carlos", "Comprador", [Rol.GENERADOR, Rol.COMPRADOR])
        usuario("particular", "Paola", "Particular", [Rol.PARTICULAR])
        e1 = empresa("PLA010101AAA", "Plásticos del Centro S.A. de C.V.", gen, "Pachuca", "Hidalgo")
        e2 = empresa("REC020202BBB", "Recicladora Norte S.A. de C.V.", com, "Monterrey", "Nuevo León")

        pet = Material.objects.get(nombre="PET")
        carton = Material.objects.get(nombre="Cartón corrugado")
        if not Publicacion.objects.exists():
            Publicacion.objects.create(usuario=gen, empresa=e1, material=pet, titulo="1,000 kg de PET triturado", descripcion="PET limpio, color cristal.",
                                       cantidad=Decimal("1000"), unidad="kg", modalidad="venta", precio_unitario=Decimal("8.50"),
                                       municipio="Pachuca", estado_geo="Hidalgo", estado="publicada")
            Publicacion.objects.create(usuario=com, empresa=e2, material=carton, titulo="Cartón corrugado en pacas", descripcion="Pacas de 500 kg.",
                                       cantidad=Decimal("2000"), unidad="kg", modalidad="venta", precio_unitario=Decimal("5.00"),
                                       municipio="Monterrey", estado_geo="Nuevo León", estado="publicada")
            Publicacion.objects.create(usuario=gen, empresa=e1, material=carton, titulo="Cartón para donar", cantidad=Decimal("300"), unidad="kg",
                                       modalidad="donacion", municipio="Pachuca", estado_geo="Hidalgo", estado="pendiente")

        if not Articulo.objects.exists():
            Articulo.objects.create(titulo="Cómo separar tus residuos reciclables", tipo="articulo", resumen="Guía rápida para separar PET, cartón, vidrio y metales.",
                                    cuerpo="Separa en seco y húmedo.\nEnjuaga los envases.\nAplana el cartón.\nEntrega cada material limpio para que conserve su valor.",
                                    publicado=True)
            Articulo.objects.create(titulo="Reto: 30 días sin desperdicio de alimentos", tipo="reto", resumen="Súmate al reto mensual.",
                                    cuerpo="Planifica tus compras, congela excedentes y dona lo que no vayas a consumir.", publicado=True)

        self.stdout.write(self.style.SUCCESS("Datos de demostración cargados."))
        if credenciales:
            self.stdout.write("Cuentas creadas (guarda estas contraseñas, no se vuelven a mostrar):")
            for u, c in credenciales:
                self.stdout.write(f"  {u}  /  {c}")
