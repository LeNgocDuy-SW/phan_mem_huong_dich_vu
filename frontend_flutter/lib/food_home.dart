import 'package:flutter/material.dart';
import 'ui_kit.dart';
import 'entry_widgets.dart';
import 'food_detail.dart';

class FoodHome extends StatefulWidget {
  final List<dynamic> menu;
  final Map<int, int> cart;
  final void Function(int) add;
  final void Function(int, Offset)? addWithOrigin;

  /// Optional delta callback for the inline quantity control.
  /// It remains optional so existing callers keep the original API.
  final void Function(int, int)? changeQuantity;
  final VoidCallback checkout;
  final bool disabled;
  const FoodHome({
    super.key,
    required this.menu,
    required this.cart,
    required this.add,
    this.addWithOrigin,
    this.changeQuantity,
    required this.checkout,
    this.disabled = false,
  });
  @override
  State<FoodHome> createState() => _FoodHomeState();
}

class _FoodHomeState extends State<FoodHome> {
  String selected = 'Tất cả', query = '';
  final search = TextEditingController();
  final menuAnchor = GlobalKey();
  final detailRevision = ValueNotifier(0);

  @override
  void didUpdateWidget(covariant FoodHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) detailRevision.value++;
    });
  }

  Future<void> showDetails(int id) => showDialog<void>(
    context: context,
    barrierLabel: 'Đóng chi tiết món',
    animationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (dialogContext) => ValueListenableBuilder(
      valueListenable: detailRevision,
      builder: (_, revision, child) {
        final matches = widget.menu.where((m) => m['id'] == id);
        if (matches.isEmpty) {
          return AlertDialog(
            title: const Text('Món không còn trong thực đơn'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Đóng'),
              ),
            ],
          );
        }
        return FoodDetailDialog(
          dish: matches.first as Map,
          quantity: widget.cart[id] ?? 0,
          disabled: widget.disabled,
          add: (sourceContext) {
            add(id, sourceContext);
            Navigator.pop(dialogContext);
          },
        );
      },
    ),
  );

  void add(int id, BuildContext sourceContext) {
    final box = sourceContext.findRenderObject();
    if (widget.addWithOrigin != null && box is RenderBox && box.hasSize) {
      widget.addWithOrigin!(
        id,
        box.localToGlobal(box.size.center(Offset.zero)),
      );
    } else {
      widget.add(id);
    }
  }

  @override
  void dispose() {
    detailRevision.dispose();
    search.dispose();
    super.dispose();
  }

  void browse() => Scrollable.ensureVisible(
    menuAnchor.currentContext!,
    duration: Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 500,
    ),
    curve: Curves.easeInOutCubic,
  );
  @override
  Widget build(BuildContext context) {
    final available = widget.menu
        .where((item) => (item['available_quantity'] as int) > 0)
        .length;
    final filtered = widget.menu
        .where(
          (m) =>
              (selected == 'Tất cả' || dishCategory(m) == selected) &&
              searchable(dishName(m)).contains(searchable(query)),
        )
        .toList();
    return PageBody(
      children: [
        Row(
          children: [
            const Icon(
              Icons.table_restaurant_outlined,
              size: 18,
              color: brandRed,
            ),
            const SizedBox(width: 8),
            const Text(
              'Phục vụ tại bàn',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '$available món còn suất',
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 13, color: muted),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Entrance(
          child: LayoutBuilder(
            builder: (_, box) {
              final compact = box.maxWidth < 700;
              final text = Padding(
                padding: EdgeInsets.all(compact ? 24 : 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Thực đơn tại bàn',
                      style: TextStyle(color: brandRed, fontSize: 14),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Chọn món ngon.\nGửi ngay đến bếp.',
                      style: displayStyle(compact ? 34 : 46),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Xem số suất còn lại, chọn món và theo dõi đơn của bạn.',
                      style: TextStyle(color: muted, fontSize: 16, height: 1.6),
                    ),
                    const SizedBox(height: 28),
                    Tactile(
                      child: FilledButton.icon(
                        onPressed: browse,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        iconAlignment: IconAlignment.end,
                        label: const Text('Xem thực đơn'),
                      ),
                    ),
                  ],
                ),
              );
              final photo = ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: const FoodPhoto(id: 1, height: 340),
              );
              return Container(
                decoration: BoxDecoration(
                  color: const Color(0xfff0e9dc),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: compact
                    ? text
                    : Row(
                        children: [
                          Expanded(child: text),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: photo,
                            ),
                          ),
                        ],
                      ),
              );
            },
          ),
        ),
        const SizedBox(height: 30),
        LayoutBuilder(
          builder: (_, box) => Wrap(
            spacing: 16,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: box.maxWidth > 700 ? box.maxWidth - 346 : box.maxWidth,
                child: const PageHeading(
                  eyebrow: 'Thực đơn Bếp Nhà',
                  title: 'Chọn món cho bữa này',
                  subtitle: 'Giá món và số suất được cập nhật theo kho.',
                ),
              ),
              SizedBox(
                width: box.maxWidth > 700 ? 330 : box.maxWidth,
                child: TextField(
                  controller: search,
                  onChanged: (v) => setState(() => query = v),
                  decoration: InputDecoration(
                    labelText: 'Tìm món',
                    hintText: 'Tìm món bạn thích…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xóa tìm kiếm',
                            onPressed: () {
                              search.clear();
                              setState(() => query = '');
                            },
                            icon: const Icon(Icons.close, size: 18),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          key: menuAnchor,
          height: 90,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 6,
            separatorBuilder: (_, i) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final label = [
                'Tất cả',
                'Món chính',
                'Burger',
                'Ăn kèm',
                'Đồ uống',
                'Tráng miệng',
              ][i];
              final active = selected == label;
              final count = label == 'Tất cả'
                  ? widget.menu.length
                  : widget.menu.where((m) => dishCategory(m) == label).length;
              return Semantics(
                selected: active,
                button: true,
                label: 'Danh mục $label, $count món',
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => selected = label),
                  child: AnimatedContainer(
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 220,
                    ),
                    width: 100,
                    decoration: BoxDecoration(
                      color: active ? brandRed : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: active ? brandRed : sand),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Badge(
                          label: Text('$count'),
                          backgroundColor: active
                              ? Colors.white.withValues(alpha: .18)
                              : sand,
                          textColor: active ? Colors.white : muted,
                          child: Icon(
                            [
                              Icons.grid_view_rounded,
                              Icons.ramen_dining_rounded,
                              Icons.lunch_dining_outlined,
                              Icons.fastfood_outlined,
                              Icons.local_cafe_outlined,
                              Icons.icecream_outlined,
                            ][i],
                            color: active ? Colors.white : muted,
                            size: 26,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: active ? Colors.white : ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                query.isNotEmpty
                    ? 'Kết quả tìm kiếm'
                    : selected == 'Tất cả'
                    ? 'Món ngon nhà làm'
                    : selected,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Text(
              '${filtered.length} món',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (filtered.isEmpty)
          EmptyState(
            icon: Icons.search_off_rounded,
            title: widget.menu.isEmpty
                ? 'Thực đơn đang được chuẩn bị'
                : 'Chưa tìm thấy món bạn muốn',
            message: widget.menu.isEmpty
                ? 'Bạn hãy làm mới để xem thực đơn nhé.'
                : 'Thử tên món khác hoặc chọn lại danh mục.',
            action: widget.menu.isEmpty
                ? null
                : TextButton(
                    onPressed: () {
                      search.clear();
                      setState(() {
                        selected = 'Tất cả';
                        query = '';
                      });
                    },
                    child: const Text('Xem tất cả món'),
                  ),
          ),
        LayoutBuilder(
          builder: (_, box) {
            final columns = box.maxWidth > 950
                ? 3
                : box.maxWidth > 520
                ? 2
                : 1;
            final width = (box.maxWidth - (columns - 1) * 20) / columns;
            return Wrap(
              spacing: 20,
              runSpacing: 20,
              children: filtered.map((m) {
                final id = m['id'] as int,
                    stock = m['available_quantity'] as int,
                    quantity = widget.cart[m['id']] ?? 0;
                return SizedBox(
                  width: width,
                  child: KeyedSubtree(
                    key: ValueKey(id),
                    child: HoverCard(
                      child: Surface(
                        padding: EdgeInsets.zero,
                        child: InkWell(
                          key: ValueKey('dish-$id'),
                          onTap: () => showDetails(id),
                          borderRadius: BorderRadius.circular(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(12),
                                ),
                                child: Stack(
                                  children: [
                                    _MenuPhoto(id: id),
                                    Positioned(
                                      top: 14,
                                      left: 14,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cream,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Text(
                                          stock == 0
                                              ? 'Tạm hết món'
                                              : stock <= 5
                                              ? 'Còn $stock suất'
                                              : dishCategory(m),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: stock == 0
                                                ? muted
                                                : brandRed,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dishName(m),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      dishDescriptions[id] ??
                                          'Món ngon được chuẩn bị tại Bếp Nhà.',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    LayoutBuilder(
                                      builder: (_, details) {
                                        final price = Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              money(m['price']),
                                              style: const TextStyle(
                                                color: brandRed,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 19,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              'Còn $stock suất',
                                              style: const TextStyle(
                                                color: muted,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        );
                                        final canAdd =
                                            !widget.disabled &&
                                            quantity < stock &&
                                            quantity < 100;
                                        final controls = Builder(
                                          builder: (sourceContext) =>
                                              quantity > 0
                                              ? QuantityControl(
                                                  value: quantity,
                                                  minus:
                                                      widget.disabled ||
                                                          widget.changeQuantity ==
                                                              null
                                                      ? null
                                                      : () =>
                                                            widget
                                                                .changeQuantity!(
                                                              id,
                                                              -1,
                                                            ),
                                                  plus: canAdd
                                                      ? () => add(
                                                          id,
                                                          sourceContext,
                                                        )
                                                      : null,
                                                )
                                              : IconButton.filled(
                                                  tooltip:
                                                      'Thêm ${dishName(m)} vào giỏ',
                                                  onPressed: canAdd
                                                      ? () => add(
                                                          id,
                                                          sourceContext,
                                                        )
                                                      : null,
                                                  style: IconButton.styleFrom(
                                                    backgroundColor: brandRed,
                                                    minimumSize: const Size(
                                                      46,
                                                      46,
                                                    ),
                                                  ),
                                                  icon: const Icon(
                                                    Icons.add_rounded,
                                                  ),
                                                ),
                                        );
                                        if (details.maxWidth < 290) {
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              price,
                                              const SizedBox(height: 12),
                                              Align(
                                                alignment:
                                                    Alignment.centerRight,
                                                child: Semantics(
                                                  label: quantity > 0
                                                      ? 'Số lượng ${dishName(m)} trong giỏ: $quantity'
                                                      : 'Thêm ${dishName(m)} vào giỏ',
                                                  child: controls,
                                                ),
                                              ),
                                            ],
                                          );
                                        }
                                        return Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Expanded(child: price),
                                            Semantics(
                                              label: quantity > 0
                                                  ? 'Số lượng ${dishName(m)} trong giỏ: $quantity'
                                                  : 'Thêm ${dishName(m)} vào giỏ',
                                              child: controls,
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 28),
        Surface(
          color: sand.withValues(alpha: .55),
          child: Row(
            children: [
              const Icon(
                Icons.favorite_border_rounded,
                color: brandRed,
                size: 34,
              ),
              const SizedBox(width: 18),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ngon như một bữa cơm nhà.',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Chọn món yêu thích, để phần còn lại Bếp Nhà lo.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Mở giỏ món',
                onPressed: widget.checkout,
                icon: const Icon(Icons.arrow_forward_rounded, color: brandRed),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'BẾP NHÀ  /  GÓI GHÉM TỪNG CHÚT YÊU THƯƠNG',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 9, letterSpacing: 1.6, color: muted),
        ),
      ],
    );
  }
}

/// A pointer response stays inside the photograph and stops for reduced motion.
class _MenuPhoto extends StatefulWidget {
  final int id;
  const _MenuPhoto({required this.id});

  @override
  State<_MenuPhoto> createState() => _MenuPhotoState();
}

class _MenuPhotoState extends State<_MenuPhoto> {
  bool hovering = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hovering = true),
      onExit: (_) => setState(() => hovering = false),
      child: ClipRect(
        child: AnimatedScale(
          scale: hovering && !reduce ? 1.025 : 1,
          duration: Duration(milliseconds: reduce ? 0 : (hovering ? 600 : 400)),
          curve: Curves.easeOutCubic,
          child: FoodPhoto(id: widget.id, height: 195),
        ),
      ),
    );
  }
}
