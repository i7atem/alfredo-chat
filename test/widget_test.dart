import 'package:flutter_test/flutter_test.dart';
import 'package:alfredo_chat/services/app_theme.dart';

void main() {
  test('dark and light themes expose independent error colors', () {
    expect(AppTheme.dark.colorScheme.error, AlfredoTokens.errorDark);
    expect(AppTheme.light.colorScheme.error, AlfredoTokens.errorLight);
    expect(AlfredoTokens.errorDark, isNot(AlfredoTokens.coral));
  });

  test('typography uses Poppins with Cairo fallback and Arabic line height', () {
    final dark = AppTheme.dark;
    expect(dark.textTheme.bodyMedium?.fontFamily, 'Poppins');
    expect(dark.textTheme.bodyMedium?.fontFamilyFallback, contains('Cairo'));
    expect(dark.textTheme.bodyMedium?.height, 1.55);
  });
}
