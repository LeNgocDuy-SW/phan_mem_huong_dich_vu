import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restaurant_soa/orders_view.dart';
import '../../frontend_flutter/test/order_recovery_test.dart'
    show recoveryHarness, recoveryOrder;

void main() {
  testWidgets('Render recovery status and action at desktop and mobile widths', (
    tester,
  ) async {
    const root = 'D:/pt_phanmem_huong_dich_vu';
    final fonts = FontLoader('BepSans');
    for (final weight in ['regular', 'medium', 'bold']) {
      fonts.addFont(Future.value(ByteData.sublistView(
        File('$root/frontend_flutter/assets/fonts/$weight.ttf').readAsBytesSync(),
      )));
    }
    await fonts.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(File(
        'D:/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ).readAsBytesSync())));
    await icons.load();
    for (final status in ['INVENTORY_UNKNOWN', 'PENDING']) {
      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        final boundary = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: boundary,
          child: recoveryHarness(OrdersView(
            orders: [recoveryOrder('recovery-demo', status)],
            kitchen: false,
            busy: false,
            act: (_, _) {},
            browse: () {},
          )),
        ));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Kiểm tra đơn hàng'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('$root/docs/kiem_chung_hoan_thien_2026-11-26/recovery-${status.toLowerCase()}-${size.width.toInt()}.png');
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
        await tester.pumpWidget(const SizedBox());
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
