from django.db import migrations


class Migration(migrations.Migration):
    """Sin comisiones ya no hay tarifas."""

    dependencies = [("catalogo", "0001_initial")]

    operations = [migrations.DeleteModel(name="TarifaComision")]
