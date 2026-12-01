# Cómo instalar un diseño nuevo

La lógica (vistas, modelos, permisos) está separada de la presentación. Un
diseño nuevo **no requiere tocar Python**: solo plantillas, CSS e imágenes.

## 1. Tres niveles, de menor a mayor esfuerzo

1. **Solo colores, tipografía y anchos** — editar `static/css/tema.css`
   (variables `--eco-*`, `--fuente`, `--ancho-contenido`).
2. **Cambiar piezas sueltas** (cabecera, pie, barra lateral) — crear un tema
   y sobrescribir solo esas plantillas.
3. **Rediseño completo** — un tema con todas las plantillas de la tabla de abajo.

## 2. Estructura de un tema

```
temas/
  mi_diseno/
    templates/         # mismas rutas que templates/; lo que exista aquí gana
      base.html
      panel/inicio.html
    static/
      css/tema.css     # reemplaza al de static/css/
      img/logo.svg
```

Activarlo en `.env`:

```
TEMA=mi_diseno
```

Reiniciar `runserver`. Si no hay `TEMA`, se usa `templates/` y `static/`.
Cualquier plantilla que el tema no incluya cae automáticamente a la original,
así que se puede migrar pantalla por pantalla. Para producción, ejecutar
`python manage.py collectstatic` después de cambiar el tema.

## 3. Puntos de entrada que no hay que reescribir

| Archivo | Para qué sirve |
| --- | --- |
| `base.html` | Estructura de la app: barra lateral (bloque `menu`), barra superior y contenido (bloque `content`). Las páginas sin menú (registro, aviso de acceso) usan `base_publica.html`; el login (`cuentas/login.html`) define su propia pantalla dividida. |
| `partials/_logo.html` | Marca (logo y nombre). Se cambia solo aquí. |
| `partials/_tema.html` | Único lugar donde se carga Tailwind (CDN), su paleta `eco` y `tema.css`. Si el diseño nuevo trae su propio CSS, se cambia aquí. |
| `static/css/tema.css` | Variables de color/tipografía/ancho y la clase `.contenedor`. |
| `partials/_form.html` | Dibuja cualquier formulario de Django (rejilla, etiquetas, errores). |
| `partials/_mensajes.html` | Mensajes `messages` (éxito, error). |
| `partials/_paginacion.html` | Paginación; conserva filtros con `{% qs_sin_pagina %}`. |

Los widgets de los formularios reciben sus clases de Tailwind en
`apps/cuentas/forms.py` (`EstiloMixin`). Si el diseño nuevo no usa Tailwind,
es el único sitio en Python que hay que ajustar.

## 4. Plantillas y su contexto

Todas heredan de `base.html` (bloques `title`, `head`, `menu`, `content`); las del panel y de la zona de empresa usan además el bloque `seccion`. Contexto
global (context processor `contexto_global`): `user`, `es_personal_admin`,
`empresas_usuario`, `messages`. La paginación llega como `pagina`
(objeto `Page` de Django) y se pinta con `partials/_paginacion.html`.

| Plantilla | Hereda de | Variables principales |
| --- | --- | --- |
| `cuentas/login.html` | base | `form` |
| `cuentas/registro.html` | base | `form`, `tipo` |
| `cuentas/perfil.html` | `portal/base_cuenta.html` (bloque `seccion`) | `form`, `empresas_usuario` |
| `cuentas/empresa.html` | `portal/base_cuenta.html` | `empresa`, `form`, `doc_form` |
| `portal/sin_acceso.html` | base | n/a |
| `portal/mis_publicaciones.html` | `portal/base_cuenta.html` | `pagina` |
| `portal/publicacion_form.html` | `portal/base_cuenta.html` | `form`, `titulo` |
| `portal/publicacion_detalle.html` | `portal/base_cuenta.html` | `pub` |
| `portal/historial.html` | `portal/base_cuenta.html` | `operaciones` (paginado) |
| `portal/operacion_detalle.html` | `portal/base_cuenta.html` | `op`, `comisiones`, `historial`, `incidencias` |
| `panel/base_panel.html` | base | menú lateral según rol; bloque `seccion` |
| `panel/inicio.html` | panel | `d` (estadísticas), `f` (filtros), `empresas`, `categorias`, `tipos`, `estados`, `modalidades`, `pendientes`, `querystring` |
| `panel/moderacion.html` | panel | `publicaciones`, `alimentos`, `empresas` |
| `panel/empresas.html` | panel | `pagina`, `estados`, `estado`, `q` |
| `panel/empresa_detalle.html` | panel | `emp`, `estados` |
| `panel/usuarios.html` | panel | `pagina` |
| `panel/usuario_form.html` | panel | `form`, `u` |
| `panel/crud_lista.html` | panel | `cfg`, `clave`, `etiquetas`, `filas`, `pagina` |
| `panel/crud_form.html` | panel | `cfg`, `clave`, `form`, `obj` |
| `panel/finanzas.html` | panel | `pagina` |
| `panel/finanzas_operacion.html` | panel | `op`, `comisiones`, `pagos`, `liquidacion`, `facturas`, `historial`, `metodos`, `puede_finanzas`, formularios de acción |
| `panel/operacion_nueva.html` | panel | `form` |
| `panel/facturas.html`, `disputas.html`, `bitacora.html` | panel | `pagina` |

Para ver el contexto exacto de una pantalla, abrir su vista en
`apps/panel/views.py` o `apps/portal/views.py` (el `render(...)` final lista
todo lo que recibe la plantilla).

## 5. Contrato que sí debe respetarse

- **URLs**: usar `{% url %}` con los nombres existentes (`panel:inicio`,
  `portal:mis_publicaciones`, `cuentas:login`…). No hay URLs a mano.
- **Formularios**: mantener `method="post"`, `{% csrf_token %}` y los nombres
  de campo (`field.name`); los botones de acción llevan `name`/`value`
  (p. ej. `accion=aprobar`, `estado=aprobada`) que las vistas leen.
- **Salir** es un `POST` a `cuentas:logout`, no un enlace.
- **Etiquetas** de `{% load eco %}`: `badge`, `dinero`, `num`, `qs_sin_pagina`.
  Devuelven HTML/formatos listos; el diseño solo cambia las clases en
  `apps/portal/templatetags/eco.py` si hace falta.
- **Gráficas** del dashboard: Chart.js 4.4.1 con los datos que entrega la vista
  (`json_script`); se puede cambiar el estilo sin tocar los datos.
- **Sin emojis**: los textos son planos; los iconos, si el diseño los trae,
  deben ir como SVG o fuente de iconos en la plantilla.

## 6. Comprobación rápida

```powershell
.\.venv\Scripts\python.exe manage.py check
$env:USE_SQLITE="1"; .\.venv\Scripts\python.exe manage.py test apps.portal
```

Las pruebas validan que cada pantalla responda y muestre su contenido con los
roles correctos; si el diseño nuevo las rompe, indican qué plantilla falla.

## 7. Validación de campos

Las reglas viven en `apps/cuentas/validadores.py` y se aplican por nombre de
campo desde `EstiloMixin`, así que un diseño nuevo no las pierde mientras
renderice los campos de Django (`{{ field }}`). Los atributos `maxlength`,
`min`, `max`, `inputmode` y `data-solo` ya vienen en el HTML; un script al final
de `base.html` filtra las teclas según `data-solo`. Si el diseño nuevo trae su
propio `base.html`, debe conservar ese script. La validación real es la del
servidor. Los campos sueltos que no pasan por un formulario (motivos, referencias,
UUID del CFDI) se leen con `campo_post()` en las vistas.
