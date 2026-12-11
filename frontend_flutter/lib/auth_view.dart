import 'package:flutter/material.dart';
import 'entry_widgets.dart';
import 'ui_kit.dart';

class AuthView extends StatefulWidget {
  final bool busy, initialRegister;
  final VoidCallback back;
  final Future<void> Function(
    String username,
    String password,
    String? fullName,
  )
  authenticate;
  const AuthView({
    super.key,
    required this.busy,
    required this.authenticate,
    required this.back,
    this.initialRegister = false,
  });
  @override
  State<AuthView> createState() => _AuthViewState();
}

class _AuthViewState extends State<AuthView> {
  final form = GlobalKey<FormState>();
  final username = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      confirmation = TextEditingController();
  late bool register = widget.initialRegister;
  bool showPassword = false;
  @override
  void dispose() {
    username.dispose();
    password.dispose();
    name.dispose();
    confirmation.dispose();
    super.dispose();
  }

  void changeMode(bool value) {
    if (widget.busy) return;
    FocusScope.of(context).unfocus();
    form.currentState?.reset();
    setState(() {
      register = value;
      showPassword = false;
    });
  }

  void submit() {
    if (!widget.busy && form.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      widget.authenticate(
        username.text.trim(),
        password.text,
        register ? name.text.trim() : null,
      );
    }
  }

  Widget label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
  );
  Widget formPanel() => AutofillGroup(
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              for (final mode in [false, true])
                Expanded(
                  child: Semantics(
                    selected: register == mode,
                    child: TextButton(
                      key: Key(mode ? 'auth-register-tab' : 'auth-login-tab'),
                      onPressed: widget.busy ? null : () => changeMode(mode),
                      style: TextButton.styleFrom(
                        foregroundColor: register == mode ? brandRed : muted,
                        shape: const RoundedRectangleBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        side: BorderSide.none,
                      ),
                      child: Column(
                        children: [
                          Text(
                            mode ? 'Đăng ký' : 'Đăng nhập',
                            style: const TextStyle(fontSize: 16),
                          ),
                          const SizedBox(height: 12),
                          AnimatedContainer(
                            duration: Duration(
                              milliseconds:
                                  MediaQuery.disableAnimationsOf(context)
                                  ? 0
                                  : 180,
                            ),
                            height: 2,
                            color: register == mode ? brandRed : sand,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          AnimatedSwitcher(
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 220,
            ),
            child: Align(
              key: ValueKey(register),
              alignment: Alignment.centerLeft,
              child: Semantics(
                header: true,
                child: Text(
                  register ? 'Tạo tài khoản\nBếp Nhà.' : 'Đăng nhập\nBếp Nhà.',
                  style: displayStyle(38),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            register
                ? 'Lưu đơn hàng và bắt đầu chọn món bạn thích.'
                : 'Tiếp tục chọn món và theo dõi đơn của bạn.',
            style: const TextStyle(fontSize: 15, color: muted),
          ),
          const SizedBox(height: 28),
          if (register) ...[
            label('Họ và tên'),
            TextFormField(
              key: const Key('auth-name'),
              controller: name,
              enabled: !widget.busy,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(
                hintText: 'Nhập họ và tên',
                prefixIcon: Icon(Icons.badge_outlined, size: 20),
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty || (v ?? '').trim().length > 100
                  ? 'Nhập họ tên từ 1 đến 100 ký tự.'
                  : null,
            ),
            const SizedBox(height: 18),
          ],
          label('Tên đăng nhập'),
          TextFormField(
            key: const Key('auth-username'),
            controller: username,
            enabled: !widget.busy,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(
              hintText: 'Nhập tên đăng nhập',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
            ),
            validator: (v) =>
                (v ?? '').trim().length < 3 || (v ?? '').trim().length > 60
                ? 'Tên đăng nhập cần từ 3 đến 60 ký tự.'
                : null,
          ),
          const SizedBox(height: 18),
          label('Mật khẩu'),
          TextFormField(
            key: const Key('auth-password'),
            controller: password,
            enabled: !widget.busy,
            obscureText: !showPassword,
            textInputAction: register
                ? TextInputAction.next
                : TextInputAction.done,
            autofillHints: [
              register ? AutofillHints.newPassword : AutofillHints.password,
            ],
            onFieldSubmitted: (_) {
              if (!register) submit();
            },
            decoration: InputDecoration(
              hintText: 'Nhập mật khẩu',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
              suffixIcon: IconButton(
                tooltip: showPassword ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
                onPressed: () => setState(() => showPassword = !showPassword),
                icon: Icon(
                  showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
              ),
            ),
            validator: (v) => (v ?? '').length < 3 || (v ?? '').length > 200
                ? 'Mật khẩu cần từ 3 đến 200 ký tự.'
                : null,
          ),
          if (register) ...[
            const SizedBox(height: 18),
            label('Nhập lại mật khẩu'),
            TextFormField(
              key: const Key('auth-confirm'),
              controller: confirmation,
              enabled: !widget.busy,
              obscureText: !showPassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => submit(),
              decoration: const InputDecoration(
                hintText: 'Nhập lại mật khẩu',
                prefixIcon: Icon(Icons.lock_reset_rounded, size: 20),
              ),
              validator: (v) => v != password.text || (v ?? '').isEmpty
                  ? 'Mật khẩu nhập lại chưa khớp.'
                  : null,
            ),
          ],
          const SizedBox(height: 28),
          Tactile(
            child: FilledButton(
              key: const Key('auth-submit'),
              onPressed: widget.busy ? null : submit,
              child: widget.busy
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 12),
                        Text('Đang xử lý…'),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            register ? 'Tạo tài khoản' : 'Vào Bếp Nhà',
                          ),
                        ),
                        const Icon(Icons.arrow_forward_rounded, size: 20),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock_outline, size: 15, color: muted),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  register
                      ? 'Tài khoản mới dành cho khách hàng.'
                      : 'Mật khẩu được ẩn khi bạn nhập.',
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              ),
            ],
          ),
          if (!register) ...[
            const SizedBox(height: 28),
            const Row(
              children: [
                Expanded(child: Divider()),
                Flexible(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Tài khoản trải nghiệm',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                ),
                Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final account in [
                  ('Khách hàng', 'customer1', Icons.restaurant_menu),
                  ('Đầu bếp', 'kitchen1', Icons.soup_kitchen_outlined),
                ])
                  OutlinedButton.icon(
                    onPressed: widget.busy
                        ? null
                        : () {
                            username.text = account.$2;
                            password.text = '123';
                          },
                    icon: Icon(account.$3, size: 18),
                    label: Text(account.$1),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 1000;
      return SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Padding(
                padding: EdgeInsets.all(constraints.maxWidth < 600 ? 20 : 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    EntryHeader(back: widget.busy ? null : widget.back),
                    const SizedBox(height: 32),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Entrance(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  28,
                                  0,
                                  56,
                                  32,
                                ),
                                child: formPanel(),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Entrance(
                              order: 2,
                              child: SizedBox(
                                height: register ? 820 : 740,
                                child: EntryStory(register: register),
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Entrance(child: formPanel()),
                        ),
                      ),
                    const SizedBox(height: 32),
                    const Text(
                      'Bếp Nhà · Đặt món và theo dõi đơn tại bàn',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
