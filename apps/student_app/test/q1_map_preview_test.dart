import 'package:flutter_test/flutter_test.dart';
import 'quarter_map_checks.dart';

void main() {
  testWidgets(
    'Q1 map preserves saved progress and shows every current path stop',
    (tester) => checkQuarterMap(tester, 1),
  );
}
