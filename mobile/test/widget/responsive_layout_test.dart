import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundermatch/core/design_system/app_theme.dart';
import 'package:foundermatch/core/providers.dart';
import 'package:foundermatch/features/authentication/presentation/login_screen.dart';
import 'package:foundermatch/features/authentication/presentation/register_screen.dart';
import 'package:foundermatch/features/onboarding/presentation/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders entry screens at real device sizes; any RenderFlex overflow fails the test.
void main() {
  const sizes = {
    'small phone 360x640': Size(360, 640),
    'iPhone 390x844': Size(390, 844),
    'tablet 820x1180': Size(820, 1180),
    'desktop 1440x900': Size(1440, 900),
  };
  final screens = <String, Widget>{
    'onboarding': const OnboardingScreen(),
    'login': const LoginScreen(),
    'register': const RegisterScreen(),
  };

  for (final s in screens.entries) {
    for (final size in sizes.entries) {
      testWidgets('${s.key} lays out without overflow on ${size.key}', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = size.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
            child: MaterialApp(theme: AppTheme.light(), home: s.value),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
