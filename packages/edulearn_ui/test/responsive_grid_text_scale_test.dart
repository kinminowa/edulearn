import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// At 200% text the grid uses fewer, wider columns instead of truncating card labels (WCAG 1.4.4).
void main() {
  Future<List<double>> widths(WidgetTester tester, double textScale) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(1016, 800), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SizedBox(
            width: 1016,
            child: ResponsiveGrid(children: [
              for (var i = 0; i < 4; i++) SizedBox(key: ValueKey(i), height: 40),
            ]),
          ),
        ),
      ),
    ));
    return [for (var i = 0; i < 4; i++) tester.getSize(find.byKey(ValueKey(i))).width];
  }

  testWidgets('100% text: four columns', (tester) async {
    final w = await widths(tester, 1);
    expect(w.first, lessThan(260));
  });

  testWidgets('200% text: two wider columns', (tester) async {
    final w = await widths(tester, 2);
    expect(w.first, greaterThan(480));
  });
}
