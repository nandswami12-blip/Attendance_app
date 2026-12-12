import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Displays the official NAND KISHOR MANDAL LOYADHAM logo
/// while preserving its exact original design and proportions.
class MandalLogo extends StatelessWidget {
  final double size;
  final bool showBorder;

  const MandalLogo({
    super.key,
    this.size = 120,
    this.showBorder = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.12),
        border: showBorder
            ? Border.all(color: AppColors.accentGold, width: 2)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/images/mandal_logo.jpg',
        fit: BoxFit.contain,
        semanticLabel: 'NAND KISHOR MANDAL LOYADHAM Official Logo',
      ),
    );
  }
}
