from django.db import migrations, models


class Migration(migrations.Migration):
    """LÜMA deja de cobrar comisiones: se eliminan las comisiones y los porcentajes congelados."""

    dependencies = [
        ("operaciones", "0002_etiqueta_pago_luma"),
        ("finanzas", "0002_sin_comisiones"),  # primero se suelta Factura.comision
    ]

    operations = [
        migrations.DeleteModel(name="AjusteComision"),
        migrations.DeleteModel(name="Comision"),
        migrations.RemoveField(model_name="operacion", name="pct_generador"),
        migrations.RemoveField(model_name="operacion", name="pct_comprador"),
        migrations.AlterField(
            model_name="incidencia",
            name="tipo",
            field=models.CharField(choices=[("cantidad", "Diferencia de cantidad"), ("calidad", "Calidad del material"), ("pago", "Pago"), ("entrega", "Entrega"), ("otro", "Otro")], default="otro", max_length=10),
        ),
    ]
