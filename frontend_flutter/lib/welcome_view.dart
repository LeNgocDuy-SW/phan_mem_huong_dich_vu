import 'package:flutter/material.dart';
import 'entry_widgets.dart';
import 'ui_kit.dart';

class WelcomeView extends StatelessWidget {
  final VoidCallback login, register;
  const WelcomeView({super.key, required this.login, required this.register});

  Widget introduction(BuildContext context, bool compact) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Entrance(
        child: Row(
          children: [
            Icon(Icons.table_restaurant_outlined, color: brandRed, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Đặt món ngay tại bàn',
                style: TextStyle(
                  color: brandRed,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      Entrance(
        order: 1,
        child: Semantics(
          header: true,
          child: Text(
            'Bữa ngon\nbắt đầu ở đây.',
            style: displayStyle(compact ? 48 : 76),
          ),
        ),
      ),
      const SizedBox(height: 24),
      const Entrance(
        order: 2,
        child: SizedBox(
          width: 400,
          child: Text(
            'Chọn món bạn thích, gửi đơn đến bếp và theo dõi từng bước ngay trên Bếp Nhà.',
            style: TextStyle(fontSize: 17, height: 1.7, color: muted),
          ),
        ),
      ),
      const SizedBox(height: 32),
      Entrance(
        order: 3,
        child: SizedBox(
          width: compact ? double.infinity : 280,
          child: Tactile(
            child: FilledButton(
              key: const Key('welcome-start'),
              onPressed: login,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('Bắt đầu đặt món')),
                  Icon(Icons.arrow_forward_rounded, size: 21),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Entrance(
        order: 4,
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            const Text(
              'Lần đầu đến Bếp Nhà?',
              style: TextStyle(color: muted, fontSize: 14),
            ),
            TextButton(
              key: const Key('welcome-register'),
              onPressed: register,
              child: const Text('Tạo tài khoản'),
            ),
          ],
        ),
      ),
    ],
  );

  Widget visual(bool compact) => Entrance(
    order: 2,
    child: SizedBox(
      height: compact ? 300 : 520,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: const FoodPhoto(id: 3),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 900;
      final gutter = constraints.maxWidth < 600 ? 24.0 : 48.0;
      return SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1320),
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    EntryHeader(
                      action: TextButton(
                        key: const Key('welcome-login'),
                        onPressed: login,
                        child: const Text('Đăng nhập'),
                      ),
                    ),
                    SizedBox(height: compact ? 44 : 64),
                    if (compact) ...[
                      introduction(context, true),
                      const SizedBox(height: 32),
                      visual(true),
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: introduction(context, false)),
                          const SizedBox(width: 56),
                          Expanded(child: visual(false)),
                        ],
                      ),
                    SizedBox(height: compact ? 32 : 48),
                    const Divider(),
                    const SizedBox(height: 24),
                    LayoutBuilder(
                      builder: (_, box) {
                        const steps = [
                          (
                            '01',
                            'Chọn món',
                            'Xem thực đơn và số suất còn lại.',
                          ),
                          (
                            '02',
                            'Gửi đến bếp',
                            'Chọn bàn, kiểm tra giỏ rồi đặt món.',
                          ),
                          (
                            '03',
                            'Theo dõi đơn',
                            'Xem trạng thái bếp và thanh toán.',
                          ),
                        ];
                        return Wrap(
                          spacing: 24,
                          runSpacing: 24,
                          children: steps
                              .map(
                                (step) => SizedBox(
                                  width: box.maxWidth >= 700
                                      ? (box.maxWidth - 48) / 3
                                      : box.maxWidth,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        step.$1,
                                        style: const TextStyle(
                                          color: brandRed,
                                          fontSize: 14,
                                          height: 1.8,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              step.$2,
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              step.$3,
                                              style: const TextStyle(
                                                color: muted,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 32),
                    const Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        Text(
                          'Bếp Nhà · Phục vụ tại bàn',
                          style: TextStyle(fontSize: 13, color: muted),
                        ),
                        Text(
                          'Ảnh minh họa: Unsplash',
                          style: TextStyle(fontSize: 13, color: muted),
                        ),
                      ],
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
