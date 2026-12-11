import 'package:flutter/material.dart';
import 'ui_kit.dart';

class FoodDetailDialog extends StatelessWidget {
  final Map dish;
  final int quantity;
  final bool disabled;
  final void Function(BuildContext)? add;

  const FoodDetailDialog({
    super.key,
    required this.dish,
    required this.quantity,
    required this.disabled,
    required this.add,
  });

  @override
  Widget build(BuildContext context) {
    final stock = dish['available_quantity'] as int;
    final canAdd =
        !disabled && stock > quantity && quantity < 100 && add != null;
    return Dialog(
      key: const Key('food-detail'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Chi tiết món',
                        style: TextStyle(color: muted),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng chi tiết món',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              FoodPhoto(id: dish['id'] as int, height: 240),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      dishCategory(dish),
                      style: const TextStyle(color: brandRed),
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        dishName(dish),
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      dish['description'] as String? ??
                          dishDescriptions[dish['id']] ??
                          'Món ngon được chuẩn bị tại Bếp Nhà.',
                      style: const TextStyle(fontSize: 16, height: 1.6),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      money(dish['price']),
                      style: const TextStyle(
                        color: brandRed,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      stock == 0 ? 'Tạm hết món' : 'Còn $stock suất',
                      style: const TextStyle(color: muted),
                    ),
                    if (quantity > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Đã có $quantity suất trong giỏ',
                        style: const TextStyle(color: muted),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Builder(
                      builder: (sourceContext) => FilledButton.icon(
                        key: const Key('detail-add'),
                        onPressed: canAdd ? () => add!(sourceContext) : null,
                        icon: const Icon(Icons.add_shopping_cart_rounded),
                        label: Text(
                          stock == 0
                              ? 'Tạm hết món'
                              : quantity >= stock || quantity >= 100
                              ? 'Đã đạt số lượng tối đa'
                              : 'Thêm vào giỏ',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
