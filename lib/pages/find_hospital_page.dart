import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/supabase_service.dart';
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
      final data = await supabase
          .from('facilities')
          .select()
          .eq('type', 'hospital') 
          .ilike('place', '%$query%') 
          .order('name', ascending: true);
      
      setState(() {
        _facilities = (data as List).cast<Map<String, dynamic>>();
      });

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() { _isLoading = false; });
    }
  }

  Future<void> _fetchSpecializations(int facilityId) async {
    if (_specializations.containsKey(facilityId)) return;

    try {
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
      // Error handling
    }
  }

  Future<void> _fetchDoctors(int facilityId, int specializationId) async {
    final key = '$facilityId-$specializationId';
    if (_doctors.containsKey(key)) return;

    try {
      final data = await supabase
          .from('doctors')
          .select()
          .eq('facility_id', facilityId)
          .eq('specialization_id', specializationId);

      final doctorsList = (data as List).cast<Map<String, dynamic>>();

      if (mounted) {
        setState(() { _doctors[key] = doctorsList; });
      }
    } catch (e) {
       // Error handling
    }
  }

  void _showBookingDialog(Map<String, dynamic> doctor) {
    showDialog(
      context: context,
      builder: (context) {
        return BookingDialog(
          doctorId: doctor['id'].toString(),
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
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)]
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: translations.searchByPlace,
                prefixIcon: Icon(Icons.location_on_outlined, color: theme.primaryColor),
                border: InputBorder.none,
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
                setState(() { _searchQuery = value; });
                _searchFacilities(value.trim());
              },
            ),
          ).animate().slideY(begin: -0.2, end: 0),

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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.map_outlined, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              _isSearching 
                ? "No hospitals found."
                : "Enter a location to find hospitals\n(e.g., 'Kochi', 'Delhi')",
              style: theme.textTheme.titleMedium?.copyWith(color: Colors.grey.shade600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ).animate().fadeIn(delay: 200.ms);
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16.0),
      itemCount: _facilities.length,
      itemBuilder: (context, index) {
        final facility = _facilities[index];
        final facilityId = facility['id'] as int;

        return Card(
          margin: const EdgeInsets.only(bottom: 16.0),
          elevation: 4,
          shadowColor: Colors.black.withOpacity(0.1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              collapsedBackgroundColor: theme.cardColor,
              backgroundColor: theme.cardColor,
              title: Text(facility['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              subtitle: Row(
                children: [
                  Icon(Icons.location_on, size: 12, color: Colors.grey.shade500),
                  const SizedBox(width: 4),
                  Text(facility['place'], style: TextStyle(color: Colors.grey.shade600)),
                ],
              ),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.primaryColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.local_hospital, color: theme.primaryColor),
              ),
              onExpansionChanged: (isExpanding) {
                setState(() { _isHospitalExpanded[facilityId] = isExpanding; });
                if (isExpanding) {
                  _fetchSpecializations(facilityId);
                }
              },
              children: [
                if (_isHospitalExpanded[facilityId] == true)
                  _buildSpecializationList(facilityId, theme)
              ],
            ),
          ),
        ).animate().fadeIn(delay: (index * 50).ms).slideX(begin: 0.1, end: 0);
      },
    );
  }

  Widget _buildSpecializationList(int facilityId, ThemeData theme) {
    final specs = _specializations[facilityId];

    if (specs == null) {
      return const Padding(padding: EdgeInsets.all(16.0), child: Center(child: CircularProgressIndicator()));
    }
    if (specs.isEmpty) {
      return const Padding(padding: EdgeInsets.all(16.0), child: Center(child: Text('No specializations listed.')));
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: specs.length,
      itemBuilder: (context, index) {
        final specialization = specs[index];
        final specializationId = specialization['id'] as int;
        final key = '$facilityId-$specializationId';

        return ExpansionTile(
          leading: Icon(Icons.medical_services_outlined, color: theme.primaryColor.withOpacity(0.7), size: 20),
          title: Text(specialization['name'], style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
          tilePadding: const EdgeInsets.symmetric(horizontal: 24.0),
          onExpansionChanged: (isExpanding) {
            if (isExpanding) _fetchDoctors(facilityId, specializationId);
          },
          children: [
            _buildDoctorList(key, theme)
          ],
        );
      },
    );
  }

  Widget _buildDoctorList(String key, ThemeData theme) {
    final doctorsList = _doctors[key];

    if (doctorsList == null) return const Padding(padding: EdgeInsets.all(16.0), child: Center(child: CircularProgressIndicator()));
    if (doctorsList.isEmpty) return const Padding(padding: EdgeInsets.all(16.0), child: Center(child: Text('No doctors available.')));

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: doctorsList.length,
      itemBuilder: (context, index) {
        final doctor = doctorsList[index];
        
        String startTime = "N/A";
        String endTime = "N/A";
        if(doctor['consult_start_time'] != null) {
           try {
             final time = TimeOfDay(
              hour: int.parse(doctor['consult_start_time'].split(':')[0]),
              minute: int.parse(doctor['consult_start_time'].split(':')[1]),
            );
            startTime = time.format(context);
           } catch (e) {}
        }
         if(doctor['consult_end_time'] != null) {
           try {
             final time = TimeOfDay(
              hour: int.parse(doctor['consult_end_time'].split(':')[0]),
              minute: int.parse(doctor['consult_end_time'].split(':')[1]),
            );
            endTime = time.format(context);
           } catch (e) {}
        }

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.withOpacity(0.1)),
          ),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundImage: (doctor['profile_pic_url'] != null) ? NetworkImage(doctor['profile_pic_url']) : null,
              backgroundColor: Colors.grey.shade200,
              child: (doctor['profile_pic_url'] == null) ? Icon(Icons.person, color: Colors.grey.shade400) : null,
            ),
            title: Text(doctor['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text('Time: $startTime - $endTime', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            trailing: ElevatedButton(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                minimumSize: const Size(60, 36),
              ),
              child: Text(AppLocalizations.of(context)!.book, style: const TextStyle(fontSize: 12)),
              onPressed: () => _showBookingDialog(doctor),
            ),
          ),
        ).animate().fadeIn(delay: (index * 50).ms).slideX(begin: 0.1, end: 0);
      },
    );
  }
}