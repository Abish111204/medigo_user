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

  bool _isLoadingLeaveDates = true;
  final List<DateTime> _leaveDates = [];

  // --- NEW: Time Slots Variable ---
  List<TimeOfDay> _availableTimeSlots = [];

  @override
  void initState() {
    super.initState();
    _fetchDoctorLeaveDates();
    _generateTimeSlots();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    super.dispose();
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
      if (mounted) {
        setState(() {
          _isLoadingLeaveDates = false;
        });
      }
    }
  }

  // --- NEW: Generate Time Slots Logic ---
  void _generateTimeSlots() {
    if (widget.consultStartTime == null || widget.consultEndTime == null) {
      return;
    }

    try {
      final startParts = widget.consultStartTime!.split(':');
      final endParts = widget.consultEndTime!.split(':');

      final startHour = int.parse(startParts[0]);
      final startMinute = int.parse(startParts[1]);
      
      final endHour = int.parse(endParts[0]);
      final endMinute = int.parse(endParts[1]);

      final slots = <TimeOfDay>[];
      
      // Create simple minute-based loop
      int currentMinutes = startHour * 60 + startMinute;
      int endMinutes = endHour * 60 + endMinute;

      // Interval in minutes (e.g., 30 mins per slot)
      const interval = 30; 

      while (currentMinutes < endMinutes) {
        final hour = currentMinutes ~/ 60;
        final minute = currentMinutes % 60;
        slots.add(TimeOfDay(hour: hour, minute: minute));
        currentMinutes += interval;
      }

      setState(() {
        _availableTimeSlots = slots;
      });
    } catch (e) {
      print("Error parsing time slots: $e");
    }
  }

  Future<void> _confirmBooking() async {
    final translations = AppLocalizations.of(context)!;
    
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_selectedDate == null || _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translations.pleaseFillAllFields)),
      );
      return;
    }

    // Leave Date Check
    final isLeaveDate = _leaveDates.any((leaveDate) =>
        _selectedDate!.year == leaveDate.year &&
        _selectedDate!.month == leaveDate.month &&
        _selectedDate!.day == leaveDate.day);
        
    if (isLeaveDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(translations.doctorOnLeave),
          backgroundColor: Colors.red,
        ),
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
        if (e.code == '23505') {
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

  Future<void> _selectDate(BuildContext context) async {
    if (_isLoadingLeaveDates) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loading doctor schedule...')),
      );
      return;
    }

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      selectableDayPredicate: (DateTime day) {
        for (final leaveDate in _leaveDates) {
          if (day.year == leaveDate.year &&
              day.month == leaveDate.month &&
              day.day == leaveDate.day) {
            return false;
          }
        }
        return true;
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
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
              // --- PATIENT DETAILS SECTION ---
              Text(
                translations.patientDetails.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.bold, 
                  fontSize: 12, 
                  color: Colors.grey.shade600,
                  letterSpacing: 1.0
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: translations.patientName,
                  prefixIcon: const Icon(Icons.person_outline),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  isDense: true,
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) return translations.patientName;
                  if (value.length < 3) return translations.validation_nameMinLength;
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _ageController,
                decoration: InputDecoration(
                  labelText: translations.patientAge,
                  prefixIcon: const Icon(Icons.cake_outlined),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  isDense: true,
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.isEmpty) return translations.patientAge;
                  final age = int.tryParse(value);
                  if (age == null || age < 0 || age > 120) return translations.validation_ageInvalid;
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text(
                translations.gender,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  Radio<String>(
                    value: 'Male',
                    groupValue: _selectedGender,
                    activeColor: theme.primaryColor,
                    onChanged: (v) => setState(() => _selectedGender = v!),
                  ),
                  Text(translations.male, style: const TextStyle(fontSize: 13)),
                  Radio<String>(
                    value: 'Female',
                    groupValue: _selectedGender,
                    activeColor: theme.primaryColor,
                    onChanged: (v) => setState(() => _selectedGender = v!),
                  ),
                  Text(translations.female, style: const TextStyle(fontSize: 13)),
                  Radio<String>(
                    value: 'Other',
                    groupValue: _selectedGender,
                    activeColor: theme.primaryColor,
                    onChanged: (v) => setState(() => _selectedGender = v!),
                  ),
                  Text(translations.other, style: const TextStyle(fontSize: 13)),
                ],
              ),
              
              const Divider(height: 30),

              // --- APPOINTMENT DATE ---
              Text(
                translations.appointmentDate.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.bold, 
                  fontSize: 12, 
                  color: Colors.grey.shade600,
                  letterSpacing: 1.0
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => _selectDate(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, color: theme.primaryColor),
                      const SizedBox(width: 10),
                      Text(
                        _selectedDate == null
                            ? translations.selectDate
                            : DateFormat('EEEE, d MMMM yyyy').format(_selectedDate!),
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // --- NEW TIME SLOTS UI ---
              Text(
                translations.selectTime.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.bold, 
                  fontSize: 12, 
                  color: Colors.grey.shade600,
                  letterSpacing: 1.0
                ),
              ),
              const SizedBox(height: 12),
              
              if (_availableTimeSlots.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12)
                  ),
                  child: const Text(
                    "No specific time slots available.\nPlease contact the clinic directly.",
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                SizedBox(
                  height: 180, // Limited height for scrolling if many slots
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _availableTimeSlots.map((time) {
                        final isSelected = _selectedTime == time;
                        return ChoiceChip(
                          label: Text(
                            time.format(context),
                            style: TextStyle(
                              color: isSelected ? Colors.white : Colors.black87,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: theme.primaryColor,
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(
                              color: isSelected ? theme.primaryColor : Colors.grey.shade300,
                            ),
                          ),
                          onSelected: (selected) {
                            setState(() {
                              _selectedTime = selected ? time : null;
                            });
                          },
                        );
                      }).toList(),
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
          style: ElevatedButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(translations.confirmBooking),
        ),
      ],
    );
  }
}