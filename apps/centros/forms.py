from django import forms

from apps.catalogo.models import Categoria
from apps.cuentas.forms import EstiloMixin

from .models import CentroAcopio


class CentroForm(EstiloMixin, forms.ModelForm):
    class Meta:
        model = CentroAcopio
        fields = ("nombre", "tipo", "descripcion", "direccion", "municipio", "estado_geo", "latitud", "longitud",
                  "categorias", "horario", "telefono", "sitio_web", "activo")
        widgets = {
            "descripcion": forms.Textarea(attrs={"rows": 3}),
            "categorias": forms.CheckboxSelectMultiple,
            "latitud": forms.NumberInput(attrs={"step": "0.000001"}),
            "longitud": forms.NumberInput(attrs={"step": "0.000001"}),
        }
        help_texts = {"latitud": "Haz clic en el mapa o busca la dirección para llenarla.", "horario": "Ej. Lun a vie 9:00–17:00"}

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.fields["categorias"].queryset = Categoria.objects.filter(activa=True)
        self.fields["categorias"].widget.attrs.pop("class", None)
