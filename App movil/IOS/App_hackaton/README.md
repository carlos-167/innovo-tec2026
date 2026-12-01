# EcoCircular iOS (SwiftUI)

App nativa para iOS que sustituye a la PWA. Por ahora usa **datos estáticos** (equivalentes a `python manage.py seed --demo`) y aplica las mismas reglas de negocio que Django.

## Estructura (`App_hackaton/`)

| Carpeta | Contenido |
|---|---|
| `Core/Models` | Espejo de los modelos Django: catálogo, usuario/empresa, publicación/solicitud, operación/comisión/pesos, alimentos, notificaciones. |
| `Core/Domain` | Reglas puras: `Comisiones` (V = Q × P, dos comisiones), `ReglasOperacion` (aceptar, confirmar entrega, aprovechamiento, cancelar), `Estadisticas` (6 etapas), errores. |
| `Core/Data` | `EcoRepository` (contrato), `InMemoryEcoRepository` (simula el backend) y `MockData`. |
| `Core/State` | `AppStore` (`@Observable`) que usan las vistas. |
| `DesignSystem` | Verde `#2E7D4F`, badges de estado, tarjetas y alertas. |
| `Features/*` | Pantallas: Login, Inicio, Explorar, Publicar, Operaciones, Estadísticas, Notificaciones, Perfil. |

El proyecto usa carpeta sincronizada: cualquier `.swift` dentro de `App_hackaton/` se compila sin tocar el `.xcodeproj`.

## Flujo de la demo

1. Entrar como **Gabriela Generadora** → Publicar material → abrir la publicación pendiente → «Simular aprobación».
2. Entrar como **Carlos Comprador** → Explorar → Solicitar.
3. Gabriela → Operaciones → Aceptar (se reserva la cantidad, se congela la tarifa y se crea el folio).
4. Carlos → abrir la operación → «Confirmar entrega con peso real» (p. ej. 95 entregados, 90 aceptados) → se calculan las dos comisiones sobre lo aceptado.
5. Estadísticas → publicado vs aprovechado.
6. Explorar → Alimentos: el yogur vencido aparece bloqueado; al publicar un alimento con caducidad pasada, el formulario lo impide.

Cualquier contraseña no vacía funciona con datos estáticos.

## Conectar con Django

1. Crear `APIEcoRepository: EcoRepository` con `URLSession` + `JSONDecoder` (`keyDecodingStrategy = .convertFromSnakeCase`; los `rawValue` de los enums ya coinciden con los `TextChoices`).
2. En `App_hackatonApp.swift` cambiar `InMemoryEcoRepository()` por `APIEcoRepository(baseURL:)`.
3. Hoy la API (`apps/api/urls.py`) solo expone categorías, materiales, publicaciones y operaciones; faltan endpoints de solicitudes, aceptar, confirmar entrega, alimentos y notificaciones, además de un login por token.

## Pruebas

`App_hackatonTests/ReglasNegocioTests.swift` (Swift Testing) repite los casos de `apps/operations/tests.py`. Para ejecutarlas: *File → New → Target → Unit Testing Bundle* con el nombre `App_hackatonTests` y agregar ese archivo al target.
