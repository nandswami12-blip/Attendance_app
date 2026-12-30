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

/// Royal About Mandal dialog used across Member Dashboard and Settings.
Future<void> showRoyalAboutMandalDialog(
  BuildContext context, {
  required String appTitle,
  required String jaySwaminarayan,
  required bool isGu,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: AppColors.royalIvoryCardGradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.accentGold, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primaryMaroon,
                      AppColors.primaryDarkMaroon,
                    ],
                  ),
                  border: Border(
                    bottom: BorderSide(color: AppColors.accentGold, width: 1.5),
                  ),
                ),
                child: Column(
                  children: [
                    const MandalLogo(size: 76),
                    const SizedBox(height: 10),
                    Text(
                      appTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.goldLight,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      jaySwaminarayan,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isGu
                          ? 'શ્રી સ્વામિનારાયણ મંદિર લોયાધામ — નંદ કિશોર મંડળ\nસત્સંગ, સેવા, સંપ અને સંસ્કારનું પાવન ધામ.'
                          : 'Shree Swaminarayan Mandir Loyadham — Nand Kishor Mandal\nA sacred fellowship of Satsang, Seva, Unity, and Sanskar.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accentGold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.goldBorder.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            isGu
                                ? '• વિભાગ A અને વિભાગ B'
                                : '• Vibhag A & Vibhag B',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isGu
                                ? '• નિત્ય સત્સંગ સભા • યુવા ઉત્સવ • મંડળ સેવા'
                                : '• Weekly Satsang Sabha • Youth Utsav • Mandal Seva',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(isGu ? 'બંધ કરો' : 'Close'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
