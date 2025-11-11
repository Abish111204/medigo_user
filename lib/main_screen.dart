import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/pages/booking_page.dart';
import 'package:medigo/pages/home_page.dart';
import 'package:medigo/pages/settings_page.dart';
import 'package:medigo/pages/shops_page.dart';
import 'package:medigo/supabase_service.dart';
import 'package:provider/provider.dart'; // <-- 1. IMPORT PROVIDER
import 'theme_provider.dart'; // <-- 2. IMPORT THEME PROVIDER

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;

  static const List<Widget> _widgetOptions = <Widget>[
    HomePage(),
    ShopsPage(),
    BookingPage(),
    SettingsPage(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _showEmergencyCallDialog(AppLocalizations translations) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(translations.confirmEmergencyCall),
          content: Text("Are you sure you want to call emergency services?"), 
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(translations.cancel),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(
                translations.confirm,
                style: TextStyle(color: Colors.red[700]),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    
    final List<String> pageTitles = [
      'dashboard', // Special key for our dashboard
      translations.shops,
      translations.yourBookings,
      translations.settings,
    ];

    return Scaffold(
      appBar: CustomAppBar(
        pageTitle: pageTitles[_selectedIndex],
        translations: translations,
        onProfileTap: () => _onItemTapped(3), 
        onEmergencyTap: () => _showEmergencyCallDialog(translations),
      ),
      body: Center(
        child: _widgetOptions.elementAt(_selectedIndex),
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: const Icon(Icons.home_filled),
            label: translations.home,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.storefront),
            label: translations.shops,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.calendar_month),
            label: translations.booking,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.settings),
            label: translations.settings,
          ),
        ],
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
      ),
    );
  }
}

// --- NEW, CORRECTED APP BAR WIDGET ---
// This new "smart" AppBar fixes the layout bug and adds the theme switcher.

class CustomAppBar extends StatefulWidget implements PreferredSizeWidget {
  final String pageTitle;
  final AppLocalizations translations;
  final VoidCallback onProfileTap;
  final VoidCallback onEmergencyTap;

  const CustomAppBar({
    super.key,
    required this.pageTitle,
    required this.translations,
    required this.onProfileTap,
    required this.onEmergencyTap,
  });

  @override
  State<CustomAppBar> createState() => _CustomAppBarState();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class _CustomAppBarState extends State<CustomAppBar> {
  Future<String?>? _profileNameFuture;

  @override
  void initState() {
    super.initState();
    _profileNameFuture = _fetchProfileName();
  }

  Future<String?> _fetchProfileName() async {
    try {
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) return null;
      
      final data = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', userId)
          .single();
          
      return data['full_name'];
    } catch (e) {
      print('Error fetching profile name: $e');
      return null;
    }
  }

  // --- NEW: Function to update theme in Supabase ---
  Future<void> _updateTheme(bool isDark) async {
    final themeString = isDark ? 'Dark' : 'Light';
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await supabase.from('profiles').update({
        'theme': themeString,
      }).eq('id', userId);
    } catch (e) {
      print('Error saving theme: $e');
      // We don't show a snackbar here to keep the UI clean
    }
  }

  @override
  Widget build(BuildContext context) {
    // Get the theme provider
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.themeMode == ThemeMode.dark;

    return AppBar(
      // --- LAYOUT FIX: The "title" is now the dynamic part ---
      title: widget.pageTitle == 'dashboard'
          // --- 1. IF HOME PAGE: Show the "Welcome" dashboard ---
          ? FutureBuilder<String?>(
              future: _profileNameFuture,
              builder: (context, snapshot) {
                String name = snapshot.data ?? '...';
                return Row(
                  children: [
                    GestureDetector(
                      onTap: widget.onProfileTap, // Tap to go to Settings
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
                        child: Icon(
                          Icons.person_outline,
                          size: 20,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Welcome back,",
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Theme.of(context).textTheme.bodyLarge?.color,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            )
          // --- 2. IF OTHER PAGES: Show the page title ---
          : Text(
              widget.pageTitle,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
      
      // --- LAYOUT FIX: All icons are now in the 'actions' list ---
      actions: [
        // --- NEW: THEME SWITCHER BUTTON ---
        IconButton(
          icon: Icon(
            isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
          onPressed: () {
            final newMode = isDarkMode ? ThemeMode.light : ThemeMode.dark;
            themeProvider.setThemeMode(newMode);
            _updateTheme(!isDarkMode); // Save the new setting
          },
        ),

        // --- EMERGENCY CALL BUTTON ---
        IconButton(
          icon: Icon(Icons.call, color: Colors.red[700]),
          onPressed: widget.onEmergencyTap,
        ),
      ],
      automaticallyImplyLeading: false, // Removes the default "back" button
    );
  }
}