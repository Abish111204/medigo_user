import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/supabase_service.dart';
import 'package:intl/intl.dart';

class EditProfilePage extends StatefulWidget {
  final Map<String, dynamic> profile;
  const EditProfilePage({super.key, required this.profile});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _fullNameController;
  late TextEditingController _phoneController;
  late TextEditingController _dobController;
  DateTime? _selectedDate;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _fullNameController =
        TextEditingController(text: widget.profile['full_name']);
    _phoneController =
        TextEditingController(text: widget.profile['phone_number']);

    if (widget.profile['dob'] != null) {
      _selectedDate = DateTime.parse(widget.profile['dob']);
      _dobController =
          TextEditingController(text: DateFormat('yyyy-MM-dd').format(_selectedDate!));
    } else {
      _dobController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _dobController.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _saveChanges() async {
    // --- NEW: RUN VALIDATION ---
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final translations = AppLocalizations.of(context)!;

    try {
      final userId = supabase.auth.currentUser!.id;
      await supabase.from('profiles').update({
        'full_name': _fullNameController.text.trim(),
        'phone_number': _phoneController.text.trim(),
        'dob': _selectedDate?.toIso8601String(),
      }).eq('id', userId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(translations.profileUpdated),
          backgroundColor: Colors.green,
        ));
        Navigator.of(context).pop(); // Go back to settings page
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error updating profile: ${e.toString()}'),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(translations.editProfile),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            TextFormField(
              controller: _fullNameController,
              decoration: InputDecoration(labelText: translations.fullName),
              // --- NEW VALIDATION ---
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return translations.fullName;
                }
                if (value.length < 3) {
                  return translations.validation_nameMinLength;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phoneController,
              decoration: InputDecoration(labelText: translations.phoneNumber),
              keyboardType: TextInputType.phone,
              // --- NEW VALIDATION ---
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return translations.phoneNumber;
                }
                if (value.length != 10 || int.tryParse(value) == null) {
                  return translations.validation_phoneInvalid;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _dobController,
              decoration: InputDecoration(
                labelText: translations.dob,
                suffixIcon: const Icon(Icons.calendar_today),
              ),
              readOnly: true,
              onTap: () => _selectDate(context),
            ),
            const SizedBox(height: 32),
            _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ElevatedButton(
                    onPressed: _saveChanges,
                    child: Text(translations.saveChanges),
                  ),
          ],
        ),
      ),
    );
  }
}