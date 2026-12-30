import 'package:flutter/material.dart';

import '../../config/theme/app_colors.dart';

/// Marks [child] as having something new with a quiet 6px dot at its top-right.
class UnreadDot extends StatelessWidget {
  static const dotKey = ValueKey('unread-dot');

  final bool show;
  final Widget child;

  const UnreadDot({super.key, required this.show, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!show) return child;
    return Semantics(
      label: 'New notifications',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              key: dotKey,
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: context.appColors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
