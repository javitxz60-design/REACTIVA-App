# Reactiva App

Administración financiera del consultorio. Flutter (Android nativo) + Supabase.

## Estado
- SQL de Supabase: probado en PostgreSQL 16 local (`supabase/tests/run_local.sh`).
- Código Flutter: **escrito pero aún no compilado**. La primera compilación (abajo) puede
  mostrar errores que habrá que corregir.
- APK: se genera con los pasos 2 o 3.

## 1. Supabase
1. Crea un proyecto en https://supabase.com.
2. SQL Editor: ejecuta en orden `supabase/01_schema.sql`, `02_functions.sql`, `03_security.sql`, `04_storage.sql`.
3. Authentication > Users > Add user: `equipo@reactiva.app`, con una **clave larga** y "Auto Confirm User".
4. Ejecuta `supabase/05_authorize.sql` (debe devolver 1).
5. Authentication > Sign In / Providers: desactiva "Allow new users to sign up".
6. En los ajustes de API copia la URL del proyecto y la clave pública `anon`.

No ejecutes nada de `supabase/tests/` en Supabase. No uses la clave `service_role` en la app.

## 2. APK en la nube (sin instalar nada)
1. Sube el contenido de esta carpeta a un repositorio **privado** de GitHub, en la rama `main`
   (incluida la carpeta oculta `.github`).
2. Settings > Secrets and variables > Actions: crea `SUPABASE_URL` y `SUPABASE_ANON_KEY`.
3. Actions > "APK Reactiva" > Run workflow.
4. Al terminar, descarga `reactiva-apk`, descomprímelo e instala el APK en el teléfono.

Para poder instalar versiones nuevas encima de la anterior, crea una llave una sola vez y
guárdala como secreto `DEBUG_KEYSTORE_BASE64` (conserva una copia):

    keytool -genkeypair -keystore debug.keystore -storepass android -keypass android \
      -alias androiddebugkey -keyalg RSA -validity 10000 -dname "CN=Reactiva"
    base64 -w0 debug.keystore

Esta firma sirve para instalar directamente en los teléfonos del consultorio, no para Google Play.

## 3. APK en tu computadora
Con Flutter 3.32 y Android Studio:

    cp env.example.json env.json      # y complétalo
    bash tool/setup_android.sh
    flutter test
    flutter build apk --release --dart-define-from-file=env.json

## Uso y acceso
Cada teléfono escribe la clave del consultorio una vez. Si se pierde un teléfono: cambia la
clave en Supabase y cierra las sesiones de ese usuario.

## Dónde está cada cosa
| Pedido | Lugar en la app |
|---|---|
| Panel, gráficos, accesos rápidos | Inicio |
| Consultas, ventas, gastos, compra de mercadería | Registros |
| Inventario, ajustes, historial de stock | Productos |
| Balance, historial, anulaciones, devoluciones, PDF/Excel | Wallet |
| Servicios, categorías, métodos de pago, datos del consultorio | Inicio > engranaje |

## Reglas contables
- Ganancia neta = ingresos - costo de lo vendido - gastos operativos.
- Comprar mercadería baja el dinero (flujo) pero no la ganancia; el costo se descuenta al vender.
- El costo del producto es un **promedio ponderado**; cada venta guarda el costo de ese momento.
- Una **anulación** corrige el período original. Una **devolución** cuenta el día en que ocurre.
- "Daño o pérdida" de inventario resta su costo como gasto; una corrección de conteo no.
- Nada financiero se borra: queda la operación, su contrapartida y el registro en `audit_log`.

## Arquitectura
    lib/config        entorno y tema
    lib/core          dinero en centavos, fechas de Guayaquil, identificadores
    lib/models        modelos y cálculo de totales
    lib/data          repositorio (única conexión con Supabase)
    lib/logic         estado compartido y tiempo real
    lib/services      exportación PDF/Excel
    lib/presentation  pantallas y componentes
