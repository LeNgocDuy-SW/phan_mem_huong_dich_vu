import 'package:flutter/material.dart';
import 'api_client.dart';
import 'entry_widgets.dart';
import 'ui_kit.dart';

class ProfileView extends StatefulWidget {
  final String displayName, username, role;
  final List<dynamic> orders;
  final int cartCount;
  final bool kitchen, busy, offline, demoActive, demoLocked, reduceMotion;
  final VoidCallback openMenu, openOrders, openCart, openStock;
  final VoidCallback refresh, openDemo, logout;
  final ValueChanged<bool> onReduceMotion;
  final Future<void> Function(String) saveProfile;
  final Future<void> Function(String, String) changePassword;

  const ProfileView({
    super.key,
    required this.displayName,
    required this.username,
    required this.role,
    required this.orders,
    required this.cartCount,
    required this.kitchen,
    required this.busy,
    required this.offline,
    required this.demoActive,
    required this.demoLocked,
    required this.reduceMotion,
    required this.onReduceMotion,
    required this.saveProfile,
    required this.changePassword,
    required this.openMenu,
    required this.openOrders,
    required this.openCart,
    required this.openStock,
    required this.refresh,
    required this.openDemo,
    required this.logout,
  });

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final nameForm = GlobalKey<FormState>(),
      passwordForm = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.displayName);
  final currentPassword = TextEditingController(),
      newPassword = TextEditingController(),
      confirmation = TextEditingController();
  bool showPasswords = false, savingName = false, changingPassword = false;
  String nameMessage = '', passwordMessage = '';
  bool nameSuccess = false, passwordSuccess = false;
  bool get locked => widget.busy || savingName || changingPassword;

  @override
  void didUpdateWidget(covariant ProfileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.displayName != widget.displayName &&
        (name.text == oldWidget.displayName || savingName)) {
      name.text = widget.displayName;
    }
  }

  @override
  void dispose() {
    name.dispose();
    currentPassword.dispose();
    newPassword.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> saveName() async {
    if (locked || !nameForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      savingName = true;
      nameMessage = '';
    });
    try {
      await widget.saveProfile(name.text.trim());
      if (mounted) {
        setState(() {
          nameSuccess = true;
          nameMessage = 'Thông tin đã được lưu.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          nameSuccess = false;
          nameMessage = friendlyError(error);
        });
      }
    } finally {
      if (mounted) setState(() => savingName = false);
    }
  }

  Future<void> savePassword() async {
    if (locked || !passwordForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      changingPassword = true;
      passwordMessage = '';
    });
    try {
      await widget.changePassword(currentPassword.text, newPassword.text);
      if (!mounted) return;
      passwordForm.currentState?.reset();
      currentPassword.clear();
      newPassword.clear();
      confirmation.clear();
      setState(() {
        showPasswords = false;
        passwordSuccess = true;
        passwordMessage = 'Mật khẩu đã được cập nhật.';
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          passwordSuccess = false;
          passwordMessage = friendlyError(error);
        });
      }
    } finally {
      if (mounted) setState(() => changingPassword = false);
    }
  }

  Widget message(String text, bool success) => text.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  success ? Icons.check_circle_outline : Icons.info_outline,
                  color: success ? leaf : brandRed,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      color: success ? leaf : brandRed,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

  Widget sectionTitle(String title, String detail, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: brandRed),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(detail, style: const TextStyle(color: muted, fontSize: 14)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget namePanel() => Surface(
    child: Form(
      key: nameForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionTitle(
            'Thông tin tài khoản',
            'Họ tên này sẽ hiển thị khi bạn đăng nhập.',
            Icons.badge_outlined,
          ),
          const Text(
            'Tên đăng nhập',
            style: TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 6),
          SelectableText(
            widget.username,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('profile-name'),
            controller: name,
            enabled: !locked,
            maxLength: 100,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(
              labelText: 'Họ và tên',
              errorMaxLines: 3,
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Vui lòng nhập họ tên.'
                : (value ?? '').trim().length > 100
                ? 'Họ tên tối đa 100 ký tự.'
                : null,
            onChanged: (_) => setState(() => nameMessage = ''),
            onFieldSubmitted: (_) => saveName(),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Tactile(
              child: FilledButton.icon(
                key: const Key('profile-save'),
                onPressed: locked || name.text.trim() == widget.displayName
                    ? null
                    : saveName,
                icon: Icon(
                  savingName
                      ? Icons.hourglass_top_rounded
                      : Icons.check_rounded,
                  size: 19,
                ),
                label: Text(savingName ? 'Đang lưu…' : 'Lưu thông tin'),
              ),
            ),
          ),
          message(nameMessage, nameSuccess),
        ],
      ),
    ),
  );

  Widget passwordField(
    String label,
    String keyName,
    TextEditingController controller, {
    bool last = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: TextFormField(
      key: Key(keyName),
      controller: controller,
      enabled: !locked,
      obscureText: !showPasswords,
      enableSuggestions: false,
      autocorrect: false,
      autofillHints: [
        controller == currentPassword
            ? AutofillHints.password
            : AutofillHints.newPassword,
      ],
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        errorMaxLines: 3,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
      ),
      validator: (value) {
        if (value == null || value.length < 3 || value.length > 200) {
          return '$label cần từ 3 đến 200 ký tự.';
        }
        if (controller == confirmation && value != newPassword.text) {
          return 'Mật khẩu nhập lại chưa khớp.';
        }
        if (controller == newPassword && value == currentPassword.text) {
          return 'Mật khẩu mới cần khác mật khẩu hiện tại.';
        }
        return null;
      },
      onChanged: (_) {
        if (passwordMessage.isNotEmpty) setState(() => passwordMessage = '');
      },
      onFieldSubmitted: last ? (_) => savePassword() : null,
    ),
  );

  Widget passwordPanel() => Surface(
    child: Form(
      key: passwordForm,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            sectionTitle(
              'Đổi mật khẩu',
              'Dùng mật khẩu mới cho những lần đăng nhập tiếp theo.',
              Icons.shield_outlined,
            ),
            passwordField(
              'Mật khẩu hiện tại',
              'profile-current-password',
              currentPassword,
            ),
            passwordField('Mật khẩu mới', 'profile-new-password', newPassword),
            passwordField(
              'Nhập lại mật khẩu mới',
              'profile-confirm-password',
              confirmation,
              last: true,
            ),
            Material(
              color: Colors.transparent,
              child: CheckboxListTile(
                value: showPasswords,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: locked
                    ? null
                    : (value) => setState(() => showPasswords = value!),
                title: const Text(
                  'Hiện mật khẩu',
                  style: TextStyle(fontSize: 14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Tactile(
                child: OutlinedButton.icon(
                  key: const Key('profile-password-save'),
                  onPressed: locked ? null : savePassword,
                  icon: const Icon(Icons.lock_reset_rounded, size: 19),
                  label: Text(
                    changingPassword ? 'Đang cập nhật…' : 'Cập nhật mật khẩu',
                  ),
                ),
              ),
            ),
            message(passwordMessage, passwordSuccess),
          ],
        ),
      ),
    ),
  );

  Widget quickAction(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap, {
    bool enabled = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: HoverCard(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: sand),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 8,
          ),
          enabled: !locked && enabled,
          leading: Icon(icon, color: brandRed),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          trailing: const Icon(Icons.arrow_forward_rounded, size: 18),
          onTap: onTap,
        ),
      ),
    ),
  );

  Widget shortcuts() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          'Truy cập nhanh',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      quickAction(
        widget.kitchen
            ? Icons.soup_kitchen_outlined
            : Icons.restaurant_menu_rounded,
        widget.kitchen ? 'Mở đơn bếp' : 'Mở thực đơn',
        widget.kitchen
            ? 'Tiếp nhận và chế biến đơn'
            : 'Chọn món cho bữa ăn của bạn',
        widget.kitchen ? widget.openOrders : widget.openMenu,
      ),
      quickAction(
        widget.kitchen
            ? Icons.inventory_2_outlined
            : Icons.receipt_long_outlined,
        widget.kitchen ? 'Quản lý kho suất ăn' : 'Xem đơn hàng',
        widget.kitchen
            ? 'Cập nhật số suất còn lại'
            : 'Theo dõi trạng thái và thanh toán',
        widget.kitchen ? widget.openStock : widget.openOrders,
      ),
      if (!widget.kitchen) ...[
        quickAction(
          Icons.shopping_bag_outlined,
          'Giỏ món',
          widget.cartCount == 0
              ? 'Chưa có món nào trong giỏ'
              : '${widget.cartCount} phần đang chờ đặt',
          widget.openCart,
        ),
        quickAction(
          Icons.tune_rounded,
          'Tùy chọn demo',
          widget.demoLocked
              ? 'Đang chờ kết quả đơn đã gửi'
              : widget.demoActive
              ? 'Đang bật tình huống thanh toán'
              : 'Thử các tình huống thanh toán',
          widget.openDemo,
          enabled: !widget.demoLocked,
        ),
      ],
      const SizedBox(height: 14),
      Surface(
        color: const Color(0xfff3ede3),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: Colors.transparent,
              child: SwitchListTile.adaptive(
                key: const Key('profile-reduce-motion'),
                value: widget.reduceMotion,
                contentPadding: EdgeInsets.zero,
                onChanged: widget.onReduceMotion,
                title: const Text(
                  'Giảm chuyển động',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
                subtitle: const Text(
                  'Tắt hiệu ứng chuyển cảnh trong ứng dụng.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ),
            const Divider(height: 24),
            OutlinedButton.icon(
              key: const Key('profile-logout'),
              onPressed: locked ? null : widget.logout,
              icon: const Icon(Icons.logout_rounded, size: 19),
              label: const Text('Đăng xuất'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      const Text(
        'Bản demo dùng thanh toán mô phỏng. Không phát sinh giao dịch tiền thật.',
        style: TextStyle(fontSize: 13, color: muted),
      ),
    ],
  );

  Widget activity() {
    final active = widget.orders
        .where((o) => !['CANCELLED', 'COMPLETED'].contains(o['status']))
        .length;
    final completed = widget.orders
        .where((o) => o['status'] == 'COMPLETED')
        .length;
    final cancelled = widget.orders
        .where((o) => o['status'] == 'CANCELLED')
        .length;
    return Surface(
      color: const Color(0xfff3ede3),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          for (final item in [
            ('$active', 'Đang phục vụ'),
            ('$completed', 'Hoàn thành'),
            ('$cancelled', 'Đã hủy'),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.$1,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.$2,
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    final initials = words.isEmpty
        ? 'BN'
        : words.length == 1
        ? words.first.characters.take(2).toString().toUpperCase()
        : '${words.first.characters.first}${words.last.characters.first}'
              .toUpperCase();
    final compact = MediaQuery.sizeOf(context).width < 600;
    return PageBody(
      children: [
        PageHeading(
          eyebrow: 'Tài khoản Bếp Nhà',
          title: 'Hồ sơ cá nhân',
          subtitle: widget.kitchen
              ? 'Thông tin tài khoản và công việc của bếp.'
              : 'Thông tin tài khoản và các bữa ăn của bạn.',
          trailing: IconButton(
            tooltip: 'Làm mới hồ sơ',
            onPressed: locked ? null : widget.refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        Entrance(
          child: Container(
            padding: EdgeInsets.all(compact ? 22 : 32),
            decoration: BoxDecoration(
              color: brandRed,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: compact ? 28 : 36,
                  backgroundColor: Colors.white.withValues(alpha: .16),
                  child: Text(
                    initials,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 20 : 26,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.displayName,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 24 : 32,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          Text(
                            widget.kitchen
                                ? 'Tài khoản bếp'
                                : 'Tài khoản khách hàng',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.offline
                                    ? Icons.cloud_off_outlined
                                    : Icons.check_circle_outline_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                widget.offline
                                    ? 'Chưa kết nối'
                                    : 'Đã đăng nhập',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        activity(),
        const SizedBox(height: 32),
        LayoutBuilder(
          builder: (context, box) {
            final forms = Column(
              children: [
                namePanel(),
                const SizedBox(height: 20),
                passwordPanel(),
              ],
            );
            if (box.maxWidth < 860) {
              return Column(
                children: [forms, const SizedBox(height: 28), shortcuts()],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: forms),
                const SizedBox(width: 24),
                Expanded(flex: 2, child: shortcuts()),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
