import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/main_screen.dart';
import 'package:medigo/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'locale_provider.dart';
import 'theme_provider.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _isLogin = true;
  bool _isLoading = false;
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _dobController = TextEditingController();

  DateTime? _selectedDate;

  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;

  // --- LOGIN ---
  Future<void> _signIn() async {
    final translations = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final response = await supabase.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );
      
      if (response.user != null && response.session == null) {
        if (mounted) {
          _showErrorDialog(translations.emailNotConfirmed, isError: false);
        }
        setState(() => _isLoading = false);
        return; 
      }


      if (mounted && response.user != null) {
        try {
          final userId = response.user!.id;
          final data = await supabase
              .from('profiles')
              .select('language, theme')
              .eq('id', userId)
              .single();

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
        } catch (e) {
          print('Error fetching user preferences on login: $e');
        }

        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => const MainScreen()));
      }
    } on AuthException catch (e) {
      if (mounted) {
        _showErrorDialog(e.message);
      }
    } catch (e) {
      if (mounted) {
        _showErrorDialog('An unexpected error occurred: ${e.toString()}');
      }
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  // --- SIGN UP ---
  Future<void> _signUp() async {
    final translations = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate()) return;

    if (_passwordController.text != _confirmPasswordController.text) {
      _showErrorDialog(translations.passwordsDoNotMatch);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await supabase.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      if (response.user != null) {
          await supabase.from('profiles').update({
            'full_name': _fullNameController.text.trim(),
            'phone_number': _phoneController.text.trim(),
            'dob': _selectedDate?.toIso8601String(),
            'theme': 'Light',
            'language': 'English',
            'notifications_enabled': true,
          }).eq('id', response.user!.id);

          if (mounted) {
            await _signIn(); 
          }
      }
    } on AuthException catch (e) {
      if (mounted) {
        if (e.message.toLowerCase().contains('user already registered') || e.message.toLowerCase().contains('duplicate key')) {
          _showErrorDialog(translations.accountAlreadyExists);
        } else {
          _showErrorDialog(e.message);
        }
      }
    } catch (e) {
      if (mounted) {
        _showErrorDialog('An unexpected error occurred: ${e.toString()}');
      }
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  // --- FORGOT PASSWORD ---
  Future<void> _forgotPassword() async {
    final translations = AppLocalizations.of(context)!;
    if (_emailController.text.isEmpty) {
      _showErrorDialog(translations.email);
      return;
    }
    setState(() => _isLoading = true);
    try {
      await supabase.auth.resetPasswordForEmail(_emailController.text.trim());
      if (mounted) {
        _showErrorDialog('Password reset link sent! Check your email.',
            isError: false);
      }
    } on AuthException catch (e) {
      if (mounted) {
        _showErrorDialog(e.message);
      }
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  void _showErrorDialog(String message, {bool isError = true}) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(isError ? 'Error' : 'Notice'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _dobController.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose(); 
    _fullNameController.dispose();
    _phoneController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      ?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).textTheme.displaySmall?.color
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  _isLogin
                      ? translations.welcomeBack
                      : translations.createAccount,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  _isLogin
                      ? translations.signInToContinue
                      : translations.fillDetails,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.grey,
                      ),
                ),
                const SizedBox(height: 32),

                if (!_isLogin) ...[
                  TextFormField(
                    controller: _fullNameController,
                    decoration:
                        InputDecoration(labelText: translations.fullName),
                    // --- NEW VALIDATION ---
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return translations.fullName; // "Full Name"
                      }
                      if (value.length < 3) {
                        return translations.validation_nameMinLength; // "Name must be at least 3 characters."
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phoneController,
                    decoration:
                        InputDecoration(labelText: translations.phoneNumber),
                    keyboardType: TextInputType.phone,
                    // --- NEW VALIDATION ---
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return translations.phoneNumber; // "Phone Number"
                      }
                      // Simple 10-digit check
                      if (value.length != 10 || int.tryParse(value) == null) {
                        return translations.validation_phoneInvalid; // "Please enter a valid 10-digit phone number."
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _dobController,
                    decoration: InputDecoration(
                      labelText: translations.dob,
                      suffixIcon: const Icon(Icons.calendar_today),
                    ),
                    readOnly: true,
                    onTap: () => _selectDate(context),
                    // --- NEW VALIDATION ---
                    validator: (value) {
                       if (value == null || value.isEmpty) {
                        return translations.dob; // "Date of Birth"
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _emailController,
                  decoration: InputDecoration(labelText: translations.email),
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) =>
                      value!.isEmpty || !value.contains('@')
                          ? 'Please enter a valid email'
                          : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: !_passwordVisible,
                  decoration: InputDecoration(
                    labelText: translations.password,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _passwordVisible
                            ? Icons.visibility
                            : Icons.visibility_off,
                      ),
                      onPressed: () {
                        setState(() {
                          _passwordVisible = !_passwordVisible;
                        });
                      },
                    ),
                  ),
                  // --- NEW VALIDATION (8 CHARS) ---
                  validator: (value) {
                     if (value == null || value.isEmpty) {
                       return translations.password;
                     }
                     if (value.length < 8) {
                       return translations.validation_passwordLength; // "Password must be at least 8 characters."
                     }
                     return null;
                  }
                ),
                const SizedBox(height: 16),

                if (!_isLogin) ...[
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: !_confirmPasswordVisible,
                    decoration: InputDecoration(
                      labelText: translations.confirmPassword, 
                      suffixIcon: IconButton(
                        icon: Icon(
                          _confirmPasswordVisible
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () {
                          setState(() {
                            _confirmPasswordVisible = !_confirmPasswordVisible;
                          });
                        },
                      ),
                    ),
                    validator: (value) {
                      if (value!.isEmpty) {
                        return 'Please confirm your password';
                      }
                      if (value != _passwordController.text) {
                        return translations.passwordsDoNotMatch; 
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),
                ],

                if (_isLogin)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _forgotPassword,
                      child: Text(translations.forgotPassword),
                    ),
                  ),
                if (_isLogin) const SizedBox(height: 8),

                _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ElevatedButton(
                        onPressed: _isLogin ? _signIn : _signUp,
                        child: Text(
                          _isLogin ? translations.signIn : translations.signUp,
                        ),
                      ),
                const SizedBox(height: 16),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_isLogin
                        ? translations.dontHaveAccount
                        : translations.haveAccount),
                    TextButton(
                      onPressed: () {
                        _formKey.currentState?.reset();
                        _passwordController.clear();
                        _confirmPasswordController.clear();
                        setState(() {
                          _isLogin = !_isLogin;
                        });
                      },
                      child: Text(
                        _isLogin ? translations.signUp : translations.signIn,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}