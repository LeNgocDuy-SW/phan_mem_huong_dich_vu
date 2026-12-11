import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restaurant_soa/tables_view.dart';
import 'package:restaurant_soa/main.dart';
import 'package:restaurant_soa/cart_view.dart';
import 'package:restaurant_soa/ui_kit.dart';
import 'widget_test.dart' show StockApi, tapVisible;

List<dynamic> roomTables() => List.generate(
  100,
  (i) => {
    'number': i + 1,
    'status': i == 1 || i == 2 ? 'OCCUPIED' : 'EMPTY',
    'can_order': i != 1,
    'is_yours': i == 2,
    'active_orders': i == 1 ? 1 : 0,
    'can_release': i == 2,
  },
);

class RoomApi extends StockApi {
  bool unavailable = false;
  @override
  Future<dynamic> call(
    int port,
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    if (path == '/tables') {
      if (unavailable) throw StateError('Offline');
      return roomTables();
    }
    return super.call(port, path, method: method, body: body, headers: headers);
  }
}

Widget roomHarness(Widget child) => MaterialApp(
  theme: restaurantTheme(),
  home: Scaffold(body: child),
);

void main() {
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('Seat map selects only available tables at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var selected = 0;
      await tester.pumpWidget(
        roomHarness(
          TablesView(
            tables: roomTables(),
            selected: 1,
            kitchen: false,
            busy: false,
            offline: false,
            select: (v) => selected = v,
            update: (_, _) {},
            refresh: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('table-1')));
      expect(selected, 1);
      await tapVisible(tester, find.byKey(const ValueKey('table-2')));
      expect(selected, 1);
      await tapVisible(tester, find.byKey(const ValueKey('table-3')));
      expect(selected, 3);
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Trống'));
      expect(find.byKey(const ValueKey('table-2')), findsNothing);
      expect(find.byKey(const ValueKey('table-3')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'Kitchen blocks release of unfinished orders and confirms release',
    (tester) async {
      final changes = <String>[];
      await tester.pumpWidget(
        roomHarness(
          TablesView(
            tables: roomTables(),
            selected: 1,
            kitchen: true,
            busy: false,
            offline: false,
            select: (_) {},
            update: (n, s) => changes.add('$n:$s'),
            refresh: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('table-2')));
      expect(find.text('Trả bàn'), findsNothing);
      await tapVisible(tester, find.text('Đóng'));
      await tapVisible(tester, find.byKey(const ValueKey('table-3')));
      await tapVisible(tester, find.text('Trả bàn'));
      expect(changes, ['3:EMPTY']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'App map selection reaches cart and stale table data prevents checkout',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = RoomApi();
      await tester.pumpWidget(MyApp(api: api));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('welcome-login')));
      await tapVisible(tester, find.text('Khách hàng'));
      await tapVisible(tester, find.byKey(const Key('auth-submit')));
      await tapVisible(tester, find.byTooltip('Thêm ${dishNames[1]} vào giỏ'));
      await tapVisible(tester, find.text('Bàn ăn'));
      await tapVisible(tester, find.byKey(const ValueKey('table-4')));
      expect(find.byType(CartView), findsOneWidget);
      expect(tester.widget<CartView>(find.byType(CartView)).table, 4);
      expect(
        tester.widget<CartView>(find.byType(CartView)).tableAvailable,
        isTrue,
      );
      api.unavailable = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CartView>(find.byType(CartView)).tableAvailable,
        isFalse,
      );
      final button = find.widgetWithText(FilledButton, 'Đặt món & thanh toán');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
