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
import 'package:flutter_animate/flutter_animate.dart';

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
          content: const Text("Are you sure you want to call emergency services?"), 
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(translations.cancel),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                // Add call functionality here
              },
              icon: const Icon(Icons.call),
              label: Text(translations.confirm),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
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
      
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(animation),
              child: child
            ),
          );
        },
        child: KeyedSubtree(
          key: ValueKey<int>(_selectedIndex),
          child: _widgetOptions.elementAt(_selectedIndex),
        ),
      ),
      
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))],
        ),
        child: BottomNavigationBar(
          items: <BottomNavigationBarItem>[
            BottomNavigationBarItem(
              icon: const Icon(Icons.home_rounded),
              activeIcon: const Icon(Icons.home_rounded),
              label: translations.home,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.storefront_rounded),
              activeIcon: const Icon(Icons.storefront_rounded),
              label: translations.shops,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.local_hospital_rounded),
              activeIcon: const Icon(Icons.local_hospital_rounded),
              label: 'Find',
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.calendar_month_rounded),
              activeIcon: const Icon(Icons.calendar_month_rounded),
              label: translations.booking,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.settings_rounded),
              activeIcon: const Icon(Icons.settings_rounded),
              label: translations.settings,
            ),
          ],
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          type: BottomNavigationBarType.fixed,
          showUnselectedLabels: true,
          selectedFontSize: 12,
          unselectedFontSize: 12,
        ),
      ),
    );
  }
}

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
          .select('first_name, last_name')
          .eq('id', userId)
          .single();
          
      final firstName = data['first_name'] as String? ?? '';
      final lastName = data['last_name'] as String? ?? '';
      final fullName = '$firstName $lastName'.trim();
      return fullName.isEmpty ? null : fullName;

    } catch (e) {
      return null;
    }
  }

  Future<void> _updateTheme(bool isDark) async {
    final themeString = isDark ? 'Dark' : 'Light';
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await supabase.from('profiles').update({'theme': themeString}).eq('id', userId);
    } catch (e) {}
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
                String name = snapshot.data ?? 'Guest';
                return Row(
                  children: [
                    GestureDetector(
                      onTap: widget.onProfileTap, 
                      child: Hero(
                        tag: 'profile_avatar',
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Theme.of(context).primaryColor, width: 1.5),
                          ),
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
                            child: Icon(Icons.person, size: 18, color: Theme.of(context).primaryColor),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Welcome back,",
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.normal),
                        ),
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: Theme.of(context).textTheme.bodyLarge?.color,
                          ),
                        ).animate().fadeIn(),
                      ],
                    ),
                  ],
                );
              },
            )
          : Text(widget.pageTitle),
      
      actions: [
        IconButton(
          icon: Icon(
            isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            color: Theme.of(context).iconTheme.color,
          ),
          onPressed: () {
            final newMode = isDarkMode ? ThemeMode.light : ThemeMode.dark;
            themeProvider.setThemeMode(newMode);
            _updateTheme(!isDarkMode); 
          },
        ),

        Container(
          margin: const EdgeInsets.only(right: 16, left: 8),
          decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: IconButton(
            icon: const Icon(Icons.emergency_share, color: Colors.red),
            onPressed: widget.onEmergencyTap,
            tooltip: "Emergency Call",
          ),
        )
        // --- FIX: REPLACED .pulse() with .scale() ---
        .animate(
          onPlay: (controller) => controller.repeat(reverse: true),
        ).scale(
          duration: 1.seconds, 
          begin: const Offset(1.0, 1.0), 
          end: const Offset(1.1, 1.1)
        ),
      ],
      automaticallyImplyLeading: false, 
    );
  }
}