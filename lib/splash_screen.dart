import 'dart:async';
import 'package:flutter/material.dart';
import 'package:medigo/login_page.dart';
import 'package:medigo/main_screen.dart';
import 'package:medigo/reset_password_page.dart';
import 'package:medigo/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'locale_provider.dart';
import 'theme_provider.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _redirected = false;

  @override
  void initState() {
    super.initState();
    _handleAuthRedirect();
  }

  Future<void> _handleAuthRedirect() async {
    // 1. Setup Auth Listener immediately
    final subscription = supabase.auth.onAuthStateChange.listen((data) async {
      if (_redirected) return;

      final event = data.event;
      final session = data.session;

      // PRIORITY: Password Recovery
      if (event == AuthChangeEvent.passwordRecovery) {
        _redirected = true;
        if (mounted) {
          debugPrint("SPLASH: Going to Reset Password Page");
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const ResetPasswordPage()),
            (route) => false,
          );
        }
        return;
      }

      // SECONDARY: Signed In
      if (event == AuthChangeEvent.signedIn && session != null) {
        // Wait 1 second to ensure it's not actually a recovery flow
        await Future.delayed(const Duration(seconds: 1));
        if (!_redirected && mounted) {
          _redirected = true;
          debugPrint("SPLASH: Going to Main Screen");
          _navigateToHome(session);
        }
      }
    });

    // 2. Initial Session Check (with delay for Deep Link processing)
    // We wait 4 seconds. If deep link handling hasn't fired an event by then, we check manually.
    await Future.delayed(const Duration(seconds: 4));

    if (!_redirected && mounted) {
      final session = supabase.auth.currentSession;
      
      // If we have a session, go Home. If not, go Login.
      if (session != null) {
        _redirected = true;
        _navigateToHome(session);
      } else {
        _redirected = true;
        debugPrint("SPLASH: Timeout - Going to Login");
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      }
    }
    
    // Cleanup subscription is not strictly necessary here as we pushReplacement, 
    // but good practice if this widget stays in the tree.
  }

  Future<void> _navigateToHome(Session session) async {
    await _fetchPreferences(session);
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const MainScreen()),
      );
    }
  }

  Future<void> _fetchPreferences(Session session) async {
    try {
      final userId = session.user.id;
      final data = await supabase
          .from('profiles')
          .select('language, theme')
          .eq('id', userId)
          .maybeSingle();

      if (mounted && data != null) {
        if (data['language'] != null) {
          String langCode = 'en';
          if (data['language'] == 'Malayalam') langCode = 'ml';
          if (data['language'] == 'Hindi') langCode = 'hi';
          Provider.of<LocaleProvider>(context, listen: false).setLocale(Locale(langCode));
        }

        if (data['theme'] != null) {
          ThemeMode themeMode = data['theme'] == 'Dark' ? ThemeMode.dark : ThemeMode.light;
          Provider.of<ThemeProvider>(context, listen: false).setThemeMode(themeMode);
        }
      }
    } catch (e) {
      debugPrint('Error fetching preferences: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_clock, // Changed icon to verify visual update
              size: 64,
              color: Theme.of(context).primaryColor,
            ),
            const SizedBox(height: 16),
            Text(
              'Verifying...',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}