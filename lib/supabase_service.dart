import 'package:supabase_flutter/supabase_flutter.dart';

// This simple line makes 'supabase' available to all other files!
late SupabaseClient supabase;

// This function takes the client from main.dart and assigns it
// to our global 'supabase' variable.
void initializeSupabase(SupabaseClient client) {
  supabase = client;
}