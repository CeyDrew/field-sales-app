import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/features/deliveries/data/deliveries_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'deliveries_providers.g.dart';

@Riverpod(keepAlive: true)
DeliveriesRepository deliveriesRepository(Ref ref) => DeliveriesRepository(
  ref.watch(appDatabaseProvider),
  clock: ref.watch(clockProvider),
);

@riverpod
Stream<List<Delivery>> todayDeliveries(Ref ref) =>
    ref.watch(deliveriesRepositoryProvider).watchToday();

@riverpod
Stream<Delivery?> delivery(Ref ref, int id) =>
    ref.watch(deliveriesRepositoryProvider).watchOne(id);
