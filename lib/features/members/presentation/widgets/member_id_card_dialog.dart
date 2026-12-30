import 'package:flutter/material.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/l10n/data_translator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_magic.dart';
import '../../../../core/widgets/mandal_logo.dart';
import '../../domain/member_model.dart';

Future<void> showMemberIdCardDialog(BuildContext context, Member member) {
  final l10n = AppLocalizations.of(context)!;
  final isGu = l10n.localeName == 'gu';
  final qrPayload = 'NKM-MEMBER:${member.id}:${member.memberNumber}';

  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Magic3DTiltCard(
          borderRadius: 22,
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primaryMaroon, AppColors.primaryDarkMaroon],
                ),
                border: Border(
                  bottom: BorderSide(color: AppColors.accentGold, width: 1.5),
                ),
              ),
              child: Row(
                children: [
                  const MandalLogo(size: 40, showBorder: false),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.appTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          isGu ? 'ડિજિટલ સભ્ય ઓળખપત્ર' : 'DIGITAL MEMBER ID CARD',
                          style: const TextStyle(
                            color: AppColors.accentGold,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: AppColors.goldMetallicGradient,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 38,
                      backgroundColor: AppColors.primaryMaroon,
                      child: member.displayPhotoUrl != null
                          ? ClipOval(
                              child: Image.network(
                                member.displayPhotoUrl!,
                                width: 76,
                                height: 76,
                                fit: BoxFit.cover,
                                alignment: const Alignment(0, -0.78),
                                errorBuilder: (_, __, ___) => Text(
                                  '#${member.memberNumber}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            )
                          : Text(
                              '#${member.memberNumber}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TranslatedText(
                    member.fullName,
                    isPersonName: true,
                    textAlign: TextAlign.center,
                    style: RoyalFonts.display(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryMaroon,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentGold.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.goldBorder.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Text(
                      '${isGu ? 'સભ્ય નં.' : 'No.'} #${member.memberNumber} • ${isGu ? 'વિભાગ' : 'Vibhag'} ${member.vibhag} • ${member.mobileNumber}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                  ),
                  if (member.address != null && member.address!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    TranslatedText(
                      member.address!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.goldBorder),
                    ),
                    child: QrImageView(
                      data: qrPayload,
                      version: QrVersions.auto,
                      size: 140,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: AppColors.primaryDarkMaroon,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isGu
                        ? 'સભામાં હાજરી પુરાવવા એડમિનને આ QR કોડ બતાવો'
                        : 'Show this QR code to Admin to mark Sabha attendance',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.jaySwaminarayan,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryMaroon,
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
    ),
  );
}
