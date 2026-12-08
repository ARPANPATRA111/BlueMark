import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Locale-aware date and time formatting (12/24-hour and date order follow
/// the user's language). Always formats in the device's local time zone.
class DateFormatters {
  const DateFormatters._();

  static String _locale(BuildContext context) => Localizations.localeOf(context).toLanguageTag();

  static String date(BuildContext context, DateTime value) =>
      DateFormat.yMMMd(_locale(context)).format(value.toLocal());

  static String time(BuildContext context, DateTime value) {
    final use24h = MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false;
    final locale = _locale(context);
    return (use24h ? DateFormat.Hm(locale) : DateFormat.jm(locale)).format(value.toLocal());
  }

  static String dateTime(BuildContext context, DateTime value) =>
      '${date(context, value)}, ${time(context, value)}';

  /// "Today", "Yesterday" or a date, used for grouping history.
  static String dayLabel(BuildContext context, DateTime value) {
    final local = value.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    final locale = _locale(context);
    if (diff == 0 || diff == 1) {
      return _relativeDay(locale, diff);
    }
    if (diff < 7) {
      return DateFormat.EEEE(locale).format(local);
    }
    return DateFormat.yMMMd(locale).format(local);
  }

  static String _relativeDay(String locale, int daysAgo) {
    final language = locale.split('-').first;
    const today = <String, String>{'en': 'Today', 'es': 'Hoy', 'hi': 'आज', 'ar': 'اليوم'};
    const yesterday = <String, String>{'en': 'Yesterday', 'es': 'Ayer', 'hi': 'कल', 'ar': 'أمس'};
    final table = daysAgo == 0 ? today : yesterday;
    return table[language] ?? table['en']!;
  }

  /// m:ss countdown, e.g. 2:41.
  static String countdown(Duration value) {
    final seconds = value.inSeconds.clamp(0, 59 * 60 + 59);
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
