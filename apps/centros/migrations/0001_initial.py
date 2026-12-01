import django.core.validators
from django.db import migrations, models

ENTIDADES = [
    "Aguascalientes", "Baja California", "Baja California Sur", "Campeche", "Chiapas", "Chihuahua",
    "Ciudad de México", "Coahuila", "Colima", "Durango", "Estado de México", "Guanajuato", "Guerrero",
    "Hidalgo", "Jalisco", "Michoacán", "Morelos", "Nayarit", "Nuevo León", "Oaxaca", "Puebla", "Querétaro",
    "Quintana Roo", "San Luis Potosí", "Sinaloa", "Sonora", "Tabasco", "Tamaulipas", "Tlaxcala", "Veracruz",
    "Yucatán", "Zacatecas",
]


class Migration(migrations.Migration):

    initial = True

    dependencies = [("catalogo", "0001_initial")]

    operations = [
        migrations.CreateModel(
            name="CentroAcopio",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("nombre", models.CharField(max_length=150)),
                ("tipo", models.CharField(choices=[("acopio", "Centro de acopio"), ("recicladora", "Recicladora"), ("punto_limpio", "Punto limpio / contenedor"), ("alimentos", "Banco de alimentos")], default="acopio", max_length=15)),
                ("descripcion", models.TextField(blank=True, verbose_name="descripción")),
                ("direccion", models.CharField(max_length=250, verbose_name="dirección")),
                ("municipio", models.CharField(max_length=100, verbose_name="municipio o alcaldía")),
                ("estado_geo", models.CharField(choices=[(e, e) for e in ENTIDADES], default="Hidalgo", max_length=40, verbose_name="estado")),
                ("latitud", models.DecimalField(decimal_places=6, max_digits=9, validators=[django.core.validators.MinValueValidator(14), django.core.validators.MaxValueValidator(33)])),
                ("longitud", models.DecimalField(decimal_places=6, max_digits=9, validators=[django.core.validators.MinValueValidator(-119), django.core.validators.MaxValueValidator(-86)])),
                ("horario", models.CharField(blank=True, max_length=200)),
                ("telefono", models.CharField(blank=True, max_length=20, verbose_name="teléfono")),
                ("sitio_web", models.URLField(blank=True, verbose_name="sitio web")),
                ("activo", models.BooleanField(default=True)),
                ("creado", models.DateTimeField(auto_now_add=True)),
                ("actualizado", models.DateTimeField(auto_now=True)),
                ("categorias", models.ManyToManyField(blank=True, related_name="centros", to="catalogo.categoria", verbose_name="materiales que recibe")),
            ],
            options={
                "verbose_name": "centro de acopio",
                "verbose_name_plural": "centros de acopio",
                "ordering": ["estado_geo", "municipio", "nombre"],
            },
        ),
    ]
