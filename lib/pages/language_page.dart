import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';
import '../locale_provider.dart';
import '../supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LanguagePage extends StatefulWidget {
  final String currentLanguage;

  const LanguagePage({super.key, required this.currentLanguage});

  @override
  State<LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends State<LanguagePage> {
  late String _selectedLanguage;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _selectedLanguage = widget.currentLanguage;
  }

  // --- MODIFIED: Made this function async ---
  Future<void> _updateLanguagePreference(String langCode, String langName) async {
    if (_selectedLanguage == langName) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _isLoading = true;
      _selectedLanguage = langName;
    });

    try {
      // 1. Update the app state
      Provider.of<LocaleProvider>(context, listen: false)
          .setLocale(Locale(langCode));

      // 2. Update the database
      final userId = supabase.auth.currentUser?.id;
      if (userId != null) {
        await supabase
            .from('profiles')
            .update({'language': langName}) // Save the full name
            .eq('id', userId);
      }

      if (mounted) {
        Navigator.of(context).pop();
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => _isLoading = false); // Stop loading on error
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving language: ${e.message}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(translations.selectLanguage),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                RadioListTile<String>(
                  title: const Text('English'),
                  value: 'English',
                  groupValue: _selectedLanguage,
                  // --- MODIFIED: Await the function call ---
                  onChanged: (value) async {
                    await _updateLanguagePreference('en', 'English');
                  },
                ),
                RadioListTile<String>(
                  title: const Text('മലയാളം (Malayalam)'),
                  value: 'Malayalam',
                  groupValue: _selectedLanguage,
                  // --- MODIFIED: Await the function call ---
                  onChanged: (value) async {
                    await _updateLanguagePreference('ml', 'Malayalam');
                  },
                ),
                RadioListTile<String>(
                  title: const Text('हिन्दी (Hindi)'),
                  value: 'Hindi',
                  groupValue: _selectedLanguage,
                  // --- MODIFIED: Await the function call ---
                  onChanged: (value) async {
                    await _updateLanguagePreference('hi', 'Hindi');
                  },
                ),
              ],
            ),
    );
  }
}