import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants/app_colors.dart';
import '../l10n/locale_controller.dart';

class LanguageTogglePill extends ConsumerWidget {
  final bool lightOnDark;

  const LanguageTogglePill({
    super.key,
    this.lightOnDark = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLocale = ref.watch(localeControllerProvider);
    final isGujarati = currentLocale.languageCode == 'gu';

    final dark = AppColors.isDark(context);
    final fg = lightOnDark
        ? Colors.white
        : (dark ? AppColors.goldLight : AppColors.primaryMaroon);

    return InkWell(
      onTap: () {
        final nextLocale = isGujarati ? const Locale('en') : const Locale('gu');
        ref.read(localeControllerProvider.notifier).setLocale(nextLocale);
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: lightOnDark
              ? Colors.white.withValues(alpha: 0.18)
              : fg.withValues(alpha: dark ? 0.14 : 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: lightOnDark
                ? Colors.white.withValues(alpha: 0.45)
                : fg.withValues(alpha: 0.40),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.translate,
              size: 16,
              color: fg,
            ),
            const SizedBox(width: 6),
            Text(
              isGujarati ? 'ગુજરાતી' : 'EN',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
