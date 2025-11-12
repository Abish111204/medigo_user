// lib/pages/find_hospital_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/supabase_service.dart'; // Use your global supabase instance
import 'package:medigo/pages/booking_dialog.dart';

class FindHospitalPage extends StatefulWidget {
  const FindHospitalPage({super.key});

  @override
  State<FindHospitalPage> createState() => _FindHospitalPageState();
}

class _FindHospitalPageState extends State<FindHospitalPage> {
  String _searchQuery = '';
  List<Map<String, dynamic>> _facilities = [];
  bool _isLoading = false;

  // State for nested expansions
  final Map<int, List<Map<String, dynamic>>> _specializations = {};
  final Map<String, List<Map<String, dynamic>>> _doctors = {};
  final Map<int, bool> _isHospitalExpanded = {};

  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;

  Future<void> _searchFacilities(String query) async {
    if (query.isEmpty) {
      setState(() {
        _facilities = [];
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _isSearching = true;
    });

    try {
      // Use your 'facilities' table
      final data = await supabase
          .from('facilities')
          .select()
          .eq('type', 'hospital') // Only show hospitals
          .ilike('place', '%$query%') // Search by place name
          .order('name', ascending: true);
      
      setState(() {
        _facilities = (data as List).cast<Map<String, dynamic>>();
      });

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error searching facilities: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() { _isLoading = false; });
      }
    }
  }

  Future<void> _fetchSpecializations(int facilityId) async {
    // If we already fetched them, don't do it again
    if (_specializations.containsKey(facilityId)) return;

    try {
      // Call the NEW database function we just made
      final data = await supabase.rpc(
        'get_specializations_for_facility',
        params: {'facility_id_input': facilityId},
      );

      if (mounted) {
        setState(() {
          _specializations[facilityId] = (data as List).cast<Map<String, dynamic>>();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error fetching specializations: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _fetchDoctors(int facilityId, int specializationId) async {
    final key = '$facilityId-$specializationId';
    if (_doctors.containsKey(key)) return;

    try {
      // This is a simple query on your 'doctors' table
      final data = await supabase
          .from('doctors')
          .select() // Get all columns for the booking dialog
          .eq('facility_id', facilityId)
          .eq('specialization_id', specializationId);

      final doctorsList = (data as List).cast<Map<String, dynamic>>();

      if (mounted) {
        setState(() {
          _doctors[key] = doctorsList;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error fetching doctors: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showBookingDialog(Map<String, dynamic> doctor) {
    // This now matches your existing BookingDialog
    showDialog(
      context: context,
      builder: (context) {
        return BookingDialog(
          doctorId: doctor['id'].toString(), // 'id' from doctors table
          doctorName: doctor['name'],
          consultStartTime: doctor['consult_start_time'],
          consultEndTime: doctor['consult_end_time'],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      // The AppBar will be handled by MainScreen.dart
      body: Column(
        children: [
          // 1. Search Box
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: translations.searchByPlace,
                prefixIcon: const Icon(Icons.location_on_outlined),
                suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        _searchFacilities('');
                      },
                    )
                  : null,
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
                _searchFacilities(value.trim());
              },
            ),
          ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.1, end: 0),

          // 2. Loading Indicator or Results List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _buildResultsList(context, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsList(BuildContext context, ThemeData theme) {
    if (_facilities.isEmpty) {
      return Center(
        child: Text(
          _isSearching 
            ? "No hospitals found for '$_searchQuery'."
            : "Search by place name (e.g., 'Kochi')",
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
      ).animate().fadeIn(delay: 200.ms);
    }

    // This is the main list of hospitals
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      itemCount: _facilities.length,
      itemBuilder: (context, index) {
        final facility = _facilities[index];
        final facilityId = facility['id'] as int; // This is 'bigint'

        return Card(
          margin: const EdgeInsets.only(bottom: 12.0),
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            title: Text(facility['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(facility['place']),
            leading: CircleAvatar(
                  backgroundColor: theme.primaryColor.withOpacity(0.1),
                  child: Icon(Icons.local_hospital_outlined, color: theme.primaryColor),
                ),
            onExpansionChanged: (isExpanding) {
              setState(() {
                _isHospitalExpanded[facilityId] = isExpanding;
              });
              if (isExpanding) {
                _fetchSpecializations(facilityId);
              }
            },
            // This builds the list of Specializations
            children: [
              if (_isHospitalExpanded[facilityId] == true)
                _buildSpecializationList(facilityId, theme)
            ],
          ),
        )
        // --- ADDED ANIMATION ---
        .animate().fadeIn(delay: (index * 50).ms).slideX(begin: 0.1, end: 0);
      },
    );
  }

  Widget _buildSpecializationList(int facilityId, ThemeData theme) {
    final specs = _specializations[facilityId];

    if (specs == null) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (specs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: Text('No specializations found for this facility.')),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: specs.length,
      itemBuilder: (context, index) {
        final specialization = specs[index];
        final specializationId = specialization['id'] as int; // This is 'bigint'
        final key = '$facilityId-$specializationId';

        return ExpansionTile(
          // --- ADDED UI POLISH ---
          leading: Icon(Icons.medical_services_outlined, color: theme.primaryColor.withOpacity(0.7)),
          title: Text(specialization['name'], style: theme.textTheme.titleMedium),
          tilePadding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
          onExpansionChanged: (isExpanding) {
            if (isExpanding) {
              _fetchDoctors(facilityId, specializationId);
            }
          },
          // This builds the list of Doctors
          children: [
            _buildDoctorList(key, theme)
          ],
        )
        // --- ADDED ANIMATION ---
        .animate().fadeIn(delay: (index * 30).ms).slideX(begin: 0.1, end: 0);
      },
    );
  }

  Widget _buildDoctorList(String key, ThemeData theme) {
    final doctorsList = _doctors[key];

    if (doctorsList == null) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    
    if (doctorsList.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: Text('No doctors available for this specialty.')),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: doctorsList.length,
      itemBuilder: (context, index) {
        final doctor = doctorsList[index];
        
        // Format the consulting time
        String startTime = "N/A";
        String endTime = "N/A";
        if(doctor['consult_start_time'] != null) {
           final time = TimeOfDay(
              hour: int.parse(doctor['consult_start_time'].split(':')[0]),
              minute: int.parse(doctor['consult_start_time'].split(':')[1]),
            );
          startTime = time.format(context);
        }
         if(doctor['consult_end_time'] != null) {
           final time = TimeOfDay(
              hour: int.parse(doctor['consult_end_time'].split(':')[0]),
              minute: int.parse(doctor['consult_end_time'].split(':')[1]),
            );
          endTime = time.format(context);
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(32, 8, 16, 8),
          child: ListTile(
            leading: CircleAvatar(
              // Use a placeholder if profile_pic_url is null
              backgroundImage: (doctor['profile_pic_url'] != null)
                ? NetworkImage(doctor['profile_pic_url'])
                : null,
              child: (doctor['profile_pic_url'] == null) 
                ? const Icon(Icons.person) 
                : null,
            )
            // --- ADDED ANIMATION ---
            .animate().scale(delay: (index * 30).ms),
            title: Text(doctor['name']),
            subtitle: Text('Available: $startTime - $endTime'),
            trailing: ElevatedButton(
              child: Text(AppLocalizations.of(context)!.book),
              onPressed: () => _showBookingDialog(doctor),
            ),
          ),
        )
        // --- ADDED ANIMATION ---
        .animate().fadeIn(delay: (index * 30).ms).slideX(begin: 0.2, end: 0);
      },
    );
  }
}