import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    initial = True

    dependencies = [
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="PagoMembresia",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("monto", models.DecimalField(decimal_places=2, max_digits=10)),
                ("metodo", models.CharField(choices=[("tarjeta", "Tarjeta (simulado)"), ("transferencia", "Transferencia (simulado)"), ("oxxo", "Pago en OXXO (simulado)"), ("cortesia", "Activación por administración")], default="tarjeta", max_length=15)),
                ("referencia", models.CharField(help_text="Folio simulado del pago", max_length=40)),
                ("titular", models.CharField(blank=True, max_length=120)),
                ("ultimos4", models.CharField(blank=True, help_text="Nunca se guarda el número completo", max_length=4, verbose_name="últimos 4 dígitos")),
                ("estado", models.CharField(choices=[("pendiente", "Pendiente de validación"), ("aprobado", "Aprobado"), ("rechazado", "Rechazado")], default="pendiente", max_length=10)),
                ("motivo_rechazo", models.CharField(blank=True, max_length=250)),
                ("creado", models.DateTimeField(auto_now_add=True)),
                ("revisado_en", models.DateTimeField(blank=True, null=True)),
                ("vigente_desde", models.DateField(blank=True, null=True)),
                ("vigente_hasta", models.DateField(blank=True, null=True)),
                ("revisado_por", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="pagos_membresia_revisados", to=settings.AUTH_USER_MODEL)),
                ("usuario", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="pagos_membresia", to=settings.AUTH_USER_MODEL)),
            ],
            options={
                "verbose_name": "pago de membresía",
                "verbose_name_plural": "pagos de membresía",
                "ordering": ["-creado"],
            },
        ),
    ]
