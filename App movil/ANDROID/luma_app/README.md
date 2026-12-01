# LÜMA · EcoCircular para Android (Flutter)

La misma app que la de iOS (`App movil/IOS`), con el mismo diseño y conectada a la misma API
(`https://innovo-tec2026.onrender.com/api/v1/`, Render + Supabase). Solo datos reales.

## Primera vez

```bash
cd "App movil/ANDROID/luma_app"
bash configurar_android.sh     # genera android/, permisos de internet, nombre «LÜMA», minSdk 24
flutter run                    # con un teléfono conectado o un emulador abierto
```

Para generar el APK: `flutter build apk --release` (queda en `build/app/outputs/flutter-apk/`).

## Equivalencias con iOS

| iOS (SwiftUI) | Android (Flutter) |
|---|---|
| `Core/Models` | `lib/core/modelos.dart` |
| `Core/Domain` (comisiones, estadísticas, reglas) | `lib/core/dominio.dart` |
| `ClienteAPI`, `MapeoAPI`, `APIEcoRepository` | `lib/core/api.dart`, `mapeo.dart`, `repositorio.dart` |
| `AppStore` (`@Observable`) | `lib/core/store.dart` (`ChangeNotifier` + `provider`) |
| `DesignSystem/Tema.swift` | `lib/tema/tema.dart` (mismos colores y componentes) |
| `Features/*` | `lib/pantallas/*` |
| Token en el Llavero | Token en el almacenamiento seguro de Android (`flutter_secure_storage`) |
| Barra de pestañas Liquid Glass | `NavigationBar` de Material 3 con las mismas 5 pestañas |
| Hojas (`.sheet`) | Pantallas completas con «Cancelar» y la acción arriba |

## Funciones

- Inicio de sesión con **usuario y contraseña** (como la web); la sesión se restaura sola.
- Inicio, Explorar (materiales, productos y alimentos), Publicar, Operaciones y Perfil.
- **Publicar con foto**: cámara o galería → la IA (`POST /ia/detectar-material/`) elige material,
  categoría, unidad y estado físico, y sugiere título y descripción. La foto se sube con la publicación.
- Solicitar, aceptar/rechazar, confirmar entrega con peso real, aprovechamiento y cancelación.
- Estadísticas (del publicado al aprovechado) y notificaciones reales.

## Servidor local

En `lib/core/config.dart` cambia la URL a `http://10.0.2.2:8000/api/v1/` para usar el Django de
tu computadora desde el emulador (y agrega `10.0.2.2` a `ALLOWED_HOSTS`, ya está en `.env.example`).
Con `http://` necesitas además `android:usesCleartextTraffic="true"` en el `<application>` del manifiesto.
