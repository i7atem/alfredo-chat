import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'services/auth_service.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthService.initialize();
  runApp(const AlfredoChatApp());
}

class AlfredoChatApp extends StatelessWidget {
  const AlfredoChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF10182B);
    const purple = Color(0xFF8067F5);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ALFREDO CHAT',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: navy,
        colorScheme: ColorScheme.fromSeed(
          seedColor: purple,
          brightness: Brightness.dark,
          surface: const Color(0xFF182239),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1A2540),
          hintStyle: const TextStyle(color: Color(0xFF8792AA)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF293653)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: purple, width: 1.4),
          ),
        ),
      ),
      home: const WelcomeScreen(),
    );
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _identityController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _usePhone = true;
  bool _obscurePassword = true;
  bool _isRegistering = false;
  bool _busy = false;

  @override
  void dispose() {
    _identityController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showNotice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _submit() async {
    final identity = _identityController.text.trim();
    final password = _passwordController.text;
    if (identity.isEmpty || password.length < 6) {
      _showNotice('أدخل بيانات صحيحة وكلمة مرور من 6 أحرف على الأقل.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_isRegistering) {
        await AuthService.signUp(identity: identity, password: password, usePhone: _usePhone);
        _showNotice('تم إرسال طلب إنشاء الحساب. أكمل التحقق إذا طُلب منك.');
      } else {
        await AuthService.signIn(identity: identity, password: password, usePhone: _usePhone);
        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        }
      }
    } on AuthException catch (error) {
      _showNotice(error.message);
    } catch (_) {
      _showNotice('تعذّر إكمال العملية. تحقق من الإعدادات والاتصال.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _social(OAuthProvider provider, String name) async {
    setState(() => _busy = true);
    try {
      await AuthService.signInWithProvider(provider);
      _showNotice('تم بدء تسجيل الدخول عبر $name.');
    } on AuthException catch (error) {
      _showNotice(error.message);
    } catch (_) {
      _showNotice('تعذّر بدء تسجيل الدخول عبر $name.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 18),
                    Center(
                      child: Container(
                        width: 94,
                        height: 94,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: const LinearGradient(
                            colors: [Color(0xFF9B83FF), Color(0xFF5D49D8)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF8067F5).withOpacity(.25),
                              blurRadius: 32,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.forum_rounded, size: 48, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'ALFREDO CHAT',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 27,
                        letterSpacing: 2.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 9),
                    const Text(
                      'مساحتك، أصدقاؤك، وحكاياتك اليومية',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFFAAB4C9), fontSize: 14),
                    ),
                    const SizedBox(height: 38),
                    const Text(
                      'أهلاً بيك من جديد',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'سجّل دخولك وخلّينا نبقى على تواصل.',
                      textAlign: TextAlign.right,
                      style: TextStyle(color: Color(0xFF9AA6BE), fontSize: 14),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A2540),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        children: [
                          _modeButton('رقم الهاتف', true),
                          _modeButton('البريد الإلكتروني', false),
                        ],
                      ),
                    ),
                    const SizedBox(height: 17),
                    TextField(
                      controller: _identityController,
                      keyboardType: _usePhone ? TextInputType.phone : TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      decoration: InputDecoration(
                        hintText: _usePhone ? '07XXXXXXXXX' : 'name@example.com',
                        labelText: _usePhone ? 'رقم الهاتف' : 'البريد الإلكتروني',
                        prefixIcon: Icon(_usePhone ? Icons.phone_rounded : Icons.email_rounded),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'كلمة المرور',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF8067F5),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: _busy ? const CircularProgressIndicator() : Text(_isRegistering ? 'إنشاء الحساب' : 'تسجيل الدخول', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 17),
                    Row(
                      children: const [
                        Expanded(child: Divider(color: Color(0xFF34415C))),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('أو تابع باستخدام', style: TextStyle(color: Color(0xFF8792AA), fontSize: 12)),
                        ),
                        Expanded(child: Divider(color: Color(0xFF34415C))),
                      ],
                    ),
                    const SizedBox(height: 17),
                    Row(
                      children: [
                        Expanded(child: _socialButton('Google', 'G', () => _social(OAuthProvider.google, 'Google'))),
                        const SizedBox(width: 10),
                        Expanded(child: _socialButton('Facebook', 'f', () => _social(OAuthProvider.facebook, 'Facebook'))),
                        const SizedBox(width: 10),
                        Expanded(child: _socialButton('Apple', '●', () => _social(OAuthProvider.apple, 'Apple'))),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: TextButton(
                        onPressed: () => setState(() => _isRegistering = !_isRegistering),
                        child: Text.rich(
                          TextSpan(
                            text: _isRegistering ? 'عندك حساب؟ ' : 'ما عندك حساب؟ ',
                            style: const TextStyle(color: Color(0xFFAAB4C9)),
                            children: [
                              TextSpan(
                                text: _isRegistering ? 'سجّل دخولك' : 'أنشئ حساب',
                                style: const TextStyle(color: Color(0xFFA895FF), fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'بمتابعة استخدامك، أنت توافق على شروط الاستخدام وسياسة الخصوصية.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF69758D), fontSize: 11, height: 1.6),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeButton(String label, bool phoneMode) {
    final selected = _usePhone == phoneMode;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _usePhone = phoneMode;
          _identityController.clear();
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF8067F5) : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xFF9AA6BE),
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _socialButton(String label, String mark, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFF34415C)),
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Column(
        children: [
          Text(mark, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }
}
