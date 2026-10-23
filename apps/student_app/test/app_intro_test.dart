import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:edulearn/features/onboarding/app_intro.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled student animation parses locally', () async {
    final composition = await AssetLottie(
      'assets/animations/students-green.json',
    ).load();
    expect(composition.layers, isNotEmpty);
    expect(composition.duration.inSeconds, greaterThan(0));
  });
  testWidgets('intro advances without requiring network or enrollment', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AppIntro(
          destination: (_) => const Scaffold(body: Text('Home preview')),
        ),
      ),
    );
    expect(find.text('EduLearn'), findsOneWidget);
    expect(find.byType(Lottie), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Home preview'), findsOneWidget);
    expect(find.byType(AppIntro), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('skip replaces intro and cancels delayed navigation', (
    tester,
  ) async {
    var destinations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AppIntro(
          destination: (_) {
            destinations++;
            return const Scaffold(body: Text('Home preview'));
          },
        ),
      ),
    );
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Home preview'), findsOneWidget);
    expect(destinations, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion avoids the full animation wait', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: AppIntro(
          destination: (_) => const Scaffold(body: Text('Home preview')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(find.text('Home preview'), findsOneWidget);
  });
}
