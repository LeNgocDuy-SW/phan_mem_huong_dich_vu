import 'package:flutter/material.dart';

const brandRed = Color(0xffa51d30);
const ink = Color(0xff30251f);
const muted = Color(0xff716358);
const cream = Color(0xfffaf6ee);
const sand = Color(0xffefe7da);
const leaf = Color(0xff47745a);

ThemeData restaurantTheme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'BepSans',
  colorScheme: const ColorScheme.light(
    primary: brandRed,
    onPrimary: Colors.white,
    primaryContainer: Color(0xfff4dfe1),
    onPrimaryContainer: Color(0xff5b0d18),
    secondary: leaf,
    onSecondary: Colors.white,
    secondaryContainer: Color(0xffe0eee3),
    onSecondaryContainer: Color(0xff163c26),
    surface: cream,
    onSurface: ink,
    surfaceContainerHighest: Color(0xfff3ede3),
    outline: Color(0xffddcfc0),
    error: Color(0xffb3261e),
    onError: Colors.white,
  ),
  scaffoldBackgroundColor: cream,
  textTheme: const TextTheme(
    headlineLarge: TextStyle(
      fontSize: 38,
      height: 1.13,
      fontWeight: FontWeight.w500,
      color: ink,
      letterSpacing: 0,
    ),
    headlineMedium: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w500,
      color: ink,
      letterSpacing: 0,
    ),
    titleLarge: TextStyle(
      fontSize: 21,
      fontWeight: FontWeight.w700,
      color: ink,
    ),
    bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: ink),
    bodySmall: TextStyle(fontSize: 12, height: 1.5, color: muted),
  ),
  dividerColor: sand,
  appBarTheme: const AppBarTheme(
    backgroundColor: cream,
    foregroundColor: ink,
    surfaceTintColor: Colors.transparent,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xfff3ede3),
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: sand),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: brandRed, width: 1.5),
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: brandRed,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 52),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: const TextStyle(
        fontFamily: 'BepSans',
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: brandRed,
      minimumSize: const Size(0, 48),
      side: const BorderSide(color: Color(0xffddc6bd)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  ),
  chipTheme: ChipThemeData(
    side: BorderSide.none,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: ink,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: cream,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: brandRed,
    linearTrackColor: sand,
  ),
);

String money(num n) =>
    '${n.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')} đ';

// Presentation metadata for the six dishes supplied by this demo's inventory.
const dishNames = {
  1: 'Phở bò',
  2: 'Cơm tấm',
  3: 'Burger bò',
  4: 'Khoai tây chiên',
  5: 'Trà đào',
  6: 'Kem vani',
};
const dishDescriptions = {
  1: 'Nước dùng đậm đà, thơm hương quế hồi.',
  2: 'Một phần cơm, trọn vị thân quen.',
  3: 'Bò mọng nước, bánh mềm thơm lừng.',
  4: 'Vàng giòn bên ngoài, mềm ngon bên trong.',
  5: 'Thanh mát vị trà, ngọt ngào hương đào.',
  6: 'Mềm mịn vị sữa, ngọt dịu hương vani.',
};
const dishPhotos = {
  1: 'photo-1569718212165-3a8278d5f624',
  2: 'photo-1512621776951-a57141f2eefd',
  3: 'photo-1568901346375-23c9450c58cd',
  4: 'photo-1573080496219-bb080dd4f877',
  5: 'photo-1556679343-c7306c1976bc',
  6: 'photo-1563805042-7684c019e1cb',
};
String dishName(dynamic item) {
  final name = (item['name'] ?? item['item_name'] ?? '').toString();
  return name.contains('?') || name.isEmpty
      ? dishNames[item['id'] ?? item['item_id']] ?? 'Món ăn'
      : name;
}

String dishCategory(dynamic item) => switch (item['id']) {
  3 => 'Burger',
  4 => 'Ăn kèm',
  5 => 'Đồ uống',
  6 => 'Tráng miệng',
  _ => 'Món chính',
};
String searchable(String value) {
  var result = value.toLowerCase();
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  groups.forEach((letter, chars) {
    for (final char in chars.split('')) {
      result = result.replaceAll(char, letter);
    }
  });
  return result;
}

class Brand extends StatelessWidget {
  final bool light;
  const Brand({super.key, this.light = false});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 43,
        height: 43,
        decoration: BoxDecoration(
          color: light ? Colors.white.withValues(alpha: .16) : brandRed,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(
          Icons.ramen_dining_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
      const SizedBox(width: 10),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Bếp Nhà',
            style: TextStyle(
              color: light ? Colors.white : brandRed,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
          Text(
            'VỊ NGON • TRỌN KHOẢNH KHẮC',
            style: TextStyle(
              color: light ? Colors.white70 : muted,
              fontSize: 7,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    ],
  );
}

class Surface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.color = Colors.white,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: sand),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  const PageBody({super.key, required this.children});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Padding(
          padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width < 600 ? 18 : 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

class PageHeading extends StatelessWidget {
  final String eyebrow, title, subtitle;
  final Widget? trailing;
  const PageHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow.toUpperCase(),
                style: const TextStyle(
                  color: brandRed,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 8),
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text(subtitle, style: const TextStyle(color: muted)),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class Reveal extends StatelessWidget {
  final Widget child;
  const Reveal({super.key, required this.child});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 480,
    ),
    curve: Curves.easeOutCubic,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, 18 * (1 - value)),
        child: child,
      ),
    ),
    child: child,
  );
}

class HoverCard extends StatefulWidget {
  final Widget child;
  const HoverCard({super.key, required this.child});
  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool hovering = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hovering = true),
    onExit: (_) => setState(() => hovering = false),
    child: AnimatedContainer(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200,
      ),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(
        0,
        hovering && !MediaQuery.disableAnimationsOf(context) ? -2 : 0,
        0,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: brandRed.withValues(alpha: hovering ? .10 : .025),
            blurRadius: hovering ? 26 : 8,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: widget.child,
    ),
  );
}

class FoodPhoto extends StatelessWidget {
  final int id;
  final double? height;
  const FoodPhoto({super.key, required this.id, this.height});
  @override
  Widget build(BuildContext context) => Image.network(
    'https://images.unsplash.com/${dishPhotos[id] ?? dishPhotos[3]}?w=900&q=80&fit=crop',
    width: double.infinity,
    height: height,
    fit: BoxFit.cover,
    semanticLabel: dishNames[id],
    frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
      if (wasSynchronouslyLoaded || frame != null) return child;
      return FoodPhotoLoading(height: height);
    },
    errorBuilder: (_, error, stack) =>
        FoodPhotoFallback(id: id, height: height),
  );
}

class FoodPhotoLoading extends StatelessWidget {
  final double? height;
  const FoodPhotoLoading({super.key, this.height});
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    color: const Color(0xfff0e9dc),
    alignment: Alignment.center,
    child: Semantics(
      label: 'Đang tải ảnh món ăn',
      child: const Icon(
        Icons.restaurant_menu_rounded,
        color: brandRed,
        size: 26,
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Surface(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: const BoxDecoration(
              color: cream,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 42, color: brandRed),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: const TextStyle(color: muted),
            textAlign: TextAlign.center,
          ),
          if (action case final action?) ...[
            const SizedBox(height: 22),
            action,
          ],
        ],
      ),
    ),
  );
}

class QuantityControl extends StatelessWidget {
  final int value;
  final VoidCallback? minus, plus;
  const QuantityControl({
    super.key,
    required this.value,
    this.minus,
    this.plus,
  });
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: cream,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: sand),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Giảm số lượng',
          onPressed: minus,
          icon: const Icon(Icons.remove, size: 18),
        ),
        SizedBox(
          width: 24,
          child: AnimatedSwitcher(
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
            ),
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Text(
              '$value',
              key: ValueKey(value),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Tăng số lượng',
          onPressed: plus,
          icon: const Icon(Icons.add, size: 18, color: brandRed),
        ),
      ],
    ),
  );
}

String statusLabel(String status) => switch (status) {
  'PENDING' => 'Đang tiếp nhận',
  'INVENTORY_UNKNOWN' => 'Chờ xác minh kho',
  'CONFIRMED' => 'Đã xác nhận',
  'PREPARING' => 'Đang chế biến',
  'COMPLETED' => 'Hoàn thành',
  'CANCELLED' => 'Đã hủy',
  'PAYMENT_UNKNOWN' => 'Chờ xác minh',
  'COMPENSATION_PENDING' => 'Đang xử lý',
  'CANCELLING' => 'Đang hủy',
  _ => 'Chờ xác nhận',
};
Color statusColor(String status) => switch (status) {
  'CONFIRMED' || 'COMPLETED' => leaf,
  'CANCELLED' => muted,
  _ => const Color(0xffb27b28),
};

class StatusPill extends StatelessWidget {
  final String status;
  const StatusPill(this.status, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: statusColor(status).withValues(alpha: .10),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: statusColor(status),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          statusLabel(status),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: statusColor(status),
          ),
        ),
      ],
    ),
  );
}

/// An editorial menu tile when the external photograph is unavailable.
/// It conveys the dish name without pretending to be a product photograph.
class FoodPhotoFallback extends StatelessWidget {
  final int id;
  final double? height;
  const FoodPhotoFallback({super.key, required this.id, this.height});
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    color: const Color(0xffeae0cd),
    child: LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 150 || box.maxHeight < 100) {
          return Center(
            child: Icon(
              Icons.restaurant_menu_rounded,
              color: brandRed.withValues(alpha: .65),
              size: 30,
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Bếp Nhà',
                style: TextStyle(
                  color: brandRed,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Text(
                dishNames[id] ?? 'Thực đơn',
                style: TextStyle(
                  color: brandRed,
                  fontSize: box.maxWidth > 400 ? 56 : 32,
                  height: 1.1,
                  letterSpacing: 0,
                ),
              ),
              if (box.maxHeight > 260) ...[
                const SizedBox(height: 24),
                const Divider(color: Color(0xffcdbca1)),
                const SizedBox(height: 12),
                const Text(
                  'Chọn món. Gửi đến bếp.',
                  style: TextStyle(color: muted, fontSize: 14),
                ),
              ],
              const Spacer(),
              Align(
                alignment: Alignment.bottomRight,
                child: Icon(
                  Icons.restaurant_rounded,
                  color: brandRed.withValues(alpha: .25),
                  size: box.maxHeight > 260 ? 60 : 22,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
