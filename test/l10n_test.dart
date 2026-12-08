import 'package:bluetooth_attendance_tracker/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tables = AppLocalizations.tables;
  final english = tables['en']!;
  final placeholder = RegExp(r'\{(\w+)\}');

  Set<String> placeholdersOf(String value) => placeholder.allMatches(value).map((m) => m.group(1)!).toSet();

  test('every supported locale has a table and a native name', () {
    for (final locale in AppLocalizations.supportedLocales) {
      expect(tables, contains(locale.languageCode));
      expect(AppLocalizations.languageNames, contains(locale.languageCode));
    }
  });

  for (final entry in tables.entries) {
    test('${entry.key}: same keys as English (no missing or stray strings)', () {
      expect(entry.value.keys.toSet().difference(english.keys.toSet()), isEmpty, reason: 'stray keys');
      expect(english.keys.toSet().difference(entry.value.keys.toSet()), isEmpty, reason: 'missing keys');
    });

    test('${entry.key}: placeholders match English', () {
      for (final key in english.keys) {
        expect(placeholdersOf(entry.value[key]!), placeholdersOf(english[key]!), reason: key);
      }
    });

    test('${entry.key}: no empty strings', () {
      for (final value in entry.value.entries) {
        expect(value.value.trim(), isNotEmpty, reason: value.key);
      }
    });
  }

  test('formatting fills placeholders', () {
    const l10n = AppLocalizations(Locale('en'));
    expect(l10n.presentCount(12), '12 present');
    expect(l10n.pendingBody('GREENFIELD'), contains('GREENFIELD'));
  });

  test('unknown locales fall back to English', () {
    const l10n = AppLocalizations(Locale('xx'));
    expect(l10n.checkIn, 'Check in');
  });
}
