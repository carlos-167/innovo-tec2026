# LÜMA (Django + Supabase PostgreSQL)

Plataforma web de intermediación y aprovechamiento de recursos: marketplace de residuos y productos reutilizables,
membresía mensual (sin comisiones), rescate de alimentos, finanzas y estadísticas de impacto.

## Puesta en marcha (Windows / PowerShell)

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

1. Copia `.env.example` a `.env` y reemplaza `[YOUR-DATABASE-PASSWORD]` por la contraseña de tu base en Supabase
   (Project Settings → Database). Si tiene caracteres especiales (`@ : / # ? %`), codifícalos en la URL (`@` → `%40`).
2. Crea las tablas en Supabase y un superadministrador:

```powershell
.\.venv\Scripts\python.exe manage.py migrate
.\.venv\Scripts\python.exe manage.py createsuperuser
.\.venv\Scripts\python.exe manage.py cargar_demo   # opcional: materiales, empresas y publicaciones de ejemplo
.\.venv\Scripts\python.exe manage.py runserver
```

Abre http://127.0.0.1:8000/ (sitio) y http://127.0.0.1:8000/panel/ (administración).

Para trabajar sin conexión a Supabase usa `USE_SQLITE=1` (`$env:USE_SQLITE = "1"`).

## Mapa de la aplicación

La web es de **administración**; las empresas solo gestionan sus publicaciones y consultan su historial.
Las acciones de compradores y particulares (explorar el marketplace, solicitar, comprar, favoritos, solicitar alimentos)
no están en la web: corresponden a las apps móviles nativas (iOS y Android), que se conectan por la API REST (`/api/v1/`, ver `API.md`).

| Zona | Ruta | Quién |
|---|---|---|
| Entrada (cada rol va a su zona) | `/` | todos |
| Empresas: mis publicaciones (crear, editar, pausar, finalizar) e historial completo | `/mi/` | usuarios de una empresa |
| Panel de administración | `/panel/` | roles R01, R02, R03, R09 |
| Admin técnico de Django | `/admin/` | superusuarios |

Panel: estadísticas (filtros + PDF/Excel/CSV), moderación de publicaciones/empresas, usuarios y roles (altas, suspensión,
permisos), catálogo (categorías, materiales, factores CO₂), operaciones y finanzas (nueva operación,
avance, pago vía plataforma, liquidación, conciliación),
disputas y casos especiales, contenido «Aprende» y bitácora.

Roles: R01 todo · R02 moderación, empresas, disputas, catálogo y operaciones (sin dinero) · R03 operaciones, cobros
y tarifas · R09 contenido.

## API para las apps móviles

`/api/v1/` (Django REST Framework, autenticación por token). Endpoints, convenciones y flujo en [`API.md`](API.md).
Tras instalar dependencias corre `manage.py migrate` una vez para crear la tabla de tokens.

## Diseño intercambiable

La presentación está aislada de la lógica. Para instalar un diseño nuevo se
crea `temas/<nombre>/{templates,static}` y se activa con `TEMA=<nombre>` en
`.env`; solo hay que incluir lo que cambie. Colores, tipografía y anchos viven
en `static/css/tema.css`. Guía completa y contrato de plantillas en
[DISENO.md](DISENO.md).

## Pruebas

```powershell
$env:USE_SQLITE = "1"; .\.venv\Scripts\python.exe manage.py test apps.portal apps.api
```

## Pendiente de definir (no inventado en el código)

- Pasarela de pagos (modalidad B): hoy se registran los movimientos a mano; falta integrar un proveedor con soporte de marketplace.
- Las siete decisiones de negocio abiertas (sección 9 del documento): el código sigue la propuesta vigente (valor sobre cantidad aceptada; LÜMA no cobra comisión, su ingreso es la membresía).
- Archivos: se guardan en `media/` local; para producción conviene Supabase Storage u otro almacenamiento de objetos.
- Notificaciones push (FCM) para las apps móviles.

## Zona de empresas e inteligencia artificial

La web de cada empresa tiene tres secciones:

1. **Mis publicaciones (panel principal):** indicadores (publicaciones activas, en revisión, vendido, kg entregados, operaciones en curso), ventas de los últimos 6 meses y actividad reciente.
2. **Historial completo:** cantidades exactas por material (vendido y comprado) y por tipo de alimento, más el **Analista IA**, que interpreta esas cifras (cuánto cartón, plástico o comida se ha movido, tendencias y recomendaciones) y responde preguntas.
3. **Configuración:** color de la interfaz (Bosque, Océano, Ciruela, Terracota, Grafito), modo claro, oscuro o igual que el sistema, datos del perfil y empresas.

En la **app móvil**, al publicar con una foto (cámara o galería), la IA elige el material del catálogo (y con ello su categoría), la unidad y el estado físico, y sugiere título y descripción.

La IA usa Groq. Variables de entorno (en Render → Environment):

| Variable | Valor | Uso |
|---|---|---|
| `GROQ_API_KEY` | tu clave de https://console.groq.com/keys | obligatoria para ambas funciones |
| `GROQ_MODEL` | `openai/gpt-oss-120b` (predeterminado) | analista del historial |
| `GROQ_MODEL_VISION` | `qwen/qwen3.8-27b` (predeterminado) | detección por foto en la app (`POST /api/v1/ia/detectar-material/`) |

Sin `GROQ_API_KEY` la web funciona igual y las funciones de IA aparecen desactivadas. Las cifras siempre las calcula la base de datos (`apps/portal/resumen.py`); la IA solo las interpreta (`apps/portal/ia.py`). Límite: 20 consultas de IA por usuario por hora; los análisis repetidos se reutilizan 30 min.

## Membresía (pago simulado)

- Membresía mensual de $120 MXN por defecto (`MEMBRESIA_PRECIO_MXN`). LÜMA **no cobra comisiones** por operación.
- **Plan gratuito** (sin membresía): donar y recibir donaciones (materiales y alimentos) y el **mapa de centros de acopio** (`/centros/`, Hidalgo y CDMX primero). Venta, intercambio, estadísticas e historial con IA requieren membresía.
- Los centros de acopio los dan de alta R01/R02 en **Panel → Centros de acopio** (ubicación con clic en el mapa o búsqueda de dirección).
- El pago es **simulado**: queda pendiente y un administrador (R01/R02/R03) lo aprueba o rechaza en **Panel → Membresías**; ahí también puede activar una cuenta sin pago.
- Al aprobar se activan 30 días (`MEMBRESIA_DIAS`); renovar antes de vencer suma al periodo vigente.
- `MEMBRESIA_OBLIGATORIA=0` desactiva el requisito (todo queda como plan completo).
