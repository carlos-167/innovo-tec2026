"""Borra los datos de demostración que crea `cargar_demo`, para dejar solo datos reales.

Uso:
    python manage.py borrar_demo              # solo muestra qué se borraría
    python manage.py borrar_demo --confirmar  # lo borra

Se borra: las cuentas demo (correo @demo.ecocircular.test), sus empresas de ejemplo, y todo lo que
dependa de ellas (publicaciones, solicitudes, operaciones con sus comisiones y pagos, alimentos) más
los dos artículos de ejemplo. NO se toca el catálogo (categorías y materiales) ni nada de cuentas reales
que no esté ligado a los datos demo.
"""
from django.core.management.base import BaseCommand
from django.db import transaction
from django.db.models import Q

from apps.alimentos.models import PublicacionAlimento
from apps.contenido.models import Articulo
from apps.cuentas.models import Empresa, Usuario
from apps.finanzas.models import Conciliacion, Factura, Liquidacion, Pago
from apps.marketplace.models import Publicacion, Solicitud
from apps.operaciones.models import Incidencia, Operacion

DOMINIO_DEMO = "@demo.ecocircular.test"
RFC_DEMO = ["PLA010101AAA", "REC020202BBB"]
ARTICULOS_DEMO = ["Cómo separar tus residuos reciclables", "Reto: 30 días sin desperdicio de alimentos"]


class Command(BaseCommand):
    help = "Borra los datos de demostración (cuentas, empresas y publicaciones de ejemplo)."

    def add_arguments(self, parser):
        parser.add_argument("--confirmar", action="store_true", help="Borra de verdad (sin esto solo muestra el resumen).")

    def handle(self, *args, confirmar=False, **opts):
        usuarios = Usuario.objects.filter(email__iendswith=DOMINIO_DEMO)
        empresas = Empresa.objects.filter(rfc__in=RFC_DEMO)
        publicaciones = Publicacion.objects.filter(Q(usuario__in=usuarios) | Q(empresa__in=empresas))
        operaciones = Operacion.objects.filter(
            Q(publicacion__in=publicaciones)
            | Q(generador__in=usuarios) | Q(comprador__in=usuarios)
            | Q(generador_empresa__in=empresas) | Q(comprador_empresa__in=empresas)
        )
        solicitudes = Solicitud.objects.filter(Q(publicacion__in=publicaciones) | Q(solicitante__in=usuarios) | Q(empresa__in=empresas))
        alimentos = PublicacionAlimento.objects.filter(Q(establecimiento__in=usuarios) | Q(empresa__in=empresas))
        articulos = Articulo.objects.filter(titulo__in=ARTICULOS_DEMO)

        self.stdout.write("Datos de demostración encontrados:")
        self.stdout.write(f"  Cuentas:        {usuarios.count()}  ({', '.join(usuarios.values_list('username', flat=True)) or '—'})")
        self.stdout.write(f"  Empresas:       {empresas.count()}  ({', '.join(empresas.values_list('razon_social', flat=True)) or '—'})")
        self.stdout.write(f"  Publicaciones:  {publicaciones.count()}")
        for t in publicaciones.values_list("titulo", flat=True):
            self.stdout.write(f"      · {t}")
        self.stdout.write(f"  Solicitudes:    {solicitudes.count()}")
        self.stdout.write(f"  Operaciones:    {operaciones.count()}  {list(operaciones.values_list('folio', flat=True))}")
        self.stdout.write(f"  Alimentos:      {alimentos.count()}")
        self.stdout.write(f"  Artículos:      {articulos.count()}")

        if not confirmar:
            self.stdout.write(self.style.WARNING("\nNo se borró nada. Revisa la lista y corre de nuevo con --confirmar."))
            return

        with transaction.atomic():
            ids_ops = list(operaciones.values_list("id", flat=True))
            # Lo financiero protege a la operación: se borra primero.
            Factura.objects.filter(
                Q(operacion_id__in=ids_ops) | Q(receptor_usuario__in=usuarios) | Q(receptor_empresa__in=empresas)
            ).delete()
            Pago.objects.filter(operacion_id__in=ids_ops).delete()
            Liquidacion.objects.filter(operacion_id__in=ids_ops).delete()
            Conciliacion.objects.filter(operacion_id__in=ids_ops).delete()
            Incidencia.objects.filter(Q(operacion_id__in=ids_ops) | Q(abierta_por__in=usuarios)).delete()
            Operacion.objects.filter(id__in=ids_ops).delete()  # historial y comisiones se van en cascada
            solicitudes.delete()
            publicaciones.delete()
            alimentos.delete()
            articulos.delete()
            empresas.delete()
            usuarios.delete()

        self.stdout.write(self.style.SUCCESS("\nListo: se borraron los datos de demostración. Solo quedan datos reales."))
