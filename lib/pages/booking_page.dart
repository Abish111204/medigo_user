import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import '../supabase_service.dart';
import 'package:intl/intl.dart';
import 'booking_details_dialog.dart'; 
import 'package:flutter_animate/flutter_animate.dart'; 

class BookingPage extends StatefulWidget {
  const BookingPage({super.key});

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  Stream<List<Map<String, dynamic>>>? _bookingsStream;
  Map<String, Map<String, dynamic>> _doctorDetails = {};
  bool _isLoading = true;

  String _activeFilter = 'Confirmed'; 

  @override
  void initState() {
    super.initState();
    _initializeBookings();
  }

  void _initializeBookings() {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    _bookingsStream = supabase
        .from('appointments')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('appointment_date', ascending: false);

    _bookingsStream!.listen((bookings) {
      _fetchDoctorDetailsForBookings(bookings);
    }, onError: (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    });
  }

  Future<void> _fetchDoctorDetailsForBookings(
      List<Map<String, dynamic>> bookings) async {
    if (bookings.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      return;
    }

    final doctorIds = bookings.map((b) => b['doctor_id']).toSet().toList();
     if (doctorIds.isEmpty) {
      if (mounted) {
        setState(() { _isLoading = false; });
      }
      return;
    }

    try {
      final doctorData = await supabase
          .from('doctors')
          .select('id, name, specialization_id, facility_id')
          .filter('id', 'in', doctorIds);

      final doctors = (doctorData as List);
      final facilityIds = doctors.map((d) => d['facility_id']).toSet().toList();
      final specIds =
          doctors.map((d) => d['specialization_id']).toSet().toList();

      final facilityData = await supabase
          .from('facilities')
          .select('id, name, place')
          .filter('id', 'in', facilityIds);
      final facilityMap = {for (var f in (facilityData as List)) f['id']: f};

      final specData = await supabase
          .from('specializations')
          .select('id, name')
          .filter('id', 'in', specIds);
      final specMap = {for (var s in (specData as List)) s['id']: s['name']};

      final Map<String, Map<String, dynamic>> detailsMap = {};
      for (var doc in doctors) {
        final facility = facilityMap[doc['facility_id']];
        final specName = specMap[doc['specialization_id']] ?? 'N/A';

        detailsMap[doc['id'].toString()] = {
          'doctor_name': doc['name'] ?? 'No Name',
          'facility_name': facility?['name'] ?? 'N/A',
          'facility_place': facility?['place'] ?? 'N/A',
          'specialization_name': specName,
        };
      }

      if (mounted) {
        setState(() {
          _doctorDetails = detailsMap;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error fetching doctor details: ${e.toString()}')));
      }
    }
  }

  Widget buildFilterToggle(AppLocalizations translations) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: 45,
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _activeFilter = 'Confirmed'),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _activeFilter == 'Confirmed' ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: _activeFilter == 'Confirmed' ? [BoxShadow(color: Colors.black12, blurRadius: 2)] : [],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      translations.filterUpcoming,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _activeFilter == 'Confirmed' ? Colors.black : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _activeFilter = 'Past'),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _activeFilter == 'Past' ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: _activeFilter == 'Past' ? [BoxShadow(color: Colors.black12, blurRadius: 2)] : [],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      translations.filterPast,
                      style: TextStyle(
                         fontWeight: FontWeight.w600,
                        color: _activeFilter == 'Past' ? Colors.black : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }
    ).animate().fadeIn(duration: 300.ms);
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        children: [
          buildFilterToggle(translations),
          const SizedBox(height: 24),

          if (_isLoading)
            const Center(child: Padding(padding: EdgeInsets.only(top: 32), child: CircularProgressIndicator()))
          else
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: _bookingsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && _doctorDetails.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error.toString()}'));
                }

                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 64.0),
                      child: Column(
                        children: [
                          Icon(Icons.event_busy, size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          Text(
                            translations.noAppointments,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ).animate().fadeIn();
                }

                final allBookings = snapshot.data!;
                
                final List<Map<String, dynamic>> filteredBookings;
                if (_activeFilter == 'Confirmed') {
                  filteredBookings = allBookings
                      .where((b) => b['status'] == 'Confirmed')
                      .toList();
                } else {
                  filteredBookings = allBookings
                      .where((b) => b['status'] == 'Cancelled' || b['status'] == 'Completed')
                      .toList();
                }

                if (filteredBookings.isEmpty) {
                   return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 64.0),
                      child: Text(
                        _activeFilter == 'Confirmed' 
                          ? translations.noAppointments
                          : translations.noPastAppointments,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ).animate().fadeIn();
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredBookings.length, 
                  itemBuilder: (context, index) {
                    final booking = filteredBookings[index]; 
                    final details = _doctorDetails[booking['doctor_id'].toString()];
                    return _buildBookingCard(booking, details, translations)
                        .animate()
                        .fadeIn(delay: (index * 50).ms, duration: 400.ms)
                        .slideX(begin: 0.1, end: 0);
                  },
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildBookingCard(Map<String, dynamic> booking,
      Map<String, dynamic>? details, AppLocalizations translations) {
    
    final String status = booking['status'] ?? 'Confirmed'; 
    String doctorName = details?['doctor_name'] ?? 'Loading...';
    String facilityName = details?['facility_name'] ?? '...';
    
    String formattedDate = '...';
    try {
      if (booking['appointment_date'] != null) {
        final date = DateTime.parse(booking['appointment_date']);
        formattedDate = DateFormat('EEE, MMM d, yyyy').format(date);
      }
    } catch (e) {
      // ignore
    }

    Color statusColor;
    if (status == 'Confirmed') statusColor = Colors.green;
    else if (status == 'Cancelled') statusColor = Colors.red;
    else statusColor = Colors.grey;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 5)),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
           showDialog(
            context: context, 
            builder: (context) => BookingDetailsDialog(
              booking: booking,
              details: details,
            )
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Row(
            children: [
              // Left Color Strip indicating status
              Container(
                width: 6,
                height: 100,
                color: statusColor,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(doctorName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              const SizedBox(height: 4),
                              Text(facilityName, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                            ],
                          ),
                          // Status Chip
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              status,
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 11
                              ),
                            ),
                          )
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(Icons.calendar_today_outlined, size: 14, color: Colors.grey.shade500),
                          const SizedBox(width: 6),
                          Text(formattedDate, style: TextStyle(fontWeight: FontWeight.w500, color: Colors.grey.shade800)),
                          const Spacer(),
                          Icon(Icons.arrow_forward_ios, size: 12, color: Colors.grey.shade300),
                        ],
                      )
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}