import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService._();

  static bool get isConfigured =>
      const String.fromEnvironment('SUPABASE_URL').isNotEmpty &&
      const String.fromEnvironment('SUPABASE_ANON_KEY').isNotEmpty;

  static Future<void> initialize() async {
    if (!isConfigured) return;
    await Supabase.initialize(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  }

  static get _auth => Supabase.instance.client.auth;

  static Future<void> signIn({required String phone, required String password}) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    await _auth.signInWithPassword(phone: phone, password: password);
  }

  static Future<AuthResponse> signUp({
    required String phone,
    required String password,
    required DateTime dateOfBirth,
    required String countryIso,
    required String countryCallingCode,
  }) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    return _auth.signUp(
      phone: phone,
      password: password,
      data: {
        'date_of_birth': dateOfBirth.toIso8601String().split('T').first,
        'country_iso': countryIso.toUpperCase(),
        'country_calling_code': countryCallingCode,
      },
    );
  }

  static Future<void> signInWithProvider(OAuthProvider provider) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    await Supabase.instance.client.auth.signInWithOAuth(
      provider,
      redirectTo: 'com.alfredo.chat://login-callback/',
    );
  }
}
