import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'package:medigo/l10n/generated/app_localizations.dart';
import '../supabase_service.dart';
import '../locale_provider.dart';
import '../theme_provider.dart';
import '../login_page.dart';
import 'edit_profile_page.dart'; 
import 'language_page.dart';
import 'medical_records_page.dart'; 
import 'about_page.dart'; 
import 'report_issue_page.dart'; // Ensure this is imported

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Future<Map<String, dynamic>?> _profileFuture;
  bool _notificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    _profileFuture = _fetchProfile();
  }
  
  Future<Map<String, dynamic>?> _fetchProfile() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return null;

    try {
      final data = await supabase
          .from('profiles')
          .select(
              'first_name, last_name, phone_number, dob, notifications_enabled, language, theme')
          .eq('id', userId)
          .maybeSingle();

      if (data != null) {
        if (mounted) {
          setState(() {
            _notificationsEnabled = data['notifications_enabled'] ?? true;
          });
          final themeProvider =
              Provider.of<ThemeProvider>(context, listen: false);
          final savedTheme = data['theme'];
          themeProvider
              .setThemeMode(savedTheme == 'Dark' ? ThemeMode.dark : ThemeMode.light);
        }
      }
      return data;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading profile: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return null;
    }
  }

  Future<void> _updateTheme(bool isDark) async {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    themeProvider.setThemeMode(themeMode);

    final themeString = isDark ? 'Dark' : 'Light';
    final userId = supabase.auth.currentUser?.id;

    try {
      await supabase.from('profiles').update({
        'theme': themeString,
      }).eq('id', userId!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save theme: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _updateNotificationSetting(bool value) async {
    final userId = supabase.auth.currentUser?.id;
    setState(() {
      _notificationsEnabled = value;
    });

    try {
      await supabase.from('profiles').update({
        'notifications_enabled': value,
      }).eq('id', userId!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save setting: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
        setState(() {
          _notificationsEnabled = !value; // Revert on failure
        });
      }
    }
  }

  String _getCurrentLanguageName(LocaleProvider localeProvider, AppLocalizations translations) {
    final langCode = localeProvider.locale.languageCode;
    if (langCode == 'ml') {
      return 'മലയാളം';
    }
    if (langCode == 'hi') {
      return 'हिंदी';
    }
    return 'English';
  }

  Future<void> _showDeleteAccountDialog(AppLocalizations translations) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(translations.deleteAccountWarningTitle),
          content: Text(translations.deleteAccountWarningMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(translations.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                translations.delete,
                style: TextStyle(color: Colors.red[700]),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await supabase.rpc('delete_user_account'); 
        
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const LoginPage()),
            (route) => false,
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error deleting account: ${e.toString()}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    final themeProvider = Provider.of<ThemeProvider>(context);
    final localeProvider = Provider.of<LocaleProvider>(context);
    bool isDarkMode = themeProvider.themeMode == ThemeMode.dark;
    
    final String currentLanguageName = _getCurrentLanguageName(localeProvider, translations);

    return Scaffold(
      // --- ADDED: AppBar with Back Arrow ---
      appBar: AppBar(
        title: Text(translations.settings),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        elevation: 0,
      ),
      // ------------------------------------
      
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        children: [
          _buildProfileCard(context, translations), 
          
          _SettingCard(
            child: ListTile(
              leading: Icon(Icons.folder_copy_outlined, color: Theme.of(context).primaryColor),
              title: Text(translations.myMedicalRecords),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => const MedicalRecordsPage()),
                );
              },
            ),
          ),
          
          _buildSectionHeader(context, translations.preferences),
          _SettingCard(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: Text(translations.darkTheme),
                  trailing: Switch(
                    value: isDarkMode,
                    onChanged: _updateTheme,
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: Text(translations.notifications),
                  trailing: Switch(
                    value: _notificationsEnabled,
                    onChanged: _updateNotificationSetting,
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.language_outlined),
                  title: Text(translations.language),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(currentLanguageName,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600])),
                      const SizedBox(width: 8),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) =>
                            LanguagePage(currentLanguage: currentLanguageName),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          _buildSectionHeader(context, translations.aboutMediGo),
           _SettingCard(
            child: Column(
              children: [
                 ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(translations.aboutMediGo),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const AboutPage()),
                    );
                  },
                ),
                // Report Issue Button
                ListTile(
                  leading: const Icon(Icons.report_problem_outlined, color: Colors.orange),
                  title: const Text("Report Issue"),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const ReportIssuePage()),
                    );
                  },
                ),
                
                ListTile(
                  leading: Icon(Icons.delete_forever_outlined, color: Colors.red[700]),
                  title: Text(
                    translations.deleteAccount,
                    style: TextStyle(color: Colors.red[700]),
                  ),
                  onTap: () => _showDeleteAccountDialog(translations),
                ),
                ListTile(
                  leading: const Icon(Icons.logout_outlined),
                  title: Text(translations.logout),
                  onTap: () async {
                    await supabase.auth.signOut();
                    if (mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (context) => const LoginPage()),
                        (route) => false,
                      );
                    }
                  },
                ),
              ],
            ),
           ),

        ].animate(interval: 50.ms) 
         .fadeIn(duration: 400.ms)
         .slideY(begin: 0.2, end: 0, curve: Curves.easeOut),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24.0, bottom: 8.0, left: 12.0),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Colors.grey[600],
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _SettingCard({required Widget child}) {
    return Card(
      elevation: 1,
      child: child,
    );
  }

  Widget _buildProfileCard(
      BuildContext context, AppLocalizations translations) {
    final user = supabase.auth.currentUser;
    return Card(
      elevation: 2,
      color: Theme.of(context).primaryColor, 
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            FutureBuilder<Map<String, dynamic>?>(
              future: _profileFuture,
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Colors.white));
                }
                
                final profile = snapshot.data ?? {}; 
                
                final firstName = profile['first_name'] ?? '';
                final lastName = profile['last_name'] ?? '';
                final combinedFullName = (firstName.isEmpty && lastName.isEmpty)
                    ? translations.noNameSet
                    : '$firstName $lastName'.trim();

                final dob = profile['dob'] != null
                    ? DateFormat('yyyy-MM-dd')
                        .format(DateTime.parse(profile['dob']))
                    : translations.notSet;

                return Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                combinedFullName,
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                user?.email ?? 'No email',
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Colors.white.withOpacity(0.8)
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, color: Colors.white),
                          onPressed: () async {
                            if (mounted) {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) =>
                                      EditProfilePage(profile: profile),
                                ),
                              );
                              setState(() {
                                _profileFuture = _fetchProfile();
                              });
                            }
                          },
                        )
                      ],
                    ),
                    const Divider(color: Colors.white24, height: 32),
                     _InfoRow(
                      icon: Icons.phone_outlined,
                      text: profile['phone_number'] ?? translations.noPhoneSet,
                      color: Colors.white, 
                    ),
                    const SizedBox(height: 12),
                    _InfoRow(
                      icon: Icons.calendar_today_outlined,
                      text: dob,
                      color: Colors.white, 
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color; 

  const _InfoRow({
    required this.icon, 
    required this.text, 
    this.color
  });

  @override
  Widget build(BuildContext context) {
    final textColor = color ?? Theme.of(context).textTheme.bodyLarge?.color;
    final iconColor = color?.withOpacity(0.8) ?? Colors.grey[600];

    return Row(
      children: [
        Icon(icon, color: iconColor, size: 20),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            text, 
            style: TextStyle(fontSize: 16, color: textColor),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}