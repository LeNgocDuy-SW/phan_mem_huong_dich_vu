import 'dart:async';
import 'package:flutter/material.dart';
import 'api_client.dart';
import 'auth_view.dart';
import 'cart_view.dart';
import 'cart_flight.dart';
import 'food_home.dart';
import 'orders_view.dart';
import 'profile_view.dart';
import 'stock_view.dart';
import 'tables_view.dart';
import 'ui_kit.dart';
import 'welcome_view.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  final ApiClient? api;
  const MyApp({super.key, this.api});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Bếp Nhà • Vị ngon trọn khoảnh khắc',
    theme: restaurantTheme(),
    home: RestaurantApp(api: api),
  );
}

class RestaurantApp extends StatefulWidget {
  final ApiClient? api;
  const RestaurantApp({super.key, this.api});
  @override
  State<RestaurantApp> createState() => _RestaurantAppState();
}

class _RestaurantAppState extends State<RestaurantApp> {
  late final api = widget.api ?? ApiClient();
  final cart = <int, int>{};
  final cartTarget = GlobalKey();
  final cartFlights = <OverlayEntry>{};
  List<dynamic> menu = [], orders = [];
  List<dynamic> tables = [];
  bool tablesOffline = true;
  String role = '',
      displayName = '',
      accountUsername = '',
      error = '',
      mode = 'NORMAL';
  String entryPage = 'welcome';
  bool busy = false, refreshing = false, offline = false, duplicate = false;
  bool reduceEffects = false;
  int page = 0, table = 1, session = 0;
  int profileRevision = 0;
  String? pendingKey;
  Map<String, dynamic>? pendingBody;
  String? pendingMode;
  Timer? timer;
  bool get kitchen => role == 'KITCHEN';
  bool get motionOff =>
      reduceEffects || MediaQuery.disableAnimationsOf(context);
  int get cartCount => cart.values.fold(0, (sum, q) => sum + q);
  String get currentPageLabel => kitchen
      ? (page == 1
            ? 'Kho suất ăn'
            : page == 3
            ? 'Hồ sơ cá nhân'
            : page == 2
            ? 'Bàn ăn'
            : 'Đơn bếp')
      : switch (page) {
          1 => 'Đơn hàng',
          2 => 'Giỏ món',
          3 => 'Hồ sơ cá nhân',
          4 => 'Bàn ăn',
          _ => 'Thực đơn',
        };
  @override
  void dispose() {
    for (final entry in cartFlights) {
      entry.remove();
      entry.dispose();
    }
    timer?.cancel();
    api.close();
    super.dispose();
  }

  void toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
        showCloseIcon: true,
      ),
    );
  }

  Future<void> action(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        if (e is ApiException && e.status == 401 && role.isNotEmpty) logout();
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> refresh({bool background = false}) async {
    if (role.isEmpty || (background && (refreshing || busy))) return;
    final current = session;
    final currentProfileRevision = profileRevision;
    refreshing = true;
    try {
      final results = await Future.wait([
        api.call(8001, '/menu'),
        api.call(8002, '/orders'),
        api.call(8000, '/auth/me'),
      ]);
      if (!mounted || current != session) return;
      setState(() {
        menu = results[0] as List;
        orders = results[1] as List;
        // A refresh started before a profile edit may contain the old name.
        if (currentProfileRevision == profileRevision) {
          final profile = results[2] as Map;
          accountUsername = profile['username'] as String;
          displayName = profile['full_name'] as String;
        }
        offline = false;
      });
      try {
        final currentTables = await api.call(8002, '/tables');
        if (mounted && current == session) {
          setState(() {
            tables = currentTables as List;
            tablesOffline = false;
          });
        }
      } catch (e) {
        if (mounted && current == session) {
          if (e is ApiException && e.status == 401) rethrow;
          setState(() => tablesOffline = true);
        }
      }
    } catch (e) {
      if (!mounted || current != session) return;
      if (e is ApiException && e.status == 401) {
        logout();
        setState(() => error = friendlyError(e));
      } else {
        setState(() => offline = true);
        if (!background) rethrow;
      }
    } finally {
      if (current == session) refreshing = false;
    }
  }

  Future<void> authenticate(
    String username,
    String password,
    String? fullName,
  ) => action(() async {
    if (fullName != null) {
      await api.call(
        8000,
        '/auth/register',
        method: 'POST',
        body: {
          'username': username,
          'password': password,
          'full_name': fullName,
        },
      );
      toast('Tài khoản đã được tạo. Chào mừng bạn đến Bếp Nhà!');
    }
    final data = await api.call(
      8000,
      '/auth/login',
      method: 'POST',
      body: {'username': username, 'password': password},
    );
    if (!mounted) return;
    api.token = data['access_token'];
    timer?.cancel();
    setState(() {
      role = data['role'];
      accountUsername = data['username'] ?? username;
      displayName = data['full_name'] ?? fullName ?? username;
      page = 0;
      session++;
    });
    timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => refresh(background: true),
    );
    await refresh();
  });
  void logout() {
    timer?.cancel();
    setState(() {
      session++;
      role = '';
      entryPage = 'welcome';
      displayName = '';
      accountUsername = '';
      api.token = '';
      cart.clear();
      menu = [];
      orders = [];
      tables = [];
      tablesOffline = true;
      page = 0;
      table = 1;
      pendingKey = null;
      pendingBody = null;
      pendingMode = null;
      offline = false;
      refreshing = false;
      error = '';
      mode = 'NORMAL';
      duplicate = false;
      busy = false;
    });
  }

  Future<void> accountAction(Future<void> Function() work) async {
    if (busy) return;
    final current = session;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await work();
    } on ApiException catch (e) {
      if (mounted && current == session && e.status == 401) logout();
      rethrow;
    } finally {
      if (mounted && current == session) setState(() => busy = false);
    }
  }

  Future<void> saveProfile(String name) => accountAction(() async {
    final current = session;
    profileRevision++;
    final profile = await api.call(
      8000,
      '/auth/me',
      method: 'PATCH',
      body: {'full_name': name},
    );
    if (!mounted || current != session) return;
    setState(() => displayName = profile['full_name'] as String);
  });

  Future<void> changePassword(String currentPassword, String newPassword) =>
      accountAction(() async {
        await api.call(
          8000,
          '/auth/password',
          method: 'POST',
          body: {
            'current_password': currentPassword,
            'new_password': newPassword,
          },
        );
      });

  Future<void> requestLogout() async {
    if (busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất khỏi Bếp Nhà?'),
        content: Text(
          pendingKey != null
              ? 'Đơn vừa gửi có thể vẫn đang xử lý. Hãy kiểm tra đơn hàng sau khi đăng nhập lại. Giỏ món hiện tại sẽ được xóa.'
              : cart.isNotEmpty
              ? 'Giỏ món hiện tại sẽ được xóa. Các đơn đã gửi vẫn được lưu trong tài khoản.'
              : 'Bạn có thể đăng nhập lại để tiếp tục xem các đơn hàng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xác nhận đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) logout();
  }

  void changeQuantity(int id, int delta) {
    if (busy || pendingKey != null) return;
    final item = menu.firstWhere((m) => m['id'] == id);
    final next = (cart[id] ?? 0) + delta;
    if (delta > 0 && (next > item['available_quantity'] || next > 100)) return;
    setState(() {
      if (next <= 0) {
        cart.remove(id);
      } else {
        cart[id] = next;
      }
    });
  }

  Future<void> submit() => action(() async {
    if (cart.isEmpty) return;
    pendingKey ??= api.newKey();
    pendingMode ??= mode;
    pendingBody ??= {
      'table_number': table,
      'items': cart.entries
          .map((e) => {'item_id': e.key, 'quantity': e.value})
          .toList(),
    };
    Future<dynamic> send() => api.call(
      8002,
      '/orders',
      method: 'POST',
      body: pendingBody,
      headers: {'X-Idempotency-Key': pendingKey!, 'X-Mock-Mode': pendingMode!},
    );
    dynamic order;
    try {
      if (duplicate) {
        final responses = await Future.wait([send(), send()]);
        order = responses.first;
      } else {
        order = await send();
      }
    } on ApiException catch (e) {
      if (e.status == 400 ||
          e.status == 422 ||
          e.detail == 'Table is occupied' ||
          e.detail == 'Stock unavailable') {
        pendingKey = null;
        pendingBody = null;
        pendingMode = null;
        await refresh(background: false);
      }
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      cart.clear();
      pendingKey = null;
      pendingBody = null;
      pendingMode = null;
      page = 1;
      orders = [order, ...orders.where((o) => o['id'] != order['id'])];
    });
    toast(switch (order['status']) {
      'CONFIRMED' => 'Bếp đã nhận đơn. Cảm ơn bạn nhé!',
      'CANCELLED' =>
        'Thanh toán chưa thành công. Đơn đã hủy và hoàn lại suất ăn.',
      _ => 'Đơn đã được ghi nhận. Bạn có thể kiểm tra trạng thái thanh toán.',
    });
    await refresh();
  });
  Future<void> updateOrder(dynamic order, String actionName) async {
    if (busy) return;
    if (actionName == 'cancel' && order['status'] == 'CONFIRMED') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Bạn muốn hủy bữa này?'),
          content: const Text(
            'Bạn có thể hủy khi bếp chưa bắt đầu chế biến. Các suất ăn sẽ được hoàn lại vào kho. Bản demo chưa hỗ trợ hoàn tiền.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Giữ đơn'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận hủy'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await action(() async {
      final statusUpdate = ['PREPARING', 'COMPLETED'].contains(actionName);
      final data = await api.call(
        8002,
        '/orders/${order['id']}/${statusUpdate ? 'status' : actionName}',
        method: statusUpdate ? 'PATCH' : 'POST',
        body: statusUpdate ? {'status': actionName} : null,
      );
      if (!mounted) return;
      setState(
        () => orders = orders
            .map((o) => o['id'] == data['id'] ? data : o)
            .toList(),
      );
      toast(
        actionName == 'reconcile' && data['status'] == order['status']
            ? 'Chưa có kết quả mới. Bạn hãy kiểm tra lại sau ít giây.'
            : 'Đã cập nhật: ${statusLabel(data['status'])}.',
      );
      await refresh();
    });
    if (mounted && error.isNotEmpty) await refresh(background: true);
  }

  Future<void> saveStock(dynamic item, int value) => action(() async {
    await api.call(
      8001,
      '/menu/${item['id']}/stock',
      method: 'PATCH',
      body: {'available_quantity': value},
    );
    toast('Đã cập nhật ${dishName(item)}: $value suất.');
    await refresh();
  });
  Future<void> demoSettings() async {
    var selectedMode = mode, selectedDuplicate = duplicate;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AlertDialog(
          title: const Text('Trải nghiệm thanh toán'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Công cụ minh họa cho bản demo. Áp dụng cho đơn tiếp theo.',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
                const SizedBox(height: 22),
                DropdownButtonFormField<String>(
                  initialValue: selectedMode,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tình huống thanh toán',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'NORMAL',
                      child: Text('Thành công'),
                    ),
                    DropdownMenuItem(
                      value: 'FAIL',
                      child: Text('Thanh toán thất bại'),
                    ),
                    DropdownMenuItem(
                      value: 'TIMEOUT',
                      child: Text('Chậm phản hồi'),
                    ),
                  ],
                  onChanged: (value) => change(() => selectedMode = value!),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Gửi đơn hai lần',
                    style: TextStyle(fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Kiểm tra hệ thống chỉ tạo một đơn.',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: selectedDuplicate,
                  onChanged: (value) => change(() => selectedDuplicate = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      ),
    );
    if (save == true && mounted) {
      setState(() {
        mode = selectedMode;
        duplicate = selectedDuplicate;
      });
    }
  }

  Widget navItem(
    int index,
    IconData icon,
    String label, {
    bool compact = false,
  }) {
    final selected = page == index;
    final count = index == 2 && !kitchen ? cartCount : 0;
    return Padding(
      key: index == 2 && !kitchen ? cartTarget : null,
      padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: busy ? null : () => setState(() => page = index),
        child: AnimatedContainer(
          duration: Duration(milliseconds: motionOff ? 0 : 220),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 14,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: selected ? brandRed : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: compact
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Badge(
                      isLabelVisible: count > 0,
                      label: Text('$count'),
                      backgroundColor: selected ? cream : brandRed,
                      textColor: selected ? brandRed : Colors.white,
                      child: Icon(
                        icon,
                        size: 22,
                        color: selected ? Colors.white : muted,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      label,
                      style: TextStyle(
                        color: selected ? Colors.white : muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 19,
                      color: selected ? Colors.white : muted,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: TextStyle(
                        color: selected ? Colors.white : muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white.withValues(alpha: .2)
                              : sand,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 11,
                            color: selected ? Colors.white : brandRed,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> navigation({bool compact = false}) => kitchen
      ? [
          navItem(0, Icons.soup_kitchen_outlined, 'Đơn bếp', compact: compact),
          navItem(
            1,
            Icons.inventory_2_outlined,
            'Kho suất ăn',
            compact: compact,
          ),
          navItem(
            2,
            Icons.table_restaurant_outlined,
            'Bàn ăn',
            compact: compact,
          ),
        ]
      : [
          navItem(
            0,
            Icons.restaurant_menu_rounded,
            'Thực đơn',
            compact: compact,
          ),
          navItem(1, Icons.receipt_long_outlined, 'Đơn hàng', compact: compact),
          navItem(2, Icons.shopping_bag_outlined, 'Giỏ món', compact: compact),
          navItem(
            4,
            Icons.table_restaurant_outlined,
            'Bàn ăn',
            compact: compact,
          ),
        ];
  Widget content() {
    if (role.isEmpty) {
      if (entryPage == 'welcome') {
        return WelcomeView(
          login: () => setState(() {
            entryPage = 'login';
            error = '';
          }),
          register: () => setState(() {
            entryPage = 'register';
            error = '';
          }),
        );
      }
      return AuthView(
        busy: busy,
        initialRegister: entryPage == 'register',
        authenticate: authenticate,
        back: () => setState(() {
          entryPage = 'welcome';
          error = '';
        }),
      );
    }
    if (busy && menu.isEmpty && orders.isEmpty && page != 3) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 20),
            Text(
              'Bếp đang chuẩn bị không gian cho bạn…',
              style: TextStyle(color: muted),
            ),
          ],
        ),
      );
    }
    if (page == 3) {
      return ProfileView(
        displayName: displayName,
        username: accountUsername,
        role: role,
        orders: orders,
        cartCount: cartCount,
        kitchen: kitchen,
        busy: busy,
        offline: offline,
        demoActive: mode != 'NORMAL' || duplicate,
        demoLocked: pendingKey != null,
        reduceMotion: reduceEffects,
        onReduceMotion: (value) => setState(() => reduceEffects = value),
        saveProfile: saveProfile,
        changePassword: changePassword,
        openMenu: () => setState(() => page = 0),
        openOrders: () => setState(() => page = kitchen ? 0 : 1),
        openCart: () => setState(() => page = 2),
        openStock: () => setState(() => page = 1),
        refresh: () => action(refresh),
        openDemo: demoSettings,
        logout: requestLogout,
      );
    }
    if (kitchen && page == 1) {
      return StockView(menu: menu, busy: busy, save: saveStock);
    }
    if (kitchen && page == 2 || !kitchen && page == 4) {
      return TablesView(
        tables: tables,
        selected: table,
        kitchen: kitchen,
        busy: busy || pendingKey != null,
        offline: tablesOffline || offline,
        select: (value) => setState(() {
          table = value;
          page = 2;
        }),
        update: updateTable,
        refresh: () => action(refresh),
      );
    }
    if (kitchen || page == 1) {
      return OrdersView(
        orders: orders,
        kitchen: kitchen,
        busy: busy,
        act: updateOrder,
        browse: () => setState(() => page = 0),
      );
    }
    if (page == 2) {
      return CartView(
        menu: menu,
        cart: cart,
        table: table,
        busy: busy,
        pending: pendingKey != null,
        selectTable: (v) => setState(() => table = v),
        changeQuantity: changeQuantity,
        browse: () => setState(() => page = 0),
        submit: submit,
        chooseTable: () => setState(() => page = 4),
        tableAvailable:
            !tablesOffline &&
            !offline &&
            tables.any((t) => t['number'] == table && t['can_order'] == true),
        tablesOffline: tablesOffline || offline,
      );
    }
    return FoodHome(
      menu: menu,
      cart: cart,
      changeQuantity: (id, delta) => changeQuantity(id, delta),
      disabled: busy || pendingKey != null,
      add: (id) => changeQuantity(id, 1),
      addWithOrigin: addToCart,
      checkout: () => setState(() => page = 2),
    );
  }

  void addToCart(int id, Offset origin) {
    final before = cart[id] ?? 0;
    changeQuantity(id, 1);
    if ((cart[id] ?? 0) <= before || motionOff) return;
    final target = cartTarget.currentContext?.findRenderObject();
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject();
    if (target is! RenderBox || overlayBox is! RenderBox) return;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => CartFlight(
        id: id,
        start: overlayBox.globalToLocal(origin),
        end: overlayBox.globalToLocal(
          target.localToGlobal(target.size.center(Offset.zero)),
        ),
        onComplete: () {
          cartFlights.remove(entry);
          entry.remove();
          entry.dispose();
        },
      ),
    );
    cartFlights.add(entry);
    overlay.insert(entry);
  }

  Future<void> updateTable(int number, String status) async {
    await action(() async {
      await api.call(
        8002,
        '/tables/$number',
        method: 'PATCH',
        body: {'status': status},
      );
      await refresh();
    });
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: motionOff),
    child: buildShell(context),
  );

  Widget buildShell(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1050;
    return Scaffold(
      appBar: role.isEmpty
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(86),
              child: SafeArea(
                bottom: false,
                child: Container(
                  decoration: const BoxDecoration(
                    color: cream,
                    border: Border(bottom: BorderSide(color: sand)),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: wide ? 32 : 18,
                          vertical: 16,
                        ),
                        child: Row(
                          children: [
                            if (MediaQuery.sizeOf(context).width < 600)
                              const Text(
                                'Bếp Nhà',
                                style: TextStyle(
                                  color: brandRed,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 22,
                                ),
                              )
                            else
                              const Brand(),
                            if (wide)
                              const Spacer()
                            else ...[
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  currentPageLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            if (wide) ...[...navigation(), const Spacer()],
                            if (wide)
                              IconButton(
                                tooltip: 'Làm mới',
                                onPressed: busy ? null : () => action(refresh),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 21,
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: IconButton(
                                key: const Key('profile-avatar'),
                                tooltip: 'Mở hồ sơ cá nhân',
                                onPressed: busy
                                    ? null
                                    : () => setState(() => page = 3),
                                icon: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: page == 3 ? brandRed : sand,
                                  child: Icon(
                                    kitchen
                                        ? Icons.soup_kitchen_outlined
                                        : Icons.person_outline,
                                    color: page == 3 ? Colors.white : brandRed,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Tài khoản và tùy chọn',
                              enabled: !busy,
                              icon: const Icon(Icons.more_horiz_rounded),
                              onSelected: (value) {
                                if (value == 'profile') {
                                  setState(() => page = 3);
                                }
                                if (value == 'logout') requestLogout();
                                if (value == 'demo') demoSettings();
                                if (value == 'refresh') action(refresh);
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem<String>(
                                  enabled: false,
                                  child: Text(
                                    '${kitchen ? 'Bếp' : 'Khách'} • $displayName',
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'profile',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.person_outline_rounded,
                                        size: 19,
                                      ),
                                      SizedBox(width: 10),
                                      Text('Hồ sơ cá nhân'),
                                    ],
                                  ),
                                ),
                                if (!wide)
                                  const PopupMenuItem(
                                    value: 'refresh',
                                    child: Text('Làm mới dữ liệu'),
                                  ),
                                if (!kitchen)
                                  PopupMenuItem(
                                    value: 'demo',
                                    enabled: pendingKey == null,
                                    child: const Text('Tùy chọn demo'),
                                  ),
                                const PopupMenuItem(
                                  value: 'logout',
                                  child: Text('Đăng xuất'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: Column(
        children: [
          SizedBox(
            height: 3,
            child: busy
                ? const LinearProgressIndicator(minHeight: 3)
                : const SizedBox.shrink(),
          ),
          if (error.isNotEmpty || offline)
            Container(
              width: double.infinity,
              color: const Color(0xfff9e8df),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: brandRed,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      error.isNotEmpty
                          ? error
                          : 'Kết nối đang gián đoạn. Dữ liệu có thể chưa được cập nhật.',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (role.isNotEmpty)
                    TextButton(
                      onPressed: busy ? null : () => action(refresh),
                      child: const Text('Thử lại'),
                    ),
                  if (error.isNotEmpty)
                    IconButton(
                      tooltip: 'Đóng thông báo',
                      onPressed: () => setState(() => error = ''),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                ],
              ),
            ),
          if (role == 'CUSTOMER' && (mode != 'NORMAL' || duplicate))
            Container(
              width: double.infinity,
              color: sand,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                'Demo: ${mode == 'FAIL'
                    ? 'thanh toán thất bại'
                    : mode == 'TIMEOUT'
                    ? 'chậm phản hồi'
                    : 'thanh toán thành công'}${duplicate ? ' • gửi đơn hai lần' : ''}',
                style: const TextStyle(fontSize: 11, color: brandRed),
              ),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: motionOff ? 0 : 240),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, .025),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey(
                  '$role-$page-$entryPage-${page != 3 && busy && menu.isEmpty && role.isNotEmpty}',
                ),
                child: content(),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: role.isNotEmpty && !wide
          ? Container(
              decoration: const BoxDecoration(
                color: cream,
                border: Border(top: BorderSide(color: sand)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: navigation(compact: true),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
