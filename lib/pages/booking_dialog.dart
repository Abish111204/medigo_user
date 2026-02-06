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
  final _symptomsController = TextEditingController();
  
  String _selectedGender = 'Male';
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  
  // Record Sharing
  List<String> _patientFolders = [];
  String? _selectedShareFolder;
  
  bool _isLoading = false;
  bool _isLoadingLeaveDates = true;
  final List<DateTime> _leaveDates = [];

  @override
  void initState() {
    super.initState();
    _fetchDoctorLeaveDates();
    _fetchPatientFolders();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _symptomsController.dispose();
    super.dispose();
  }

  Future<void> _fetchPatientFolders() async {
    try {
      final userId = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('medical_records')
          .select('patient_name')
          .eq('user_id', userId);
      
      final Set<String> names = {};
      for (var item in (data as List)) {
        if (item['patient_name'] != null) {
          names.add(item['patient_name']);
        }
      }
      
      if (mounted) {
        setState(() {
          _patientFolders = names.toList()..sort();
        });
      }
    } catch (e) {
      // ignore
    }
  }

  Future<void> _fetchDoctorLeaveDates() async {
    try {
      final data = await supabase
          .from('doctor_leave_dates')
          .select('leave_date')
          .eq('doctor_id', widget.doctorId);

      for (var item in (data as List)) {
        _leaveDates.add(DateTime.parse(item['leave_date']));
      }
    } catch (e) {
      print('Error fetching leave dates: $e');
    } finally {
      if (mounted) setState(() => _isLoadingLeaveDates = false);
    }
  }

  Future<bool> _checkTimeAvailability(DateTime date, TimeOfDay time) async {
    try {
      // 1. Get existing bookings
      final response = await supabase
          .from('appointments')
          .select('appointment_time')
          .eq('doctor_id', widget.doctorId)
          .eq('appointment_date', date.toIso8601String())
          .neq('status', 'Cancelled');

      final existingTimes = (response as List).map((e) {
        final parts = e['appointment_time'].toString().split(':');
        return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
      }).toList();

      final int newTimeMinutes = time.hour * 60 + time.minute;

      // 2. Check for overlap (4 minute buffer)
      for (var existing in existingTimes) {
        final int existingMinutes = existing.hour * 60 + existing.minute;
        final int diff = (newTimeMinutes - existingMinutes).abs();
        
        if (diff < 4) { // Less than 4 minutes difference
          return false; // Conflict found
        }
      }
      return true; // No conflict
    } catch (e) {
      print("Error checking availability: $e");
      return true;
    }
  }

  void _showUnavailableDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
            SizedBox(width: 10),
            Text("Slot Unavailable"),
          ],
        ),
        content: const Text(
          "This time slot is already booked or too close to another appointment.\n\nPlease choose a time at least 4 minutes apart.",
          style: TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("OK", style: TextStyle(fontWeight: FontWeight.bold)),
          )
        ],
      ),
    );
  }

  Future<void> _confirmBooking() async {
    final translations = AppLocalizations.of(context)!;
    
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_selectedDate == null || _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translations.pleaseFillAllFields)),
      );
      return;
    }

    // Leave Check
    final isLeaveDate = _leaveDates.any((leaveDate) =>
        _selectedDate!.year == leaveDate.year &&
        _selectedDate!.month == leaveDate.month &&
        _selectedDate!.day == leaveDate.day);
        
    if (isLeaveDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translations.doctorOnLeave), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);

    // Conflict Check
    final isAvailable = await _checkTimeAvailability(_selectedDate!, _selectedTime!);
    if (!isAvailable) {
      setState(() => _isLoading = false);
      if (mounted) {
        _showUnavailableDialog(); 
      }
      return;
    }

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
        'medical_notes': _symptomsController.text.trim(),
        'share_records': _selectedShareFolder != null,
        'shared_patient_folder': _selectedShareFolder,
      };

      final response = await supabase.from('appointments').insert(data).select('token_number');
      final token = response[0]['token_number'];

      if (mounted) {
        Navigator.of(context).pop(); 
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${translations.bookingSuccessful} ${translations.yourTokenIs} $token'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${translations.bookingFailed}: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- FIXED DATE SELECTION ---
  Future<void> _selectDate(BuildContext context) async {
    final now = DateTime.now();
    // Normalize to just the date (remove time) to prevent 'initialDate must be on or after firstDate' error
    final today = DateTime(now.year, now.month, now.day);
    
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
      selectableDayPredicate: (DateTime day) {
        // Check if day is a leave date
        for (final leaveDate in _leaveDates) {
          if (day.year == leaveDate.year &&
              day.month == leaveDate.month &&
              day.day == leaveDate.day) return false;
        }
        return true;
      },
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _selectTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child!,
        );
      },
    );

    if (picked != null) {
      if (widget.consultStartTime != null && widget.consultEndTime != null) {
        try {
          final startParts = widget.consultStartTime!.split(':');
          final endParts = widget.consultEndTime!.split(':');
          
          final startMinutes = int.parse(startParts[0]) * 60 + int.parse(startParts[1]);
          final endMinutes = int.parse(endParts[0]) * 60 + int.parse(endParts[1]);
          final pickedMinutes = picked.hour * 60 + picked.minute;

          if (pickedMinutes < startMinutes || pickedMinutes > endMinutes) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Please select a time within consulting hours."), backgroundColor: Colors.orange),
              );
            }
            return;
          }
        } catch (e) {
          print("Error validating time: $e");
        }
      }
      
      setState(() => _selectedTime = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(translations.bookAppointment),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(translations.patientDetails.toUpperCase(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey.shade600)),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(labelText: translations.patientName, prefixIcon: const Icon(Icons.person_outline), isDense: true),
                validator: (v) => (v == null || v.length < 3) ? translations.validation_nameMinLength : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _ageController,
                decoration: InputDecoration(labelText: translations.patientAge, prefixIcon: const Icon(Icons.cake_outlined), isDense: true),
                keyboardType: TextInputType.number,
                validator: (v) => (v == null || int.tryParse(v) == null) ? translations.validation_ageInvalid : null,
              ),
              const SizedBox(height: 16),
              Row(
                children: ['Male', 'Female', 'Other'].map((gender) => Row(
                  children: [
                    Radio<String>(
                      value: gender,
                      groupValue: _selectedGender,
                      onChanged: (v) => setState(() => _selectedGender = v!),
                    ),
                    Text(gender, style: const TextStyle(fontSize: 13)),
                  ],
                )).toList(),
              ),
              const Divider(height: 24),

              Text("MEDICAL DETAILS", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey.shade600)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _symptomsController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: "Reason / Symptoms",
                  prefixIcon: Icon(Icons.healing_outlined),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              
              if (_patientFolders.isNotEmpty)
                DropdownButtonFormField<String>(
                  value: _selectedShareFolder,
                  decoration: const InputDecoration(
                    labelText: "Share Medical Records?",
                    prefixIcon: Icon(Icons.folder_shared_outlined),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text("Don't Share Records")),
                    ..._patientFolders.map((folder) => DropdownMenuItem(value: folder, child: Text("Share '$folder' Folder"))),
                  ],
                  onChanged: (val) => setState(() => _selectedShareFolder = val),
                )
              else
                const Text("No medical records uploaded to share.", style: TextStyle(color: Colors.grey, fontSize: 12, fontStyle: FontStyle.italic)),

              const Divider(height: 24),

              // --- DATE & TIME SELECTION ---
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _selectDate(context),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: translations.selectDate,
                          prefixIcon: const Icon(Icons.calendar_today),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          _selectedDate == null ? 'Select' : DateFormat('dd/MM/yyyy').format(_selectedDate!),
                          style: TextStyle(fontWeight: _selectedDate != null ? FontWeight.bold : FontWeight.normal),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => _selectTime(context),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: translations.selectTime,
                          prefixIcon: const Icon(Icons.access_time),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          _selectedTime == null ? 'Select' : _selectedTime!.format(context),
                          style: TextStyle(fontWeight: _selectedTime != null ? FontWeight.bold : FontWeight.normal),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (widget.consultStartTime != null && widget.consultEndTime != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4.0),
                  child: Text(
                    "Doctor Available: ${widget.consultStartTime} - ${widget.consultEndTime}",
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(translations.cancel)),
        ElevatedButton(
          onPressed: _isLoading ? null : _confirmBooking,
          style: ElevatedButton.styleFrom(backgroundColor: theme.primaryColor, foregroundColor: Colors.white),
          child: _isLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : Text(translations.confirmBooking),
        ),
      ],
    );
  }
}