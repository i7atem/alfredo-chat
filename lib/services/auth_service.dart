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

  static GoTrueClient get _auth => Supabase.instance.client.auth;

  static Future<void> signIn({required String identity, required String password, required bool usePhone}) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    if (usePhone) {
      await _auth.signInWithPassword(phone: identity, password: password);
    } else {
      await _auth.signInWithPassword(email: identity, password: password);
    }
  }

  static Future<void> signUp({required String identity, required String password, required bool usePhone}) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    if (usePhone) {
      await _auth.signUp(phone: identity, password: password);
    } else {
      await _auth.signUp(email: identity, password: password);
    }
  }

  static Future<void> sendPhoneCode(String phone) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    await _auth.signInWithOtp(phone: phone);
  }

  static Future<void> verifyPhoneCode({required String phone, required String code}) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    await _auth.verifyOTP(phone: phone, token: code, type: OtpType.sms);
  }

  static Future<void> resetPassword(String email) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    await _auth.resetPasswordForEmail(email);
  }

  static Future<void> signInWithProvider(OAuthProvider provider) async {
    if (!isConfigured) throw const AuthException('Supabase is not configured yet.');
    await _auth.signInWithOAuth(provider, redirectTo: 'com.alfredo.chat://login-callback/');
  }
}
