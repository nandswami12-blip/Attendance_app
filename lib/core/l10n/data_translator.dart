import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'locale_controller.dart';

final dataTranslatorProvider =
    ChangeNotifierProvider<DataTranslationService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return DataTranslationService(prefs);
});

/// Lightweight hybrid translator for Supabase dynamic strings (`en` <-> `gu`).
/// Uses an in-memory + SharedPreferences persistent cache, deduplicates in-flight
/// requests, and skips API calls when text is already in the target script.
class DataTranslationService extends ChangeNotifier {
  static const String _prefsKey = 'data_tr_cache_v4';
  static const int _maxCacheEntries = 2000;

  final SharedPreferences _prefs;
  final Map<String, String> _cache = {};
  final Set<String> _inFlight = {};
  final List<_QueueItem> _queue = [];
  int _activeRequests = 0;
  static const int _maxConcurrent = 4;
  Timer? _persistTimer;

  static final RegExp _latinRegex = RegExp(r'[A-Za-z]');
  static final RegExp _gujaratiRegex = RegExp(r'[\u0A80-\u0AFF]');

  DataTranslationService(this._prefs) {
    _loadCache();
  }

  void _loadCache() {
    try {
      final raw = _prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          if (k is String && v is String) {
            _cache[k] = v;
          }
        });
      }
    } catch (_) {}
  }

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(seconds: 2), () {
      try {
        if (_cache.length > _maxCacheEntries) {
          final keysToRemove =
              _cache.keys.take(_cache.length - _maxCacheEntries).toList();
          for (final k in keysToRemove) {
            _cache.remove(k);
          }
        }
        _prefs.setString(_prefsKey, jsonEncode(_cache));
      } catch (_) {}
    });
  }

  bool needsTranslation(String text, String targetLang) {
    final t = text.trim();
    if (t.isEmpty) return false;
    if (targetLang == 'gu') {
      return _latinRegex.hasMatch(t);
    }
    if (targetLang == 'en') {
      return _gujaratiRegex.hasMatch(t);
    }
    return false;
  }

  static const Map<String, String> _quickGujaratiWords = {
    'satsang': 'સત્સંગ',
    'sabha': 'સભા',
    'nand': 'નંદ',
    'kishor': 'કિશોર',
    'nandkishor': 'નંદકિશોર',
    'mandal': 'મંડળ',
    'loyadham': 'લોયાધામ',
    'birthday': 'જન્મદિવસ',
    'janmadivas': 'જન્મદિવસ',
    'mangal': 'મંગલ',
    'utsav': 'ઉત્સવ',
    'mahotsav': 'મહોત્સવ',
    'mandir': 'મંદિર',
    'prasad': 'પ્રસાદ',
    'aarti': 'આરતી',
    'seva': 'સેવા',
    'surat': 'સુરત',
    'ravi': 'રવિ',
    'bhajan': 'ભજન',
    'kirtan': 'કીર્તન',
    'katha': 'કથા',
    'bhagat': 'ભગત',
    'devarshi': 'દેવર્ષિ',
    'devarshibhagat': 'દેવર્ષિભગત',
    'prince': 'પ્રિન્સ',
    'pal': 'પાલ',
    'raj': 'રાજ',
    'meet': 'મીત',
    'deep': 'દીપ',
    'ved': 'વેદ',
    'kunj': 'કુંજ',
    'parth': 'પાર્થ',
    'tatva': 'તત્વ',
    'jay': 'જય',
    'dev': 'દેવ',
    'savani': 'સવાણી',
    'rushit': 'ઋષિત',
    'kaswala': 'કાસ્વાલા',
    'kathiriya': 'કથીરિયા',
    'dudhat': 'દુધાત',
    'monar': 'મોનાર',
    'italiya': 'ઈટાલીયા',
    'asalaliya': 'અસલાલીયા',
    'gajera': 'ગજેરા',
    'savaliya': 'સાવલિયા',
    'jeel': 'જીલ',
    'jill': 'જીલ',
    'yash': 'યશ',
    'vasani': 'વાસાણી',
    'vastani': 'વસ્તાની',
    'buha': 'બુહા',
    'kasadiya': 'કસાડીયા',
    'kashadiya': 'કસાડીયા',
    'kachhadiya': 'કછાડીયા',
    'koradiya': 'કોરાડીયા',
    'dankhara': 'ડાંખરા',
    'dakhra': 'ડાંખરા',
    'vaghasiya': 'વઘાસીયા',
    'radadiya': 'રાદડીયા',
    'vekariya': 'વેકરીયા',
    'jogani': 'જોગણી',
    'kashyap': 'કશ્યપ',
    'patel': 'પટેલ',
    'dharmik': 'ધાર્મિક',
    'haresh': 'હરેશ',
    'hareshbhai': 'હરેશભાઈ',
    'aksh': 'અક્ષ',
    'dhruv': 'ધ્રુવ',
    'manoj': 'મનોજ',
    'manojbhai': 'મનોજભાઈ',
    'namra': 'નમ્ર',
    'purv': 'પૂર્વ',
    'poorv': 'પૂર્વ',
    'dinesh': 'દિનેશ',
    'dineshbhai': 'દિનેશભાઈ',
    'ridham': 'રિધમ',
    'riddham': 'રિધમ',
    'priyank': 'પ્રિયાંક',
    'darshan': 'દર્શન',
    'girish': 'ગિરીશ',
    'girishbhai': 'ગિરીશભાઈ',
    'nirmit': 'નિર્મિત',
    'gulab': 'ગુલાબ',
    'gulabbhai': 'ગુલાબભાઈ',
    'kalpesh': 'કલ્પેશ',
    'kalpeshbhai': 'કલ્પેશભાઈ',
    'yogesh': 'યોગેશ',
    'yogeshbhai': 'યોગેશભાઈ',
    'paresh': 'પરેશ',
    'pareshbhai': 'પરેશભાઈ',
    'jash': 'જશ',
    'bharat': 'ભરત',
    'bharatbhai': 'ભરતભાઈ',
    'asodariya': 'અસોદરીયા',
    'kirtibhai': 'કીર્તિભાઈ',
  };

  String _instantMandalFallback(String text, String targetLang) {
    if (targetLang != 'gu') return text;
    return text.replaceAllMapped(RegExp(r'[A-Za-z]+'), (m) {
      final word = m.group(0)!;
      final lower = word.toLowerCase();
      return _quickGujaratiWords[lower] ?? word;
    });
  }

  /// Returns translated string if cached, else schedules async translation and
  /// returns an instant fallback (replacing common Mandal words) in the meantime.
  String translateOrQueue(
    String text,
    String targetLang, {
    bool isPersonName = false,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !needsTranslation(trimmed, targetLang)) {
      return text;
    }

    final instant = _instantMandalFallback(text, targetLang);
    if (!needsTranslation(instant, targetLang)) {
      return instant;
    }

    final key = '${isPersonName ? 'name' : 'txt'}|$targetLang|$trimmed';
    final cached = _cache[key];
    if (cached != null) {
      return cached;
    }

    if (!_inFlight.contains(key)) {
      _inFlight.add(key);
      _queue.add(
        _QueueItem(
          key: key,
          text: trimmed,
          targetLang: targetLang,
          isPersonName: isPersonName,
        ),
      );
      _drainQueue();
    }
    return instant;
  }

  void _drainQueue() {
    while (_activeRequests < _maxConcurrent && _queue.isNotEmpty) {
      final item = _queue.removeAt(0);
      _activeRequests++;
      _fetchTranslation(item).whenComplete(() {
        _activeRequests--;
        _drainQueue();
      });
    }
  }

  Future<String?> _transliterateWordToGujarati(String word) async {
    final lower = word.toLowerCase();
    final quick = _quickGujaratiWords[lower];
    if (quick != null) return quick;
    final uri = Uri.https(
      'inputtools.google.com',
      '/request',
      {
        'text': word,
        'itc': 'gu-t-i0-und',
        'num': '1',
        'cp': '0',
        'cs': '1',
        'ie': 'utf-8',
        'oe': 'utf-8',
      },
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 5));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is List &&
          decoded.length >= 2 &&
          decoded[0] == 'SUCCESS' &&
          decoded[1] is List &&
          (decoded[1] as List).isNotEmpty) {
        final first = (decoded[1] as List)[0];
        if (first is List &&
            first.length >= 2 &&
            first[1] is List &&
            (first[1] as List).isNotEmpty) {
          final cand = (first[1] as List)[0]?.toString().trim();
          if (cand != null && cand.isNotEmpty) return cand;
        }
      }
    }
    return null;
  }

  Future<void> _fetchTranslation(_QueueItem item) async {
    try {
      if (item.isPersonName && item.targetLang == 'gu') {
        final parts = item.text.split(RegExp(r'\s+'));
        final out = <String>[];
        for (final p in parts) {
          if (p.isEmpty) continue;
          if (_latinRegex.hasMatch(p)) {
            final clean = p.replaceAll(RegExp(r'[^A-Za-z]'), '');
            if (clean.isEmpty) {
              out.add(p);
            } else {
              final tr = await _transliterateWordToGujarati(clean);
              out.add(tr ?? p);
            }
          } else {
            out.add(p);
          }
        }
        final result = out.join(' ').trim();
        if (result.isNotEmpty) {
          _cache[item.key] = result;
          _schedulePersist();
          notifyListeners();
        }
        return;
      }

      final sourceLang = item.targetLang == 'gu' ? 'en' : 'gu';
      final uri = Uri.https(
        'translate.googleapis.com',
        '/translate_a/single',
        {
          'client': 'gtx',
          'sl': sourceLang,
          'tl': item.targetLang,
          'dt': 't',
          'q': item.text,
        },
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded[0] is List) {
          final buf = StringBuffer();
          for (final seg in decoded[0] as List) {
            if (seg is List && seg.isNotEmpty && seg[0] is String) {
              buf.write(seg[0]);
            }
          }
          final translated = buf.toString().trim();
          if (translated.isNotEmpty) {
            _cache[item.key] = translated;
            _schedulePersist();
            notifyListeners();
          }
        }
      }
    } catch (_) {
      // Offline / transient failure: keep original text cleanly without error.
    } finally {
      _inFlight.remove(item.key);
    }
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    super.dispose();
  }
}

class _QueueItem {
  final String key;
  final String text;
  final String targetLang;
  final bool isPersonName;

  _QueueItem({
    required this.key,
    required this.text,
    required this.targetLang,
    this.isPersonName = false,
  });
}

/// Drop-in Text widget for dynamic Supabase database values that automatically
/// translates/transliterates between English and Gujarati based on app locale.
class TranslatedText extends ConsumerWidget {
  final String text;
  final String prefix;
  final String suffix;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool isPersonName;

  const TranslatedText(
    this.text, {
    super.key,
    this.prefix = '',
    this.suffix = '',
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.isPersonName = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(localeControllerProvider).languageCode;
    final translator = ref.watch(dataTranslatorProvider);
    final converted = translator.translateOrQueue(
      text,
      lang,
      isPersonName: isPersonName,
    );
    return Text(
      '$prefix$converted$suffix',
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
