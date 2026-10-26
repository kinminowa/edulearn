import 'package:flutter_test/flutter_test.dart';
import 'quarter_map_checks.dart';

void main() {
  testWidgets(
    'Q4 map preserves saved progress and shows every current path stop',
    (tester) => checkQuarterMap(tester, 4),
  );
}
