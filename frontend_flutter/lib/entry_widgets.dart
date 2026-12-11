import 'package:flutter/material.dart';
import 'ui_kit.dart';

/// A finite entrance. Reduced motion keeps the final composition visible.
class Entrance extends StatelessWidget {
  final Widget child;
  final int order;
  const Entrance({super.key, required this.child, this.order = 0});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context)
          ? 0
          : 700 + order * 80,
    ),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (_, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, 16 * (1 - value)),
        child: child,
      ),
    ),
  );
}

/// Keeps the native button's semantics, keyboard action and focus indication.
class Tactile extends StatefulWidget {
  final Widget child;
  const Tactile({super.key, required this.child});
  @override
  State<Tactile> createState() => _TactileState();
}

class _TactileState extends State<Tactile> {
  bool hover = false, down = false;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() {
        hover = false;
        down = false;
      }),
      child: Listener(
        onPointerDown: (_) => setState(() => down = true),
        onPointerUp: (_) => setState(() => down = false),
        onPointerCancel: (_) => setState(() => down = false),
        child: AnimatedContainer(
          duration: Duration(
            milliseconds: reduce
                ? 0
                : down
                ? 90
                : 150,
          ),
          curve: Curves.easeOut,
          transformAlignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(
              0,
              reduce
                  ? 0
                  : down
                  ? 1
                  : hover
                  ? -2
                  : 0,
              0,
              1,
            )
            ..scaleByDouble(
              !reduce && down ? .985 : 1,
              !reduce && down ? .985 : 1,
              1,
              1,
            ),
          child: widget.child,
        ),
      ),
    );
  }
}

TextStyle displayStyle(double size, {Color color = ink}) => TextStyle(
  fontSize: size,
  height: 1.1,
  letterSpacing: 0,
  fontWeight: FontWeight.w500,
  color: color,
);

class EntryHeader extends StatelessWidget {
  final VoidCallback? back;
  final Widget? action;
  const EntryHeader({super.key, this.back, this.action});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (back != null) ...[
        IconButton(
          tooltip: 'Về trang chào mừng',
          onPressed: back,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: MediaQuery.sizeOf(context).width < 450
            ? const Text(
                'Bếp Nhà',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: brandRed,
                ),
              )
            : const Brand(),
      ),
      ?action,
    ],
  );
}

class EntryStory extends StatelessWidget {
  final bool register;
  const EntryStory({super.key, this.register = false});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(40),
    decoration: BoxDecoration(
      color: const Color(0xffeee6d8),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.restaurant_menu_rounded, size: 19, color: brandRed),
            SizedBox(width: 10),
            Text(
              'Bữa ăn tại Bếp Nhà',
              style: TextStyle(color: brandRed, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text(
          register
              ? 'Một tài khoản.\nCả thực đơn.'
              : 'Chọn món ngon.\nBếp lo phần còn lại.',
          style: displayStyle(42),
        ),
        const SizedBox(height: 16),
        Text(
          register
              ? 'Đặt món, xem đơn và theo dõi bếp trong cùng một nơi.'
              : 'Từ lúc bạn chọn món đến khi bếp hoàn thành, mọi bước đều có trong đơn hàng.',
          style: const TextStyle(color: muted, fontSize: 16, height: 1.7),
        ),
        const SizedBox(height: 32),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: const FoodPhoto(id: 1),
          ),
        ),
        const SizedBox(height: 28),
        const Row(
          children: [
            Icon(Icons.table_restaurant_outlined, size: 20, color: brandRed),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Chọn món · Chọn bàn · Theo dõi đơn',
                style: TextStyle(fontSize: 14, color: ink),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
