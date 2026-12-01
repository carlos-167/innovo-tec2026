#!/usr/bin/env bash
# Prepara la carpeta android/ de Flutter (una sola vez) y deja la app lista para correr.
# Uso:  cd "App movil/ANDROID/luma_app" && bash configurar_android.sh
set -euo pipefail
cd "$(dirname "$0")"

command -v flutter >/dev/null || { echo "Instala Flutter primero: https://docs.flutter.dev/get-started/install"; exit 1; }

# 1) Genera solo lo que falta (android/, etc.). No toca lib/, test/ ni pubspec.yaml.
flutter create . --platforms=android --org mx.luma --project-name luma_app
flutter pub get

MANIFEST=android/app/src/main/AndroidManifest.xml

# 2) Internet también en la versión de producción (Flutter solo lo pone en debug).
if ! grep -q 'android.permission.INTERNET' "$MANIFEST"; then
  perl -0pi -e 's#(<manifest[^>]*>)#$1\n    <uses-permission android:name="android.permission.INTERNET"/>#' "$MANIFEST"
fi

# 3) Nombre visible de la app.
perl -pi -e 's/android:label="[^"]*"/android:label="LÜMA"/' "$MANIFEST"

# 4) flutter_secure_storage necesita Android 6 (API 23) o superior.
for G in android/app/build.gradle.kts android/app/build.gradle; do
  [ -f "$G" ] && perl -pi -e 's/minSdk(Version)?\s*=?\s*flutter\.minSdkVersion/minSdk = 24/' "$G"
done

echo
echo "Listo. Conecta un teléfono Android (o abre un emulador) y corre:  flutter run"
