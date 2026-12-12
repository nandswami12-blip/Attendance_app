import '../../events/domain/event_model.dart';

enum ConsentMethod {
  inPerson('in_person'),
  written('written'),
  app('app'),
  withdrawn('withdrawn');

  final String value;
  const ConsentMethod(this.value);

  static ConsentMethod fromString(String? raw) {
    switch (raw) {
      case 'written':
        return ConsentMethod.written;
      case 'app':
        return ConsentMethod.app;
      case 'withdrawn':
        return ConsentMethod.withdrawn;
      case 'in_person':
      default:
        return ConsentMethod.inPerson;
    }
  }
}

class WhatsAppConsent {
  final String memberId;
  final bool hasConsented;
  final ConsentMethod method;
  final DateTime? consentedAt;
  final String updatedBy;

  const WhatsAppConsent({
    required this.memberId,
    required this.hasConsented,
    required this.method,
    this.consentedAt,
    this.updatedBy = '',
  });

  factory WhatsAppConsent.fromMap(Map<String, dynamic> data) {
    return WhatsAppConsent(
      memberId: data['member_id'] as String? ?? '',
      hasConsented: data['has_consented'] as bool? ?? false,
      method: ConsentMethod.fromString(data['method'] as String?),
      consentedAt: data['consented_at'] != null
          ? DateTime.tryParse(data['consented_at'].toString())
          : null,
      updatedBy: data['updated_by'] as String? ?? '',
    );
  }
}

enum ReminderTemplateType {
  newEvent,
  reminder,
  absent,
  changed,
  cancelled;

  String buildMessage({
    required MandalEvent event,
    required String memberName,
    required String languageCode,
  }) {
    final isGu = languageCode == 'gu';
    switch (this) {
      case ReminderTemplateType.newEvent:
        return isGu
            ? 'જય સ્વામિનારાયણ $memberName,\n\nનંદ કિશોર મંડળ લોયાધામનો નવો કાર્યક્રમ જાહેર થયો છે:\nકાર્યક્રમ: ${event.name}\nતારીખ: ${event.date}\nસમય: ${event.time}\nસ્થળ: ${event.venue}\n\nઆપ સૌની હાજરી અપેક્ષિત છે.'
            : 'Jay Swaminarayan $memberName,\n\nNew event announced by NAND KISHOR MANDAL LOYADHAM:\nEvent: ${event.name}\nDate: ${event.date}\nTime: ${event.time}\nVenue: ${event.venue}\n\nYour presence is requested.';
      case ReminderTemplateType.reminder:
        return isGu
            ? 'જય સ્વામિનારાયણ $memberName,\n\nકાર્યક્રમ રિમાઇન્ડર:\n${event.name}\nતારીખ: ${event.date} • સમય: ${event.time}\nસ્થળ: ${event.venue}\n\nકૃપા કરીને સમયસર હાજર રહેશો.'
            : 'Jay Swaminarayan $memberName,\n\nEvent Reminder:\n${event.name}\nDate: ${event.date} • Time: ${event.time}\nVenue: ${event.venue}\n\nPlease join on time.';
      case ReminderTemplateType.absent:
        return isGu
            ? 'જય સ્વામિનારાયણ $memberName,\n\nતાજેતરના કાર્યક્રમ "${event.name}" (${event.date}) માં આપની ગેરહાજરી નોંધાઈ હતી. આશા છે કે આપ સ્વસ્થ હશો. આગામી કાર્યક્રમમાં જરૂર જોડાશો.'
            : 'Jay Swaminarayan $memberName,\n\nWe missed you at "${event.name}" (${event.date}). Hope everything is well. Looking forward to seeing you at the next event.';
      case ReminderTemplateType.changed:
        return isGu
            ? 'જય સ્વામિનારાયણ $memberName,\n\nમહત્વપૂર્ણ સૂચના — કાર્યક્રમ "${event.name}" ની વિગતોમાં ફેરફાર થયો છે:\nનવી તારીખ: ${event.date}\nસમય: ${event.time}\nસ્થળ: ${event.venue}'
            : 'Jay Swaminarayan $memberName,\n\nSchedule Update for "${event.name}":\nNew Date: ${event.date}\nTime: ${event.time}\nVenue: ${event.venue}';
      case ReminderTemplateType.cancelled:
        return isGu
            ? 'જય સ્વામિનારાયણ $memberName,\n\nસૂચના: કાર્યક્રમ "${event.name}" (${event.date}) હાલ પૂરતો રદ કરવામાં આવ્યો છે.'
            : 'Jay Swaminarayan $memberName,\n\nNotice: The event "${event.name}" (${event.date}) has been cancelled.';
    }
  }
}
