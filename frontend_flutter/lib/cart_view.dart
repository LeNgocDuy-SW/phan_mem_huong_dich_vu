import 'package:flutter/material.dart';
import 'entry_widgets.dart';
import 'ui_kit.dart';

class CartView extends StatelessWidget {
  final List<dynamic> menu;
  final Map<int, int> cart;
  final int table;
  final bool busy, pending;
  final ValueChanged<int> selectTable;
  final void Function(int, int) changeQuantity;
  final VoidCallback browse, submit;
  final VoidCallback? chooseTable;
  final bool tableAvailable, tablesOffline;
  const CartView({
    super.key,
    required this.menu,
    required this.cart,
    required this.table,
    required this.busy,
    required this.pending,
    required this.selectTable,
    required this.changeQuantity,
    required this.browse,
    required this.submit,
    this.chooseTable,
    this.tableAvailable = true,
    this.tablesOffline = false,
  });
  @override
  Widget build(BuildContext context) {
    final items = menu.where((m) => cart.containsKey(m['id'])).toList();
    final count = cart.values.fold(0, (a, b) => a + b);
    final total = items.fold<num>(
      0,
      (a, m) => a + (m['price'] as num) * cart[m['id']]!,
    );
    final stockChanged = items.any(
      (m) => cart[m['id']]! > (m['available_quantity'] as int),
    );
    final locked = busy || pending;
    Widget summary() => Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_outlined, color: brandRed),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tóm tắt đơn',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (chooseTable != null)
            OutlinedButton.icon(
              onPressed: locked ? null : chooseTable,
              icon: const Icon(Icons.table_restaurant_outlined),
              label: Text(
                'Bàn ${table.toString().padLeft(2, '0')} · Chọn trên sơ đồ',
              ),
            )
          else
            DropdownButtonFormField<int>(
              initialValue: table,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Phục vụ tại',
                prefixIcon: Icon(Icons.table_restaurant_outlined),
              ),
              items: List.generate(
                100,
                (i) => DropdownMenuItem(
                  value: i + 1,
                  child: Text('Bàn ${(i + 1).toString().padLeft(2, '0')}'),
                ),
              ),
              onChanged: locked ? null : (v) => selectTable(v!),
            ),
          if (!tableAvailable && !pending) ...[
            const SizedBox(height: 12),
            Text(
              tablesOffline
                  ? 'Chưa cập nhật được bàn. Hãy làm mới trước khi gửi đơn.'
                  : 'Bàn này đang được sử dụng. Hãy chọn bàn trống trên sơ đồ.',
              style: const TextStyle(color: brandRed),
            ),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tạm tính ($count món)',
                  style: const TextStyle(color: muted),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                money(total),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Row(
            children: [
              Text('Phí phục vụ', style: TextStyle(color: muted)),
              Spacer(),
              Text(
                'Miễn phí',
                style: TextStyle(color: leaf, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const Divider(height: 36, color: sand),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tổng cộng', style: TextStyle(color: muted)),
              const SizedBox(height: 4),
              Text(
                money(total),
                style: const TextStyle(
                  color: brandRed,
                  fontWeight: FontWeight.w500,
                  fontSize: 32,
                  height: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (stockChanged && !pending)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(
                'Số suất còn lại đã thay đổi. Bạn hãy giảm số lượng món đang vượt quá tồn kho.',
                style: TextStyle(color: brandRed, fontSize: 12),
              ),
            ),
          Tactile(
            child: FilledButton(
              onPressed: busy || ((stockChanged || !tableAvailable) && !pending)
                  ? null
                  : submit,
              child: busy
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        ),
                        SizedBox(width: 12),
                        Text('Đang gửi đơn…'),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            pending
                                ? 'Kiểm tra lại đơn vừa gửi'
                                : 'Đặt món & thanh toán',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 16),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: muted),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Thanh toán mô phỏng trong bản demo. Không phát sinh giao dịch tiền thật.',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return PageBody(
      children: [
        PageHeading(
          eyebrow: 'Bếp Nhà / Đặt món',
          title: 'Giỏ món của bạn',
          subtitle:
              '$count phần ăn. Kiểm tra món và chọn bàn trước khi gửi đơn.',
        ),
        if (pending)
          Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: Semantics(
              liveRegion: true,
              child: Surface(
                color: const Color(0xfffff0d8),
                child: Row(
                  children: [
                    Icon(Icons.hourglass_top_rounded, color: Color(0xffb27b28)),
                    SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Chưa nhận được kết quả đơn vừa gửi. Giỏ món được giữ nguyên để bạn kiểm tra lại an toàn, tránh tạo thêm đơn.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (cart.isEmpty)
          EmptyState(
            icon: Icons.shopping_bag_outlined,
            title: 'Giỏ món đang đợi vị ngon',
            message: 'Thêm vài món yêu thích để bắt đầu bữa ăn của bạn.',
            action: FilledButton.icon(
              onPressed: browse,
              icon: const Icon(Icons.restaurant_menu),
              label: const Text('Khám phá thực đơn'),
            ),
          )
        else
          LayoutBuilder(
            builder: (_, box) {
              final list = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...items.map(
                    (m) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Surface(
                        padding: const EdgeInsets.all(16),
                        child: LayoutBuilder(
                          builder: (_, row) {
                            final compact = row.maxWidth < 440;
                            final controls = Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                QuantityControl(
                                  value: cart[m['id']]!,
                                  minus: locked
                                      ? null
                                      : () => changeQuantity(m['id'], -1),
                                  plus:
                                      locked ||
                                          cart[m['id']]! >=
                                              (m['available_quantity']
                                                  as int) ||
                                          cart[m['id']]! >= 100
                                      ? null
                                      : () => changeQuantity(m['id'], 1),
                                ),
                                IconButton(
                                  tooltip: 'Bỏ ${dishName(m)}',
                                  onPressed: locked
                                      ? null
                                      : () => changeQuantity(
                                          m['id'],
                                          -cart[m['id']]!,
                                        ),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                    color: muted,
                                  ),
                                ),
                              ],
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: SizedBox(
                                        width: compact ? 74 : 94,
                                        child: FoodPhoto(
                                          id: m['id'],
                                          height: compact ? 74 : 94,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            dishName(m),
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            money(m['price']),
                                            style: const TextStyle(
                                              color: muted,
                                              fontSize: 13,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            money(
                                              (m['price'] as num) *
                                                  cart[m['id']]!,
                                            ),
                                            style: const TextStyle(
                                              color: brandRed,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!compact) controls,
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Icon(
                                      cart[m['id']]! > m['available_quantity']
                                          ? Icons.info_outline_rounded
                                          : Icons.inventory_2_outlined,
                                      size: 15,
                                      color:
                                          cart[m['id']]! >
                                              m['available_quantity']
                                          ? brandRed
                                          : muted,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        pending
                                            ? 'Số lượng được giữ nguyên trong khi kiểm tra đơn.'
                                            : cart[m['id']]! >
                                                  m['available_quantity']
                                            ? 'Còn ${m['available_quantity']} suất. Vui lòng giảm số lượng.'
                                            : 'Còn ${m['available_quantity']} suất trong kho',
                                        style: TextStyle(
                                          color:
                                              cart[m['id']]! >
                                                  m['available_quantity']
                                              ? brandRed
                                              : muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (compact)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 14),
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: controls,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: browse,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Thêm món ngon khác'),
                    ),
                  ),
                ],
              );
              return box.maxWidth >= 900
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: list),
                        const SizedBox(width: 24),
                        SizedBox(width: 350, child: summary()),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [list, const SizedBox(height: 20), summary()],
                    );
            },
          ),
      ],
    );
  }
}
