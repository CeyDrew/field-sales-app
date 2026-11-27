import 'package:field_sales/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('falls back to the given flavor and emulator host', () {
    final config = AppConfig.fromEnvironment(fallback: AppFlavor.demo);

    expect(config.flavor, AppFlavor.demo);
    expect(config.apiBaseUrl, 'http://10.0.2.2:5080');
  });
}
