import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/supabase_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/l10n/data_translator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_ui.dart';
import '../../../../core/widgets/mandal_logo.dart';
import '../../../chat/data/chat_providers.dart';
import '../../../members/domain/member_model.dart';

({int month, int day})? parseBirthdayMonthDay(String? rawDob) {
  final raw = rawDob?.trim() ?? '';
  if (raw.isEmpty) return null;

  // Support YYYY-MM-DD
  final iso = DateTime.tryParse(raw);
  if (iso != null) {
    return (month: iso.month, day: iso.day);
  }

  // Support DD/MM/YYYY or DD-MM-YYYY
  final parts = raw.split(RegExp(r'[/\-]'));
  if (parts.length >= 2) {
    final p0 = int.tryParse(parts[0]);
    final p1 = int.tryParse(parts[1]);
    if (p0 != null && p1 != null) {
      if (p0 >= 1 && p0 <= 31 && p1 >= 1 && p1 <= 12) {
        return (month: p1, day: p0);
      }
      if (p0 >= 1 && p0 <= 12 && p1 >= 1 && p1 <= 31) {
        return (month: p0, day: p1);
      }
    }
  }
  return null;
}

bool _matchesMonthDay(String? rawDob, DateTime target) {
  final md = parseBirthdayMonthDay(rawDob);
  return md != null && md.month == target.month && md.day == target.day;
}

bool isBirthdayToday(String? rawDob) {
  return _matchesMonthDay(rawDob, DateTime.now());
}

bool isBirthdayTomorrow(String? rawDob) {
  final tomorrow = DateTime.now().add(const Duration(days: 1));
  return _matchesMonthDay(rawDob, tomorrow);
}

const List<Map<String, String>> _dailySwaminarayanSuvichars = [
  {
    'gu': 'જે ભગવાનના ભક્ત હોય તેને કોઈનો અવગુણ ન લેવો, સૌમાં ભગવાનનું દર્શન કરવું. — વચનામૃત',
    'en': 'A true devotee sees the divine in everyone and never finds faults in others. — Vachanamrut',
  },
  {
    'gu': 'સત્સંગ વિના સાચો આનંદ અને શાંતિ મળતા નથી; નિત્ય સત્સંગ અને સેવા જ જીવનનું સાચું ધન છે.',
    'en': 'True peace and joy come from daily Satsang and selfless Seva in the Mandal.',
  },
  {
    'gu': 'શ્રીજી મહારાજનો રાજીપો એ જ આપણું પરમ ધ્યેય છે — પ્રેમ, નમ્રતા અને સંપથી સર્વ કાર્યો કરો.',
    'en': 'Earning Shriji Maharaj’s grace is our highest goal — serve with love, humility, and unity.',
  },
  {
    'gu': 'સદા સત્ય બોલવું, મૃદુ વચન કહેવા અને સૌનું હિત થાય તેવું જ આચરણ કરવું. — શિક્ષાપત્રી',
    'en': 'Speak truth gently and act always for the welfare of all beings. — Shikshapatri',
  },
  {
    'gu': 'જેમ ચંદન ઘસાય તેમ વધુ સુગંધ આપે છે, તેમ ભક્ત કસોટીમાં પણ ભક્તિ છોડતા નથી.',
    'en': 'Just as sandalwood spreads fragrance when rubbed, a true devotee’s faith shines in every test.',
  },
  {
    'gu': 'ભગવાનની સ્મૃતિ સાથે કરેલું દરેક નાનું કાર્ય પણ મહાન સેવા બની જાય છે.',
    'en': 'Even the smallest duty performed with remembrance of Bhagwan Swaminarayan becomes great Seva.',
  },
  {
    'gu': 'મંડળની એકતા અને સંપ એ જ શ્રીહરિની સૌથી પ્રિય ભેટ છે. જય સ્વામિનારાયણ 🙏',
    'en': 'Unity and harmony in our Mandal is the dearest offering to Shri Hari. Jay Swaminarayan 🙏',
  },
  {
    'gu': 'નિત્ય પૂજા, આરતી અને સત્સંગથી મન નિર્મળ થાય છે અને જીવનમાં સકારાત્મક ઊર્જા આવે છે.',
    'en': 'Daily Puja, Aarti, and Satsang purify the heart and fill life with divine positivity.',
  },
  {
    'gu': 'માતા-પિતા, ગુરુ અને સંતોની સેવા એ જ સાચો ધર્મ અને સફળ જીવનનો માર્ગ છે. — શિક્ષાપત્રી',
    'en': 'Serving parents, Guru, and saints is true Dharma and the path to a blessed life. — Shikshapatri',
  },
  {
    'gu': 'જેટલો વિશ્વાસ ભગવાનમાં વધે તેટલી જ જીવનની ચિંતાઓ ઓછી થતી જાય છે.',
    'en': 'The deeper our faith in Bhagwan Swaminarayan, the lighter every worldly worry becomes.',
  },
  {
    'gu': 'સંતોનો સમાગમ જીવના દોષો ટાળીને ભગવાન તરફની પ્રીતિ દૃઢ કરે છે. — વચનામૃત',
    'en': 'Association with genuine saints removes inner flaws and strengthens love for God. — Vachanamrut',
  },
  {
    'gu': 'નમ્રતા એ ભક્તનું સૌથી મોટું ઘરેણું છે; નમે તે સૌને ગમે અને શ્રીજીને વહાલા લાગે.',
    'en': 'Humility is the finest ornament of a devotee — pleasing to all and dear to Shriji Maharaj.',
  },
  {
    'gu': 'દુઃખમાં ધીરજ અને સુખમાં ભગવાનનો આભાર — એ જ સાચા સત્સંગીની ઓળખ છે.',
    'en': 'Patience in hardship and gratitude to God in joy — this defines a true Satsangi.',
  },
  {
    'gu': 'જે બીજાનું ભલું વિચારે છે, ભગવાન સ્વામિનારાયણ હંમેશા તેનું રક્ષણ અને કલ્યાણ કરે છે.',
    'en': 'Bhagwan Swaminarayan always protects and uplifts the one who wishes well for others.',
  },
  {
    'gu': 'ક્રોધ અને અહંકાર છોડી પ્રેમથી બોલવાથી ઘર અને મંડળ બંનેમાં સ્વર્ગ જેવું વાતાવરણ બને છે.',
    'en': 'Letting go of anger and ego brings heavenly harmony to both home and Mandal.',
  },
  {
    'gu': 'દરેક એકાદશી અને ઉત્સવના દિવસે વિશેષ ભજન-સ્મરણ કરવાથી આત્મબળ વધે છે.',
    'en': 'Devoting Ekadashi and sacred festivals to extra bhajan deepens inner spiritual strength.',
  },
  {
    'gu': 'સફળતા ભગવાનની કૃપાથી મળે છે અને પ્રયત્ન આપણી ફરજ છે — નિષ્કામ ભાવે સેવા કરતા રહો.',
    'en': 'Effort is our duty and success is God’s grace — keep serving selflessly.',
  },
  {
    'gu': 'વાણીમાં મીઠાશ, વર્તનમાં વિનય અને હૃદયમાં સ્વામિનારાયણ — એ જ શ્રેષ્ઠ જીવનશૈલી છે.',
    'en': 'Sweetness in speech, grace in conduct, and Swaminarayan in the heart — the noblest way to live.',
  },
  {
    'gu': 'સત્સંગી ક્યારેય એકલો નથી હોતો, કારણ કે શ્રીજી મહારાજ સદાય તેની સાથે જ હોય છે.',
    'en': 'A Satsangi is never alone, for Shriji Maharaj is forever walking beside them.',
  },
  {
    'gu': 'નિયમ, ધર્મ અને ભક્તિના ત્રણ પગથિયાં પર ચાલનાર ક્યારેય જીવનમાં પછડાતા નથી. — શિક્ષાપત્રી',
    'en': 'One who walks on Niyam, Dharma, and Bhakti never stumbles in life. — Shikshapatri',
  },
  {
    'gu': 'નાની-મોટી સેવામાં આગળ રહેવું એ જ મંડળના સાચા કાર્યકરની શાન છે.',
    'en': 'Stepping forward for every big or small Seva is the true pride of a Mandal karyakar.',
  },
  {
    'gu': 'સવારે ઊઠીને પ્રથમ ‘જય સ્વામિનારાયણ’ કહેવાથી આખો દિવસ શુભ અને મંગળમય બને છે.',
    'en': 'Beginning each morning with "Jay Swaminarayan" makes the entire day auspicious.',
  },
  {
    'gu': 'પોતાના દોષ જોવા અને બીજાના ગુણ જોવા — એ જ આધ્યાત્મિક પ્રગતિની ચાવી છે. — વચનામૃત',
    'en': 'Seeing our own faults and others’ virtues is the true key to spiritual growth. — Vachanamrut',
  },
  {
    'gu': 'ભગવાન રાજી થાય તેવું જીવન જીવવું, દુનિયાની વાતોની ચિંતા ન કરવી.',
    'en': 'Live in a way that pleases Bhagwan Swaminarayan rather than chasing worldly praise.',
  },
  {
    'gu': 'દાન, સેવા અને સદ્ભાવના વધારવાથી ધન અને મન બંને પવિત્ર બને છે.',
    'en': 'Charity, Seva, and goodwill purify both our wealth and our mind.',
  },
  {
    'gu': 'સમયસર સભામાં ઉપસ્થિતિ એ ગુરુ અને મંડળ પ્રત્યેના પ્રેમ અને શિસ્તનું પ્રતીક છે.',
    'en': 'Timely presence in Satsang Sabha reflects love, discipline, and devotion to Guru and Mandal.',
  },
  {
    'gu': 'જેના હૃદયમાં દયા અને ક્ષમા હોય છે, ત્યાં ભગવાનનો નિવાસ હોય છે.',
    'en': 'Where compassion and forgiveness dwell in the heart, Bhagwan resides there.',
  },
  {
    'gu': 'દરેક મુશ્કેલીમાં ‘સ્વામિનારાયણ, સ્વામિનારાયણ’ ધૂન બોલવાથી અપાર શક્તિ મળે છે.',
    'en': 'Chanting "Swaminarayan, Swaminarayan" in difficult times fills the soul with boundless strength.',
  },
  {
    'gu': 'યુવાપેઢીમાં સંસ્કાર અને સત્સંગનું સિંચન એ જ સમાજની સૌથી મોટી સેવા છે.',
    'en': 'Nurturing sanskar and satsang in youth is the greatest service to society.',
  },
  {
    'gu': 'આળસ ત્યાગી ઉત્સાહથી સત્સંગ કાર્યમાં જોડાવાથી જીવન ધન્ય બની જાય છે.',
    'en': 'Giving up laziness and joining Satsang activities with enthusiasm makes life truly blessed.',
  },
  {
    'gu': 'શ્રી સ્વામિનારાયણ ભગવાનની કૃપાથી આપણો આજનો દિવસ ભક્તિ, સેવા અને આનંદથી ભરપૂર રહે. 🙏',
    'en': 'May today be filled with devotion, Seva, and joy by the grace of Bhagwan Swaminarayan. 🙏',
  },
];

String _todaySwaminarayanSuvichar({required bool isGu}) {
  final now = DateTime.now();
  final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
  final item = _dailySwaminarayanSuvichars[
      dayOfYear % _dailySwaminarayanSuvichars.length];
  return isGu ? item['gu']! : item['en']!;
}

class DailyNoticeCard extends ConsumerWidget {
  final bool canEdit;

  const DailyNoticeCard({super.key, this.canEdit = false});

  Future<void> _showEditNoticeDialog(
    BuildContext context,
    AppLocalizations l10n,
    String currentTitle,
    String currentBody,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final titleCtrl = TextEditingController(text: currentTitle);
    final bodyCtrl = TextEditingController(text: currentBody);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGu ? 'દૈનિક સુવિચાર / નોટિસ' : 'Daily Notice / Suvichar'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: InputDecoration(
                  labelText: isGu ? 'શીર્ષક (વૈકલ્પિક)' : 'Title (Optional)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: bodyCtrl,
                minLines: 3,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: isGu ? 'સુવિચાર અથવા સૂચના' : 'Notice / Suvichar',
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (currentBody.isNotEmpty)
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop(false);
                try {
                  await Supabase.instance.client
                      .from('mandal_notices')
                      .update({'is_active': false})
                      .eq('is_active', true);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isGu
                              ? 'ઓટો દૈનિક સ્વામિનારાયણ સુવિચાર ચાલુ થયો!'
                              : 'Switched back to Auto Daily Swaminarayan Suvichar!',
                        ),
                        backgroundColor: AppColors.successGreen,
                      ),
                    );
                  }
                } catch (_) {}
              },
              child: Text(isGu ? 'ઓટો સુવિચાર' : 'Auto Suvichar'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(96, 40)),
            child: Text(l10n.save),
          ),
        ],
      ),
    );

    if (saved == true && bodyCtrl.text.trim().isNotEmpty) {
      try {
        final client = Supabase.instance.client;
        final title = titleCtrl.text.trim();
        final body = bodyCtrl.text.trim();
        await client.from('mandal_notices').insert({
          'title': title,
          'body': body,
          'is_active': true,
          'created_by': client.auth.currentUser?.id,
        });
        try {
          await client.functions.invoke(
            'send-push-notification',
            body: {
              'kind': 'notice',
              'title': title,
              'body': body,
            },
          );
        } catch (_) {}
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isGu ? 'નોટિસ અપડેટ થઈ!' : 'Notice published!'),
              backgroundColor: AppColors.successGreen,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$e'),
              backgroundColor: AppColors.errorRed,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!SupabaseConfig.isConfigured) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: resilientRealtimeStream(
        () => Supabase.instance.client
            .from('mandal_notices')
            .stream(primaryKey: ['id'])
            .eq('is_active', true)
            .order('created_at', ascending: false)
            .limit(1),
        restFallback: () async {
          final rows = await SupabaseConfig.runWithAuthRetry(
            () => Supabase.instance.client
                .from('mandal_notices')
                .select()
                .eq('is_active', true)
                .order('created_at', ascending: false)
                .limit(1),
          );
          return List<Map<String, dynamic>>.from(rows as List);
        },
      ),
      builder: (context, snap) {
        final rows = snap.data ?? [];
        final notice = rows.isNotEmpty ? rows.first : null;
        final title = (notice?['title'] as String? ?? '').trim();
        final body = (notice?['body'] as String? ?? '').trim();
        final autoSuvichar = _todaySwaminarayanSuvichar(isGu: isGu);

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: RoyalFiligreeCard(
            glowColor: AppColors.kesarGlow,
            cornerLength: 20,
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const RoyalGlowingDiya(size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title.isNotEmpty
                          ? TranslatedText(
                              title,
                              style: RoyalFonts.display(
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.isDark(context)
                                    ? AppColors.goldLight
                                    : AppColors.primaryMaroon,
                              ),
                            )
                          : Embossed3DText(
                              isGu
                                  ? 'આજનો સુવિચાર / નોટિસ'
                                  : 'Mandal Notice / Suvichar',
                              fontSize: 16.5,
                              isGold: AppColors.isDark(context),
                              textAlign: TextAlign.left,
                              baseColor: AppColors.isDark(context)
                                  ? AppColors.goldLight
                                  : AppColors.primaryMaroon,
                            ),
                      const SizedBox(height: 5),
                      body.isNotEmpty
                          ? TranslatedText(
                              body,
                              style: RoyalFonts.body(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMain(context),
                                height: 1.42,
                              ),
                            )
                          : Text(
                              autoSuvichar,
                              style: RoyalFonts.body(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMain(context),
                                height: 1.42,
                              ),
                            ),
                    ],
                  ),
                ),
                if (canEdit)
                  IconButton(
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: AppColors.isDark(context)
                          ? AppColors.goldLight
                          : AppColors.primaryMaroon,
                    ),
                    onPressed: () =>
                        _showEditNoticeDialog(context, l10n, title, body),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class TodayBirthdaysCard extends ConsumerStatefulWidget {
  final List<Member> activeMembers;

  const TodayBirthdaysCard({super.key, required this.activeMembers});

  @override
  ConsumerState<TodayBirthdaysCard> createState() => _TodayBirthdaysCardState();
}

class _TodayBirthdaysCardState extends ConsumerState<TodayBirthdaysCard> {
  final Set<String> _wishedIds = {};

  Future<void> _sendWish(Member m, AppLocalizations l10n) async {
    final isGu = l10n.localeName == 'gu';
    setState(() => _wishedIds.add(m.id));
    try {
      final repo = ref.read(chatRepositoryProvider);
      final cid = await repo.getOrCreateConversation(memberId: m.id);
      final msg = isGu
          ? 'જય સ્વામિનારાયણ ${m.fullName} 🙏\nનંદ કિશોર મંડળ લોયાધામ તરફથી આપને જન્મદિવસની ખૂબ ખૂબ શુભેચ્છાઓ! 🎂🎉'
          : 'Jay Swaminarayan ${m.fullName} 🙏\nWishing you a very Happy Birthday from Nand Kishor Mandal Loyadham! 🎂🎉';
      await repo.sendMessage(conversationId: cid, messageText: msg);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu
                ? '${m.fullName} ને જન્મદિવસની શુભેચ્છા મોકલાઈ!'
                : 'Birthday wish sent to ${m.fullName}!',
          ),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _wishedIds.remove(m.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final birthdayMembers = widget.activeMembers
        .where((m) => isBirthdayToday(m.dateOfBirth))
        .toList();

    if (birthdayMembers.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: RoyalFiligreeCard(
        glowColor: AppColors.lotusPink,
        padding: const EdgeInsets.all(13),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.cake_outlined,
                    color: AppColors.primaryMaroon,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isGu
                        ? 'આજના જન્મદિવસ (${birthdayMembers.length})'
                        : 'Today\'s Birthdays (${birthdayMembers.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                      color: AppColors.primaryMaroon,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...birthdayMembers.map((m) {
                final wished = _wishedIds.contains(m.id);
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.primaryMaroon,
                    foregroundColor: Colors.white,
                    child: Text(
                      '${m.memberNumber}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: TranslatedText(
                    m.fullName,
                    isPersonName: true,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(m.mobileNumber),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: isGu ? 'રોયલ બર્થડે કાર્ડ' : 'Birthday Card',
                        icon: const Icon(
                          Icons.card_giftcard_rounded,
                          color: AppColors.primaryMaroon,
                          size: 20,
                        ),
                        onPressed: () => showRoyalBirthdayCardDialog(
                          context,
                          member: m,
                          isGu: isGu,
                        ),
                      ),
                      OutlinedButton(
                        onPressed: wished ? null : () => _sendWish(m, l10n),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        child: Text(
                          wished
                              ? (isGu ? 'મોકલાઈ ✓' : 'Sent ✓')
                              : (isGu ? 'શુભેચ્છા મોકલો' : 'Send Wish'),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
        ),
      ),
    );
  }
}

class TomorrowBirthdaysCard extends StatelessWidget {
  final List<Member> activeMembers;

  const TomorrowBirthdaysCard({super.key, required this.activeMembers});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final bdayMembers =
        activeMembers.where((m) => isBirthdayTomorrow(m.dateOfBirth)).toList();

    if (bdayMembers.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: RoyalFiligreeCard(
        glowColor: AppColors.secondarySaffron,
        padding: const EdgeInsets.all(14),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    color: AppColors.primaryMaroon,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isGu
                          ? 'આવતીકાલે જન્મદિવસ (${bdayMembers.length})'
                          : 'Birthdays Tomorrow (${bdayMembers.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...bdayMembers.map((m) {
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor:
                        AppColors.accentGold.withValues(alpha: 0.25),
                    child: Text(
                      '${m.memberNumber}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDarkMaroon,
                      ),
                    ),
                  ),
                  title: TranslatedText(
                    m.fullName,
                    isPersonName: true,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text('${m.mobileNumber} • વિભાગ ${m.vibhag}'),
                );
              }),
            ],
        ),
      ),
    );
  }
}

const List<String> _guMonths = [
  'જાન્યુઆરી',
  'ફેબ્રુઆરી',
  'માર્ચ',
  'એપ્રિલ',
  'મે',
  'જૂન',
  'જુલાઈ',
  'ઓગસ્ટ',
  'સપ્ટેમ્બર',
  'ઓક્ટોબર',
  'નવેમ્બર',
  'ડિસેમ્બર',
];

const List<String> _enMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

Future<void> showRoyalBirthdayCardDialog(
  BuildContext context, {
  required Member member,
  required bool isGu,
}) async {
  final cardKey = GlobalKey();
  final photoUrl = Member.normalizePhotoUrl(member.photoUrl) ??
      Member.normalizePhotoUrl(member.chatPhotoUrl);
  final md = parseBirthdayMonthDay(member.dateOfBirth);
  final dateLabel = md != null
      ? '${md.day} ${isGu ? _guMonths[md.month - 1] : _enMonths[md.month - 1]}'
      : '';

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      var sharing = false;
      return StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  key: cardKey,
                  child: Container(
                    width: 340,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF7A1C1C),
                          Color(0xFF530E0E),
                          Color(0xFF7A1C1C),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: AppColors.goldBright,
                        width: 3,
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8EC),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: AppColors.goldBright,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const MandalLogo(size: 56),
                          const SizedBox(height: 8),
                          Text(
                            isGu
                                ? '|| જય સ્વામિનારાયણ ||'
                                : '|| Jay Swaminarayan ||',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isGu
                                ? '🎂 જન્મદિવસની હાર્દિક શુભેચ્છાઓ 🎂'
                                : '🎂 Happy Birthday Wishes 🎂',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.goldBright,
                                width: 2.5,
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 40,
                              backgroundColor: AppColors.primaryMaroon,
                              child: photoUrl != null
                                  ? ClipOval(
                                      child: Image.network(
                                        photoUrl,
                                        width: 80,
                                        height: 80,
                                        fit: BoxFit.cover,
                                        alignment: const Alignment(0, -0.75),
                                        errorBuilder: (_, __, ___) => Text(
                                          member.fullName.isNotEmpty
                                              ? member.fullName[0].toUpperCase()
                                              : '?',
                                          style: const TextStyle(
                                            fontSize: 28,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.goldLight,
                                          ),
                                        ),
                                      ),
                                    )
                                  : Text(
                                      member.fullName.isNotEmpty
                                          ? member.fullName[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.goldLight,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TranslatedText(
                            member.fullName,
                            isPersonName: true,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDarkMaroon,
                            ),
                          ),
                          if (dateLabel.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.accentGold.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                dateLabel,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryMaroon,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            isGu
                                ? 'શ્રીજી મહારાજ આપને નિરોગી દીર્ઘાયુ અને સત્સંગમાં અખંડ સુખ-શાંતિ અર્પે એ જ પ્રાર્થના.'
                                : 'May Bhagwan Swaminarayan bless you with health, joy, and eternal Satsang.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Divider(color: AppColors.goldBorder),
                          Text(
                            isGu
                                ? 'નંદ કિશોર મંડળ લોયાધામ'
                                : 'Nand Kishor Mandal Loyadham',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: sharing
                          ? null
                          : () async {
                              setDialogState(() => sharing = true);
                              try {
                                final boundary = cardKey.currentContext
                                    ?.findRenderObject() as RenderRepaintBoundary?;
                                if (boundary != null) {
                                  final image = await boundary.toImage(
                                    pixelRatio: 3.0,
                                  );
                                  final byteData = await image.toByteData(
                                    format: ui.ImageByteFormat.png,
                                  );
                                  if (byteData != null) {
                                    final bytes = byteData.buffer.asUint8List();
                                    final wishText = isGu
                                        ? 'જય સ્વામિનારાયણ ${member.fullName} 🙏\nનંદ કિશોર મંડળ લોયાધામ તરફથી આપને જન્મદિવસની ખૂબ ખૂબ શુભેચ્છાઓ! 🎂🎉'
                                        : 'Jay Swaminarayan ${member.fullName} 🙏\nHappy Birthday from Nand Kishor Mandal Loyadham! 🎂🎉';
                                    await Share.shareXFiles(
                                      [
                                        XFile.fromData(
                                          bytes,
                                          mimeType: 'image/png',
                                          name:
                                              'birthday_${member.memberNumber}.png',
                                        ),
                                      ],
                                      text: wishText,
                                    );
                                  }
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setDialogState(() => sharing = false);
                                }
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.successGreen,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: Text(
                        sharing
                            ? (isGu ? 'તૈયાર થાય છે...' : 'Preparing...')
                            : (isGu ? 'WhatsApp / શેર કરો' : 'Share Card'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: Text(isGu ? 'બંધ કરો' : 'Close'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class MonthlyBirthdaysQuickCard extends ConsumerWidget {
  final List<Member> activeMembers;

  const MonthlyBirthdaysQuickCard({super.key, required this.activeMembers});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final nowMonth = DateTime.now().month;
    final thisMonthCount = activeMembers.where((m) {
      final md = parseBirthdayMonthDay(m.dateOfBirth);
      return md != null && md.month == nowMonth;
    }).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showMonthlyBirthdaysSheet(
          context,
          ref: ref,
          activeMembers: activeMembers,
          isGu: isGu,
        ),
        child: RoyalFiligreeCard(
          glowColor: AppColors.accentGold,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 17,
                backgroundColor: Color(0xFFFFF1D6),
                child: Icon(
                  Icons.cake_rounded,
                  color: AppColors.primaryMaroon,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isGu
                          ? '${_guMonths[nowMonth - 1]}ના જન્મદિવસ ($thisMonthCount)'
                          : '${_enMonths[nowMonth - 1]} Birthdays ($thisMonthCount)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.isDark(context)
                            ? AppColors.goldLight
                            : AppColors.primaryMaroon,
                      ),
                    ),
                    Text(
                      isGu
                          ? 'આખા મહિનાની યાદી જુઓ અને રોયલ બર્થડે કાર્ડ શેર કરો'
                          : 'View monthly birthday calendar & share Royal cards',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.isDark(context)
                    ? AppColors.goldLight
                    : AppColors.primaryMaroon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showMonthlyBirthdaysSheet(
  BuildContext context, {
  required WidgetRef ref,
  required List<Member> activeMembers,
  required bool isGu,
}) {
  var selectedMonth = DateTime.now().month;
  final today = DateTime.now();

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.backgroundWarm,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final monthItems = <({Member member, int day})>[];
          for (final m in activeMembers) {
            final md = parseBirthdayMonthDay(m.dateOfBirth);
            if (md != null && md.month == selectedMonth) {
              monthItems.add((member: m, day: md.day));
            }
          }
          monthItems.sort((a, b) => a.day.compareTo(b.day));

          return DraggableScrollableSheet(
            initialChildSize: 0.72,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            expand: false,
            builder: (ctx, scrollCtrl) {
              return Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.goldBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded),
                          color: AppColors.primaryMaroon,
                          onPressed: () => setSheetState(() {
                            selectedMonth =
                                selectedMonth == 1 ? 12 : selectedMonth - 1;
                          }),
                        ),
                        Expanded(
                          child: Text(
                            isGu
                                ? '🎂 ${_guMonths[selectedMonth - 1]} (${monthItems.length})'
                                : '🎂 ${_enMonths[selectedMonth - 1]} (${monthItems.length})',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded),
                          color: AppColors.primaryMaroon,
                          onPressed: () => setSheetState(() {
                            selectedMonth =
                                selectedMonth == 12 ? 1 : selectedMonth + 1;
                          }),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: monthItems.isEmpty
                        ? Center(
                            child: Text(
                              isGu
                                  ? 'આ મહિનામાં કોઈ સભ્યનો જન્મદિવસ નથી'
                                  : 'No birthdays in this month',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.all(16),
                            itemCount: monthItems.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, i) {
                              final item = monthItems[i];
                              final m = item.member;
                              final isToday = selectedMonth == today.month &&
                                  item.day == today.day;
                              return Card(
                                color: isToday
                                    ? const Color(0xFFFFF4DC)
                                    : AppColors.surfaceWhite,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: isToday
                                        ? AppColors.goldBright
                                        : AppColors.goldBorder,
                                  ),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: isToday
                                        ? AppColors.primaryMaroon
                                        : AppColors.accentGold
                                            .withValues(alpha: 0.25),
                                    foregroundColor: isToday
                                        ? Colors.white
                                        : AppColors.primaryDarkMaroon,
                                    child: Text(
                                      '${item.day}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  title: TranslatedText(
                                    m.fullName,
                                    isPersonName: true,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    isToday
                                        ? (isGu
                                            ? '🎉 આજે જન્મદિવસ! • #${m.memberNumber}'
                                            : '🎉 Birthday Today! • #${m.memberNumber}')
                                        : '${item.day} ${isGu ? _guMonths[selectedMonth - 1] : _enMonths[selectedMonth - 1]} • #${m.memberNumber}',
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  trailing: IconButton(
                                    tooltip: isGu
                                        ? 'રોયલ બર્થડે કાર્ડ શેર કરો'
                                        : 'Share Birthday Card',
                                    icon: const Icon(
                                      Icons.card_giftcard_rounded,
                                      color: AppColors.primaryMaroon,
                                    ),
                                    onPressed: () => showRoyalBirthdayCardDialog(
                                      ctx,
                                      member: m,
                                      isGu: isGu,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );
}
