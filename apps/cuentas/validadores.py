"""Validadores y reglas de entrada compartidas por todos los formularios.

Cada campo se valida en tres capas:
  1. el navegador (maxlength, type=number, inputmode y un filtro de teclas por data-solo);
  2. el servidor (validadores de este módulo, que son la protección real);
  3. la base de datos (max_length / max_digits de los modelos).
"""
import re
import uuid
from decimal import Decimal

from django.core.exceptions import ValidationError
from django.core.validators import MaxLengthValidator, MaxValueValidator, MinLengthValidator, MinValueValidator, RegexValidator

LETRAS = "A-Za-zÁÉÍÓÚÜÑáéíóúüñ"

SOLO_LETRAS = RegexValidator(
    rf"^[{LETRAS}](?:[{LETRAS} '.\-]*[{LETRAS}.])?$",
    "Usa solo letras, espacios, apóstrofo, punto o guion (sin números ni símbolos).",
    code="solo_letras",
)
NOMBRE_NEGOCIO = RegexValidator(
    rf"^[{LETRAS}0-9][{LETRAS}0-9 .,&'()/\-+#%ºª_]*$",
    "Usa solo letras, números, espacios y . , & ' ( ) / - + # %% (sin símbolos como < > { } ; = ).",
    code="nombre_invalido",
)
RFC = RegexValidator(
    r"^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$", "RFC inválido: 3-4 letras, 6 dígitos de fecha y 3 caracteres de homoclave (ej. ABC010101XYZ).",
    flags=re.IGNORECASE, code="rfc",
)
USUARIO = RegexValidator(
    r"^[A-Za-z0-9._-]{4,30}$", "Entre 4 y 30 caracteres: letras, números, punto, guion o guion bajo (sin espacios).", code="usuario",
)
REFERENCIA = RegexValidator(r"^[A-Za-z0-9 ._/#\-]+$", "Usa solo letras, números, espacios y . _ / # -", code="referencia")
VERSION = RegexValidator(r"^[A-Za-z0-9 ._\-]+$", "Usa solo letras, números, espacios y . _ -", code="version")


def sin_html(valor):
    """Texto libre: sin etiquetas ni caracteres de control."""
    if re.search(r"[<>]", valor):
        raise ValidationError("No se permiten los caracteres < y >.", code="html")
    if re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]", valor):
        raise ValidationError("El texto contiene caracteres no válidos.", code="control")


def telefono(valor):
    if not re.fullmatch(r"\+?[0-9 ()\-]+", valor):
        raise ValidationError("Usa solo números, espacios, paréntesis, guion y un + inicial.", code="telefono")
    digitos = re.sub(r"\D", "", valor)
    if not 10 <= len(digitos) <= 15:
        raise ValidationError("El teléfono debe tener entre 10 y 15 dígitos.", code="telefono_largo")


def uuid_cfdi(valor):
    try:
        if str(uuid.UUID(valor)) != valor.lower():
            raise ValueError
    except (ValueError, AttributeError):
        raise ValidationError("UUID inválido: debe tener el formato 8-4-4-4-12 (36 caracteres).", code="uuid")


# --------------------------------------------------------------- reglas por nombre de campo
# tipo -> (validadores, atributo data-solo para filtrar teclas en el navegador, inputmode, autocomplete)
TIPOS_TEXTO = {
    "letras": ([SOLO_LETRAS], "letras", None),
    "nombre": ([NOMBRE_NEGOCIO], "nombre", None),
    "telefono": ([telefono], "telefono", "tel"),
    "rfc": ([RFC], "rfc", None),
    "usuario": ([USUARIO], "usuario", None),
    "referencia": ([REFERENCIA], "referencia", None),
    "version": ([VERSION], "version", None),
    "libre": ([sin_html], "libre", None),
}

# nombre de campo -> (tipo, longitud mínima, longitud máxima o None para respetar la del modelo)
REGLAS_TEXTO = {
    "first_name": ("letras", 2, 60), "last_name": ("letras", 2, 80), "representante_legal": ("letras", 3, 150),
    "municipio": ("letras", 2, 100), "estado_geo": ("letras", 2, 100),
    "telefono": ("telefono", None, 20), "rfc": ("rfc", 12, 13), "username": ("usuario", 4, 30),
    "razon_social": ("nombre", 3, 200), "nombre_comercial": ("nombre", 2, 200), "actividad": ("nombre", 3, 200),
    "regimen_fiscal": ("nombre", 3, 120), "nombre": ("nombre", 2, None), "titulo": ("libre", 5, None),
    "tipo": ("nombre", 3, 80),  # solo aplica a campos de texto (no a listas de opciones)
    "version": ("version", 1, 30),
    "referencia": ("referencia", 3, 120),
    "descripcion": ("libre", None, None), "resumen": ("libre", None, None), "cuerpo": ("libre", None, None),
    "mensaje": ("libre", None, None), "disponibilidad": ("libre", None, None), "domicilio_fiscal": ("libre", 5, None),
    "condiciones_almacenamiento": ("libre", None, None), "requisitos_manejo": ("libre", None, None),
    "restricciones": ("libre", None, None), "fuente": ("libre", 5, None), "suspendido_motivo": ("libre", None, None),
    "motivo": ("libre", None, None), "notas": ("libre", None, None),
}
# Máximos para campos de texto largo (TextField no trae límite propio)
MAXIMOS_TEXTO_LARGO = {"cuerpo": 20000, "descripcion": 1000, "mensaje": 500, "resumen": 300}
MAXIMO_TEXTO_LARGO_DEFECTO = 1000

# nombre de campo -> (mínimo, máximo) para campos numéricos
REGLAS_NUMERO = {
    "cantidad": (Decimal("0.01"), Decimal("100000000")),
    "cantidad_entregada": (Decimal("0.01"), Decimal("100000000")),
    "cantidad_aceptada": (Decimal("0"), Decimal("100000000")),
    "cantidad_aprovechada": (Decimal("0"), Decimal("100000000")),
    "precio_unitario": (Decimal("0"), Decimal("10000000")),
    "precio": (Decimal("0"), Decimal("10000000")),
    "pct_generador": (Decimal("0"), Decimal("100")),
    "pct_comprador": (Decimal("0"), Decimal("100")),
    "kg_co2e_por_kg": (Decimal("0.0001"), Decimal("1000")),
}


def aplicar_reglas(campos):
    """Añade validadores y atributos HTML a un dict de campos de formulario (según su nombre)."""
    from django import forms

    for nombre, campo in campos.items():
        w = campo.widget
        if isinstance(campo, forms.CharField) and not isinstance(campo, (forms.ChoiceField, forms.EmailField)) and nombre in REGLAS_TEXTO:
            tipo, minimo, maximo = REGLAS_TEXTO[nombre]
            validadores, solo, auto = TIPOS_TEXTO[tipo]
            campo.validators.extend(v for v in validadores if v not in campo.validators)
            if maximo is None:
                maximo = campo.max_length or MAXIMOS_TEXTO_LARGO.get(nombre, MAXIMO_TEXTO_LARGO_DEFECTO)
            if campo.max_length is None or maximo < campo.max_length:
                campo.max_length = maximo
                campo.validators.append(MaxLengthValidator(maximo))
            if minimo:
                campo.min_length = minimo
                campo.validators.append(MinLengthValidator(minimo))
                w.attrs["minlength"] = minimo
            w.attrs["maxlength"] = campo.max_length
            if not isinstance(w, forms.Textarea):
                w.attrs["data-solo"] = solo
            if tipo == "telefono":
                w.attrs.update(inputmode="tel", autocomplete="tel", placeholder="10 dígitos")
            elif tipo == "rfc":
                w.attrs.update(autocapitalize="characters", placeholder="ABC010101XYZ")
            elif tipo == "usuario":
                w.attrs.update(autocomplete="username", autocapitalize="none")
        elif isinstance(campo, forms.CharField) and isinstance(w, forms.Textarea):
            # Cualquier otro texto largo: tope y sin HTML
            tope = campo.max_length or MAXIMO_TEXTO_LARGO_DEFECTO
            if campo.max_length is None:
                campo.max_length = tope
                campo.validators.append(MaxLengthValidator(tope))
            campo.validators.append(sin_html)
            w.attrs["maxlength"] = tope
        if isinstance(campo, forms.EmailField):
            w.attrs.update(inputmode="email", autocomplete="email", autocapitalize="none")
        if isinstance(campo, forms.DecimalField) and nombre in REGLAS_NUMERO:
            minimo, maximo = REGLAS_NUMERO[nombre]
            campo.min_value, campo.max_value = minimo, maximo
            campo.validators = [v for v in campo.validators if not isinstance(v, (MinValueValidator, MaxValueValidator))]
            campo.validators += [MinValueValidator(minimo), MaxValueValidator(maximo)]
            w.attrs.update(min=str(minimo), max=str(maximo), inputmode="decimal")


# --------------------------------------------------------------- campos que llegan fuera de un Form
def campo_post(request, nombre, maximo, etiqueta=None, requerido=False, validadores=()):
    """Lee un campo de texto de request.POST validando longitud y contenido; lanza ValidationError."""
    etiqueta = etiqueta or nombre
    valor = (request.POST.get(nombre) or "").strip()
    if requerido and not valor:
        raise ValidationError(f"{etiqueta}: es obligatorio.")
    if len(valor) > maximo:
        raise ValidationError(f"{etiqueta}: máximo {maximo} caracteres (escribiste {len(valor)}).")
    if valor:
        for v in (sin_html, *validadores):
            try:
                v(valor)
            except ValidationError as e:
                raise ValidationError(f"{etiqueta}: {e.messages[0]}")
    return valor
