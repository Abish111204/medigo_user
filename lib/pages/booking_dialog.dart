import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import '../supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

class BookingDialog extends StatefulWidget {
  final String doctorId;
  final String doctorName;
  final String? consultStartTime;
  final String? consultEndTime;

  const BookingDialog({
    super.key,
    required this.doctorId,
    required this.doctorName,
    this.consultStartTime,
    this.consultEndTime,
  });

  @override
  State<BookingDialog> createState() => _BookingDialogState();
}

class _BookingDialogState extends State<BookingDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  String _selectedGender = 'Male';
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isLoading = false;

  // --- NEW: State for leave dates ---
  bool _isLoadingLeaveDates = true;
  final List<DateTime> _leaveDates = [];
  // --- END NEW ---

  // --- NEW: Fetch dates when dialog opens ---
  @override
  void initState() {
    super.initState();
    _fetchDoctorLeaveDates();
  }
  // --- END NEW ---

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  // --- NEW: Function to get leave dates from Supabase ---
  Future<void> _fetchDoctorLeaveDates() async {
    try {
      final data = await supabase
          .from('doctor_leave_dates')
          .select('leave_date')
          .eq('doctor_id', widget.doctorId); // Use the doctor's ID

      for (var item in (data as List)) {
        // Parse the date string and add it to our list
        _leaveDates.add(DateTime.parse(item['leave_date']));
      }
        } catch (e) {
      // It's okay to fail silently, but we log it
      print('Error fetching leave dates: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingLeaveDates = false; // Stop loading
        });
      }
    }
  }
  // --- END NEW ---

  // Helper function to check if the time is valid
  bool _isTimeWithinBounds(TimeOfDay selectedTime, String? startTime, String? endTime) {
    if (startTime == null || endTime == null) {
      return true; // No bounds to check
    }
    try {
      final start = TimeOfDay(
        hour: int.parse(startTime.split(':')[0]),
        minute: int.parse(startTime.split(':')[1]),
      );
      final end = TimeOfDay(
        hour: int.parse(endTime.split(':')[0]),
        minute: int.parse(endTime.split(':')[1]),
      );
      
      final selectedMinutes = selectedTime.hour * 60 + selectedTime.minute;
      final startMinutes = start.hour * 60 + start.minute;
      final endMinutes = end.hour * 60 + end.minute;

      return selectedMinutes >= startMinutes && selectedMinutes <= endMinutes;

    } catch (e) {
      return true; // Fail safe, allow booking
    }
  }

  // --- UPDATED: Added a new validation block at the top ---
  Future<void> _confirmBooking() async {
    final translations = AppLocalizations.of(context)!;
    // --- NEW: RUN VALIDATION ---
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_selectedDate == null || _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translations.pleaseFillAllFields)),
      );
      return;
    }

    // --- NEW: Safety check for leave dates ---
    final isLeaveDate = _leaveDates.any((leaveDate) =>
        _selectedDate!.year == leaveDate.year &&
        _selectedDate!.month == leaveDate.month &&
        _selectedDate!.day == leaveDate.day);
        
    if (isLeaveDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(translations.doctorOnLeave), // Using your translation
          backgroundColor: Colors.red,
        ),
      );
      return; // Stop the booking
    }
    // --- END NEW ---

    // --- NEW: TIME VALIDATION CHECK ---
    if (!_isTimeWithinBounds(_selectedTime!, widget.consultStartTime, widget.consultEndTime)) {
       ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translations.validation_timeOutsideHours), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final String timeString =
          '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}:00';

      final data = {
        'doctor_id': widget.doctorId,
        'user_id': supabase.auth.currentUser!.id,
        'patient_name': _nameController.text.trim(),
        'patient_age': int.tryParse(_ageController.text.trim()),
        'patient_gender': _selectedGender,
        'appointment_date': _selectedDate!.toIso8601String(),
        'appointment_time': timeString,
        'status': 'Confirmed', 
      };

      // --- NEW: CATCH SLOT UNAVAILABLE ERROR ---
      final response = await supabase.from('appointments').insert(data).select('token_number');
      final token = response[0]['token_number'];

      if (mounted) {
        Navigator.of(context).pop(); 
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${translations.bookingSuccessful} ${translations.yourTokenIs} $token'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        
        // This is the new, "smart" error
        if (e.code == '23505') { // 23505 is the code for a unique_violation
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(translations.validation_slotUnavailable),
              backgroundColor: Colors.red,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${translations.bookingFailed}: ${e.message}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${translations.bookingFailed}: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // --- UPDATED: This whole function is modified ---
  Future<void> _selectDate(BuildContext context) async {
    // --- NEW: Don't open calendar if still loading schedule ---
    if (_isLoadingLeaveDates) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loading doctor schedule...')),
      );
      return;
    }
    // --- END NEW ---

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      
      // --- NEW: This is the critical fix ---
      selectableDayPredicate: (DateTime day) {
        // Check if 'day' is in the _leaveDates list.
        // We must compare year, month, and day individually.
        for (final leaveDate in _leaveDates) {
          if (day.year == leaveDate.year &&
              day.month == leaveDate.month &&
              day.day == leaveDate.day) {
            return false; // It's a leave date, so it's NOT selectable
          }
        }
        return true; // It's not a leave date, so it IS selectable
      },
      // --- END NEW ---
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _selectTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
    );
    if (picked != null && picked != _selectedTime) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(translations.bookAppointment),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                translations.patientDetails.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(labelText: translations.patientName),
                // --- NEW VALIDATION ---
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return translations.patientName;
                  }
                  if (value.length < 3) {
                    return translations.validation_nameMinLength;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _ageController,
                decoration: InputDecoration(labelText: translations.patientAge),
                keyboardType: TextInputType.number,
                // --- NEW VALIDATION ---
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return translations.patientAge;
                  }
                  final age = int.tryParse(value);
                  if (age == null || age < 0 || age > 120) {
                    return translations.validation_ageInvalid;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text(
                translations.gender,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Row(
                children: [
                  Radio<String>(
                    value: 'Male',
                    groupValue: _selectedGender,
                    onChanged: (v) => setState(() => _selectedGender = v!),
                  ),
                  Text(translations.male),
                  Radio<String>(
                    value: 'Female',
                    groupValue: _selectedGender,
                    onChanged: (v) => setState(() => _selectedGender = v!),
                  ),
                  Text(translations.female),
                  Radio<String>(
                    value: 'Other',
                    groupValue: _selectedGender,
                    onChanged: (v) => setState(() => _selectedGender = v!),
                  ),
                  Text(translations.other),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                translations.appointmentDate.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => _selectDate(context),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                  child: Text(
                    _selectedDate == null
                        ? translations.selectDate
                        : DateFormat('yyyy-MM-dd').format(_selectedDate!),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => _selectTime(context),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    suffixIcon: Icon(Icons.access_time),
                  ),
                  child: Text(
                    _selectedTime == null
                        ? translations.selectTime
                        : _selectedTime!.format(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(translations.cancel),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _confirmBooking,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Text(translations.confirmBooking),
        ),
      ],
    );
  }
}