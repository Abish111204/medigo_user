import 'package:flutter/material.dart';
// This import will work *after* you run 'flutter gen-l10n'
import 'package:medigo/l10n/app_localizations.dart';

class LocaleProvider extends ChangeNotifier {
  // Default to English
  Locale _locale = Locale('en');

  Locale get locale => _locale;

  void setLocale(Locale newLocale) {
    // Check if the language is supported
    if (!AppLocalizations.supportedLocales.contains(newLocale)) {
      return; // If not, do nothing
    }

    _locale = newLocale;
    notifyListeners(); // Tell the app to rebuild with the new language
  }
}