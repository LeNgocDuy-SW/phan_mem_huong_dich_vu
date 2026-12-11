import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restaurant_soa/cart_flight.dart';
import 'package:restaurant_soa/main.dart';
import 'package:restaurant_soa/ui_kit.dart';
import 'widget_test.dart' show StockApi, tapVisible;

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final reduced in [false, true]) {
      testWidgets('Add to cart at $width, reduced motion $reduced', (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final api = StockApi()..stock = 2;
        await tester.pumpWidget(MyApp(api: api));
        await tester.pumpAndSettle();
        await tapVisible(tester, find.byKey(const Key('welcome-login')));
        await tapVisible(tester, find.text('Khách hàng'));
        await tapVisible(tester, find.byKey(const Key('auth-submit')));
        final add = find.byTooltip('Thêm ${dishNames[1]} vào giỏ');
        await tester.ensureVisible(add);
        await tester.pumpAndSettle();
        await tester.tap(add);
        await tester.pump();
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byType(CartFlight), reduced ? findsNothing : findsOneWidget);
        expect(tester.widget<QuantityControl>(find.byType(QuantityControl)).value, 1);
        if (!reduced) {
          final flight = tester.widget<CartFlight>(find.byType(CartFlight));
          expect(flight.start, isNot(flight.end));
          expect(flight.end.dx, inInclusiveRange(0, width));
          expect(flight.end.dy, inInclusiveRange(0, 1000));
        }
        await tester.pumpAndSettle();
        expect(find.byType(CartFlight), findsNothing);
        await tester.tap(find.byTooltip('Tăng số lượng'));
        await tester.pump();
        expect(tester.widget<QuantityControl>(find.byType(QuantityControl)).value, 2);
        expect(tester.widget<QuantityControl>(find.byType(QuantityControl)).plus, isNull);
        expect(find.byType(SnackBar), findsNothing);
        // Removing the app during a flight must dispose its overlay and ticker.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
