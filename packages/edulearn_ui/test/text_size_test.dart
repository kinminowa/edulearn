import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

double scaleOf(WidgetTester tester) => MediaQuery.of(
  tester.element(find.byKey(const ValueKey('probe'))),
).textScaler.scale(1);

Future<void> pumpApp(WidgetTester tester, {double browserScale = 1}) =>
    tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(browserScale)),
        child: MaterialApp(
          builder: TextSize.apply,
          home: const Scaffold(
            body: Column(
              children: [
                TextSizeButton(),
                SizedBox(key: ValueKey('probe')),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TextSize.scale.value = 1;
  });

  testWidgets('scales on top of the browser text setting', (tester) async {
    TextSize.scale.value = 1.5;
    await pumpApp(tester, browserScale: 1.2);
    expect(scaleOf(tester), closeTo(1.8, 1e-9));
  });

  testWidgets('the menu changes the size and remembers it', (tester) async {
    await pumpApp(tester);
    expect(scaleOf(tester), 1);
    await tester.tap(find.byTooltip('Text size: 100%'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('200%'));
    await tester.pumpAndSettle();
    expect(scaleOf(tester), 2);
    expect(find.byTooltip('Text size: 200%'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getDouble('edulearn.textScale'),
      2,
    );
  });

  test('restores a saved size and ignores values outside the menu', () async {
    SharedPreferences.setMockInitialValues({'edulearn.textScale': 1.75});
    await TextSize.restore();
    expect(TextSize.scale.value, 1.75);

    TextSize.scale.value = 1;
    SharedPreferences.setMockInitialValues({'edulearn.textScale': 9.0});
    await TextSize.restore();
    expect(TextSize.scale.value, 1);
  });
}
