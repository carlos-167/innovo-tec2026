# LÜMA · EcoCircular iOS (SwiftUI)

App nativa para iOS. Trabaja **solo con datos reales**: se conecta a la API de Django
(`https://innovo-tec2026.onrender.com/api/v1/`), que usa la base de datos de Supabase.

## Estructura (`App_hackaton/`)

| Carpeta | Contenido |
|---|---|
| `Core/Models` | Modelos: catálogo, usuario/empresa, publicación/solicitud, operación/comisión/pesos, alimentos, notificaciones. |
| `Core/Domain` | Reglas: comisiones (V = Q × P), validaciones de formularios, estadísticas por etapa. |
| `Core/Data` | `ClienteAPI` (HTTP + token en el Llavero), `MapeoAPI` (JSON → modelos), `APIEcoRepository`, `ConfiguracionAPI` (dirección del servidor). |
| `Core/State` | `AppStore` (`@Observable`) que usan las vistas. |
| `DesignSystem` | Estética LÜMA: colores, tarjetas, etiquetas de estado, botones. |
| `Features/*` | Pantallas: Inicio de sesión, Inicio, Explorar, Publicar, Operaciones, Estadísticas, Notificaciones, Perfil. |

## Inicio de sesión

Igual que en la web: **nombre de usuario y contraseña** (también acepta el correo).
El token se guarda en el Llavero; al volver a abrir la app la sesión se restaura sola.

## Publicar con IA

En «Publicar material» se puede tomar o elegir una foto. La app la reduce a 1280 px, la envía a
`POST /api/v1/ia/detectar-material/` y llena material (con su categoría), unidad, estado físico,
título y descripción sin borrar lo que ya escribiste. La foto se sube junto con la publicación.

## Notificaciones

Vienen de `GET /api/v1/notificaciones/` (solicitudes, cambios de estado y moderación, últimos 30 días).
Lo leído se recuerda en el teléfono.

## Servidor

La dirección está fija en `Core/Data/ConfiguracionAPI.swift`. Para probar contra tu Mac,
cambia `urlBaseTexto` a `http://127.0.0.1:8000/api/v1/` (usa la IP, no «localhost»).
El plan gratuito de Render tarda hasta un minuto en responder si estuvo inactivo.

## Qué se hace en la web

Moderación de publicaciones y alimentos, verificación de empresas, cobros, conciliación,
facturación y finalización de operaciones se hacen en `/panel/`.
