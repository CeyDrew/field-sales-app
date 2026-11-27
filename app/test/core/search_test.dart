import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/core/util/search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Turkish dotted and dotless I fold to the same key', () {
    expect(searchKey(['IŞIK']), searchKey(['ışık']));
    expect(searchKey(['İzmir']), 'izmir');
    expect(searchKey(['Çağrı Gıda', null, 'Ünye']), 'cagri gida unye');
  });

  test('money stays exact in kuruş', () {
    expect(toCents(129.9), 12990);
    expect(toCents(0.1 + 0.2), 30);
    expect(lineTotalCents(3, 3333, 0.1), 8999);
  });
}
