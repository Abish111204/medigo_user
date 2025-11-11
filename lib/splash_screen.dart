import 'dart:async';
import 'package:flutter/material.dart';
import 'package:medigo/login_page.dart';
import 'package:medigo/main_screen.dart';
import 'package:medigo/reset_password_page.dart'; // <-- 1. IMPORT RESET PAGE
import 'package:medigo/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'locale_provider.dart';
import 'theme_provider.dart';
// app_state.dart is no longer needed for this page

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    // --- THIS IS THE NEW, CONSOLIDATED LOGIC ---
    _authSubscription = supabase.auth.onAuthStateChange.listen((data) async {
      // This is the first auth event. We only care about it once.
      _authSubscription?.cancel();

      if (!mounted) return;

      // --- FIX 1: PASSWORD RECOVERY ---
      // If the event is password recovery, go to the reset page
      if (data.event == AuthChangeEvent.passwordRecovery) {
        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => const ResetPasswordPage()));
        return;
      }

      // --- FIX 2: SIGNED IN ---
      // If the event is a normal sign-in, go to main screen
      if (data.session != null) {
        await _fetchPreferences(data.session!); // Fetch data
        if (mounted) {
          Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (context) => const MainScreen()));
        }
        return;
      }

      // --- FIX 3: SIGNED OUT / NO SESSION ---
      // If session is null, go to login
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const LoginPage()));
    });

    // Fallback timer for cold start
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (_authSubscription != null && mounted) {
        // If the subscription is still active, it means no event fired.
        // This is a cold start, so we check the current session manually.
        _authSubscription?.cancel();
        
        // This also handles the case where the user opens the app
        // by clicking the link, but the listener is slow.
        final uri = Uri.base;
        if (uri.fragment.contains('type=recovery')) {
           // This is a recovery link! Go to reset page.
           Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (context) => const ResetPasswordPage()));
           return;
        }

        // It's not a recovery link, proceed as normal.
        final session = supabase.auth.currentSession;
        if (session != null) {
          _handleLoggedIn(session); // Go to main
        } else {
          Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (context) => const LoginPage()));
        }
      }
    });
  }

  // --- NEW: Helper for logged in state ---
  Future<void> _handleLoggedIn(Session session) async {
    if (!mounted) return;
    await _fetchPreferences(session);
    if (mounted) {
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const MainScreen()));
    }
  }


  // --- Renamed from _redirect to _fetchPreferences ---
  Future<void> _fetchPreferences(Session session) async {
    try {
      final userId = session.user.id;
      final data = await supabase
          .from('profiles')
          .select('language, theme')
          .eq('id', userId)
          .single();

      if (mounted) {
        if (data['language'] != null) {
          String langCode = 'en';
          if (data['language'] == 'English') {
            langCode = 'en';
          } else if (data['language'] == 'Malayalam') {
            langCode = 'ml';
          } else if (data['language'] == 'Hindi') {
            langCode = 'hi';
          }
          Provider.of<LocaleProvider>(context, listen: false)
              .setLocale(Locale(langCode));
        }

        if (data['theme'] != null) {
          ThemeMode themeMode = ThemeMode.light;
          if (data['theme'] == 'Dark') themeMode = ThemeMode.dark;
          Provider.of<ThemeProvider>(context, listen: false)
              .setThemeMode(themeMode);
        }
      }
    } catch (e) {
      print('Error fetching user preferences on splash: $e');
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel(); 
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.medical_services_rounded,
              size: 64,
              color: Theme.of(context).primaryColor,
            ),
            const SizedBox(height: 16),
            Text(
              'MediGo',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .displaySmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}