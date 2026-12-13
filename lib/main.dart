import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'package:country_picker/country_picker.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:livekit_client/livekit_client.dart';
import 'services/auth_service.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'services/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiveKitClient.initialize();
  await AuthService.initialize();
  runApp(const AlfredoChatApp());
}

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class AlfredoChatApp extends StatelessWidget {
  const AlfredoChatApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appThemeMode,
    builder: (context, mode, _) => MaterialApp(
    debugShowCheckedModeBanner: false,
    navigatorKey: navigatorKey,
    title: 'ALFREDO CHAT',
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    themeMode: mode,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    home: AlfredoSplashScreen(
      onFinished: () {
        // Supabase Flutter restores the persisted session during initialization.
        // Route returning members directly to the app instead of asking them to sign in again.
        final hasSession = AuthService.isConfigured &&
            Supabase.instance.client.auth.currentSession != null;
        navigatorKey.currentState?.pushReplacement(
          MaterialPageRoute(
            builder: (_) => hasSession ? const HomeScreen() : const WelcomeScreen(),
          ),
        );
      },
    ),
  ));
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  Country _country = CountryParser.parseCountryCode('IQ');
  DateTime? _birthDate;
  bool _obscurePassword = true;
  bool _isRegistering = true;
  bool _busy = false;
  bool _english = false;
  StreamSubscription<AuthState>? _authSubscription;
  String tr(String ar, String en) => _english ? en : ar;
  @override
  void initState() {
    super.initState();
    if (AuthService.isConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.signedIn && mounted) _openHome();
      });
    }
  }
  @override
  void dispose() {
    _authSubscription?.cancel();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
  void _openHome() {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeScreen()), (route) => false);
  }
  void _notice(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }
  String? _validatedPhone() {
    final raw = _phoneController.text.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (raw.isEmpty || raw.startsWith('+')) return null;
    try {
      final iso = IsoCode.values.byName(_country.countryCode.toUpperCase());
      final parsed = PhoneNumber.parse(raw, callerCountry: iso);
      if (!parsed.isValid()) return null;
      final digits = parsed.format().replaceAll(RegExp(r'[^0-9+]'), '');
      if (!digits.startsWith('+' + _country.phoneCode)) return null;
      return digits;
    } catch (_) {
      return null;
    }
  }
  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: tr('اختر تاريخ ميلادك', 'Select your date of birth'),
      cancelText: tr('إلغاء', 'Cancel'),
      confirmText: tr('تأكيد', 'Confirm'),
    );
    if (picked != null) setState(() => _birthDate = picked);
  }
  Future<void> _submit() async {
    final phone = _validatedPhone();
    final password = _passwordController.text;
    if (phone == null) { _notice(tr('رقم الهاتف غير صحيح أو لا يتطابق مع الدولة المختارة.','The phone number is invalid or does not match the selected country.')); return; }
    if (password.length < 8) { _notice(tr('يجب أن تتكون كلمة المرور من 8 أحرف على الأقل.','Password must be at least 8 characters.')); return; }
    if (_isRegistering && _birthDate == null) { _notice(tr('يرجى اختيار تاريخ الميلاد أولاً.','Please select your date of birth first.')); return; }
    setState(() => _busy = true);
    try {
      if (_isRegistering) {
        final response = await AuthService.signUp(
          phone: phone,
          password: password,
          dateOfBirth: _birthDate!,
          countryIso: _country.countryCode,
          countryCallingCode: '+' + _country.phoneCode,
        );
        if (response.session != null) {
          _openHome();
        } else {
          _notice(tr('تم إرسال طلب التسجيل، لكن لم يتم إنشاء جلسة دخول. تحقّق من إعدادات تأكيد الهاتف.','Sign-up was submitted, but no login session was created. Check phone confirmation settings.'));
        }
      } else {
        await AuthService.signIn(phone: phone, password: password);
        _openHome();
      }
    } on AuthException catch (e) {
      _notice(e.message);
    } catch (_) {
      _notice(tr('تعذّر إكمال العملية. تحقق من الاتصال وإعدادات الحساب.','Could not complete the operation. Check your connection and account settings.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  Future<void> _social(OAuthProvider provider, String name) async {
    setState(() => _busy = true);
    try {
      await AuthService.signInWithProvider(provider);
    } on AuthException catch (e) {
      _notice(e.message);
    } catch (e, stackTrace) {
      debugPrint('OAuth launch failed: $e');
      debugPrintStack(stackTrace: stackTrace);
      _notice('خطأ تشغيل تسجيل الدخول: ' + e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: _english ? TextDirection.ltr : TextDirection.rtl,
    child: Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2E1065), Color(0xFF130629), Color(0xFF090316)],
            stops: [0, .46, 1],
          ),
        ),
        child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _busy ? null : () => setState(() => _english = !_english), icon: const Icon(Icons.language, color: Color(0xFFE7C77A)), label: Text(_english ? 'العربية' : 'English', style: const TextStyle(color: Color(0xFFE7C77A))))),
                const SizedBox(height: 4),
                Center(child: Container(
                  width: 112, height: 112,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFFD97706)],
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(color: const Color(0xFFF59E0B).withOpacity(.34), blurRadius: 34, spreadRadius: 2),
                      BoxShadow(color: const Color(0xFF9333EA).withOpacity(.32), blurRadius: 42, spreadRadius: 5),
                    ],
                  ),
                  child: Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [Color(0xFF32105F), Color(0xFF130629), Color(0xFF090316)],
                      ),
                      border: Border.fromBorderSide(BorderSide(color: Color(0xFFC084FC), width: 1.5)),
                    ),
                    child: const Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(top: 7, child: Icon(Icons.workspace_premium_rounded, size: 27, color: Color(0xFFFFD978))),
                        Padding(
                          padding: EdgeInsets.only(top: 15),
                          child: Text('A', style: TextStyle(
                            fontFamily: 'Poppins', fontSize: 72, height: 1,
                            fontWeight: FontWeight.w700, fontStyle: FontStyle.italic,
                            color: Color(0xFFFFD978),
                            shadows: [Shadow(color: Color(0xFFFFE9A6), blurRadius: 15), Shadow(color: Color(0xFF5C279C), offset: Offset(3, 4), blurRadius: 5)],
                          )),
                        ),
                      ],
                    ),
                  ),
                )),
                const SizedBox(height: 20),
                const Text('ALFREDO CHAT', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Poppins', fontSize: 25, letterSpacing: 2.1, fontWeight: FontWeight.w800, color: Color(0xFFFFD978), shadows: [Shadow(color: Color(0xFFF59E0B), blurRadius: 18)])),
                const SizedBox(height: 8),
                Text(tr('مساحتك، أصدقاؤك، وحكاياتك اليومية','Your space, your friends, your daily stories'), textAlign: TextAlign.center, style: const TextStyle(color: AlfredoTokens.textSecondary, fontSize: 14)),
                const SizedBox(height: 34),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topRight, end: Alignment.bottomLeft,
                      colors: [Color(0xE6220F45), Color(0xE6170A2E), Color(0xF0090316)],
                    ),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: const Color(0x73C084FC), width: 1.4),
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF9333EA).withOpacity(.24), blurRadius: 30, offset: const Offset(0, 12)),
                      BoxShadow(color: const Color(0xFFF59E0B).withOpacity(.06), blurRadius: 20),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                                Text(_isRegistering ? tr('أنشئ حسابك الجديد','Create your account') : tr('مرحباً بعودتك','Welcome back'), textAlign: TextAlign.right, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(_isRegistering ? tr('اختر طريقة التسجيل وابدأ رحلتك.','Choose a sign-up method and start your journey.') : tr('سجّل الدخول للعودة إلى أصدقائك وغرفك.','Sign in to return to your friends and rooms.'), textAlign: TextAlign.right, style: const TextStyle(color: AlfredoTokens.textSecondary, fontSize: 14)),
                const SizedBox(height: 22),
                InkWell(
                  onTap: _busy ? null : () => showCountryPicker(
                    context: context,
                    showPhoneCode: true,
                    favorite: const ['IQ'],
                    countryListTheme: CountryListThemeData(
                      backgroundColor: AlfredoTokens.surface,
                      textStyle: const TextStyle(color: Colors.white),
                      searchTextStyle: const TextStyle(color: Colors.white),
                      inputDecoration: const InputDecoration(hintText: 'ابحث عن الدولة', prefixIcon: Icon(Icons.search)),
                      bottomSheetHeight: MediaQuery.of(context).size.height * .72,
                    ),
                    onSelect: (country) => setState(() => _country = country),
                  ),
                  borderRadius: BorderRadius.circular(16),
                  child: InputDecorator(
                    decoration: InputDecoration(labelText: tr('الدولة / رمز الاتصال','Country / Calling code'), prefixIcon: const Icon(Icons.public)),
                    child: Row(children: [
                      Text(_country.flagEmoji, style: const TextStyle(fontSize: 21)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_country.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                      Text('+' + _country.phoneCode, textDirection: TextDirection.ltr, style: const TextStyle(color: Color(0xFFC084FC), fontWeight: FontWeight.bold)),
                      const SizedBox(width: 6),
                      const Icon(Icons.keyboard_arrow_down, color: AlfredoTokens.textSecondary),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  decoration: InputDecoration(labelText: tr('رقم الهاتف','Phone number'), hintText: '07XXXXXXXXX', prefixIcon: const Icon(Icons.phone_rounded)),
                ),
                if (_isRegistering) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pickBirthDate,
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(_birthDate == null ? tr('تاريخ الميلاد','Date of birth') : _birthDate!.day.toString() + '/' + _birthDate!.month.toString() + '/' + _birthDate!.year.toString()),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 17), foregroundColor: Colors.white, side: BorderSide(color: AlfredoTokens.outline), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: tr('كلمة المرور','Password'),
                    hintText: tr('8 أحرف أو أكثر','8 characters or more'),
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(onPressed: () => setState(() => _obscurePassword = !_obscurePassword), icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility)),
                  ),
                ),
                const SizedBox(height: 22),
                Container(
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFFD97706)],
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: const Color(0xFFF59E0B).withOpacity(.30), blurRadius: 22, offset: const Offset(0, 8))],
                  ),
                  child: SizedBox(height: 54, child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(backgroundColor: Colors.transparent, foregroundColor: const Color(0xFF090316), elevation: 0, shadowColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF090316))) : Text(_isRegistering ? tr('إنشاء الحساب','Create account') : tr('تسجيل الدخول','Sign in'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  )),
                ),
                const SizedBox(height: 18),
                Row(children: const [
                  Expanded(child: Divider(color: AlfredoTokens.outline)),
                  Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('أو تابع باستخدام', style: TextStyle(color: AlfredoTokens.textSecondary, fontSize: 12))),
                  Expanded(child: Divider(color: AlfredoTokens.outline)),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: _socialButton('Google', 'G', () => _social(OAuthProvider.google, 'Google'))),
                  const SizedBox(width: 10),
                  Expanded(child: _socialButton('Facebook', 'f', () => _social(OAuthProvider.facebook, 'Facebook'))),
                  const SizedBox(width: 10),
                  Expanded(child: _socialButton('Apple', '●', () => _social(OAuthProvider.apple, 'Apple'))),
                ]),
                const SizedBox(height: 22),
                Center(child: TextButton(
                  onPressed: _busy ? null : () => setState(() => _isRegistering = !_isRegistering),
                  child: Text.rich(TextSpan(
                    text: _isRegistering ? tr('لديك حساب؟ ','Already have an account? ') : tr('ليس لديك حساب؟ ','Don’t have an account? '),
                    style: const TextStyle(color: AlfredoTokens.textSecondary),
                    children: [TextSpan(text: _isRegistering ? tr('سجّل دخولك','Sign in') : tr('أنشئ حساباً','Create account'), style: const TextStyle(color: Color(0xFFC084FC), fontWeight: FontWeight.bold))],
                  )),
                )),
                const SizedBox(height: 8),
                Text(tr('بمتابعة استخدامك، أنت توافق على شروط الاستخدام وسياسة الخصوصية.','By continuing, you agree to the Terms of Use and Privacy Policy.'), textAlign: TextAlign.center, style: const TextStyle(color: AlfredoTokens.textSecondary, fontSize: 11, height: 1.6)),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
        ),
    ),
  );

  Widget _socialButton(String label, String mark, VoidCallback onPressed) => OutlinedButton(
    onPressed: _busy ? null : onPressed,
    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Color(0x73C084FC), width: 1.2), backgroundColor: const Color(0xCC170A2E), padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    child: Column(children: [Text(mark, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), const SizedBox(height: 4), Text(label, style: const TextStyle(fontSize: 11))]),
  );
}
