// Supabase settings come from --dart-define-from-file=supabase.env.json (gitignored).
// Without them the app runs offline-only: no login, no sync UI.

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

bool get supabaseConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
