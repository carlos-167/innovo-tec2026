from django.db import migrations, models


def borrar_cobros_de_comision(apps, schema_editor):
    apps.get_model("finanzas", "Pago").objects.filter(concepto__in=["comision_generador", "comision_comprador"]).delete()


class Migration(migrations.Migration):
    """LÜMA deja de cobrar comisiones: el ingreso es la membresía."""

    dependencies = [("finanzas", "0001_initial")]

    operations = [
        migrations.RunPython(borrar_cobros_de_comision, migrations.RunPython.noop),
        migrations.RemoveField(model_name="factura", name="comision"),
        migrations.RemoveField(model_name="liquidacion", name="comision_generador"),
        migrations.AlterField(
            model_name="pago",
            name="concepto",
            field=models.CharField(choices=[("material", "Pago del material")], max_length=20),
        ),
    ]
