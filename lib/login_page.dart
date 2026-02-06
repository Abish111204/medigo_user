import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/main_screen.dart';
import 'package:medigo/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'locale_provider.dart';
import 'theme_provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:medigo/pages/forgot_password_page.dart';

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

  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();

  final _phoneController = TextEditingController();
  final _dobController = TextEditingController();

  DateTime? _selectedDate;

  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;

  // Login Logic (Unchanged)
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
              .maybeSingle();

          if (data != null) {
            if (data['language'] != null) {
              String langCode = 'en';
              if (data['language'] == 'English') langCode = 'en';
              else if (data['language'] == 'Malayalam') langCode = 'ml';
              else if (data['language'] == 'Hindi') langCode = 'hi';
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
          print('Error fetching user preferences on login: $e');
        }

        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (context) => const MainScreen()));
      }
    } on AuthException catch (e) {
      if (mounted) _showErrorDialog(e.message);
    } catch (e) {
      if (mounted) _showErrorDialog('An unexpected error occurred: ${e.toString()}');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  // Sign Up Logic (Unchanged)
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
          'first_name': _firstNameController.text.trim(),
          'last_name': _lastNameController.text.trim(),
          'phone_number': _phoneController.text.trim(),
          'dob': _selectedDate?.toIso8601String(),
          'theme': 'Light',
          'language': 'English',
          'notifications_enabled': true,
        }).eq('id', response.user!.id);

        if (mounted) {
          setState(() {
            _isLogin = true; 
            _isLoading = false;
            _formKey.currentState?.reset();
            _passwordController.clear();
            _confirmPasswordController.clear();
            _firstNameController.clear();
            _lastNameController.clear();
            _phoneController.clear();
            _dobController.clear();
          });
          _showErrorDialog("Account created! Please check email to confirm.", isError: false);
          return;
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        if (e.message.toLowerCase().contains('user already registered') ||
            e.message.toLowerCase().contains('duplicate key')) {
          _showErrorDialog(translations.accountAlreadyExists);
        } else {
          _showErrorDialog(e.message);
        }
      }
    } catch (e) {
      if (mounted) _showErrorDialog('Database Error: ${e.toString()}');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  // Forgot Password Logic (Unchanged)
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
      if (mounted) _showErrorDialog(e.message);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  void _showErrorDialog(String message, {bool isError = true}) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(isError ? 'Error' : 'Notice'),
          content: Text(message),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Scaffold(
      body: Stack(
        children: [
          // 1. Background Image
          Positioned.fill(
            child: Image.network(
              'https://images.unsplash.com/photo-1576091160399-112ba8d25d1d?auto=format&fit=crop&q=80',
              fit: BoxFit.cover,
            ),
          ),
          // 2. Gradient Overlay (To make text readable)
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    isDark ? Colors.black.withOpacity(0.7) : Colors.white.withOpacity(0.8),
                    isDark ? Colors.black.withOpacity(0.9) : Colors.white.withOpacity(0.9),
                  ],
                ),
              ),
            ),
          ),

          // 3. Content
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo Section
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).primaryColor.withOpacity(0.1),
                        border: Border.all(color: Theme.of(context).primaryColor.withOpacity(0.2), width: 2),
                      ),
                      child: Icon(
                        Icons.medical_services_rounded,
                        size: 50,
                        color: Theme.of(context).primaryColor,
                      ),
                    ).animate().scale(duration: 600.ms, curve: Curves.elasticOut),
                    
                    const SizedBox(height: 16),
                    Text(
                      'MediGo',
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).primaryColor,
                        letterSpacing: 1.2,
                      ),
                    ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.3, end: 0),
                    
                    const SizedBox(height: 40),
                    
                    // Login/Signup Card using Glassmorphism idea (or clean card)
                    Card(
                      elevation: 8,
                      color: Theme.of(context).cardTheme.color?.withOpacity(0.9),
                      shadowColor: Colors.black.withOpacity(0.2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isLogin ? translations.welcomeBack : translations.createAccount,
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _isLogin
                                    ? translations.signInToContinue
                                    : translations.fillDetails,
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: Colors.grey,
                                    ),
                              ),
                              const SizedBox(height: 24),

                              if (!_isLogin) ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _firstNameController,
                                        decoration: InputDecoration(
                                          labelText: translations.firstName,
                                          prefixIcon: const Icon(Icons.person_outline),
                                        ),
                                        validator: (value) {
                                          if (value == null || value.isEmpty) return translations.validation_firstNameRequired;
                                          if (value.length < 3) return translations.validation_nameMinLength;
                                          return null;
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _lastNameController,
                                        decoration: InputDecoration(
                                          labelText: translations.lastName,
                                        ),
                                      ),
                                    ),
                                  ],
                                ).animate().fadeIn(),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _phoneController,
                                  decoration: InputDecoration(
                                    labelText: translations.phoneNumber,
                                    prefixIcon: const Icon(Icons.phone_outlined),
                                  ),
                                  keyboardType: TextInputType.phone,
                                  validator: (value) {
                                    if (value == null || value.isEmpty) return translations.phoneNumber;
                                    if (value.length != 10 || int.tryParse(value) == null) return translations.validation_phoneInvalid;
                                    return null;
                                  },
                                ).animate().fadeIn(delay: 100.ms),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _dobController,
                                  decoration: InputDecoration(
                                    labelText: translations.dob,
                                    prefixIcon: const Icon(Icons.calendar_today_outlined),
                                  ),
                                  readOnly: true,
                                  onTap: () => _selectDate(context),
                                  validator: (value) => (value == null || value.isEmpty) ? translations.dob : null,
                                ).animate().fadeIn(delay: 200.ms),
                                const SizedBox(height: 16),
                              ],

                              TextFormField(
                                controller: _emailController,
                                decoration: InputDecoration(
                                  labelText: translations.email,
                                  prefixIcon: const Icon(Icons.email_outlined),
                                ),
                                keyboardType: TextInputType.emailAddress,
                                validator: (value) => value!.isEmpty || !value.contains('@')
                                    ? 'Please enter a valid email'
                                    : null,
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: !_passwordVisible,
                                decoration: InputDecoration(
                                  labelText: translations.password,
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    icon: Icon(_passwordVisible ? Icons.visibility : Icons.visibility_off),
                                    onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
                                  ),
                                ),
                                validator: (value) {
                                   if (value == null || value.isEmpty) return translations.password;
                                   if (value.length < 8) return translations.validation_passwordLength;
                                   return null;
                                }
                              ),
                              
                              if (!_isLogin) ...[
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _confirmPasswordController,
                                  obscureText: !_confirmPasswordVisible,
                                  decoration: InputDecoration(
                                    labelText: translations.confirmPassword,
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      icon: Icon(_confirmPasswordVisible ? Icons.visibility : Icons.visibility_off),
                                      onPressed: () => setState(() => _confirmPasswordVisible = !_confirmPasswordVisible),
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value!.isEmpty) return 'Please confirm your password';
                                    if (value != _passwordController.text) return translations.passwordsDoNotMatch;
                                    return null;
                                  },
                                ).animate().fadeIn(delay: 300.ms),
                              ],
                              
                              const SizedBox(height: 12),

                              if (_isLogin)
                                // Inside your build() method...
Align(
  alignment: Alignment.centerRight,
  child: TextButton(
    onPressed: () {
      // Navigate to the NEW OTP Page
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const ForgotPasswordPage()),
      );
    },
    child: const Text(
      "Forgot Password?", // Uses your localization string if available
      style: TextStyle(fontWeight: FontWeight.bold),
    ),
  ),
),
                              
                              const SizedBox(height: 24),

                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _isLoading ? null : (_isLogin ? _signIn : _signUp),
                                  child: _isLoading 
                                    ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                                    : Text(_isLogin ? translations.signIn.toUpperCase() : translations.signUp.toUpperCase()),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ).animate().fadeIn(duration: 600.ms, delay: 100.ms).slideY(begin: 0.1, end: 0),
                    
                    const SizedBox(height: 24),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(_isLogin ? translations.dontHaveAccount : translations.haveAccount, 
                          style: TextStyle(color: isDark ? Colors.grey[300] : Colors.grey[700]),
                        ),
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
                            style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).primaryColor),
                          ),
                        ),
                      ],
                    ).animate().fadeIn(delay: 400.ms),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}