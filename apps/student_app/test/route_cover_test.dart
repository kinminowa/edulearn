import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/route_cover.dart';

void main() {
  const heavy = ValueKey('heavy');
  Future<NavigatorState> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BuiltWhileUncovered(child: SizedBox.expand(key: heavy)),
        ),
      ),
    );
    return Navigator.of(tester.element(find.byKey(heavy)));
  }

  testWidgets('a full-screen page releases the content until it closes', (
    tester,
  ) async {
    final navigator = await pumpHome(tester);
    navigator.push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Other'))),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(heavy, skipOffstage: false), findsNothing);
    navigator.pop();
    await tester.pump();
    // Back as soon as the page starts leaving, so it is visible underneath.
    expect(find.byKey(heavy), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(heavy), findsOneWidget);
  });

  testWidgets('dialogs and bottom sheets keep the content behind them', (
    tester,
  ) async {
    final navigator = await pumpHome(tester);
    final context = tester.element(find.byKey(heavy));
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(content: Text('Sure?')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(heavy), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const Text('Pick a grade'),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(heavy), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(heavy), findsOneWidget);
  });
}
