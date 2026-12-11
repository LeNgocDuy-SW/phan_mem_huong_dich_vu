import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'ui_kit.dart';

/// A short, non-interactive confirmation from the add control to the cart.
class CartFlight extends StatelessWidget {
  final int id;
  final Offset start, end;
  final VoidCallback onComplete;

  const CartFlight({
    super.key,
    required this.id,
    required this.start,
    required this.end,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
          onEnd: onComplete,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 12)],
            ),
            child: ClipOval(child: FoodPhoto(id: id, height: 56)),
          ),
          builder: (_, t, child) {
            final point =
                Offset.lerp(start, end, t)! -
                Offset(0, math.sin(math.pi * t) * 80);
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  width: 56,
                  height: 56,
                  child: Transform.translate(
                    offset: point - const Offset(28, 28),
                    child: Transform.scale(
                      scale: 1 - .7 * t,
                      child: Opacity(
                        opacity: t < .85 ? 1 : (1 - t) / .15,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
