import 'package:flutter/material.dart';
import 'entry_widgets.dart';
import 'ui_kit.dart';

class OrdersView extends StatefulWidget {
  final List<dynamic> orders;
  final bool kitchen, busy;
  final void Function(dynamic, String) act;
  final VoidCallback browse;
  const OrdersView({
    super.key,
    required this.orders,
    required this.kitchen,
    required this.busy,
    required this.act,
    required this.browse,
  });
  @override
  State<OrdersView> createState() => _OrdersViewState();
}

class _OrdersViewState extends State<OrdersView> {
  String filter = 'Tất cả';
  final search = TextEditingController();
  String query = '';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool matches(dynamic order) {
    final status = order['status'];
    if (!matchesStatus(status, filter)) return false;
    final items = (order['items'] ?? []) as List;
    final searchableOrder = searchable(
      [
        order['id'].toString(),
        'bàn ${order['table_number']}',
        ...items.map((item) => dishName(item)),
      ].join(' '),
    );
    return searchableOrder.contains(searchable(query.trim()));
  }

  bool matchesStatus(String status, String label) => switch (label) {
    'Đang phục vụ' => ['CONFIRMED', 'PREPARING'].contains(status),
    'Cần kiểm tra' => [
      'PENDING',
      'INVENTORY_UNKNOWN',
      'PAYMENT_UNKNOWN',
      'COMPENSATION_PENDING',
      'CANCELLING',
    ].contains(status),
    'Chờ bếp' => status == 'CONFIRMED',
    'Đang nấu' => status == 'PREPARING',
    'Hoàn thành' => status == 'COMPLETED',
    'Đã hủy' => status == 'CANCELLED',
    _ => true,
  };

  int countForFilter(String label) => widget.orders
      .where((order) => matchesStatus(order['status'], label))
      .length;

  void clearSearch() {
    search.clear();
    setState(() => query = '');
  }

  void resetFilters() {
    search.clear();
    setState(() {
      query = '';
      filter = 'Tất cả';
    });
  }

  Future<void> detail(dynamic order) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: cream,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Chi tiết bữa ngon',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Bàn ${order['table_number']}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    StatusPill(order['status']),
                  ],
                ),
                const SizedBox(height: 24),
                OrderProgress(status: order['status']),
                const SizedBox(height: 20),
                Text(
                  statusMessage(order['status']),
                  style: const TextStyle(color: muted),
                ),
                const Divider(height: 36),
                ...((order['items'] ?? []) as List).map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 56,
                            child: FoodPhoto(id: item['item_id'], height: 56),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dishName(item),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${item['quantity']} × ${money(item['unit_price'])}',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          money(
                            (item['quantity'] as num) *
                                (item['unit_price'] as num),
                          ),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text(
                      'Tổng cộng',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    Text(
                      money(order['total_amount'] ?? 0),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: brandRed,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                ...orderActions(
                  order,
                  widget.kitchen,
                  widget.busy,
                  (action) => Navigator.pop(context, action),
                ),
                const SizedBox(height: 12),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text(
                    'Thông tin đơn hàng',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SelectableText(
                        'Mã đơn: ${order['id']}\nMã thanh toán: ${order['payment_tx_id'] ?? 'Chưa có'}\nMã hỗ trợ: ${order['correlation_id'] ?? 'Chưa có'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: muted,
                          height: 1.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (action != null && mounted) widget.act(order, action);
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.orders.where(matches).toList();
    final active = countForFilter('Đang phục vụ');
    final needsReview = countForFilter('Cần kiểm tra');
    final filters = widget.kitchen
        ? ['Tất cả', 'Chờ bếp', 'Đang nấu', 'Hoàn thành', 'Đã hủy']
        : ['Tất cả', 'Đang phục vụ', 'Cần kiểm tra', 'Hoàn thành', 'Đã hủy'];
    return PageBody(
      children: [
        PageHeading(
          eyebrow: widget.kitchen
              ? 'Bếp Nhà / Vận hành'
              : 'Bếp Nhà / Đơn tại bàn',
          title: widget.kitchen ? 'Đơn bếp' : 'Đơn hàng của bạn',
          subtitle: widget.kitchen
              ? 'Nhận đơn, bắt đầu chế biến và xác nhận món đã hoàn thành.'
              : 'Theo dõi bữa ăn của bạn, từ căn bếp đến bàn.',
        ),
        if (widget.kitchen) ...[
          LayoutBuilder(
            builder: (_, box) => Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final stat in [
                  (
                    'Chờ chế biến',
                    widget.orders
                        .where((o) => o['status'] == 'CONFIRMED')
                        .length,
                    Icons.receipt_long_outlined,
                    brandRed,
                  ),
                  (
                    'Đang chế biến',
                    widget.orders
                        .where((o) => o['status'] == 'PREPARING')
                        .length,
                    Icons.local_fire_department_outlined,
                    const Color(0xffb27b28),
                  ),
                  (
                    'Đã hoàn thành',
                    widget.orders
                        .where((o) => o['status'] == 'COMPLETED')
                        .length,
                    Icons.task_alt_rounded,
                    leaf,
                  ),
                ])
                  SizedBox(
                    width: box.maxWidth < 500
                        ? box.maxWidth
                        : (box.maxWidth - 24) / 3,
                    child: Surface(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: stat.$4.withValues(alpha: .09),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(stat.$3, color: stat.$4),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${stat.$2}',
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  stat.$1,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ] else if (active > 0 || needsReview > 0) ...[
          Surface(
            color: needsReview > 0
                ? const Color(0xfffff0d8)
                : const Color(0xffeee9dd),
            child: Row(
              children: [
                Icon(
                  needsReview > 0
                      ? Icons.manage_search_rounded
                      : Icons.soup_kitchen_outlined,
                  size: 32,
                  color: brandRed,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        needsReview > 0
                            ? '$needsReview đơn cần kiểm tra kết quả'
                            : '$active đơn đang được phục vụ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        needsReview > 0
                            ? 'Mở đơn để kiểm tra kết quả xử lý hoặc tiếp tục hủy.'
                            : 'Trạng thái tự cập nhật mỗi 5 giây.',
                        style: const TextStyle(fontSize: 13, color: muted),
                      ),
                    ],
                  ),
                ),
                if (needsReview > 0) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Xem đơn cần kiểm tra',
                    onPressed: () {
                      search.clear();
                      setState(() {
                        query = '';
                        filter = 'Cần kiểm tra';
                      });
                    },
                    icon: const Icon(Icons.arrow_forward_rounded),
                    color: brandRed,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: filters
              .map(
                (label) => ChoiceChip(
                  label: Text('$label  ${countForFilter(label)}'),
                  selected: filter == label,
                  onSelected: (_) => setState(() => filter = label),
                  selectedColor: brandRed,
                  backgroundColor: Colors.white,
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    color: filter == label ? Colors.white : muted,
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: search,
          onChanged: (value) => setState(() => query = value),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Tìm đơn hàng',
            hintText: 'Mã đơn, số bàn hoặc tên món',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa nội dung tìm kiếm',
                    onPressed: clearSearch,
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                query.isEmpty && filter == 'Tất cả'
                    ? '${visible.length} đơn hàng'
                    : '${visible.length} / ${widget.orders.length} đơn hàng',
                style: const TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (widget.busy) ...[
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              const Text(
                'Đang cập nhật',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
        if (visible.isEmpty && widget.busy && widget.orders.isEmpty)
          const Surface(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 18),
                  Text('Đang tải đơn hàng…', style: TextStyle(color: muted)),
                ],
              ),
            ),
          )
        else if (visible.isEmpty)
          EmptyState(
            icon: widget.kitchen
                ? Icons.soup_kitchen_outlined
                : Icons.receipt_long_outlined,
            title: widget.orders.isEmpty
                ? (widget.kitchen ? 'Chưa có đơn mới' : 'Bạn chưa có đơn hàng')
                : 'Không tìm thấy đơn phù hợp',
            message: widget.orders.isEmpty
                ? (widget.kitchen
                      ? 'Đơn mới sẽ xuất hiện khi khách đặt món.'
                      : 'Bữa ngon đầu tiên của bạn bắt đầu từ thực đơn.')
                : 'Thử đổi bộ lọc hoặc tìm theo mã đơn, số bàn và tên món.',
            action: !widget.kitchen && widget.orders.isEmpty
                ? FilledButton(
                    onPressed: widget.browse,
                    child: const Text('Chọn món ngay'),
                  )
                : widget.orders.isNotEmpty &&
                      (query.isNotEmpty || filter != 'Tất cả')
                ? TextButton.icon(
                    onPressed: resetFilters,
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    label: const Text('Xóa bộ lọc'),
                  )
                : null,
          ),
        ...visible.map(
          (o) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: HoverCard(
              key: ValueKey(o['id']),
              child: Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 14,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: cream,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Bàn ${o['table_number'].toString().padLeft(2, '0')}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '#${o['id'].toString().split('-').first.toUpperCase()}',
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                        StatusPill(o['status']),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      ((o['items'] ?? []) as List).isEmpty
                          ? 'Đơn đang được cập nhật'
                          : ((o['items'] ?? []) as List)
                                .map(
                                  (item) =>
                                      '${dishName(item)} × ${item['quantity']}',
                                )
                                .join('  •  '),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 20),
                    OrderProgress(status: o['status']),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          money(o['total_amount'] ?? 0),
                          style: const TextStyle(
                            color: brandRed,
                            fontWeight: FontWeight.w600,
                            fontSize: 22,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => detail(o),
                          label: const Text('Xem chi tiết'),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                          ),
                          iconAlignment: IconAlignment.end,
                        ),
                        ...orderActions(
                          o,
                          widget.kitchen,
                          widget.busy,
                          (action) => widget.act(o, action),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String statusMessage(String status) => switch (status) {
  'PENDING' =>
    'Đơn đã được ghi nhận và đang xử lý. Bạn có thể kiểm tra lại kết quả; không cần tạo đơn mới.',
  'INVENTORY_UNKNOWN' =>
    'Chưa xác minh được việc giữ suất ăn. Hãy kiểm tra lại để tiếp tục đơn; không cần đặt thêm đơn.',
  'CONFIRMED' =>
    'Bếp đã nhận đơn. Bạn có thể hủy trước khi bếp bắt đầu chế biến.',
  'PREPARING' =>
    'Bếp đang chuẩn bị món của bạn. Một chút chờ đợi cho một bữa thật ngon!',
  'COMPLETED' => 'Bữa ngon đã sẵn sàng. Cảm ơn bạn đã chọn Bếp Nhà!',
  'CANCELLED' =>
    'Đơn đã hủy. Các suất đã giữ được hoàn lại vào kho. Demo chưa hỗ trợ hoàn tiền.',
  'PAYMENT_UNKNOWN' =>
    'Chưa xác minh được thanh toán. Hãy kiểm tra lại để cập nhật kết quả; không cần đặt thêm đơn.',
  'COMPENSATION_PENDING' =>
    'Đang hoàn lại suất ăn sau thanh toán không thành công. Kiểm tra lại để hoàn tất xử lý đơn.',
  'CANCELLING' =>
    'Đang hoàn lại suất ăn. Bạn có thể tiếp tục thao tác hủy để kiểm tra kết quả.',
  _ => 'Đơn đang được tiếp nhận. Trạng thái sẽ tự cập nhật.',
};
List<Widget> orderActions(
  dynamic order,
  bool kitchen,
  bool busy,
  ValueChanged<String> act,
) => [
  if (!kitchen && ['CONFIRMED', 'CANCELLING'].contains(order['status']))
    OutlinedButton(
      onPressed: busy ? null : () => act('cancel'),
      child: Text(order['status'] == 'CANCELLING' ? 'Tiếp tục hủy' : 'Hủy đơn'),
    ),
  if (!kitchen &&
      [
        'PENDING',
        'INVENTORY_UNKNOWN',
        'PAYMENT_UNKNOWN',
        'COMPENSATION_PENDING',
      ].contains(order['status']))
    FilledButton.icon(
      onPressed: busy ? null : () => act('reconcile'),
      icon: const Icon(Icons.sync, size: 18),
      label: Text(
        ['PENDING', 'INVENTORY_UNKNOWN'].contains(order['status'])
            ? 'Kiểm tra đơn hàng'
            : 'Kiểm tra thanh toán',
      ),
    ),
  if (kitchen && order['status'] == 'CONFIRMED')
    FilledButton.icon(
      onPressed: busy ? null : () => act('PREPARING'),
      icon: const Icon(Icons.local_fire_department_outlined, size: 18),
      label: const Text('Bắt đầu chế biến'),
    ),
  if (kitchen && order['status'] == 'PREPARING')
    FilledButton.icon(
      onPressed: busy ? null : () => act('COMPLETED'),
      icon: const Icon(Icons.check_circle_outline, size: 18),
      label: const Text('Hoàn thành món'),
    ),
].map((button) => Tactile(child: button)).toList();

class OrderProgress extends StatelessWidget {
  final String status;
  const OrderProgress({super.key, required this.status});
  @override
  Widget build(BuildContext context) {
    if (!['CONFIRMED', 'PREPARING', 'COMPLETED'].contains(status)) {
      return Row(
        children: [
          Icon(
            status == 'CANCELLED'
                ? Icons.cancel_outlined
                : Icons.hourglass_top_rounded,
            size: 18,
            color: statusColor(status),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              statusMessage(status),
              style: TextStyle(fontSize: 12, color: statusColor(status)),
            ),
          ),
        ],
      );
    }
    final step = ['CONFIRMED', 'PREPARING', 'COMPLETED'].indexOf(status);
    return Row(
      children: List.generate(
        3,
        (i) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnimatedContainer(
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 240,
                    ),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: i < step
                          ? leaf
                          : i == step
                          ? (status == 'COMPLETED' ? leaf : brandRed)
                          : sand,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      i < step || status == 'COMPLETED'
                          ? Icons.check_rounded
                          : [
                              Icons.receipt_long_outlined,
                              Icons.soup_kitchen_outlined,
                              Icons.check_rounded,
                            ][i],
                      color: i <= step ? Colors.white : cream,
                      size: 15,
                    ),
                  ),
                  if (i < 2)
                    Expanded(
                      child: AnimatedContainer(
                        duration: Duration(
                          milliseconds: MediaQuery.disableAnimationsOf(context)
                              ? 0
                              : 240,
                        ),
                        height: 2,
                        color: i < step ? leaf : sand,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                ['Đã nhận đơn', 'Đang nấu', 'Sẵn sàng'][i],
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: i == step ? FontWeight.w600 : FontWeight.w400,
                  color: i < step || status == 'COMPLETED'
                      ? leaf
                      : i == step
                      ? brandRed
                      : muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
