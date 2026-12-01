from datetime import date, timedelta
from decimal import Decimal

from django import forms

from apps.catalogo.models import Material
from apps.cuentas.forms import EstiloMixin
from apps.marketplace.models import Publicacion
from apps.operaciones.models import Incidencia


class PublicacionForm(EstiloMixin, forms.ModelForm):
    """Las publicaciones se hacen a nombre de una empresa verificada."""

    publicar_como = forms.ChoiceField(label="Empresa")

    class Meta:
        model = Publicacion
        fields = ("titulo", "material", "descripcion", "cantidad", "unidad", "estado_fisico", "modalidad", "precio_unitario",
                  "municipio", "estado_geo", "tipo_recoleccion", "frecuencia", "disponibilidad", "foto")

    def __init__(self, *args, user=None, solo_donacion=False, **kwargs):
        super().__init__(*args, **kwargs)
        self.user = user
        self.solo_donacion = solo_donacion
        if solo_donacion:
            # Plan gratuito: solo donaciones (la membresía habilita venta e intercambio).
            self.fields["modalidad"].choices = [(Publicacion.DONACION, "Donación")]
            self.fields["modalidad"].initial = Publicacion.DONACION
            self.fields["modalidad"].help_text = "Con el plan gratuito solo puedes publicar donaciones."
            del self.fields["precio_unitario"]  # una donación siempre vale 0
        clase = self.fields["titulo"].widget.attrs["class"]
        self.fields["material"].queryset = Material.objects.filter(activo=True, categoria__activa=True).select_related("categoria")
        self.fields["unidad"] = forms.ChoiceField(choices=Material.UNIDADES, label="Unidad")
        self.fields["unidad"].widget.attrs["class"] = clase
        self.fields["publicar_como"].choices = [
            (str(e.pk), e.nombre + ("" if e.verificada else " (pendiente de verificación)")) for e in user.empresas_activas()
        ]
        self.fields["publicar_como"].widget.attrs["class"] = clase
        if self.instance.pk and self.instance.empresa_id:
            self.fields["publicar_como"].initial = str(self.instance.empresa_id)

    def clean(self):
        data = super().clean()
        self.empresa = self.user.empresas_activas().filter(pk=data.get("publicar_como") or 0).first()
        if not self.empresa:
            raise forms.ValidationError("Selecciona una empresa válida.")
        if not self.empresa.verificada:
            raise forms.ValidationError("Tu empresa aún no está verificada; no puede publicar hasta ser aprobada por un administrador.")
        if data.get("modalidad") == Publicacion.VENTA and (data.get("precio_unitario") or 0) <= 0:
            self.add_error("precio_unitario", "Una venta requiere un precio mayor que cero.")
        if self.solo_donacion and data.get("modalidad") != Publicacion.DONACION:
            raise forms.ValidationError("Con el plan gratuito solo puedes publicar donaciones.")
        if data.get("modalidad") == Publicacion.DONACION:
            data["precio_unitario"] = Decimal("0")
        return data

    def clean_cantidad(self):
        c = self.cleaned_data["cantidad"]
        if self.instance.pk and c < self.instance.cantidad_reservada:
            raise forms.ValidationError(f"Ya hay {self.instance.cantidad_reservada} reservados; la cantidad no puede ser menor.")
        return c


# --- formularios que usa la administración para registrar el avance de una operación ---
class ProgramarForm(EstiloMixin, forms.Form):
    fecha = forms.DateField(label="Fecha de entrega o recolección", widget=forms.DateInput())

    def clean_fecha(self):
        f = self.cleaned_data["fecha"]
        if f < date.today():
            raise forms.ValidationError("La fecha no puede ser pasada.")
        if f > date.today() + timedelta(days=365):
            raise forms.ValidationError("La fecha no puede ser más de un año en el futuro.")
        return f


class EntregaForm(EstiloMixin, forms.Form):
    cantidad_entregada = forms.DecimalField(label="Cantidad realmente entregada", min_value=Decimal("0.01"), decimal_places=2)


class ConfirmarForm(EstiloMixin, forms.Form):
    cantidad_aceptada = forms.DecimalField(label="Cantidad aceptada por el comprador", min_value=0, decimal_places=2)
    cantidad_aprovechada = forms.DecimalField(label="Cantidad aprovechada (opcional)", min_value=0, decimal_places=2, required=False)


class DisputaForm(EstiloMixin, forms.ModelForm):
    class Meta:
        model = Incidencia
        fields = ("tipo", "descripcion")

    def clean_descripcion(self):
        d = self.cleaned_data["descripcion"].strip()
        if len(d) < 10:
            raise forms.ValidationError("Describe el caso con al menos 10 caracteres.")
        return d
