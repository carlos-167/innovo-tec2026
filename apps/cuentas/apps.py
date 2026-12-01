from django.apps import AppConfig
from django.db.models.signals import post_migrate


def sembrar_datos_base(sender, **kwargs):
    """Tras migrar: roles R01-R09 y las diez categorías iniciales."""
    from apps.catalogo.models import Categoria
    from apps.cuentas.models import Rol

    for codigo, nombre, descripcion in Rol.CATALOGO:
        Rol.objects.get_or_create(codigo=codigo, defaults={"nombre": nombre, "descripcion": descripcion})

    categorias = [
        ("Papel y cartón", "comercializable"), ("Plásticos", "comercializable"), ("Metales", "comercializable"),
        ("Vidrio", "comercializable"), ("Textiles", "reutilizable"), ("Madera", "reutilizable"),
        ("Electrónicos", "especializada"), ("Orgánicos", "comercializable"), ("Construcción", "comercializable"),
        ("Otros", "comercializable"),
    ]
    for nombre, tipo in categorias:
        Categoria.objects.get_or_create(nombre=nombre, defaults={"tipo": tipo})


class CuentasConfig(AppConfig):
    default_auto_field = 'django.db.models.BigAutoField'
    name = 'apps.cuentas'
    label = 'cuentas'

    def ready(self):
        post_migrate.connect(sembrar_datos_base, sender=self)
