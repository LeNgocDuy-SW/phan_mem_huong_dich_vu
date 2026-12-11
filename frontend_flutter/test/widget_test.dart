import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restaurant_soa/main.dart';
import 'package:restaurant_soa/api_client.dart';
import 'package:restaurant_soa/auth_view.dart';
import 'package:restaurant_soa/food_home.dart';
import 'package:restaurant_soa/ui_kit.dart';
import 'package:restaurant_soa/welcome_view.dart';

class FakeApi extends ApiClient {
  final requests = <String>[];
  @override
  Future<dynamic> call(
    int port,
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    requests.add(path);
    if (path == '/tables') {
      return List.generate(
        100,
        (i) => {
          'number': i + 1,
          'status': 'EMPTY',
          'can_order': true,
          'is_yours': false,
          'active_orders': 0,
          'can_release': false,
        },
      );
    }
    if (path == '/auth/login') {
      return {'access_token': 'test', 'role': 'CUSTOMER'};
    }
    if (path == '/auth/register') return {'username': 'test'};
    if (path == '/auth/me') {
      return {
        'user_id': 'customer1',
        'username': 'customer1',
        'full_name': 'customer1',
        'role': 'CUSTOMER',
      };
    }
    if (path == '/menu' || path == '/orders') return <dynamic>[];
    throw StateError('Unexpected API request: $path');
  }
}

class StockApi extends FakeApi {
  int stock = 5;

  @override
  Future<dynamic> call(
    int port,
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    if (path == '/menu') {
      return [
        {
          'id': 1,
          'name': 'Phở bò',
          'price': 50000,
          'available_quantity': stock,
        },
      ];
    }
    return super.call(port, path, method: method, body: body, headers: headers);
  }
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Welcome navigates to login, register and back', (tester) async {
    await tester.pumpWidget(MyApp(api: FakeApi()));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeView), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('welcome-start')));
    expect(find.byKey(const Key('auth-username')), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Về trang chào mừng'));
    await tapVisible(tester, find.byKey(const Key('welcome-register')));
    expect(find.byKey(const Key('auth-confirm')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Registration rejects mismatched passwords without calling API', (
    tester,
  ) async {
    var submitted = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: restaurantTheme(),
        home: Scaffold(
          body: AuthView(
            busy: false,
            back: () {},
            initialRegister: true,
            authenticate: (u, p, n) async {
              submitted = true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth-name')), 'Nguyen An');
    await tester.enterText(find.byKey(const Key('auth-username')), 'newuser');
    await tester.enterText(find.byKey(const Key('auth-password')), 'secret');
    await tester.enterText(find.byKey(const Key('auth-confirm')), 'different');
    await tapVisible(tester, find.byKey(const Key('auth-submit')));
    expect(find.text('Mật khẩu nhập lại chưa khớp.'), findsOneWidget);
    expect(submitted, isFalse);
  });

  testWidgets('Demo login reaches menu through real app state', (tester) async {
    final api = FakeApi();
    await tester.pumpWidget(MyApp(api: api));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('welcome-login')));
    await tapVisible(tester, find.text('Khách hàng'));
    await tapVisible(tester, find.byKey(const Key('auth-submit')));
    expect(api.requests, containsAll(['/auth/login', '/menu', '/orders']));
    expect(find.byType(AuthView), findsNothing);
    expect(find.byType(FoodHome), findsOneWidget);
    expect(find.byTooltip('Tài khoản và tùy chọn'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Cart can be reduced after available stock drops', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final font = FontLoader('BepSans')
        ..addFont(rootBundle.load('assets/fonts/regular.ttf'));
      await font.load();
    });
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = StockApi();
    await tester.pumpWidget(MyApp(api: api));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('welcome-login')));
    await tapVisible(tester, find.text('Khách hàng'));
    await tapVisible(tester, find.byKey(const Key('auth-submit')));
    await tapVisible(tester, find.byTooltip('Thêm ${dishNames[1]} vào giỏ'));
    await tapVisible(tester, find.byTooltip('Tăng số lượng'));
    await tapVisible(tester, find.byTooltip('Tăng số lượng'));
    await tapVisible(tester, find.text('Giỏ món'));
    expect(
      tester.widget<QuantityControl>(find.byType(QuantityControl)).value,
      3,
    );

    api.stock = 0;
    await tapVisible(tester, find.byTooltip('Làm mới'));
    final submit = find.widgetWithText(FilledButton, 'Đặt món & thanh toán');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tapVisible(tester, find.byTooltip('Giảm số lượng'));
    expect(
      tester.widget<QuantityControl>(find.byType(QuantityControl)).value,
      2,
    );
    await tapVisible(tester, find.byTooltip('Bỏ ${dishNames[1]}'));
    expect(find.text('Giỏ món đang đợi vị ngon'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('Entry screens fit width $width with reduced motion', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: restaurantTheme(),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 1000),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: WelcomeView(login: () {}, register: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final registration in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: restaurantTheme(),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 1000),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: AuthView(
                  key: ValueKey(registration),
                  busy: false,
                  back: () {},
                  initialRegister: registration,
                  authenticate: (u, p, n) async {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byKey(const Key('auth-submit')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
