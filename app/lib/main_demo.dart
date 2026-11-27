import 'package:field_sales/bootstrap.dart';
import 'package:field_sales/core/config/app_config.dart';

Future<void> main() =>
    bootstrap(AppConfig.fromEnvironment(fallback: AppFlavor.demo));
