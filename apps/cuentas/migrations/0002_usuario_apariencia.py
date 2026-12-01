from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("cuentas", "0001_initial"),
    ]

    operations = [
        migrations.AddField(
            model_name="usuario",
            name="color_interfaz",
            field=models.CharField(choices=[("bosque", "Bosque"), ("oceano", "Océano"), ("ciruela", "Ciruela"), ("terracota", "Terracota"), ("grafito", "Grafito")], default="bosque", max_length=12, verbose_name="color de la interfaz"),
        ),
        migrations.AddField(
            model_name="usuario",
            name="modo_interfaz",
            field=models.CharField(choices=[("claro", "Claro"), ("oscuro", "Oscuro"), ("sistema", "Igual que el sistema")], default="claro", max_length=8, verbose_name="modo"),
        ),
    ]
