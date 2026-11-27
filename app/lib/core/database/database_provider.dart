import 'package:field_sales/core/database/app_database.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

export 'package:field_sales/core/database/app_database.dart';

part 'database_provider.g.dart';

@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
}
