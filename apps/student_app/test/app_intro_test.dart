import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/features/onboarding/app_intro.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget app({void Function()? onDestination, bool reducedMotion = false}) =>
      MaterialApp(
        builder: reducedMotion
            ? (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              )
            : null,
        home: AppIntro(
          destination: (_) {
            onDestination?.call();
            return const Scaffold(body: Text('Home preview'));
          },
        ),
      );

  // The intro loops gently forever, so tests pump fixed durations while it
  // is on screen and only settle once it has been replaced.
  Future<void> leave(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  test('bundled Rizal pencil artwork is packaged', () async {
    final data = await rootBundle.load(heroAsset);
    expect(data.lengthInBytes, greaterThan(10000));
  });

  testWidgets('welcome screen shows EduLearn and Get Started opens login', (
    tester,
  ) async {
    var destinations = 0;
    await tester.pumpWidget(app(onDestination: () => destinations++));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Welcome to'), findsOneWidget);
    expect(find.text('EduLearn'), findsOneWidget);
    expect(find.bySemanticsLabel('Jose Rizal riding a giant pencil'), findsOne);
    await tester.tap(find.text('Get Started'));
    await leave(tester);
    expect(find.text('Home preview'), findsOneWidget);
    expect(find.byType(AppIntro), findsNothing);
    expect(destinations, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('intro waits for the student instead of skipping ahead', (
    tester,
  ) async {
    var destinations = 0;
    await tester.pumpWidget(app(onDestination: () => destinations++));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(AppIntro), findsOneWidget);
    expect(destinations, 0);
  });

  testWidgets('sliding the book knob to the right also starts', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump(const Duration(seconds: 3));
    final knob = find.byIcon(Icons.menu_book_rounded);
    await tester.drag(knob, const Offset(400, 0));
    await leave(tester);
    expect(find.text('Home preview'), findsOneWidget);
  });

  testWidgets('back button replays the intro and stays on it', (tester) async {
    var destinations = 0;
    await tester.pumpWidget(app(onDestination: () => destinations++));
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.bySemanticsLabel('Replay intro'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AppIntro), findsOneWidget);
    expect(destinations, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('skip replaces intro exactly once', (tester) async {
    var destinations = 0;
    await tester.pumpWidget(app(onDestination: () => destinations++));
    await tester.tap(find.text('Skip'));
    await leave(tester);
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Home preview'), findsOneWidget);
    expect(destinations, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion shows the finished screen without waiting', (
    tester,
  ) async {
    await tester.pumpWidget(app(reducedMotion: true));
    await tester.pump();
    // Nothing is animating, so the screen settles immediately.
    await tester.pumpAndSettle();
    expect(find.text('Get Started'), findsOneWidget);
    await tester.tap(find.text('Get Started'));
    await leave(tester);
    expect(find.text('Home preview'), findsOneWidget);
  });
}
