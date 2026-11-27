import 'package:field_sales/core/database/database_provider.dart';
import 'package:field_sales/core/network/network_providers.dart';
import 'package:field_sales/core/outbox/outbox.dart';
import 'package:field_sales/core/util/money.dart';
import 'package:field_sales/features/orders/data/orders_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'orders_providers.g.dart';

@Riverpod(keepAlive: true)
OrdersRepository ordersRepository(Ref ref) => OrdersRepository(
  ref.watch(appDatabaseProvider),
  clock: ref.watch(clockProvider),
);

@riverpod
Stream<List<Order>> orders(Ref ref, OrderFilter filter) =>
    ref.watch(ordersRepositoryProvider).watchOrders(filter);

@riverpod
Stream<OrderWithLines?> orderDetail(Ref ref, int localId) =>
    ref.watch(ordersRepositoryProvider).watchOrder(localId);

@riverpod
Stream<List<OutboxEntry>> outboxEntries(Ref ref) =>
    Outbox(ref.watch(appDatabaseProvider)).watchAll();

@riverpod
Stream<int> unsentCount(Ref ref) =>
    Outbox(ref.watch(appDatabaseProvider)).watchUnsentCount();

final class Cart {
  const Cart({this.warehouseId, this.lines = const {}});

  final int? warehouseId;

  /// Keyed by product id; insertion order is the order the rep added them.
  final Map<int, DraftLine> lines;

  int get totalCents => lines.values.fold(
    0,
    (sum, l) => sum + lineTotalCents(l.quantity, l.product.unitPriceCents, 0),
  );

  int quantityOf(int productId) => lines[productId]?.quantity ?? 0;

  Cart copyWith({int? warehouseId, Map<int, DraftLine>? lines}) => Cart(
    warehouseId: warehouseId ?? this.warehouseId,
    lines: lines ?? this.lines,
  );
}

/// In-memory basket per customer; survives leaving and re-entering the
/// screen until the order is placed.
@Riverpod(keepAlive: true)
class CartController extends _$CartController {
  @override
  Cart build(int customerId) => const Cart();

  void setWarehouse(int warehouseId) =>
      state = state.copyWith(warehouseId: warehouseId);

  void setQuantity(Product product, int quantity) {
    final lines = {...state.lines};
    if (quantity <= 0) {
      lines.remove(product.id);
    } else {
      lines[product.id] = (product: product, quantity: quantity);
    }
    state = state.copyWith(lines: lines);
  }

  /// Returns the local id of the saved order.
  Future<int> place({required int defaultWarehouseId, String? note}) async {
    final localId = await ref
        .read(ordersRepositoryProvider)
        .place(
          customerId: customerId,
          warehouseId: state.warehouseId ?? defaultWarehouseId,
          lines: state.lines.values.toList(),
          note: note,
        );
    state = const Cart();
    return localId;
  }
}
