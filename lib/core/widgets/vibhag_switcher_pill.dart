import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../constants/app_colors.dart';

class VibhagSwitcherPill extends ConsumerWidget {
  const VibhagSwitcherPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final activeVibhag = ref.watch(activeVibhagProvider);
    final isMainAdmin = user?.isMainAdmin == true;

    String labelFor(String v) => isGu ? 'વિભાગ $v' : 'Vibhag $v';

    if (!isMainAdmin) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFDF3D3), Color(0xFFE6BD60)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.goldDeep, width: 1.4),
          boxShadow: [
            BoxShadow(
              color: AppColors.goldDeep.withValues(alpha: 0.25),
              offset: const Offset(0, 3),
              blurRadius: 6,
            ),
          ],
        ),
        child: Text(
          labelFor(activeVibhag),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryDarkMaroon,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFF6E7C3)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.goldBright, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: AppColors.goldDeep.withValues(alpha: 0.22),
            offset: const Offset(0, 3),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: ['A', 'B'].map((v) {
          final selected = activeVibhag == v;
          return GestureDetector(
            onTap: () =>
                ref.read(selectedAdminVibhagProvider.notifier).state = v,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 7.5),
              decoration: BoxDecoration(
                gradient: selected
                    ? const LinearGradient(
                        colors: AppColors.maroonRoyalGradient,
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      )
                    : null,
                borderRadius: BorderRadius.circular(22),
                border: selected
                    ? Border.all(color: AppColors.goldBright, width: 1.2)
                    : null,
              ),
              child: Text(
                labelFor(v),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: selected ? AppColors.goldLight : AppColors.textPrimary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
