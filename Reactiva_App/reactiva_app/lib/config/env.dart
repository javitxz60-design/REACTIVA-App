/// Valores inyectados al compilar (--dart-define-from-file=env.json).
/// Solo la clave pública "anon": la clave service_role NUNCA va en la app.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const clinicEmail = String.fromEnvironment('CLINIC_EMAIL', defaultValue: 'equipo@reactiva.app');
  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
