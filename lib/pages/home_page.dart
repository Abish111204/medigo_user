import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import '../supabase_service.dart';
import 'booking_dialog.dart';
import 'package:flutter_animate/flutter_animate.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _selectedType = 'hospital'; 
  String? _selectedSpecialization;
  List<Map<String, dynamic>> _specializations = [];
  List<Map<String, dynamic>> _results = [];
  bool _isLoading = false;
  String? _searchError;
  bool _searchPerformed = false;

  final TextEditingController _placeController = TextEditingController();
  List<String> _validPlaces = []; 

  @override
  void initState() {
    super.initState();
    _fetchSpecializations();
    _fetchPlaceNames(); 
    _placeController.addListener(() {
      if (_searchError != null && _placeController.text.isNotEmpty) {
        setState(() { _searchError = null; });
      }
    });
  }

  Future<void> _fetchSpecializations() async {
    try {
      final data = await supabase.from('specializations').select('id, name');
      if (data.isEmpty) return;
      setState(() {
        _specializations = (data as List)
            .map((item) => {
                  'id': item['id'],
                  'name': item['name'] ?? 'Unnamed',
                })
            .toList();
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error fetching specializations: ${e.toString()}')));
    }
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

      if (mounted) {
        setState(() { _validPlaces = placeSet.toList()..sort(); });
      }
    } catch (e) { print('Error: $e'); }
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

    if (_selectedSpecialization == null) {
      setState(() {
        _searchError = translations.validation_pleaseSelectSpecialization;
        _isLoading = false;
      });
      return;
    }

    try {
      final facilityData = await supabase
          .from('facilities')
          .select('id, name, place')
          .eq('type', _selectedType)
          .ilike('place', '%${_toTitleCase(place)}%');

      final facilities = facilityData;
      final facilityIds = facilities.map((f) => f['id']).toList();

      if (facilityIds.isEmpty) {
        setState(() { _isLoading = false; }); 
        return;
      }
      
      // --- FIX: Removed profile_pic_url from query ---
      final doctorData = await supabase
          .from('doctors')
          .select('id, name, specialization_id, facility_id, consult_start_time, consult_end_time') 
          .eq('specialization_id', _selectedSpecialization!)
          .filter('facility_id', 'in', facilityIds);

      final specMap = {for (var s in _specializations) s['id']: s['name']};
      final facilityMap = {for (var f in facilities) f['id']: f};

      final List<Map<String, dynamic>> finalResults = [];
      
      for (var doc in doctorData) {
        final facility = facilityMap[doc['facility_id']];
        if (facility == null) continue;

        finalResults.add({
          'doctor_id': doc['id'],
          'doctor_name': doc['name'] ?? 'No Name',
          'specialization_name': specMap[doc['specialization_id']] ?? 'N/A',
          'facility_name': facility['name'] ?? 'N/A',
          'facility_place': facility['place'] ?? 'N/A',
          'start_time': doc['consult_start_time'], 
          'end_time': doc['consult_end_time'],
          // 'profile_pic_url': doc['profile_pic_url'], // Removed to prevent crash
        });
      }

      setState(() {
        _results = finalResults;
        _isLoading = false;
      });

    } catch (e) { 
      setState(() {
        _searchError = 'Error: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _placeController.dispose();
    super.dispose();
  }

  String _formatTime(String? timeStr) {
    if (timeStr == null) return 'N/A';
    try {
      final time = TimeOfDay(
        hour: int.parse(timeStr.split(':')[0]),
        minute: int.parse(timeStr.split(':')[1]),
      );
      return time.format(context);
    } catch (e) {
      return 'N/A';
    }
  }

  Widget _buildTypeChip(String label, String value, IconData icon) {
    final isSelected = _selectedType == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedType = value),
        child: AnimatedContainer(
          duration: 300.ms,
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isSelected ? Theme.of(context).primaryColor : Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? Theme.of(context).primaryColor : Colors.grey.shade200
            ),
            boxShadow: isSelected 
              ? [BoxShadow(color: Theme.of(context).primaryColor.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))]
              : [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: isSelected ? Colors.white : Colors.grey),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey.shade700,
                  fontWeight: FontWeight.bold
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero, // Remove padding here, we will add it inside content
        children: [
          // 1. Hero Banner
          Container(
            width: double.infinity,
            height: 220,
            decoration: BoxDecoration(
              color: theme.primaryColor,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
              image: const DecorationImage(
                image: NetworkImage('https://images.unsplash.com/photo-1631217868264-e5b90bb7e133?auto=format&fit=crop&q=80'),
                fit: BoxFit.cover,
                opacity: 0.4, // Darken image for text readability
                colorFilter: ColorFilter.mode(Colors.black26, BlendMode.darken),
              ),
            ),
            padding: const EdgeInsets.all(24),
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                         Icon(Icons.verified_user_outlined, color: Colors.white, size: 16),
                         SizedBox(width: 6),
                         Text("Trusted Healthcare", style: TextStyle(color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    translations.findYourCare,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Book appointments with top doctors nearby",
                    style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white.withOpacity(0.9)),
                  ),
                ],
              ),
            ),
          ).animate().fadeIn(),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 2. Search Bar
                Container(
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 20,
                        offset: const Offset(0, 5),
                      )
                    ],
                  ),
                  child: Autocomplete<String>(
                    optionsBuilder: (TextEditingValue textEditingValue) {
                       if (textEditingValue.text == '') return const Iterable<String>.empty();
                       return _validPlaces.where((String option) {
                         return option.toLowerCase().contains(textEditingValue.text.toLowerCase());
                       });
                    },
                    onSelected: (selection) {
                      _placeController.text = selection;
                      setState(() { _searchError = null; });
                    },
                    fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
                       WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && controller.text != _placeController.text) {
                          controller.text = _placeController.text;
                        }
                      });
                      return TextField(
                        controller: controller,
                        focusNode: focusNode,
                        decoration: InputDecoration(
                          hintText: translations.searchByPlace,
                          prefixIcon: Icon(Icons.search_rounded, color: theme.primaryColor),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        ),
                        onChanged: (text) => _placeController.text = text,
                      );
                    },
                    optionsViewBuilder: (context, onSelected, options) {
                      return Align(
                        alignment: Alignment.topLeft,
                        child: Material(
                          elevation: 8.0,
                          borderRadius: BorderRadius.circular(12),
                          color: theme.cardColor,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: 200, maxWidth: MediaQuery.of(context).size.width - 40),
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              itemCount: options.length,
                              itemBuilder: (BuildContext context, int index) {
                                final String option = options.elementAt(index);
                                return InkWell(
                                  onTap: () => onSelected(option),
                                  child: ListTile(title: Text(option)),
                                );
                              },
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.2, end: 0),

                const SizedBox(height: 24),

                // 3. Type Toggle
                Row(
                  children: [
                    _buildTypeChip(translations.hospital, 'hospital', Icons.local_hospital_rounded),
                    const SizedBox(width: 12),
                    _buildTypeChip(translations.clinic, 'clinic', Icons.medical_services_rounded),
                  ],
                ),

                const SizedBox(height: 24),

                // 4. Specializations Horizontal List
                Text(
                  translations.selectSpecialization,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 110,
                  child: _specializations.isEmpty 
                    ? Center(child: Text("Loading specializations...", style: TextStyle(color: Colors.grey)))
                    : ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _specializations.length,
                    clipBehavior: Clip.none, // Allow shadows
                    itemBuilder: (context, index) {
                      final spec = _specializations[index];
                      final isSelected = _selectedSpecialization == spec['id'].toString();
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedSpecialization = spec['id'].toString();
                            if (_searchError == translations.validation_pleaseSelectSpecialization) {
                              _searchError = null;
                            }
                          });
                        },
                        child: AnimatedContainer(
                          duration: 200.ms,
                          margin: const EdgeInsets.only(right: 12, bottom: 10),
                          width: 90,
                          decoration: BoxDecoration(
                            color: isSelected ? theme.primaryColor : theme.cardColor,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelected ? theme.primaryColor : Colors.grey.shade200
                            ),
                            boxShadow: [
                               BoxShadow(
                                color: isSelected ? theme.primaryColor.withOpacity(0.3) : Colors.black.withOpacity(0.05),
                                blurRadius: 8,
                                offset: const Offset(0,4)
                               )
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.medical_information, 
                                color: isSelected ? Colors.white : theme.primaryColor,
                                size: 28,
                              ),
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                                child: Text(
                                  spec['name'] ?? '',
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : theme.textTheme.bodyMedium?.color,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ).animate().fadeIn(delay: 200.ms),

                // 5. Search Button
                const SizedBox(height: 10),
                if (_searchError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12.0),
                    child: Text(
                      _searchError!,
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),
                
                ElevatedButton(
                  onPressed: _isLoading ? null : _search,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 56),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 8,
                    shadowColor: theme.primaryColor.withOpacity(0.4),
                  ),
                  child: _isLoading 
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                    : Text(translations.search.toUpperCase(), style: const TextStyle(letterSpacing: 1.0)),
                ),
                
                const SizedBox(height: 30),
                
                // 6. Results
                if (_results.isNotEmpty) ...[
                   Row(
                     mainAxisAlignment: MainAxisAlignment.spaceBetween,
                     children: [
                       Text(translations.results, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                       Text("${_results.length} Found", style: TextStyle(color: theme.primaryColor, fontWeight: FontWeight.bold)),
                     ],
                   ),
                   const SizedBox(height: 16),
                   _buildResultsList(translations),
                ] else if (_searchPerformed && !_isLoading) ...[
                   Center(
                     child: Column(
                       children: [
                         Icon(Icons.search_off_rounded, size: 64, color: Colors.grey.shade300),
                         const SizedBox(height: 16),
                         Text("No doctors found matching your criteria.", 
                            style: TextStyle(color: Colors.grey.shade600),
                            textAlign: TextAlign.center,
                         ),
                       ],
                     ),
                   ).animate().fadeIn(duration: 500.ms),
                ]
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsList(AppLocalizations translations) {
     return ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: _results.length,
        itemBuilder: (context, index) {
          final result = _results[index];
          
          String doctorName = result['doctor_name'] ?? 'N/A';
          String facilityName = result['facility_name'] ?? 'N/A';
          String address = result['facility_place'] ?? 'N/A';
          String specName = result['specialization_name'] ?? 'N/A';
          
          // --- FIX: Removed use of profile_pic_url ---
          // String? profilePic = result['profile_pic_url']; 
          String? profilePic; 

          String startTime = _formatTime(result['start_time']);
          String endTime = _formatTime(result['end_time']);
          String consultingTime = '$startTime - $endTime';

          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15, offset: const Offset(0,5))
              ],
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color: Theme.of(context).primaryColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(16),
                          image: profilePic != null 
                              ? DecorationImage(image: NetworkImage(profilePic), fit: BoxFit.cover)
                              : null
                        ),
                        child: profilePic == null 
                            ? Icon(Icons.person_rounded, size: 32, color: Theme.of(context).primaryColor)
                            : null,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(doctorName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text(specName, style: TextStyle(color: Theme.of(context).primaryColor, fontWeight: FontWeight.w600, fontSize: 13)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(Icons.location_on, size: 14, color: Colors.grey.shade500),
                                const SizedBox(width: 4),
                                Expanded(child: Text("$facilityName, $address", style: TextStyle(color: Colors.grey.shade600, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              ],
                            )
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.access_time_rounded, size: 16, color: Colors.grey.shade600),
                          const SizedBox(width: 6),
                          Text(consultingTime, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        ],
                      ),
                      SizedBox(
                        height: 36,
                        child: ElevatedButton(
                          onPressed: () {
                             showDialog(
                              context: context,
                              builder: (context) => BookingDialog(
                                doctorId: result['doctor_id'].toString(),
                                doctorName: doctorName,
                                consultStartTime: result['start_time'],
                                consultEndTime: result['end_time'],
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(translations.book, style: const TextStyle(fontSize: 12)),
                        ),
                      )
                    ],
                  ),
                )
              ],
            ),
          ).animate().fadeIn(delay: (index * 50).ms).slideY(begin: 0.1, end: 0);
        },
     );
  }
}