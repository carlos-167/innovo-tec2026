from django import template

register = template.Library()

COLORES = {
    # verde: bien / activo
    "publicada": "emerald", "aprobada": "emerald", "aprobado": "emerald", "rechazado": "red", "finalizada": "emerald", "conciliada": "emerald", "cobrada": "emerald",
    "facturada": "emerald", "entregada": "emerald", "pagada": "emerald", "emitida": "emerald", "resuelta": "emerald", "liquidada": "emerald",
    "confirmado": "emerald", "aceptada": "emerald",
    # amarillo: en espera
    "pendiente": "amber", "en_revision": "amber", "exigible": "amber", "calculada": "slate", "pendiente_pago": "amber",
    "pendiente_facturacion": "amber", "abierta": "amber", "solicitada": "amber", "en_confirmacion": "amber", "reservada_parcial": "sky",
    # azul: en curso
    "programada": "sky", "en_transito": "sky", "en_negociacion": "sky", "reservada": "sky", "en_proceso": "sky", "solicitada_alimento": "sky",
    # rojo
    "rechazada": "red", "cancelada": "red", "suspendida": "red", "en_disputa": "red", "error": "red", "vencida": "red", "no_aprovechada": "red",
    # gris
    "pausada": "slate", "agotada": "slate", "borrador": "slate",
}


@register.simple_tag
def badge(valor, etiqueta=None):
    from django.utils.html import format_html

    color = COLORES.get(str(valor), "slate")
    return format_html(
        '<span class="inline-flex items-center rounded-full bg-{c}-100 px-2.5 py-0.5 text-xs font-medium text-{c}-800">{t}</span>',
        c=color, t=etiqueta if etiqueta is not None else str(valor).replace("_", " ").capitalize(),
    )


@register.simple_tag(takes_context=True)
def qs_sin_pagina(context):
    q = context["request"].GET.copy()
    q.pop("pagina", None)
    s = q.urlencode()
    return f"&{s}" if s else ""


@register.filter
def dinero(valor):
    try:
        return f"${float(valor):,.2f}"
    except (TypeError, ValueError):
        return "—"


@register.filter
def num(valor):
    try:
        return f"{float(valor):,.2f}".rstrip("0").rstrip(".")
    except (TypeError, ValueError):
        return "—"
