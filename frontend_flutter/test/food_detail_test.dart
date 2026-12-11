import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restaurant_soa/food_detail.dart';
import 'package:restaurant_soa/food_home.dart';
import 'package:restaurant_soa/main.dart';
import 'package:restaurant_soa/cart_flight.dart';
import 'package:restaurant_soa/ui_kit.dart';
import 'widget_test.dart' show StockApi, tapVisible;

void main() {
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('Dish detail opens, closes and adds at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MyApp(api: StockApi()));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('welcome-login')));
      await tapVisible(tester, find.text('Khách hàng'));
      await tapVisible(tester, find.byKey(const Key('auth-submit')));
      final photo = find
          .descendant(
            of: find.byKey(const ValueKey('dish-1')),
            matching: find.byType(FoodPhoto),
          )
          .first;
      await tapVisible(tester, photo);
      expect(find.byType(FoodDetailDialog), findsOneWidget);
      final dialog = find.byType(FoodDetailDialog);
      expect(
        find.descendant(of: dialog, matching: find.text(dishDescriptions[1]!)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.text('50.000 đ')),
        findsOneWidget,
      );
      await tapVisible(tester, find.byTooltip('Đóng chi tiết món'));
      expect(find.byType(FoodDetailDialog), findsNothing);
      final name = find
          .descendant(
            of: find.byKey(const ValueKey('dish-1')),
            matching: find.text(dishNames[1]!),
          )
          .last;
      await tapVisible(tester, name);
      final add = find.byKey(const Key('detail-add'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pump();
      expect(find.byType(CartFlight), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(FoodDetailDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(
        tester.widget<QuantityControl>(find.byType(QuantityControl)).value,
        1,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Open detail follows stock, quantity and disabled state', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var stock = 5, quantity = 0, disabled = false, present = true, adds = 0;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: restaurantTheme(),
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return Scaffold(
              body: FoodHome(
                menu: present
                    ? [
                        {
                          'id': 1,
                          'name': 'Phở bò',
                          'price': 50000,
                          'available_quantity': stock,
                        },
                      ]
                    : [],
                cart: {1: quantity},
                disabled: disabled,
                add: (_) => adds++,
                checkout: () {},
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final photo = find
        .descendant(
          of: find.byKey(const ValueKey('dish-1')),
          matching: find.byType(FoodPhoto),
        )
        .first;
    await tapVisible(tester, photo);
    FilledButton button() =>
        tester.widget<FilledButton>(find.byKey(const Key('detail-add')));
    expect(button().onPressed, isNotNull);
    update(() => stock = 0);
    await tester.pumpAndSettle();
    expect(button().onPressed, isNull);
    expect(
      find.descendant(
        of: find.byType(FoodDetailDialog),
        matching: find.text('Tạm hết món'),
      ),
      findsNWidgets(2),
    );
    update(() {
      stock = 2;
      quantity = 2;
    });
    await tester.pumpAndSettle();
    expect(button().onPressed, isNull);
    expect(find.text('Đã có 2 suất trong giỏ'), findsOneWidget);
    update(() {
      quantity = 0;
      disabled = true;
    });
    await tester.pumpAndSettle();
    expect(button().onPressed, isNull);
    update(() => disabled = false);
    await tester.pumpAndSettle();
    expect(button().onPressed, isNotNull);
    update(() => present = false);
    await tester.pumpAndSettle();
    expect(find.text('Món không còn trong thực đơn'), findsOneWidget);
    expect(adds, 0);
    await tapVisible(tester, find.text('Đóng'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
