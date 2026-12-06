import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';

/// Restrained skeleton loading box respecting reduced-motion settings.
class AppSkeletonBox extends StatefulWidget {
  const AppSkeletonBox({
    this.width,
    this.height = 16,
    this.borderRadius = AppRadius.smAll,
    super.key,
  });

  final double? width;
  final double height;
  final BorderRadius borderRadius;

  @override
  State<AppSkeletonBox> createState() => _AppSkeletonBoxState();
}

class _AppSkeletonBoxState extends State<AppSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.surfaceContainerHighest;

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final alpha = 0.45 + (_controller.value * 0.35);
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: baseColor.withValues(alpha: alpha),
              borderRadius: widget.borderRadius,
            ),
          );
        },
      ),
    );
  }
}

/// Skeleton placeholder matching a standard list tile layout.
class AppSkeletonListTile extends StatelessWidget {
  const AppSkeletonListTile({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          AppSkeletonBox(width: 40, height: 40, borderRadius: AppRadius.mdAll),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSkeletonBox(width: 140, height: 14),
                SizedBox(height: AppSpacing.xs),
                AppSkeletonBox(width: 96, height: 12),
              ],
            ),
          ),
          SizedBox(width: AppSpacing.md),
          AppSkeletonBox(width: 64, height: 16),
        ],
      ),
    );
  }
}
