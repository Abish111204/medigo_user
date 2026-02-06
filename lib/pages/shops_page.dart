import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import '../supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:medigo/pages/shop_inventory_page.dart'; // Import New Page

class ShopsPage extends StatefulWidget {
  const ShopsPage({super.key});

  @override
  State<ShopsPage> createState() => _ShopsPageState();
}

class _ShopsPageState extends State<ShopsPage> {
  String _selectedType = 'pharmacy'; 
  List<Map<String, dynamic>> _results = [];
  bool _isLoading = false;
  String? _searchError;
  bool _searchPerformed = false;

  final TextEditingController _placeController = TextEditingController();
  List<String> _validPlaces = [];

  @override
  void initState() {
    super.initState();
    _fetchPlaceNames();
    _placeController.addListener(() {
      if (_searchError != null && _placeController.text.isNotEmpty) {
        setState(() => _searchError = null);
      }
    });
  }

  String _toTitleCase(String text) {
    if (text.isEmpty) return "";
    return text.split(' ')
        .map((word) => word.isNotEmpty ? '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}' : '')
        .join(' ');
  }

  Future<void> _fetchPlaceNames() async {
    try {
      final facilityData = await supabase.from('facilities').select('place');
      final shopData = await supabase.from('shops').select('place');
      final Set<String> placeSet = {}; 
      
      void addPlace(dynamic item) {
        if (item['place'] != null) {
          String cleanPlace = item['place'].toString().trim(); 
          if (cleanPlace.isNotEmpty) placeSet.add(_toTitleCase(cleanPlace));
        }
      }
      (facilityData as List).forEach(addPlace);
      (shopData as List).forEach(addPlace);

      if (mounted) setState(() => _validPlaces = placeSet.toList()..sort());
    } catch (e) {
      // ignore
    }
  }

  Future<void> _search() async {
    final translations = AppLocalizations.of(context)!;
    setState(() {
      _isLoading = true;
      _searchError = null;
      _results = [];
      _searchPerformed = true;
    });

    final place = _placeController.text.trim();

    if (place.isEmpty) {
      setState(() {
        _searchError = translations.validation_pleaseEnterPlace;
        _isLoading = false;
      });
      return;
    }
    if (!_validPlaces.any((validPlace) => validPlace.toLowerCase() == _toTitleCase(place).toLowerCase())) {
       setState(() {
        _searchError = translations.validation_invalidPlace;
        _isLoading = false;
      });
      return;
    }

    try {
      final data = await supabase
          .from('shops')
          .select() // Select all fields including ID
          .eq('type', _selectedType)
          .ilike('place', '%${_toTitleCase(place)}%');

      setState(() {
        _results = (data as List).cast<Map<String, dynamic>>();
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _searchError = 'Error: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  Future<void> _launchCall(String phoneNumber) async {
    final url = Uri(scheme: 'tel', path: phoneNumber);
    if (!await launchUrl(url)) {
       if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not make call')));
    }
  }

  String _formatTime(String? timeStr) {
    if (timeStr == null) return 'N/A';
    try {
      final time = TimeOfDay(
        hour: int.parse(timeStr.split(':')[0]),
        minute: int.parse(timeStr.split(':')[1]),
      );
      return time.format(context);
    } catch (e) { return 'N/A'; }
  }

  Widget _buildTypeToggle(AppLocalizations translations) {
    bool isPharmacy = _selectedType == 'pharmacy';
    bool isEquipment = _selectedType == 'equipment';

    return Row(
      children: [
        Expanded(
          child: isPharmacy
              ? ElevatedButton.icon(
                  icon: const Icon(Icons.local_pharmacy, size: 20),
                  label: Text(translations.pharmacy),
                  onPressed: () {},
                )
              : OutlinedButton.icon(
                  icon: const Icon(Icons.local_pharmacy, size: 20),
                  label: Text(translations.pharmacy),
                  onPressed: () => setState(() => _selectedType = 'pharmacy'),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: isEquipment
              ? ElevatedButton.icon(
                  icon: const Icon(Icons.medical_services, size: 20),
                  label: Text(translations.equipment),
                  onPressed: () {},
                )
              : OutlinedButton.icon(
                  icon: const Icon(Icons.medical_services, size: 20),
                  label: Text(translations.equipment),
                  onPressed: () => setState(() => _selectedType = 'equipment'),
                ),
        ),
      ],
    ).animate().fadeIn(); 
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                translations.searchPharmacy,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),

              Autocomplete<String>(
                optionsBuilder: (TextEditingValue val) {
                  if (val.text == '') return const Iterable<String>.empty();
                  return _validPlaces.where((String opt) => opt.toLowerCase().contains(val.text.toLowerCase()));
                },
                onSelected: (String selection) {
                  _placeController.text = selection;
                   setState(() => _searchError = null);
                },
                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                  return TextFormField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: InputDecoration(
                      labelText: translations.searchByPlace,
                      prefixIcon: const Icon(Icons.location_on_outlined),
                    ),
                     onChanged: (text) => _placeController.text = text,
                  );
                },
              ),
              
              const SizedBox(height: 16),
              _buildTypeToggle(translations),
              const SizedBox(height: 16),
              if (_searchError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: Text(_searchError!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
                ),
              ElevatedButton.icon(
                icon: const Icon(Icons.search),
                onPressed: _isLoading ? null : _search,
                label: Text(translations.search.toUpperCase()),
                style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
              ),
            ],
          ).animate().fadeIn().slideY(begin: 0.1, end: 0),

          const SizedBox(height: 24),
          if (_results.isNotEmpty || _searchPerformed)
            Text(translations.results, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),

          _buildResultsSection(translations).animate().fadeIn(delay: 300.ms),
        ],
      ),
    );
  }

  Widget _buildResultsSection(AppLocalizations translations) {
     if (_isLoading) return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    if (!_searchPerformed) return const SizedBox.shrink();
    if (_results.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text("No results found.", style: Theme.of(context).textTheme.titleMedium)));

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final result = _results[index];
        final name = result['name'] ?? 'N/A';
        final place = result['place'] ?? 'N/A';
        final phone = result['phone_number'];
        final open = _formatTime(result['opening_time']);
        final close = _formatTime(result['closing_time']);
        
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(name, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold))),
                    // --- NEW: View Products Button ---
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
                        foregroundColor: Theme.of(context).primaryColor,
                        elevation: 0,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => ShopInventoryPage(shop: result)),
                        );
                      },
                      child: const Text("View Items"),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(children: [Icon(Icons.location_on_outlined, color: Colors.grey[600], size: 16), const SizedBox(width: 8), Text(place)]),
                const SizedBox(height: 4),
                Row(children: [Icon(Icons.access_time_outlined, color: Colors.grey[600], size: 16), const SizedBox(width: 8), Text('$open - $close')]),
                const SizedBox(height: 12),
                if (phone != null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.call, size: 18),
                    label: Text(translations.callNow),
                    onPressed: () => _launchCall(phone),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 40)),
                  ),
              ],
            ),
          )
        ).animate().fadeIn(delay: (index * 50).ms);
      },
    );
  }
}