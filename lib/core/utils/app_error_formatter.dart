import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Converts raw technical exceptions (PostgrestException, SocketException,
/// AuthException, TimeoutException, etc.) into clear, user-friendly messages
/// in Gujarati or English.
class AppErrorFormatter {
  AppErrorFormatter._();

  static String format(Object error, {bool isGu = true}) {
    if (kDebugMode) {
      debugPrint('[AppErrorFormatter] Raw error: $error');
    }

    if (error is SocketException) {
      return isGu
          ? 'ઇન્ટરનેટ કનેક્શન નથી. કૃપા કરીને Wi-Fi અથવા મોબાઈલ ડેટા તપાસો.'
          : 'No internet connection. Please check your Wi-Fi or mobile data.';
    }

    if (error is TimeoutException) {
      return isGu
          ? 'સર્વર સાથે જોડાવામાં વધુ સમય લાગી રહ્યો છે. થોડી વાર પછી ફરી પ્રયાસ કરો.'
          : 'Server took too long to respond. Please try again.';
    }

    if (error is AuthException) {
      final lower = error.message.toLowerCase();
      if (lower.contains('invalid login credentials') ||
          lower.contains('invalid_credentials')) {
        return isGu
            ? 'મોબાઈલ નંબર/ઈમેઈલ અથવા પાસવર્ડ ખોટો છે.'
            : 'Incorrect mobile number/email or password.';
      }
      if (lower.contains('email not confirmed')) {
        return isGu
            ? 'આ એકાઉન્ટનું ઈમેઈલ વેરિફાઈ નથી. કૃપા કરીને મુખ્ય એડમિનનો સંપર્ક કરો.'
            : 'Account email is not verified. Please contact Main Admin.';
      }
      if (lower.contains('rate limit') || lower.contains('too many')) {
        return isGu
            ? 'ઘણા બધા પ્રયાસો થયા છે. કૃપા કરીને થોડી મિનિટ પછી ફરી પ્રયાસ કરો.'
            : 'Too many attempts. Please wait a few minutes and try again.';
      }
    }

    final raw = error.toString();
    final lower = raw.toLowerCase();

    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('clientexception') ||
        lower.contains('connection refused') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection closed')) {
      return isGu
          ? 'ઇન્ટરનેટ કનેક્શન તૂટી ગયું છે. કૃપા કરીને નેટવર્ક તપાસી ફરી પ્રયાસ કરો.'
          : 'Network connection lost. Please check your internet and try again.';
    }

    if (lower.contains('timed out') || lower.contains('timeoutexception')) {
      return isGu
          ? 'સર્વર સાથે જોડાવામાં વધુ સમય લાગી રહ્યો છે. થોડી વાર પછી ફરી પ્રયાસ કરો.'
          : 'Connection timed out. Please try again.';
    }

    if (lower.contains('23505') ||
        lower.contains('duplicate key') ||
        lower.contains('already exists')) {
      return isGu
          ? 'આ માહિતી પહેલેથી ઉમેરેલી છે (ડુપ્લિકેટ એન્ટ્રી).'
          : 'This record already exists (duplicate entry).';
    }

    if (lower.contains('23503') || lower.contains('foreign key')) {
      return isGu
          ? 'આ માહિતી અન્ય રેકોર્ડ સાથે જોડાયેલી હોવાથી બદલી શકાતી નથી.'
          : 'This item is linked to other records and cannot be modified.';
    }

    if (lower.contains('unauthorized') ||
        lower.contains('p0001') ||
        lower.contains('jwt') ||
        lower.contains('42501') ||
        lower.contains('permission denied')) {
      return isGu
          ? 'તમારું લોગિન સેશન સમાપ્ત થયું છે અથવા આ કાર્યની મંજૂરી નથી. કૃપા કરીને ફરી પ્રયાસ કરો.'
          : 'Your session expired or you do not have permission. Please try again.';
    }

    if (lower.contains('forbidden') || lower.contains('missing')) {
      return isGu
          ? 'આ કાર્ય કરવા માટે તમને મંજૂરી નથી.'
          : 'You do not have permission to perform this action.';
    }

    if (lower.contains('camera') || lower.contains('qr')) {
      return isGu
          ? 'કેમેરા અથવા QR સ્કેનરમાં તકલીફ આવી. કૃપા કરીને કેમેરા પરમિશન તપાસો.'
          : 'Camera or QR scanner error. Please check camera permission.';
    }

    if (lower.contains('postgrestexception') ||
        lower.contains('functionexception') ||
        lower.contains('storageexception') ||
        lower.contains('exception:')) {
      return isGu
          ? 'માહિતી લોડ અથવા સેવ કરવામાં તકલીફ આવી. કૃપા કરીને થોડી વાર પછી ફરી પ્રયાસ કરો.'
          : 'Could not load or save data. Please try again shortly.';
    }

    return isGu
        ? 'કંઈક તકલીફ આવી છે. કૃપા કરીને થોડી વાર પછી ફરી પ્રયાસ કરો.'
        : 'Something went wrong. Please try again shortly.';
  }

  /// Sanitizes an already-built UI string if it still contains raw exception text.
  static String sanitizeDisplayMessage(String message, {bool isGu = true}) {
    final lower = message.toLowerCase();
    final looksTechnical = message.startsWith('Error: ') ||
        message.startsWith('ભૂલ: ') ||
        lower.contains('postgrestexception') ||
        lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('timeoutexception') ||
        lower.contains('authexception') ||
        lower.contains('code: 42501') ||
        lower.contains('code: p0001');
    if (!looksTechnical) return message;
    return format(message, isGu: isGu);
  }
}
