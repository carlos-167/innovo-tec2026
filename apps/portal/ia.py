"""Analista IA del historial (Groq, API compatible con OpenAI).

Recibe las cifras ya calculadas por apps.portal.resumen y devuelve un análisis en JSON:
cantidades por material (cartón, plástico, alimentos…), hallazgos y recomendaciones.
También reconoce, a partir de una foto, el material de una publicación nueva (lo usa la app móvil).
Variables de entorno: GROQ_API_KEY (obligatoria), GROQ_MODEL y GROQ_MODEL_VISION (opcionales).
"""
import base64
import hashlib
import io
import json
import logging
import re
import urllib.error
import urllib.request

from django.conf import settings
from django.core.cache import cache

log = logging.getLogger(__name__)

URL = "https://api.groq.com/openai/v1/chat/completions"
TIEMPO_MAXIMO = 45
CACHE_SEGUNDOS = 60 * 30
LIMITE_POR_HORA = 20

INSTRUCCIONES = """Eres el analista de LÜMA, una plataforma mexicana que conecta empresas para vender, donar o \
intercambiar residuos, subproductos y alimentos excedentes (economía circular).
Recibirás en JSON el historial ya calculado de una empresa. Reglas:
- Usa EXCLUSIVAMENTE esas cifras. No inventes datos, precios ni fechas. Si algo no está, dilo.
- Agrupa por material o tipo de alimento con sus unidades exactas (kg, ton, l, m3, pz). No sumes unidades distintas.
- Escribe en español de México, claro y breve, para el dueño de un negocio (no técnico).
- Cantidades con separador de miles y dos decimales como máximo; dinero en pesos (MXN).
Responde SOLO con un objeto JSON válido."""

FORMATO_ANALISIS = """Formato:
{"resumen": "2 a 4 oraciones con lo más importante",
 "cantidades": [{"material": "Cartón", "cantidad": "1,250 kg", "detalle": "vendido en 4 operaciones, $3,750"}],
 "hallazgos": ["tendencias, meses fuertes o débiles, materiales principales, alimentos no aprovechados"],
 "recomendaciones": ["acciones concretas para vender o aprovechar más"]}
Incluye en "cantidades" cada material vendido, comprado y cada tipo de alimento con datos."""

FORMATO_PREGUNTA = """Contesta la pregunta del usuario con base en los datos. Formato:
{"respuesta": "respuesta directa en 1 a 5 oraciones", "cifras": ["cifras exactas que la sustentan"]}"""


class ErrorIA(Exception):
    pass


def disponible():
    return bool(getattr(settings, "GROQ_API_KEY", ""))


def modelo():
    return getattr(settings, "GROQ_MODEL", "") or "openai/gpt-oss-120b"


def modelo_vision():
    return getattr(settings, "GROQ_MODEL_VISION", "") or "qwen/qwen3.8-27b"


def _llamar(mensajes, modelo_id=None, json_mode=True):
    modelo_id = modelo_id or modelo()
    cuerpo = {
        "model": modelo_id,
        "messages": mensajes,
        "temperature": 0.2,
        "max_completion_tokens": 2000,
    }
    if json_mode:
        cuerpo["response_format"] = {"type": "json_object"}
    if modelo_id.startswith("openai/gpt-oss"):
        cuerpo["reasoning_effort"] = "low"
    elif modelo_id.startswith("qwen/"):
        cuerpo["reasoning_effort"] = "none"
    peticion = urllib.request.Request(
        URL, data=json.dumps(cuerpo).encode(), method="POST",
        headers={"Authorization": f"Bearer {settings.GROQ_API_KEY}", "Content-Type": "application/json",
                 "User-Agent": "LUMA-EcoCircular/1.0"},
    )
    try:
        with urllib.request.urlopen(peticion, timeout=TIEMPO_MAXIMO) as r:
            datos = json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        detalle = e.read().decode(errors="ignore")[:300]
        log.warning("Groq respondió %s: %s", e.code, detalle)
        if e.code == 401:
            raise ErrorIA("La clave de Groq no es válida. Revisa GROQ_API_KEY en Render.")
        if e.code == 429:
            raise ErrorIA("Se alcanzó el límite de uso de Groq. Intenta de nuevo en un minuto.")
        if e.code == 413:
            raise ErrorIA("La imagen es demasiado grande para analizarla.")
        if e.code in (400, 404) and "model" in detalle:
            raise ErrorIA(f"El modelo «{modelo_id}» no está disponible en Groq. Revisa GROQ_MODEL / GROQ_MODEL_VISION.")
        raise ErrorIA("El servicio de IA no pudo responder. Intenta más tarde.")
    except (urllib.error.URLError, TimeoutError) as e:
        log.warning("Sin conexión con Groq: %s", e)
        raise ErrorIA("No se pudo conectar con el servicio de IA. Intenta más tarde.")
    try:
        return datos["choices"][0]["message"]["content"] or ""
    except (KeyError, IndexError, TypeError):
        raise ErrorIA("La IA devolvió una respuesta vacía.")


def _texto(v, limite=600):
    return str(v).strip()[:limite] if v is not None else ""


def _lista(v, limite=12):
    return [_texto(x, 400) for x in v if x][:limite] if isinstance(v, list) else []


def _limpiar(crudo, pregunta):
    """Solo deja las claves esperadas y como texto plano (la vista lo pinta con textContent)."""
    try:
        d = json.loads(crudo)
    except json.JSONDecodeError:
        return {"resumen": _texto(crudo, 1500)} if not pregunta else {"respuesta": _texto(crudo, 1500), "cifras": []}
    if pregunta:
        return {"respuesta": _texto(d.get("respuesta"), 1500), "cifras": _lista(d.get("cifras"))}
    cantidades = []
    for c in d.get("cantidades") or []:
        if isinstance(c, dict) and c.get("material"):
            cantidades.append({"material": _texto(c.get("material"), 80), "cantidad": _texto(c.get("cantidad"), 60),
                               "detalle": _texto(c.get("detalle"), 200)})
    return {"resumen": _texto(d.get("resumen"), 1500), "cantidades": cantidades[:20],
            "hallazgos": _lista(d.get("hallazgos")), "recomendaciones": _lista(d.get("recomendaciones"))}


def _contar_uso(user_id):
    uso = f"ia-uso:{user_id}"
    if cache.get(uso, 0) >= LIMITE_POR_HORA:
        raise ErrorIA(f"Llegaste al límite de {LIMITE_POR_HORA} consultas de IA por hora. Intenta más tarde.")
    cache.set(uso, cache.get(uso, 0) + 1, 3600)


def analizar(user_id, datos, pregunta=""):
    """Analiza el historial o responde una pregunta sobre él. Cachea 30 min por usuario, datos y pregunta."""
    if not disponible():
        raise ErrorIA("El analista IA no está configurado. Falta GROQ_API_KEY en el entorno.")
    pregunta = (pregunta or "").strip()[:300]
    datos_json = json.dumps(datos, ensure_ascii=False, sort_keys=True)
    clave = "ia:" + hashlib.sha256(f"{user_id}|{modelo()}|{pregunta}|{datos_json}".encode()).hexdigest()
    if (guardado := cache.get(clave)) is not None:
        return guardado
    _contar_uso(user_id)
    mensajes = [
        {"role": "system", "content": INSTRUCCIONES + "\n" + (FORMATO_PREGUNTA if pregunta else FORMATO_ANALISIS)},
        {"role": "user", "content": f"Datos del historial:\n{datos_json}"
                                    + (f"\n\nPregunta: {pregunta}" if pregunta else "\n\nAnaliza este historial.")},
    ]
    resultado = _limpiar(_llamar(mensajes), pregunta)
    resultado["modelo"] = modelo()
    cache.set(clave, resultado, CACHE_SEGUNDOS)
    return resultado


# ---------------------------------------------------------------------------
# Reconocer el material a partir de una foto
# ---------------------------------------------------------------------------

INSTRUCCIONES_FOTO = """Eres el clasificador de materiales de LÜMA (economía circular en México).
Mira la foto de un residuo, subproducto o excedente y elige el material del catálogo que mejor corresponda.
Reglas:
- "material_id" DEBE ser uno de los id del catálogo. Si ninguno corresponde, usa null y propón "categoria_sugerida".
- "estado_fisico" es uno de: solido, liquido, granel, empacado.
- "confianza": alta, media o baja. Usa baja si la foto no muestra un material claro.
- "titulo": corto (máx. 80 caracteres), sin cantidades inventadas. "descripcion": 1 o 2 oraciones de lo que se ve (estado, limpieza, empaque).
- Responde SOLO con JSON, sin texto adicional:
{"material_id": 12, "confianza": "alta", "que_se_ve": "...", "titulo": "...", "descripcion": "...", "estado_fisico": "empacado", "categoria_sugerida": ""}"""

ESTADOS_FISICOS = {"solido", "liquido", "granel", "empacado"}


def _imagen_como_data_url(archivo):
    """Reduce la foto a 1024 px en JPEG: menos tokens y dentro del límite de Groq."""
    from PIL import Image, ImageOps, UnidentifiedImageError

    try:
        archivo.seek(0)
        img = ImageOps.exif_transpose(Image.open(archivo)).convert("RGB")
    except (UnidentifiedImageError, OSError, ValueError):
        raise ErrorIA("El archivo no es una imagen válida (usa JPG, PNG o WebP).")
    finally:
        try:
            archivo.seek(0)
        except Exception:
            pass
    img.thumbnail((1024, 1024))
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=82)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()


def _primer_json(texto):
    # Los modelos que «piensan» pueden anteponer <think>…</think>; eso no es la respuesta.
    texto = re.sub(r"<think>.*?</think>", "", texto or "", flags=re.S).strip()
    try:
        return json.loads(texto)
    except json.JSONDecodeError:
        m = re.search(r"\{.*\}", texto or "", re.S)
        if m:
            try:
                return json.loads(m.group(0))
            except json.JSONDecodeError:
                pass
    log.warning("Respuesta de visión sin JSON válido: %.300s", texto)
    raise ErrorIA("La IA no pudo interpretar la foto. Elige el material manualmente.")


def catalogo_materiales():
    """Materiales activos que la IA puede elegir (máx. 300)."""
    from apps.catalogo.models import Material

    return [{"id": m.pk, "material": m.nombre, "categoria": m.categoria.nombre, "unidad": m.unidad}
            for m in Material.objects.filter(activo=True, categoria__activa=True).select_related("categoria")
            .order_by("categoria__nombre", "nombre")[:300]]


def clasificar_foto(user_id, archivo, catalogo=None):
    """catalogo: [{"id", "material", "categoria", "unidad"}]. Devuelve la sugerencia ya validada."""
    if not disponible():
        raise ErrorIA("La detección por foto no está configurada. Falta GROQ_API_KEY en el entorno.")
    catalogo = catalogo if catalogo is not None else catalogo_materiales()
    if not catalogo:
        raise ErrorIA("No hay materiales activos en el catálogo.")
    imagen = _imagen_como_data_url(archivo)
    _contar_uso(user_id)
    lista = "\n".join(f'{c["id"]}: {c["material"]} (categoría: {c["categoria"]}, unidad: {c["unidad"]})' for c in catalogo)
    mensajes = [
        {"role": "system", "content": INSTRUCCIONES_FOTO},
        {"role": "user", "content": [
            {"type": "text", "text": f"Catálogo de materiales (id: nombre):\n{lista}\n\n¿Qué material es el de la foto?"},
            {"type": "image_url", "image_url": {"url": imagen}},
        ]},
    ]
    d = _primer_json(_llamar(mensajes, modelo_vision(), json_mode=False))
    log.info("Detección por foto: %s", {k: d.get(k) for k in ("material_id", "confianza", "categoria_sugerida")})
    por_id = {c["id"]: c for c in catalogo}
    try:
        material_id = int(d.get("material_id")) if d.get("material_id") is not None else None
    except (TypeError, ValueError):
        material_id = None
    elegido = por_id.get(material_id)
    estado = str(d.get("estado_fisico") or "").lower()
    confianza = str(d.get("confianza") or "").lower()
    return {
        "material_id": elegido["id"] if elegido else None,
        "material": elegido["material"] if elegido else "",
        "categoria": elegido["categoria"] if elegido else "",
        "unidad": elegido["unidad"] if elegido else "",
        "categoria_sugerida": "" if elegido else _texto(d.get("categoria_sugerida"), 80),
        "confianza": confianza if confianza in {"alta", "media", "baja"} else "baja",
        "que_se_ve": _texto(d.get("que_se_ve"), 300),
        "titulo": _texto(d.get("titulo"), 120),
        "descripcion": _texto(d.get("descripcion"), 500),
        "estado_fisico": estado if estado in ESTADOS_FISICOS else "",
        "modelo": modelo_vision(),
    }
