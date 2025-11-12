// lib/main_screen.dart

import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/pages/booking_page.dart';
import 'package:medigo/pages/home_page.dart';
import 'package:medigo/pages/settings_page.dart';
import 'package:medigo/pages/shops_page.dart';
import 'package:medigo/supabase_service.dart';
import 'package:provider/provider.dart'; 
import 'theme_provider.dart';
import 'package:medigo/pages/find_hospital_page.dart'; 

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
    FindHospitalPage(),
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
                // Add code to call emergency services here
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
      'dashboard', // Special key
      translations.shops,
      translations.findHospital,
      translations.yourBookings,
      translations.settings,
    ];

    return Scaffold(
      appBar: CustomAppBar(
        pageTitle: pageTitles[_selectedIndex],
        translations: translations,
        onProfileTap: () => _onItemTapped(4),
        onEmergencyTap: () => _showEmergencyCallDialog(translations),
      ),
      
      // --- THIS IS THE ANIMATION FIX ---
      // We wrap the body in an AnimatedSwitcher to get the fade effect
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200), // Fade duration
        transitionBuilder: (Widget child, Animation<double> animation) {
          // Use a simple fade transition
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
        child: KeyedSubtree(
          // Use the index as a key to tell the switcher it's a new page
          key: ValueKey<int>(_selectedIndex),
          child: _widgetOptions.elementAt(_selectedIndex),
        ),
      ),
      // --- END OF FIX ---
      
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
            icon: const Icon(Icons.local_hospital_outlined),
            label: translations.findHospital,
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


// --- YOUR EXISTING CUSTOM APP BAR ---
// (No changes needed here)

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
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.themeMode == ThemeMode.dark;

    return AppBar(
      title: widget.pageTitle == 'dashboard'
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
          : Text(
              widget.pageTitle,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
      
      actions: [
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

        IconButton(
          icon: Icon(Icons.call, color: Colors.red[700]),
          onPressed: widget.onEmergencyTap,
        ),
      ],
      automaticallyImplyLeading: false, 
    );
  }
}