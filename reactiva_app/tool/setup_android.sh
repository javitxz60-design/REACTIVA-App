#!/usr/bin/env bash
# Genera la carpeta android/ nativa y la ajusta. Ejecutar desde la raíz del proyecto.
set -euo pipefail
flutter create --platforms=android --org ec.reactiva --project-name reactiva_app .
rm -f test/widget_test.dart   # prueba de ejemplo que no aplica
M=android/app/src/main/AndroidManifest.xml
# La versión final (release) necesita permiso de internet y el nombre visible.
grep -q 'android.permission.INTERNET' "$M" || \
  sed -i 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <application|' "$M"
sed -i 's|android:label="[^"]*"|android:label="Reactiva App"|' "$M"
flutter pub get
dart run flutter_launcher_icons
