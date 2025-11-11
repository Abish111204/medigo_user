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

  // --- NEW: State for the filter ---
  String _activeFilter = 'Confirmed'; // 'Confirmed' or 'Past'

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

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    
    // --- NEW: STYLED FILTER WIDGET ---
    Widget buildFilterToggle() {
      return ToggleButtons(
        isSelected: [
          _activeFilter == 'Confirmed',
          _activeFilter == 'Past',
        ],
        onPressed: (index) {
          setState(() {
            _activeFilter = (index == 0) ? 'Confirmed' : 'Past';
          });
        },
        borderRadius: BorderRadius.circular(12.0),
        selectedColor: Theme.of(context).colorScheme.onPrimary,
        color: Theme.of(context).colorScheme.primary,
        fillColor: Theme.of(context).colorScheme.primary,
        renderBorder: true,
        borderColor: Theme.of(context).colorScheme.primary.withOpacity(0.5),
        selectedBorderColor: Theme.of(context).colorScheme.primary,
        constraints: BoxConstraints(
          minHeight: 40.0,
          minWidth: (MediaQuery.of(context).size.width - 36) / 2, // Half screen width
        ),
        children: [
          Text(translations.filterUpcoming),
          Text(translations.filterPast),
        ],
      ).animate().fadeIn(duration: 300.ms);
    }
    // --- END OF NEW WIDGET ---

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          // Title is now in the AppBar
          
          // --- NEW: ADD THE FILTER ---
          buildFilterToggle(),
          const SizedBox(height: 24),
          // --- END OF NEW FILTER ---

          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: _bookingsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && _doctorDetails.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                      child: Text('Error: ${snapshot.error.toString()}'));
                }

                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  // Show "no appointments" for *all* bookings
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 64.0),
                      child: Text(
                        translations.noAppointments,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ).animate().fadeIn();
                }

                final allBookings = snapshot.data!;
                
                // --- NEW: FILTER THE LIST ---
                final List<Map<String, dynamic>> filteredBookings;
                if (_activeFilter == 'Confirmed') {
                  filteredBookings = allBookings
                      .where((b) => b['status'] == 'Confirmed')
                      .toList();
                } else {
                  // "Past" includes Cancelled and Completed
                  filteredBookings = allBookings
                      .where((b) => b['status'] == 'Cancelled' || b['status'] == 'Completed')
                      .toList();
                }
                // --- END OF FILTER LOGIC ---

                // --- NEW: SHOW DYNAMIC EMPTY MESSAGE ---
                if (filteredBookings.isEmpty) {
                   return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 64.0),
                      child: Text(
                        _activeFilter == 'Confirmed' 
                          ? translations.noAppointments // "You have no upcoming appointments"
                          : translations.noPastAppointments, // "You have no past appointments"
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ).animate().fadeIn();
                }
                // --- END OF DYNAMIC MESSAGE ---

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredBookings.length, // Use filtered list
                  itemBuilder: (context, index) {
                    final booking = filteredBookings[index]; // Use filtered list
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
        formattedDate = DateFormat('EEE, MMMM d, yyyy').format(date);
      }
    } catch (e) {
      // ignore
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          showDialog(
            context: context, 
            builder: (context) => BookingDetailsDialog(
              booking: booking,
              details: details,
            )
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.calendar_today, color: Theme.of(context).primaryColor),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doctorName,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Text(facilityName, style: Theme.of(context).textTheme.bodyMedium),
                     const SizedBox(height: 4),
                    Text(
                      formattedDate,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusBadge(status: status, translations: translations),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;
  final AppLocalizations translations;
  const _StatusBadge({required this.status, required this.translations});

  @override
  Widget build(BuildContext context) {
    Color color;
    String text;
    IconData icon;

    switch (status) {
      case 'Cancelled':
        color = Colors.red;
        text = translations.statusCancelled;
        icon = Icons.cancel;
        break;
      case 'Completed':
        color = Colors.grey;
        text = translations.statusCompleted;
        icon = Icons.check_circle;
        break;
      case 'Confirmed': 
      default:
        color = Colors.green;
        text = translations.statusConfirmed; 
        icon = Icons.check_circle;
    }

    return Column(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 4),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}