import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/orders/presentation/orders_provider.dart';

void main() {
  group('OrdersStateData completedTotal', () {
    test('uses authoritative backend completedTotal when provided', () {
      final state = OrdersStateData(
        [
          {'id': 'o-1', 'status': 'PENDING'},
          {'id': 'o-2', 'status': 'PREPARING'},
        ],
        2,
        const {'status': 'PENDING'},
        completedTotal: 148,
      );

      expect(state.completedTotal, 148);
    });

    test('falls back to counting DELIVERED orders when completedTotal is omitted', () {
      final state = OrdersStateData(
        [
          {'id': 'o-1', 'status': 'DELIVERED'},
          {'id': 'o-2', 'status': 'PENDING'},
          {'id': 'o-3', 'status': 'DELIVERED'},
        ],
        3,
        const {},
      );

      expect(state.completedTotal, 2);
    });
  });
}
