"""Configuración de LÜMA (Django + PostgreSQL en Supabase)."""
import os
import sys
from pathlib import Path

import dj_database_url
from django.core.exceptions import ImproperlyConfigured
from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")

SECRET_KEY = os.getenv("SECRET_KEY", "dev-insecure-key-change-me")
DEBUG = os.getenv("DEBUG", "True").lower() in ("1", "true", "yes")
ALLOWED_HOSTS = [h.strip() for h in os.getenv("ALLOWED_HOSTS", "localhost,127.0.0.1").split(",") if h.strip()]
CSRF_TRUSTED_ORIGINS = [o.strip() for o in os.getenv("CSRF_TRUSTED_ORIGINS", "").split(",") if o.strip()]

# Render publica el dominio del servicio (ej. ecocircular.onrender.com) en esta variable.
RENDER_EXTERNAL_HOSTNAME = os.getenv("RENDER_EXTERNAL_HOSTNAME")
if RENDER_EXTERNAL_HOSTNAME:
    ALLOWED_HOSTS.append(RENDER_EXTERNAL_HOSTNAME)
    CSRF_TRUSTED_ORIGINS.append(f"https://{RENDER_EXTERNAL_HOSTNAME}")

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "django.contrib.humanize",
    "rest_framework",
    "rest_framework.authtoken",
    "apps.cuentas",
    "apps.catalogo",
    "apps.marketplace",
    "apps.operaciones",
    "apps.finanzas",
    "apps.alimentos",
    "apps.contenido",
    "apps.estadisticas",
    "apps.panel",
    "apps.portal",
    "apps.api",
    "apps.membresias",
    "apps.centros",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "apps.membresias.middleware.MembresiaMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"

# Tema visual. Un diseño nuevo se instala en temas/<nombre>/{templates,static}
# y se activa con TEMA=<nombre> en .env; sus archivos tienen prioridad sobre
# los de templates/ y static/, así que basta con sobrescribir lo que cambie.
# Ver DISENO.md.
TEMA = os.getenv("TEMA", "").strip()
_DIR_TEMA = BASE_DIR / "temas" / TEMA if TEMA else None
if TEMA and not (_DIR_TEMA and _DIR_TEMA.is_dir()):
    raise ImproperlyConfigured(f"TEMA='{TEMA}' no existe: falta la carpeta temas/{TEMA}/")
_DIRS_PLANTILLAS = [BASE_DIR / "templates"]
_DIRS_ESTATICOS = [BASE_DIR / "static"]
if _DIR_TEMA:
    _DIRS_PLANTILLAS.insert(0, _DIR_TEMA / "templates")
    _DIRS_ESTATICOS.insert(0, _DIR_TEMA / "static")

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": _DIRS_PLANTILLAS,
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
                "apps.cuentas.context_processors.contexto_global",
            ],
        },
    },
]

WSGI_APPLICATION = "config.wsgi.application"


# --- Base de datos -----------------------------------------------------------
# DATABASE_URL apunta a PostgreSQL en Supabase. USE_SQLITE=1 permite trabajar
# sin conexión (solo para desarrollo local rápido).
def _configurar_base_de_datos():
    if os.getenv("USE_SQLITE", "").lower() in ("1", "true", "yes"):
        return {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": BASE_DIR / "db.sqlite3"}}
    url = os.getenv("DATABASE_URL", "").strip()
    if not url:
        raise ImproperlyConfigured("Falta DATABASE_URL en el archivo .env")
    if "[YOUR-DATABASE-PASSWORD]" in url:
        raise ImproperlyConfigured(
            "Edita el archivo .env y reemplaza [YOUR-DATABASE-PASSWORD] por la contraseña real "
            "de tu base de datos de Supabase (Project Settings > Database)."
        )
    cfg = dj_database_url.parse(url, conn_max_age=60)
    cfg.setdefault("OPTIONS", {})["sslmode"] = "require"
    return {"default": cfg}


DATABASES = _configurar_base_de_datos()

AUTH_USER_MODEL = "cuentas.Usuario"
AUTHENTICATION_BACKENDS = ["apps.cuentas.backends.EmailOUsernameBackend"]

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator", "OPTIONS": {"min_length": 8}},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "es-mx"
TIME_ZONE = "America/Mexico_City"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
STATICFILES_DIRS = [d for d in _DIRS_ESTATICOS if d.exists()]
STATIC_ROOT = BASE_DIR / "staticfiles"
STATIC_ROOT.mkdir(exist_ok=True)
STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {"BACKEND": "whitenoise.storage.CompressedStaticFilesStorage"},
}

MEDIA_URL = "media/"
MEDIA_ROOT = BASE_DIR / "media"

# Fotos (publicaciones, alimentos, documentos). En Render el disco se borra en cada despliegue,
# así que en producción se guardan en Supabase Storage (API compatible con S3) si hay credenciales.
SUPABASE_S3_ACCESS_KEY = os.getenv("SUPABASE_S3_ACCESS_KEY", "").strip()
if SUPABASE_S3_ACCESS_KEY:
    _proyecto = os.getenv("SUPABASE_PROYECTO", "yljujeziunxrrssbeqqg").strip()
    _bucket = os.getenv("SUPABASE_S3_BUCKET", "fotos").strip()
    STORAGES["default"] = {
        "BACKEND": "storages.backends.s3.S3Storage",
        "OPTIONS": {
            "access_key": SUPABASE_S3_ACCESS_KEY,
            "secret_key": os.getenv("SUPABASE_S3_SECRET_KEY", "").strip(),
            "bucket_name": _bucket,
            "endpoint_url": f"https://{_proyecto}.supabase.co/storage/v1/s3",
            "region_name": os.getenv("SUPABASE_S3_REGION", "us-west-2").strip(),
            "addressing_style": "path",
            "signature_version": "s3v4",
            "file_overwrite": False,
            "querystring_auth": False,
            # URL pública del bucket: https://<proyecto>.supabase.co/storage/v1/object/public/<bucket>/<archivo>
            "custom_domain": f"{_proyecto}.supabase.co/storage/v1/object/public/{_bucket}",
        },
    }
# RNF-010: validación de tamaño de archivos (5 MB)
MAX_UPLOAD_BYTES = 5 * 1024 * 1024

LOGIN_URL = "cuentas:login"
LOGIN_REDIRECT_URL = "portal:entrada"
LOGOUT_REDIRECT_URL = "cuentas:login"

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# --- API REST para las apps móviles (iOS y Android) ---------------------------
# Autenticación por token: la app envía «Authorization: Token <clave>».
# La sesión se mantiene solo para explorar la API en el navegador estando logueado en la web.
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": [
        "rest_framework.authentication.TokenAuthentication",
        "rest_framework.authentication.SessionAuthentication",
    ],
    "DEFAULT_PERMISSION_CLASSES": [
        "rest_framework.permissions.IsAuthenticated",
        "apps.membresias.permisos.MembresiaActiva",
    ],
    "DEFAULT_PAGINATION_CLASS": "rest_framework.pagination.PageNumberPagination",
    "PAGE_SIZE": 20,
    "DEFAULT_RENDERER_CLASSES": ["rest_framework.renderers.JSONRenderer"]
    + (["rest_framework.renderers.BrowsableAPIRenderer"] if DEBUG else []),
    "DEFAULT_THROTTLE_RATES": {"login": "10/min"},
    "EXCEPTION_HANDLER": "apps.api.excepciones.manejar_excepcion",
    # Los montos viajan como texto ("3145.00") para no perder centavos en el móvil.
    "COERCE_DECIMAL_TO_STRING": True,
}

if not DEBUG:
    SESSION_COOKIE_SECURE = True
    CSRF_COOKIE_SECURE = True
    SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")

# Analista IA del historial (Groq). Sin clave, la web funciona igual y el analista se muestra desactivado.
GROQ_API_KEY = os.getenv("GROQ_API_KEY", "").strip()
GROQ_MODEL = os.getenv("GROQ_MODEL", "openai/gpt-oss-120b").strip()
# Modelo con visión para reconocer el material desde la foto de una publicación.
GROQ_MODEL_VISION = os.getenv("GROQ_MODEL_VISION", "qwen/qwen3.8-27b").strip()

# Mensajes de la app (p. ej. errores de Groq) visibles en la consola y en los logs de Render.
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "handlers": {"consola": {"class": "logging.StreamHandler"}},
    "loggers": {"apps": {"handlers": ["consola"], "level": "INFO"}},
}

# Membresía (pago SIMULADO validado por un administrador en /panel/membresias/).
# Sin membresía activa, las cuentas que no son de administración solo ven la pantalla de pago.
MEMBRESIA_OBLIGATORIA = os.getenv("MEMBRESIA_OBLIGATORIA", "1") == "1" and "test" not in sys.argv
MEMBRESIA_PRECIO_MXN = os.getenv("MEMBRESIA_PRECIO_MXN", "120.00").strip()
MEMBRESIA_DIAS = int(os.getenv("MEMBRESIA_DIAS", "30"))
