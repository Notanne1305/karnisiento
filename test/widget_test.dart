import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/main.dart';

void main() {
  testWidgets('App boots to LoginScreen when signed out', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const KarniSientoApp());
    await tester.pumpAndSettle();

    expect(find.text('KarniSiento'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Log In'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
  });

  testWidgets('LoginScreen validates empty fields and opens Forgot Password', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const KarniSientoApp());
    await tester.pumpAndSettle();

    final signInButton = find.widgetWithText(ElevatedButton, 'Log In');
    await tester.ensureVisible(signInButton);
    await tester.tap(signInButton);
    await tester.pump();

    expect(find.text('Email address is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset Password'), findsOneWidget);
    expect(find.text('Send Reset Link'), findsOneWidget);
  });
}
