import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restaurant_soa/orders_view.dart';
import 'package:restaurant_soa/ui_kit.dart';

Map<String, dynamic> recoveryOrder(String id, String status) => {
  'id': id,
  'table_number': 1,
  'status': status,
  'total_amount': 0,
  'items': <dynamic>[],
};

Widget recoveryHarness(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: restaurantTheme(),
  home: Scaffold(body: child),
);

void main() {
  test('Unresolved inventory and pending order have specific Vietnamese text', () {
    expect(statusLabel('PENDING'), 'Đang tiếp nhận');
    expect(statusLabel('INVENTORY_UNKNOWN'), 'Chờ xác minh kho');
    expect(statusMessage('INVENTORY_UNKNOWN'), contains('giữ suất ăn'));
    expect(statusMessage('PENDING'), contains('không cần tạo đơn mới'));
  });

  for (final status in ['PENDING', 'INVENTORY_UNKNOWN']) {
    testWidgets('Customer can reconcile $status without starting a new order', (
      tester,
    ) async {
      final actions = <String>[];
      await tester.pumpWidget(
        recoveryHarness(
          Wrap(
            children: orderActions(
              recoveryOrder('recover', status),
              false,
              false,
              actions.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kiểm tra đơn hàng'), findsOneWidget);
      expect(find.text('Hủy đơn'), findsNothing);
      await tester.tap(find.text('Kiểm tra đơn hàng'));
      await tester.pumpAndSettle();
      expect(actions, ['reconcile']);
    });

    testWidgets('Recovery action for $status is disabled while busy', (
      tester,
    ) async {
      await tester.pumpWidget(
        recoveryHarness(
          Wrap(
            children: orderActions(
              recoveryOrder('recover', status),
              false,
              true,
              (_) => fail('Busy recovery button must be disabled'),
            ),
          ),
        ),
      );
      final button = find.widgetWithText(FilledButton, 'Kiểm tra đơn hàng');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
    });
  }

  testWidgets('Needs-review filter includes pending and unresolved inventory', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      recoveryHarness(
        OrdersView(
          orders: [
            recoveryOrder('pending', 'PENDING'),
            recoveryOrder('stock', 'INVENTORY_UNKNOWN'),
            recoveryOrder('confirmed', 'CONFIRMED'),
          ],
          kitchen: false,
          busy: false,
          act: (_, _) {},
          browse: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 đơn cần kiểm tra kết quả'), findsOneWidget);
    final filter = find.widgetWithText(ChoiceChip, 'Cần kiểm tra  2');
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.text('#PENDING'), findsOneWidget);
    expect(find.text('#STOCK'), findsOneWidget);
    expect(find.text('#CONFIRMED'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Kitchen cannot trigger customer recovery actions', (tester) async {
    await tester.pumpWidget(
      recoveryHarness(
        Wrap(
          children: [
            ...orderActions(
              recoveryOrder('pending', 'PENDING'),
              true,
              false,
              (_) => fail('Kitchen must not reconcile customer orders'),
            ),
            ...orderActions(
              recoveryOrder('stock', 'INVENTORY_UNKNOWN'),
              true,
              false,
              (_) => fail('Kitchen must not reconcile customer orders'),
            ),
          ],
        ),
      ),
    );
    expect(find.text('Kiểm tra đơn hàng'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });
}
