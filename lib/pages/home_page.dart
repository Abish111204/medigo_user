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
        setState(() {
          _searchError = null;
        });
      }
    });
  }

  Future<void> _fetchSpecializations() async {
    try {
      final data = await supabase.from('specializations').select('id, name');
      if (data.isEmpty) {
        return;
      }
      setState(() {
        _specializations = (data as List)
            .map((item) => {
                  'id': item['id'],
                  'name': item['name'] ?? 'Unnamed Specialization',
                })
            .toList();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error fetching specializations: ${e.toString()}')));
      }
    }
  }

  // --- NEW: Helper function to convert "kochi" or "KOCHI" to "Kochi" ---
  String _toTitleCase(String text) {
    if (text.isEmpty) return "";
    return text.split(' ')
        .map((word) => word.isNotEmpty
            ? '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}'
            : '')
        .join(' ');
  }
  // --- END NEW ---


  // --- UPDATED: This function now cleans and de-duplicates the data ---
  Future<void> _fetchPlaceNames() async {
    try {
      final facilityData = await supabase.from('facilities').select('place');
      final shopData = await supabase.from('shops').select('place');
      
      final Set<String> placeSet = {}; // A Set automatically handles duplicates
      
      // We create a helper function to clean the data before adding it
      void addPlace(dynamic item) {
        if (item['place'] != null) {
          // 1. Trim whitespace: " kottayam " -> "kottayam"
          String cleanPlace = item['place'].toString().trim(); 
          if (cleanPlace.isNotEmpty) {
            // 2. Convert to Title Case: "kottayam" -> "Kottayam"
            placeSet.add(_toTitleCase(cleanPlace));
          }
        }
      }
      
      (facilityData as List).forEach(addPlace);
      (shopData as List).forEach(addPlace);

      if (mounted) {
        setState(() {
          _validPlaces = placeSet.toList()..sort();
        });
      }
    } catch (e) {
      print('Error fetching place names: $e');
    }
  }
  // --- END OF UPDATE ---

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
    
    // We now check against the *cleaned* place name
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
      // We search using the cleaned place name
      final facilityData = await supabase
          .from('facilities')
          .select('id, name, place')
          .eq('type', _selectedType)
          .ilike('place', '%${_toTitleCase(place)}%'); // Use cleaned name

      final facilities = facilityData;
      final facilityIds = facilities.map((f) => f['id']).toList();

      if (facilityIds.isEmpty) {
        setState(() {
          _isLoading = false;
        }); 
        return;
      }
      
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
        });
      }

      setState(() {
        _results = finalResults;
        _isLoading = false;
      });

    } on PostgrestException catch (e) {
      setState(() {
        _searchError = 'Database Error: ${e.message}';
        _isLoading = false;
      });
    } catch (e) { 
      setState(() {
        _searchError = 'An unexpected error occurred: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _placeController.dispose();
    super.dispose();
  }

  Widget _buildTypeToggle(AppLocalizations translations) {
    bool isHospital = _selectedType == 'hospital';
    bool isClinic = _selectedType == 'clinic';

    return Row(
      children: [
        Expanded(
          child: isHospital
              ? ElevatedButton.icon(
                  icon: const Icon(Icons.local_hospital, size: 20),
                  label: Text(translations.hospital),
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                )
              : OutlinedButton.icon(
                  icon: const Icon(Icons.local_hospital, size: 20),
                  label: Text(translations.hospital),
                  onPressed: () => setState(() => _selectedType = 'hospital'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: isClinic
              ? ElevatedButton.icon(
                  icon: const Icon(Icons.medical_services, size: 20),
                  label: Text(translations.clinic),
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                )
              : OutlinedButton.icon(
                  icon: const Icon(Icons.medical_services, size: 20),
                  label: Text(translations.clinic),
                  onPressed: () => setState(() => _selectedType = 'clinic'),
                   style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
        ),
      ],
    ).animate().fadeIn(delay: 200.ms, duration: 400.ms); 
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

  @override
  Widget build(BuildContext
 context) {
    final translations = AppLocalizations.of(context)!;
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                translations.findYourCare,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              
              Autocomplete<String>(
                optionsBuilder: (TextEditingValue textEditingValue) {
                  if (textEditingValue.text == '') {
                    return const Iterable<String>.empty();
                  }
                  // Show suggestions based on the *cleaned* list
                  return _validPlaces.where((String option) {
                    return option.toLowerCase().contains(textEditingValue.text.toLowerCase());
                  });
                },
                onSelected: (String selection) {
                  _placeController.text = selection; // Use the selected clean name
                  setState(() {
                     _searchError = null;
                  });
                },
                fieldViewBuilder: (BuildContext context, TextEditingController fieldController,
                                  FocusNode fieldFocusNode, VoidCallback onFieldSubmitted) {
                  
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      fieldController.text = _placeController.text;
                    }
                  });
                   _placeController.addListener(() {
                    if (fieldController.text != _placeController.text) {
                       fieldController.text = _placeController.text;
                    }
                  });

                  return TextFormField(
                    controller: fieldController,
                    focusNode: fieldFocusNode,
                    decoration: InputDecoration(
                      labelText: translations.searchByPlace,
                      prefixIcon: const Icon(Icons.location_on_outlined),
                    ),
                     onChanged: (text) => _placeController.text = text,
                  );
                },
                 optionsViewBuilder: (context, onSelected, options) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 4.0,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: 200, maxWidth: MediaQuery.of(context).size.width - 32),
                        child: ListView.builder(
                          padding: EdgeInsets.zero,
                          itemCount: options.length,
                          itemBuilder: (BuildContext context, int index) {
                            final String option = options.elementAt(index);
                            return InkWell(
                              onTap: () {
                                onSelected(option);
                              },
                              child: ListTile(
                                title: Text(option),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),
              _buildTypeToggle(translations),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _selectedSpecialization,
                hint: Text(translations.selectSpecialization),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.medical_information_outlined),
                ),
                onChanged: (value) {
                  setState(() {
                    _selectedSpecialization = value;
                    if (_searchError == translations.validation_pleaseSelectSpecialization) {
                      _searchError = null;
                    }
                  });
                },
                items: _specializations
                    .map((spec) => DropdownMenuItem(
                          value: spec['id'].toString(),
                          child: Text(spec['name'] ?? 'N/A'),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 16),
              if (_searchError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: Text(
                    _searchError!,
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                ),
              ElevatedButton.icon(
                icon: const Icon(Icons.search),
                onPressed: _isLoading ? null : _search,
                label: Text(translations.search.toUpperCase()),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                ),
              ),
            ],
          ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.1, end: 0, delay: 100.ms),


          const SizedBox(height: 24),
          Text(
            translations.results,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          
          _buildResultsSection(translations).animate().fadeIn(delay: 500.ms),
        ],
      ),
    );
  }

  Widget _buildResultsSection(AppLocalizations translations) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (!_searchPerformed) {
      return const SizedBox.shrink();
    }

    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Text(
            "No results found. Please try a different search.",
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final result = _results[index];

        String doctorName = result['doctor_name'] ?? 'N/A';
        String facilityName = result['facility_name'] ?? 'N/A';
        String address = result['facility_place'] ?? 'N/A';
        String specName = result['specialization_name'] ?? 'N/A';

        String startTime = _formatTime(result['start_time']);
        String endTime = _formatTime(result['end_time']);
        String consultingTime = '$startTime - $endTime';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(doctorName,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('$specName at $facilityName, $address', style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 12),
                
                Row(
                  children: [
                    Icon(Icons.access_time_outlined, color: Colors.grey[600], size: 16),
                    const SizedBox(width: 8),
                    Text(
                      '${translations.consultingTime}: $consultingTime',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    child: Text(translations.book),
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
                  ),
                ),
              ],
            ),
          )
        )
        .animate().fadeIn(delay: (index * 50).ms, duration: 300.ms);
      },
    );
  }
}