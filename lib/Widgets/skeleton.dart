import 'package:material_ui/material_ui.dart';

import '../Configuration/app_theme.dart';

class SkeletonLigne extends StatelessWidget {
  final double height;
  final double? width;
  final EdgeInsetsGeometry margin;
  final BorderRadius? borderRadius;

  const SkeletonLigne({
    super.key,
    this.height = 72,
    this.width,
    this.margin = const EdgeInsets.only(bottom: 8),
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      margin: margin,
      decoration: BoxDecoration(
        color: AppTheme.bordure.withValues(alpha: 0.4),
        borderRadius: borderRadius ?? BorderRadius.circular(12),
      ),
    );
  }
}
