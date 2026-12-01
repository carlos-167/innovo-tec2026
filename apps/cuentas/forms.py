from django import forms
from django.contrib.auth.forms import UserCreationForm
from django.db import transaction

from .validadores import aplicar_reglas
from .models import DocumentoEmpresa, Empresa, EmpresaUsuario, Rol, Usuario

CLASE_INPUT = "w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:border-emerald-600 focus:ring-1 focus:ring-emerald-600"
CLASE_CHECK = "h-4 w-4 rounded border-slate-300 text-emerald-600"


class EstiloMixin:
    """Aplica estilos Tailwind a todos los campos."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        for campo in self.fields.values():
            w = campo.widget
            if isinstance(w, (forms.CheckboxInput,)):
                w.attrs["class"] = CLASE_CHECK
            elif isinstance(w, (forms.FileInput, forms.ClearableFileInput)):
                w.attrs["class"] = "block w-full text-sm text-slate-600"
            elif isinstance(w, (forms.SelectMultiple, forms.CheckboxSelectMultiple)):
                if not isinstance(w, forms.CheckboxSelectMultiple):
                    w.attrs["class"] = CLASE_INPUT
            else:
                w.attrs["class"] = CLASE_INPUT
            if isinstance(w, forms.Textarea):
                w.attrs["rows"] = 4
            if isinstance(w, forms.DateInput):
                w.input_type = "date"
        aplicar_reglas(self.fields)


class RegistroParticularForm(EstiloMixin, UserCreationForm):
    first_name = forms.CharField(label="Nombre", max_length=60)
    last_name = forms.CharField(label="Apellidos", max_length=80)
    email = forms.EmailField(label="Correo electrónico")
    telefono = forms.CharField(label="Teléfono", max_length=30, required=False)

    class Meta:
        model = Usuario
        fields = ("username", "first_name", "last_name", "email", "telefono")

    def clean_email(self):
        email = self.cleaned_data["email"].lower()
        if Usuario.objects.filter(email__iexact=email).exists():
            raise forms.ValidationError("Ya existe una cuenta con este correo.")
        return email

    def save(self, commit=True):
        user = super().save(commit=commit)
        if commit:
            user.roles.add(Rol.objects.get(codigo=Rol.PARTICULAR))
        return user


class RegistroEmpresaForm(RegistroParticularForm):
    razon_social = forms.CharField(label="Razón social", max_length=200)
    nombre_comercial = forms.CharField(label="Nombre comercial", max_length=200, required=False)
    rfc = forms.CharField(label="RFC", max_length=13, min_length=12)
    actividad = forms.CharField(label="Actividad", max_length=200, required=False)
    municipio = forms.CharField(max_length=100, required=False)
    estado_geo = forms.CharField(label="Estado (entidad)", max_length=100, required=False)

    class Meta(RegistroParticularForm.Meta):
        fields = ("username", "first_name", "last_name", "email", "telefono")

    def clean_rfc(self):
        rfc = self.cleaned_data["rfc"].upper().strip()
        if Empresa.objects.filter(rfc=rfc).exists():
            raise forms.ValidationError("Ya hay una empresa registrada con este RFC.")
        return rfc

    @transaction.atomic
    def save(self, commit=True):
        user = super(RegistroParticularForm, self).save(commit=True)
        d = self.cleaned_data
        empresa = Empresa.objects.create(
            razon_social=d["razon_social"], nombre_comercial=d.get("nombre_comercial", ""), rfc=d["rfc"],
            actividad=d.get("actividad", ""), municipio=d.get("municipio", ""), estado_geo=d.get("estado_geo", ""),
            representante_legal=user.get_full_name(),
        )
        EmpresaUsuario.objects.create(empresa=empresa, usuario=user, es_propietario=True)
        user.roles.add(*Rol.objects.filter(codigo__in=[Rol.GENERADOR, Rol.COMPRADOR, Rol.GESTOR]))
        return user


class PerfilForm(EstiloMixin, forms.ModelForm):
    class Meta:
        model = Usuario
        fields = ("first_name", "last_name", "email", "telefono")


class PreferenciasForm(forms.ModelForm):
    """Apariencia de la web: color de acento y modo claro / oscuro / sistema."""

    class Meta:
        model = Usuario
        fields = ("color_interfaz", "modo_interfaz")
        widgets = {"color_interfaz": forms.RadioSelect(attrs={"class": "sr-only"}),
                   "modo_interfaz": forms.RadioSelect(attrs={"class": "sr-only"})}


class EmpresaForm(EstiloMixin, forms.ModelForm):
    class Meta:
        model = Empresa
        fields = ("razon_social", "nombre_comercial", "regimen_fiscal", "domicilio_fiscal", "representante_legal", "actividad", "municipio", "estado_geo")


class DocumentoEmpresaForm(EstiloMixin, forms.ModelForm):
    class Meta:
        model = DocumentoEmpresa
        fields = ("tipo", "archivo")

    def clean_archivo(self):
        a = self.cleaned_data["archivo"]
        from django.conf import settings
        if a.size > settings.MAX_UPLOAD_BYTES:
            raise forms.ValidationError("El archivo supera 5 MB.")
        if not a.name.lower().endswith((".pdf", ".png", ".jpg", ".jpeg")):
            raise forms.ValidationError("Formato no permitido (usa PDF, PNG o JPG).")
        return a
