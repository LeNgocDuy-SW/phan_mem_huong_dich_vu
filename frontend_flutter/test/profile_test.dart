import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restaurant_soa/api_client.dart';
import 'package:restaurant_soa/cart_view.dart';
import 'package:restaurant_soa/food_home.dart';
import 'package:restaurant_soa/main.dart';
import 'package:restaurant_soa/orders_view.dart';
import 'package:restaurant_soa/profile_view.dart';
import 'package:restaurant_soa/stock_view.dart';
import 'package:restaurant_soa/welcome_view.dart';

class ProfileApi extends ApiClient {
  final String role;
  final requests = <({int port, String path, String method, Object? body})>[];
  String fullName;
  String password = '123';

  ProfileApi({this.role = 'CUSTOMER', this.fullName = 'Nguyễn Minh An'});

  Map<String, dynamic> get user => {
    'user_id': role == 'KITCHEN' ? 'kitchen1' : 'customer1',
    'username': role == 'KITCHEN' ? 'kitchen1' : 'customer1',
    'full_name': fullName,
    'role': role,
  };

  List<Map<String, dynamic>> get orders => [
    {
      'id': 'profile-order-confirmed',
      'user_id': user['user_id'],
      'table_number': 3,
      'status': 'CONFIRMED',
      'total_amount': 105000,
      'created_at': '2026-11-25T04:30:00+00:00',
      'items': [
        {
          'item_id': 1,
          'item_name': 'Phở bò',
          'quantity': 2,
          'unit_price': 45000,
        },
      ],
    },
    {
      'id': 'profile-order-completed',
      'user_id': user['user_id'],
      'table_number': 3,
      'status': 'COMPLETED',
      'total_amount': 90000,
      'created_at': '2026-11-24T04:30:00+00:00',
      'items': <dynamic>[],
    },
    {
      'id': 'profile-order-cancelled',
      'user_id': user['user_id'],
      'table_number': 3,
      'status': 'CANCELLED',
      'total_amount': 45000,
      'created_at': '2026-11-23T04:30:00+00:00',
      'items': <dynamic>[],
    },
  ];

  @override
  Future<dynamic> call(
    int port,
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    requests.add((port: port, path: path, method: method, body: body));
    if (path == '/auth/login') {
      return {'access_token': 'profile-test-token', 'role': role, 'user': user};
    }
    if (path == '/auth/me') {
      if (method == 'PATCH') {
        fullName = (body as Map)['full_name'] as String;
      }
      return user;
    }
    if (path == '/auth/password' && method == 'POST') {
      final payload = body as Map;
      if (payload['current_password'] != password) {
        throw const ApiException(400, 'Current password is incorrect');
      }
      password = payload['new_password'] as String;
      return {'status': 'UPDATED'};
    }
    if (path == '/menu') return <dynamic>[];
    if (path == '/orders') return orders;
    throw StateError('Unexpected API request: $method $port $path');
  }
}

class DelayedProfileApi extends ProfileApi {
  Completer<Map<String, dynamic>>? pendingRefresh;
  bool delayRefresh = false;

  @override
  Future<dynamic> call(
    int port,
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    if (delayRefresh && path == '/auth/me' && method == 'GET') {
      pendingRefresh = Completer<Map<String, dynamic>>();
      return pendingRefresh!.future;
    }
    return super.call(port, path, method: method, body: body, headers: headers);
  }
}

Future<void> profileTap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> profileLogin(
  WidgetTester tester,
  ProfileApi api, {
  double width = 1440,
  double height = 1000,
  Widget Function(Widget app)? wrap,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(wrap?.call(MyApp(api: api)) ?? MyApp(api: api));
  await tester.pumpAndSettle();
  await profileTap(tester, find.byKey(const Key('welcome-login')));
  await profileTap(
    tester,
    find.text(api.role == 'KITCHEN' ? 'Đầu bếp' : 'Khách hàng'),
  );
  await profileTap(tester, find.byKey(const Key('auth-submit')));
}

Future<void> openProfile(WidgetTester tester) =>
    profileTap(tester, find.byKey(const Key('profile-avatar')));

Future<void> loadProfileFonts(WidgetTester tester) async {
  await tester.runAsync(() async {
    final font = FontLoader('BepSans')
      ..addFont(rootBundle.load('assets/fonts/regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/bold.ttf'));
    await font.load();
  });
}

Future<void> fillPassword(
  WidgetTester tester, {
  String current = '123',
  String next = 'new-password-456',
  String? confirm,
}) async {
  await tester.enterText(
    find.byKey(const Key('profile-current-password')),
    current,
  );
  await tester.enterText(find.byKey(const Key('profile-new-password')), next);
  await tester.enterText(
    find.byKey(const Key('profile-confirm-password')),
    confirm ?? next,
  );
}

void main() {
  for (final width in [1440.0, 1024.0, 768.0, 390.0, 320.0]) {
    testWidgets('Profile avatar opens a fitting page at width $width', (
      tester,
    ) async {
      await loadProfileFonts(tester);
      await profileLogin(tester, ProfileApi(), width: width);
      expect(find.byTooltip('Mở hồ sơ cá nhân'), findsOneWidget);
      final avatarSize = tester.getSize(
        find.byKey(const Key('profile-avatar')),
      );
      expect(avatarSize.width, greaterThanOrEqualTo(44));
      expect(avatarSize.height, greaterThanOrEqualTo(44));
      await openProfile(tester);
      expect(find.byType(ProfileView), findsOneWidget);
      expect(find.text('Nguyễn Minh An'), findsWidgets);
      expect(find.byKey(const Key('profile-name')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const Key('profile-logout')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final width in [1440.0, 390.0]) {
    testWidgets('Account popup opens profile at width $width', (tester) async {
      await loadProfileFonts(tester);
      await profileLogin(tester, ProfileApi(), width: width);
      await profileTap(tester, find.byTooltip('Tài khoản và tùy chọn'));
      await profileTap(tester, find.text('Hồ sơ cá nhân'));
      expect(find.byType(ProfileView), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Profile saves name through the authenticated account API', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    final api = ProfileApi();
    await profileLogin(tester, api);
    await openProfile(tester);
    await tester.enterText(
      find.byKey(const Key('profile-name')),
      'Nguyễn Thanh Bình',
    );
    await profileTap(tester, find.byKey(const Key('profile-save')));
    final writes = api.requests.where(
      (request) => request.path == '/auth/me' && request.method == 'PATCH',
    );
    expect(writes, hasLength(1));
    expect(writes.single.port, 8000);
    expect(writes.single.body, {'full_name': 'Nguyễn Thanh Bình'});
    expect(find.text('Thông tin đã được lưu.'), findsOneWidget);
    expect(find.text('Nguyễn Thanh Bình'), findsWidgets);
    await profileTap(tester, find.text('Mở thực đơn'));
    await openProfile(tester);
    final editable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('profile-name')),
        matching: find.byType(EditableText),
      ),
    );
    expect(editable.controller.text, 'Nguyễn Thanh Bình');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Late background refresh preserves the newly saved name', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    final api = DelayedProfileApi();
    await profileLogin(tester, api);
    await openProfile(tester);
    final staleProfile = api.user;
    api.delayRefresh = true;
    await tester.pump(const Duration(seconds: 5));
    expect(api.pendingRefresh, isNotNull);
    await tester.enterText(
      find.byKey(const Key('profile-name')),
      'Nguyễn Thanh Bình',
    );
    await profileTap(tester, find.byKey(const Key('profile-save')));
    api.pendingRefresh!.complete(staleProfile);
    api.delayRefresh = false;
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Minh An'), findsNothing);
    expect(find.text('Nguyễn Thanh Bình'), findsWidgets);
    await profileTap(tester, find.text('Mở thực đơn'));
    await openProfile(tester);
    final field = tester.widget<TextFormField>(
      find.byKey(const Key('profile-name')),
    );
    expect(field.controller!.text, 'Nguyễn Thanh Bình');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Profile rejects empty account name before API request', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    final api = ProfileApi();
    await profileLogin(tester, api);
    await openProfile(tester);
    await tester.enterText(find.byKey(const Key('profile-name')), '   ');
    await profileTap(tester, find.byKey(const Key('profile-save')));
    expect(
      api.requests.where(
        (request) => request.path == '/auth/me' && request.method == 'PATCH',
      ),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Profile requires password fields before calling API', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    final api = ProfileApi();
    await profileLogin(tester, api);
    await openProfile(tester);
    await profileTap(tester, find.byKey(const Key('profile-password-save')));
    expect(
      api.requests.where((request) => request.path == '/auth/password'),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Profile validates password confirmation before calling API', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    final api = ProfileApi();
    await profileLogin(tester, api);
    await openProfile(tester);
    await fillPassword(tester, confirm: 'different-password');
    await profileTap(tester, find.byKey(const Key('profile-password-save')));
    expect(find.text('Mật khẩu nhập lại chưa khớp.'), findsOneWidget);
    expect(
      api.requests.where((request) => request.path == '/auth/password'),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Profile displays wrong current password then saves corrected one',
    (tester) async {
      await loadProfileFonts(tester);
      final api = ProfileApi();
      await profileLogin(tester, api);
      await openProfile(tester);
      await fillPassword(tester, current: 'incorrect-password');
      await profileTap(tester, find.byKey(const Key('profile-password-save')));
      expect(find.text('Mật khẩu hiện tại chưa đúng.'), findsOneWidget);
      expect(api.password, '123');
      await fillPassword(tester);
      await profileTap(tester, find.byKey(const Key('profile-password-save')));
      final writes = api.requests.where(
        (request) => request.path == '/auth/password',
      );
      expect(writes, hasLength(2));
      expect(writes.last.method, 'POST');
      expect(writes.last.port, 8000);
      expect(writes.last.body, {
        'current_password': '123',
        'new_password': 'new-password-456',
      });
      expect(api.password, 'new-password-456');
      expect(find.text('Mật khẩu đã được cập nhật.'), findsOneWidget);
      for (final key in [
        'profile-current-password',
        'profile-new-password',
        'profile-confirm-password',
      ]) {
        final editable = tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(EditableText),
          ),
        );
        expect(editable.controller.text, isEmpty);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Customer profile shortcuts open menu, orders and cart', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    await profileLogin(tester, ProfileApi());
    await openProfile(tester);
    await profileTap(tester, find.text('Mở thực đơn'));
    expect(find.byType(FoodHome), findsOneWidget);
    await openProfile(tester);
    await profileTap(tester, find.text('Xem đơn hàng'));
    expect(find.byType(OrdersView), findsOneWidget);
    await openProfile(tester);
    await profileTap(
      tester,
      find.descendant(
        of: find.byType(ProfileView),
        matching: find.text('Giỏ món'),
      ),
    );
    expect(find.byType(CartView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Kitchen profile routes orders separately from inventory', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    await profileLogin(tester, ProfileApi(role: 'KITCHEN'));
    await openProfile(tester);
    expect(find.text('Mở thực đơn'), findsNothing);
    await profileTap(tester, find.text('Quản lý kho suất ăn'));
    expect(find.byType(StockView), findsOneWidget);
    await openProfile(tester);
    await profileTap(tester, find.text('Mở đơn bếp'));
    expect(find.byType(OrdersView), findsOneWidget);
    expect(find.byType(StockView), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Profile reduced-motion preference updates inherited settings', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    await profileLogin(tester, ProfileApi());
    await openProfile(tester);
    final profileContext = tester.element(find.byType(ProfileView));
    expect(MediaQuery.disableAnimationsOf(profileContext), isFalse);
    await profileTap(tester, find.byKey(const Key('profile-reduce-motion')));
    expect(MediaQuery.disableAnimationsOf(profileContext), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Profile logout requires confirmation then clears the session', (
    tester,
  ) async {
    await loadProfileFonts(tester);
    final api = ProfileApi();
    await profileLogin(tester, api);
    await openProfile(tester);
    await profileTap(tester, find.byKey(const Key('profile-logout')));
    expect(find.text('Đăng xuất khỏi Bếp Nhà?'), findsOneWidget);
    expect(api.token, isNotEmpty);
    await profileTap(tester, find.text('Xác nhận đăng xuất'));
    expect(api.token, isEmpty);
    expect(find.byType(WelcomeView), findsOneWidget);
    expect(find.byType(ProfileView), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
