import 'package:flutter/material.dart';
import 'entry_widgets.dart';
import 'ui_kit.dart';

class StockView extends StatefulWidget {
  final List<dynamic> menu;
  final bool busy;
  final Future<void> Function(dynamic, int) save;
  const StockView({
    super.key,
    required this.menu,
    required this.busy,
    required this.save,
  });
  @override
  State<StockView> createState() => _StockViewState();
}

class _StockViewState extends State<StockView> {
  String query = '';
  final search = TextEditingController();
  bool lowOnly = false;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> edit(dynamic item) async {
    final value = await showDialog<int>(
      context: context,
      builder: (_) => StockDialog(item: item),
    );
    if (value != null && mounted) {
      await widget.save(item, value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.menu
        .where(
          (m) =>
              searchable(dishName(m)).contains(searchable(query.trim())) &&
              (!lowOnly || m['available_quantity'] <= 5),
        )
        .toList();
    final low = widget.menu.where((m) => m['available_quantity'] <= 5).length;
    final soldOut = widget.menu
        .where((m) => m['available_quantity'] == 0)
        .length;
    final portions = widget.menu.fold<int>(
      0,
      (total, item) => total + (item['available_quantity'] as int),
    );
    return PageBody(
      children: [
        const PageHeading(
          eyebrow: 'Bếp Nhà / Vận hành',
          title: 'Kho suất ăn',
          subtitle: 'Cập nhật số suất sẵn có để khách luôn chọn được món.',
        ),
        Surface(
          color: const Color(0xffeee9dd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    color: brandRed,
                    size: 32,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.menu.length} món trong thực đơn',
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 20,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          low == 0
                              ? 'Các món đều đang sẵn sàng phục vụ.'
                              : '$low món còn ít suất hoặc đã hết. Kiểm tra để bổ sung nhé.',
                          style: const TextStyle(color: muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 24,
                runSpacing: 12,
                children: [
                  Text(
                    '$portions suất sẵn có',
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '${low - soldOut} món sắp hết',
                    style: const TextStyle(color: brandRed),
                  ),
                  Text(
                    '$soldOut món đã hết',
                    style: const TextStyle(color: muted),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: search,
          onChanged: (value) => setState(() => query = value),
          decoration: InputDecoration(
            labelText: 'Tìm món trong kho',
            hintText: 'Tìm món trong kho…',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm kiếm trong kho',
                    onPressed: () {
                      search.clear();
                      setState(() => query = '');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            avatar: const Icon(Icons.filter_list_rounded, size: 18),
            label: const Text('Còn ít suất / hết món'),
            selected: lowOnly,
            backgroundColor: Colors.white,
            selectedColor: sand,
            side: const BorderSide(color: sand),
            showCheckmark: false,
            padding: const EdgeInsets.all(8),
            onSelected: (value) => setState(() => lowOnly = value),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '${visible.length} / ${widget.menu.length} món',
          style: const TextStyle(color: muted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        if (visible.isEmpty)
          const EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Không có món phù hợp',
            message: 'Thử thay đổi tìm kiếm hoặc bộ lọc tồn kho.',
          ),
        LayoutBuilder(
          builder: (_, box) => Wrap(
            spacing: 18,
            runSpacing: 18,
            children: visible.map((m) {
              final stock = m['available_quantity'] as int;
              return SizedBox(
                width: box.maxWidth > 760
                    ? (box.maxWidth - 18) / 2
                    : box.maxWidth,
                child: HoverCard(
                  child: Surface(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                width: 82,
                                child: FoodPhoto(id: m['id'], height: 82),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dishName(m),
                                    style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    money(m['price']),
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    stock == 0
                                        ? 'Đã hết món'
                                        : stock <= 5
                                        ? 'Sắp hết suất'
                                        : 'Sẵn sàng phục vụ',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: stock <= 5 ? brandRed : leaf,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 30, color: sand),
                        Row(
                          children: [
                            Text(
                              '$stock',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 7),
                            const Expanded(
                              child: Text(
                                'suất còn lại',
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                            ),
                            Tactile(
                              child: OutlinedButton.icon(
                                onPressed: widget.busy ? null : () => edit(m),
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                label: const Text('Cập nhật'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class StockDialog extends StatefulWidget {
  final dynamic item;
  const StockDialog({super.key, required this.item});
  @override
  State<StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<StockDialog> {
  late final controller = TextEditingController(
    text: '${widget.item['available_quantity']}',
  );
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void save() {
    if (form.currentState!.validate()) {
      Navigator.pop(context, int.parse(controller.text));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sẵn sàng thêm vị ngon'),
    content: SizedBox(
      width: 360,
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              dishName(widget.item),
              style: const TextStyle(
                color: brandRed,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Nhập tổng số suất hiện có thể phục vụ.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 22),
            TextFormField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              onFieldSubmitted: (_) => save(),
              decoration: const InputDecoration(
                labelText: 'Số suất còn lại',
                suffixText: 'suất',
              ),
              validator: (value) {
                final n = int.tryParse(value ?? '');
                return n == null || n < 0 || n > 100000
                    ? 'Nhập số nguyên từ 0 đến 100.000.'
                    : null;
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Để sau'),
      ),
      Tactile(
        child: FilledButton(onPressed: save, child: const Text('Lưu số suất')),
      ),
    ],
  );
}
