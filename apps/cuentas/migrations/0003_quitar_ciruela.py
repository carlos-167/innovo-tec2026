from django.db import migrations, models


def ciruela_a_bosque(apps, schema_editor):
    apps.get_model("cuentas", "Usuario").objects.filter(color_interfaz="ciruela").update(color_interfaz="bosque")


class Migration(migrations.Migration):

    dependencies = [("cuentas", "0002_usuario_apariencia")]

    operations = [
        migrations.RunPython(ciruela_a_bosque, migrations.RunPython.noop),
        migrations.AlterField(
            model_name="usuario",
            name="color_interfaz",
            field=models.CharField(choices=[("bosque", "Bosque"), ("oceano", "Océano"), ("terracota", "Terracota"), ("grafito", "Grafito")], default="bosque", max_length=12, verbose_name="color de la interfaz"),
        ),
    ]
