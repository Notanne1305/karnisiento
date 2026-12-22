import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karnisiento/utils/app_theme.dart';
import 'package:karnisiento/widgets/app_loading_screen.dart';

Widget _wrap({
  TextScaler textScaler = TextScaler.noScaling,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: buildAppTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: textScaler,
        disableAnimations: disableAnimations,
      ),
      child: child ?? const SizedBox.shrink(),
    ),
    home: const AppLoadingScreen(),
  );
}

void main() {
  testWidgets('renders logo, wordmark, tagline, and progress indicator', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_wrap());
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(AppLoadingScreen), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('KarniSiento'), findsOneWidget);
    expect(find.text('Kasama mo, syento porsyento'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('Loading KarniSiento'), findsOneWidget);
    expect(tester.takeException(), isNull);

    semantics.dispose();
  });

  testWidgets('does not overflow at 360x640 with 1.3x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(textScaler: const TextScaler.linear(1.3)),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('KarniSiento'), findsOneWidget);
    expect(find.text('Kasama mo, syento porsyento'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion renders a static progress value safely', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(disableAnimations: true));
    await tester.pump(const Duration(milliseconds: 400));

    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
