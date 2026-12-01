# API REST v1 — apps móviles LÜMA (iOS y Android)

Base: `http://<servidor>/api/v1/` · JSON · Django REST Framework.

- Desde el emulador de Android tu computadora es `http://10.0.2.2:8000/api/v1/`.
- Desde el simulador de iOS es `http://127.0.0.1:8000/api/v1/`.
- Desde un teléfono físico usa la IP local de la Mac y agrégala a `ALLOWED_HOSTS` en `.env`; arranca el servidor con `runserver 0.0.0.0:8000`.

## Autenticación

1. `POST auth/login/` con `{"usuario": "correo o usuario", "contrasena": "..."}` → `{"token": "...", "usuario": {...}}`
2. En cada petición: encabezado `Authorization: Token <token>`
3. `POST auth/logout/` invalida el token.

`POST auth/registro/` crea un usuario particular (R08): `{first_name, last_name, email, password, telefono?}`. Las empresas se registran en la web (requieren RFC y verificación).

## Convenciones

- Montos y cantidades viajan como **texto**: `"3145.00"`. En Swift decodifícalos con `Decimal(string:)` y en Kotlin con `BigDecimal(...)`; no uses `Double`.
- Los estados traen el código (`estado`) y el texto para mostrar (`estado_display`).
- Las listas vienen paginadas: `{count, next, previous, results}`, 20 por página (`?page=2`).
- Errores: `{"detalle": "mensaje"}` o, por campo, `{"cantidad": ["mensaje"]}`. Códigos: 400 regla o dato inválido, 401 sin token, 403 sin permiso, 404 no existe o no es tuyo.
- Fotos: envía la petición como `multipart/form-data` con el campo `foto` (máx. 5 MB).

## Endpoints

| Método | Ruta | Para qué |
|---|---|---|
| GET | `salud/` | El servidor y la base de datos responden (sin token) |
| GET / PATCH | `yo/` | Perfil, roles, empresas, `puede_publicar`, `puede_solicitar` |
| GET | `catalogo/` | Categorías con sus materiales |
| GET | `publicaciones/` | Explorar. Filtros: `q`, `categoria`, `material`, `modalidad`, `municipio`, `estado_geo`, `excluir_mias=1` |
| GET | `publicaciones/{id}/` | Detalle |
| POST | `publicaciones/{id}/solicitar/` | `{cantidad, precio_propuesto?, mensaje?, empresa?}`. Encabezado opcional `Idempotency-Key` para no duplicar al reintentar |
| POST / DELETE | `publicaciones/{id}/favorito/` | Marcar / quitar favorito |
| GET | `publicaciones/favoritas/` | Mis favoritas |
| GET / POST | `mis-publicaciones/` | Mis publicaciones (`?estado=`) / publicar: queda `pendiente` de moderación |
| PATCH | `mis-publicaciones/{id}/` | Editar (cambios sustanciales regresan a moderación) |
| POST | `mis-publicaciones/{id}/pausar/` · `reanudar/` · `finalizar/` | Cambiar estado |
| GET | `mis-publicaciones/{id}/solicitudes/` | Solicitudes recibidas en esa publicación |
| GET | `solicitudes/?tipo=enviadas\|recibidas&estado=` | Solicitudes |
| POST | `solicitudes/{id}/aceptar/` | `{modalidad_cobro: "directo"\|"plataforma"}` → crea la operación (quien publicó) |
| POST | `solicitudes/{id}/rechazar/` · `cancelar/` | Rechazar (quien publicó) / cancelar (quien solicitó) |
| GET | `operaciones/?estado=&activas=1` | Operaciones donde participo; incluye `mi_rol` y `acciones` |
| POST | `operaciones/{id}/programar/` | `{fecha: "AAAA-MM-DD"}` |
| POST | `operaciones/{id}/en-transito/` | |
| POST | `operaciones/{id}/registrar-entrega/` | `{cantidad_entregada}` |
| POST | `operaciones/{id}/confirmar-recepcion/` | `{cantidad_aceptada, cantidad_aprovechada?}`, solo el comprador; el valor comercial se calcula sobre lo aceptado |
| POST | `operaciones/{id}/aprovechamiento/` | `{cantidad_aprovechada}`, no más que lo aceptado |
| POST | `operaciones/{id}/cancelar/` | `{motivo?}`, libera la reserva |
| POST | `operaciones/{id}/disputa/` | `{tipo: cantidad\|calidad\|pago\|entrega\|otro, descripcion}` |
| GET | `alimentos/` | Alimentos publicados y no vencidos. Filtros: `q`, `tipo`, `modalidad`, `municipio`, `incluir_vencidos=1` |
| POST | `alimentos/{id}/solicitar/` | `{cantidad?}`; un alimento vencido se rechaza |
| GET | `alimentos/solicitados/` | Los que yo pedí |
| GET / POST | `mis-alimentos/` | Mis alimentos / publicar: queda `pendiente` de moderación |
| POST | `mis-alimentos/{id}/entregar/` | `{cantidad_entregada, cantidad_recuperada?}` |
| POST | `mis-alimentos/{id}/no-aprovechado/` · `cancelar/` | |
| GET | `articulos/` · `articulos/{slug}/` | Contenido «Aprende» (sin token) |
| GET | `estadisticas/` | Mis seis cantidades en kg, operaciones y kg de alimentos rescatados |

## Flujo de una operación (lo que la app debe ofrecer)

`aceptada` → `programar` → `programada` → `en-transito` (opcional) → `registrar-entrega` → `entregada` → `confirmar-recepcion` (comprador) → `en_confirmacion`.

Después, administración concilia y finaliza desde la web (`conciliada` → `finalizada`). Si se acepta con cobro vía plataforma, la operación empieza en `pendiente_pago` hasta que finanzas registre el pago en la web.

La lista `acciones` de cada operación dice qué botones mostrar; el servidor vuelve a validar todo.

## Ejemplo con curl

```bash
TOKEN=$(curl -s -X POST http://127.0.0.1:8000/api/v1/auth/login/ \
  -H "Content-Type: application/json" \
  -d '{"usuario":"compradora","contrasena":"..."}' | python3 -c "import sys,json;print(json.load(sys.stdin)['token'])")

curl -H "Authorization: Token $TOKEN" http://127.0.0.1:8000/api/v1/publicaciones/
```

Con `DEBUG=True`, abrir `http://127.0.0.1:8000/api/v1/` en el navegador (con sesión iniciada en la web) muestra la API navegable.

## Inteligencia artificial

`POST /api/v1/ia/detectar-material/` · multipart con el campo `foto` (JPG/PNG/WebP, máx. 5 MB) · requiere token.

Respuesta 200:
```json
{"material_id": 12, "material": "Cartón", "categoria": "Papel y cartón", "unidad": "kg",
 "categoria_sugerida": "", "confianza": "alta", "que_se_ve": "Cajas de cartón dobladas",
 "titulo": "Cajas de cartón corrugado", "descripcion": "…", "estado_fisico": "empacado", "modelo": "qwen/qwen3.8-27b"}
```
`material_id` es `null` si ningún material del catálogo coincide (entonces `categoria_sugerida` trae una pista).
Errores: 400 sin foto o muy grande; 503 si falta `GROQ_API_KEY`, se alcanzó el límite (20/h) o Groq no respondió. Siempre con `{"detalle": "..."}`.

## Notificaciones

`GET /api/v1/notificaciones/` · avisos de los últimos 30 días generados con datos reales: solicitudes nuevas a tus publicaciones, respuesta a tus solicitudes, cambios de estado de tus operaciones hechos por la otra parte o por administración, y resultados de moderación. Lista (sin paginar, máx. 60) de `{id, tipo, titulo, mensaje, operacion_id, publicacion_id, creada_en}`. La app guarda en el teléfono qué ya se leyó.

## Membresía (pago simulado)

Sin membresía activa la cuenta usa el **plan gratuito**: puede ver, publicar y solicitar **solo donaciones**
(materiales y alimentos), seguir esas operaciones, ver notificaciones y el mapa de centros (`centros/`).
Lo demás (p. ej. `estadisticas/`, o tocar una venta/intercambio) responde **403** con
`{"detalle": "...", "codigo": "membresia_inactiva"}`. Los listados de `publicaciones/` y `alimentos/`
solo devuelven donaciones. `GET yo/` incluye `membresia` con el mismo formato (`plan`: `gratuito` | `completo`).

| Método | Ruta | Descripción |
|---|---|---|
| GET | `membresia/` | Estado: `requerida`, `activa`, `vigente_hasta`, `dias_restantes`, `precio`, `moneda`, `periodo`, `dias_periodo`, `pendiente` `{referencia, monto, metodo, creado}` o null, `rechazo` `{referencia, motivo}` o null |
| POST | `membresia/pagar/` | `{metodo: tarjeta\|transferencia\|oxxo, titular?, numero?, vence_mes?, vence_anio?}` — pago **simulado** (no hay cargo); queda pendiente hasta que un administrador lo apruebe en `/panel/membresias/`. Con tarjeta solo se guardan los últimos 4 dígitos. Responde 201 con el estado. |

## Centros de acopio

| Método | Ruta | Descripción |
|---|---|---|
| GET | `centros/?estado=` | `{entidades: [...], principales: ["Hidalgo", "Ciudad de México"], centros: [{id, nombre, tipo, tipo_display, descripcion, direccion, municipio, estado_geo, latitud, longitud, categorias, horario, telefono, sitio_web}]}`. Disponible en el plan gratuito. Los centros se capturan en `/panel/centros/`. |
