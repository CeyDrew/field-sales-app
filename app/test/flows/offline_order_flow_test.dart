import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'offline_order_flow.dart';

void main() {
  testWidgets('offline order reaches the server once after reconnecting', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('tr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await offlineOrderFlow(tester);
  });
}
