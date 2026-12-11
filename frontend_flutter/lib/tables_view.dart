import 'package:flutter/material.dart';
import 'ui_kit.dart';

class TablesView extends StatefulWidget {
  final List<dynamic> tables;
  final int selected;
  final bool kitchen, busy, offline;
  final ValueChanged<int> select;
  final void Function(int, String) update;
  final VoidCallback refresh;
  const TablesView({
    super.key,
    required this.tables,
    required this.selected,
    required this.kitchen,
    required this.busy,
    required this.offline,
    required this.select,
    required this.update,
    required this.refresh,
  });
  @override
  State<TablesView> createState() => _TablesViewState();
}

class _TablesViewState extends State<TablesView> {
  String filter = 'ALL';
  int group = 0;

  @override
  Widget build(BuildContext context) {
    final empty = widget.tables.where((t) => t['status'] == 'EMPTY').length;
    final shown = widget.tables
        .where(
          (t) =>
              (t['number'] as int) > group * 20 &&
              (t['number'] as int) <= (group + 1) * 20 &&
              (filter == 'ALL' || t['status'] == filter),
        )
        .toList();
    return PageBody(
      children: [
        PageHeading(
          eyebrow: 'Bếp Nhà / Không gian',
          title: 'Chọn một chỗ ngồi',
          subtitle: widget.kitchen
              ? 'Theo dõi bàn và xác nhận trả bàn khi khách đã rời đi.'
              : 'Chọn bàn trống để bắt đầu bữa ăn. Bàn của bạn có thể gọi thêm món.',
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$empty bàn trống',
              style: const TextStyle(color: leaf, fontWeight: FontWeight.w600),
            ),
            Text(
              '${widget.tables.length - empty} bàn đang dùng',
              style: const TextStyle(color: muted),
            ),
            TextButton.icon(
              onPressed: widget.busy ? null : widget.refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Cập nhật bàn'),
            ),
          ],
        ),
        if (widget.offline)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
              'Chưa cập nhật được trạng thái bàn. Vui lòng thử lại trước khi chọn.',
              style: TextStyle(color: brandRed),
            ),
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in const {
              'ALL': 'Tất cả',
              'EMPTY': 'Trống',
              'OCCUPIED': 'Đang dùng',
            }.entries)
              ChoiceChip(
                label: Text(option.value),
                selected: filter == option.key,
                onSelected: (_) => setState(() => filter = option.key),
              ),
          ],
        ),
        const SizedBox(height: 20),
        DropdownButtonFormField<int>(
          initialValue: group,
          decoration: const InputDecoration(
            labelText: 'Nhóm bàn',
            prefixIcon: Icon(Icons.grid_view_rounded),
          ),
          items: List.generate(
            5,
            (i) => DropdownMenuItem(
              value: i,
              child: Text(
                'Bàn ${(i * 20 + 1).toString().padLeft(2, '0')} – ${(i + 1) * 20}',
              ),
            ),
          ),
          onChanged: (value) => setState(() => group = value!),
        ),
        const SizedBox(height: 24),
        Surface(
          color: const Color(0xfff3ede3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.door_front_door_outlined, size: 20, color: muted),
                  SizedBox(width: 8),
                  Text('Sơ đồ bàn', style: TextStyle(color: muted)),
                ],
              ),
              const SizedBox(height: 24),
              if (widget.tables.isEmpty)
                const Text('Chưa tải được sơ đồ bàn. Hãy chọn Cập nhật bàn.')
              else if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Không có bàn phù hợp trong nhóm này.'),
                )
              else
                LayoutBuilder(
                  builder: (_, box) {
                    final columns = box.maxWidth >= 850
                        ? 5
                        : box.maxWidth >= 540
                        ? 4
                        : box.maxWidth >= 350
                        ? 3
                        : 2;
                    final width = (box.maxWidth - (columns - 1) * 16) / columns;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 20,
                      children: [
                        for (final table in shown)
                          SizedBox(
                            width: width,
                            child: TableSeat(
                              number: table['number'] as int,
                              occupied: table['status'] == 'OCCUPIED',
                              selected:
                                  !widget.kitchen &&
                                  widget.selected == table['number'],
                              yours: table['is_yours'] == true,
                              onTap: widget.busy || widget.offline
                                  ? null
                                  : widget.kitchen
                                  ? () => manage(table)
                                  : table['can_order'] == true
                                  ? () => widget.select(table['number'] as int)
                                  : null,
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Trống: có thể chọn · Đang dùng: có khách · Viền đỏ: bàn đang chọn',
          style: TextStyle(color: muted, height: 1.6),
        ),
      ],
    );
  }

  Future<void> manage(dynamic table) async {
    final occupied = table['status'] == 'OCCUPIED';
    final number = table['number'] as int;
    final allowed = !occupied || table['can_release'] == true;
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => AlertDialog(
        title: Text('Bàn ${number.toString().padLeft(2, '0')}'),
        content: Text(
          !allowed
              ? 'Bàn còn ${table['active_orders']} đơn chưa hoàn tất. Hãy xử lý đơn trước khi trả bàn.'
              : occupied
              ? 'Xác nhận khách đã rời bàn và bàn sẵn sàng đón khách mới?'
              : 'Đánh dấu bàn này đang có khách sử dụng?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Đóng'),
          ),
          if (allowed)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(occupied ? 'Trả bàn' : 'Đánh dấu đang dùng'),
            ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      widget.update(number, occupied ? 'EMPTY' : 'OCCUPIED');
    }
  }
}

/// Chairs describe a table visually; they do not declare a seating capacity.
class TableSeat extends StatelessWidget {
  final int number;
  final bool occupied, selected, yours;
  final VoidCallback? onTap;
  const TableSeat({
    super.key,
    required this.number,
    required this.occupied,
    required this.selected,
    required this.yours,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final color = selected
        ? brandRed
        : occupied
        ? muted
        : leaf;
    final status = yours
        ? 'Bàn của bạn'
        : occupied
        ? 'Đang dùng'
        : 'Trống';
    Widget chair() => Container(
      width: 26,
      height: 9,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .28),
        borderRadius: BorderRadius.circular(4),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: 'Bàn $number, $status',
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('table-$number'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [chair(), chair()],
                  ),
                  const SizedBox(height: 5),
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 76),
                    decoration: BoxDecoration(
                      color: selected
                          ? brandRed
                          : occupied
                          ? sand
                          : const Color(0xffe3ede2),
                      border: Border.all(color: color, width: selected ? 2 : 1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Bàn ${number.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: selected ? Colors.white : ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          selected && !occupied ? 'Đang chọn' : status,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: selected ? Colors.white : color,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [chair(), chair()],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
