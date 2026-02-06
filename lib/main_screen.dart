import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/pages/booking_page.dart';
import 'package:medigo/pages/home_page.dart';
import 'package:medigo/pages/settings_page.dart';
import 'package:medigo/pages/shops_page.dart';
import 'package:medigo/pages/find_hospital_page.dart';
import 'package:medigo/pages/about_page.dart'; 
import 'package:medigo/pages/medical_records_page.dart';
import 'package:medigo/pages/labs_page.dart'; // <--- NEW IMPORT
import 'package:medigo/supabase_service.dart';
import 'package:medigo/login_page.dart';
import 'package:flutter_animate/flutter_animate.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;

  // --- UPDATED WIDGET OPTIONS (Added LabsPage) ---
  static const List<Widget> _widgetOptions = <Widget>[
    HomePage(),
    ShopsPage(),
    LabsPage(), // <--- NEW PAGE
    FindHospitalPage(),
  ];

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  void _navigateTo(Widget page) {
    Navigator.pop(context); // Close Drawer
    Navigator.push(context, MaterialPageRoute(builder: (context) => page));
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    // Update titles list
    final List<String> pageTitles = ['dashboard', translations.shops, 'Labs', translations.findHospital];

    return Scaffold(
      appBar: CustomAppBar(
        pageTitle: pageTitles[_selectedIndex],
        translations: translations,
      ),
      drawer: _buildDrawer(context, translations),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _widgetOptions.elementAt(_selectedIndex),
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: const Icon(Icons.home_rounded), label: translations.home),
          BottomNavigationBarItem(icon: const Icon(Icons.storefront_rounded), label: translations.shops),
          const BottomNavigationBarItem(icon: Icon(Icons.science_rounded), label: 'Labs'), // <--- NEW BUTTON
          BottomNavigationBarItem(icon: const Icon(Icons.local_hospital_rounded), label: 'Find Care'),
        ],
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        selectedFontSize: 12,
        unselectedFontSize: 12,
        selectedItemColor: Theme.of(context).primaryColor,
        unselectedItemColor: Colors.grey,
      ),
    );
  }

  Widget _buildDrawer(BuildContext context, AppLocalizations translations) {
    final user = supabase.auth.currentUser;
    final theme = Theme.of(context);

    return Drawer(
      child: Column(
        children: [
          UserAccountsDrawerHeader(
            accountName: FutureBuilder<String>(
              future: _fetchUserName(),
              builder: (context, snapshot) => Text(snapshot.data ?? "User", style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            accountEmail: Text(user?.email ?? ""),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Colors.white,
              child: Icon(Icons.person, size: 40, color: theme.primaryColor),
            ),
            decoration: BoxDecoration(color: theme.primaryColor),
          ),
          ListTile(
            leading: const Icon(Icons.calendar_month_outlined),
            title: Text(translations.yourBookings),
            onTap: () => _navigateTo(Scaffold(appBar: AppBar(title: const Text("Bookings")), body: const BookingPage())), 
          ),
          ListTile(
            leading: const Icon(Icons.folder_copy_outlined),
            title: Text(translations.myMedicalRecords),
            onTap: () => _navigateTo(const MedicalRecordsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(translations.settings),
            onTap: () => _navigateTo(const SettingsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(translations.aboutMediGo),
            onTap: () => _navigateTo(const AboutPage()),
          ),
          const Spacer(),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: Text(translations.logout, style: const TextStyle(color: Colors.red)),
            onTap: () async {
              await supabase.auth.signOut();
              if (mounted) {
                Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginPage()), (r) => false);
              }
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Future<String> _fetchUserName() async {
    try {
      final data = await supabase.from('profiles').select('first_name').eq('id', supabase.auth.currentUser!.id).single();
      return data['first_name'] ?? 'User';
    } catch (e) { return 'User'; }
  }
}

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String pageTitle;
  final AppLocalizations translations;

  const CustomAppBar({super.key, required this.pageTitle, required this.translations});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: pageTitle == 'dashboard' ? const Text("MediGo") : Text(pageTitle),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: IconButton(
            icon: const Icon(Icons.emergency, color: Colors.red),
            onPressed: () {},
            tooltip: 'Emergency',
          ),
        )
      ],
    );
  }
}