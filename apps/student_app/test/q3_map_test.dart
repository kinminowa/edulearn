import 'package:flutter_test/flutter_test.dart';
import 'quarter_map_checks.dart';

void main() {
  testWidgets(
    'Q3 map preserves saved progress and shows every current path stop',
    (tester) => checkQuarterMap(tester, 3),
  );
  testWidgets(
    'quarter entry pages forwards and backwards without changing saved progress',
    checkQuarterPaging,
  );
}
