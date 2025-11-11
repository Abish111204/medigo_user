import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/supabase_service.dart';
import 'package:intl/intl.dart';

class BookingDetailsDialog extends StatefulWidget {
  final Map<String, dynamic> booking;
  final Map<String, dynamic>? details;

  const BookingDetailsDialog({
    super.key,
    required this.booking,
    this.details,
  });

  @override
  State<BookingDetailsDialog> createState() => _BookingDetailsDialogState();
}

class _BookingDetailsDialogState extends State<BookingDetailsDialog> {
  bool _isLoading = false;

  Future<void> _cancelBooking(String bookingId, AppLocalizations translations) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(translations.cancelWarningTitle),
          content: Text(translations.cancelWarningMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(translations.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                translations.cancelBooking,
                style: TextStyle(color: Colors.red[700]),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      try {
        await supabase
            .from('appointments')
            .update({'status': 'Cancelled'})
            .eq('id', bookingId);
        
        if (mounted) {
          Navigator.of(context).pop(); // Close details dialog
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Booking Cancelled"),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error: ${e.toString()}'),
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
  }


  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;

    String doctorName = widget.details?['doctor_name'] ?? 'Doctor details not found';
    String facilityName = widget.details?['facility_name'] ?? '...';
    String facilityPlace = widget.details?['facility_place'] ?? '...';
    String specName = widget.details?['specialization_name'] ?? '';
    final String status = widget.booking['status'] ?? 'Confirmed'; 


    String formattedDate = '...';
    String formattedTime = '...';
    try {
      if (widget.booking['appointment_date'] != null) {
        final date = DateTime.parse(widget.booking['appointment_date']);
        formattedDate = DateFormat('EEE, MMMM d, yyyy').format(date);
      }
      if (widget.booking['appointment_time'] != null) {
        final time = TimeOfDay(
          hour: int.parse(widget.booking['appointment_time'].split(':')[0]),
          minute: int.parse(widget.booking['appointment_time'].split(':')[1]),
        );
        formattedTime = time.format(context);
      }
    } catch (e) {
      // ignore
    }

    final patientName = widget.booking['patient_name'] ?? 'N/A';
    final patientAge = widget.booking['patient_age'] ?? 'N/A';
    final patientGender = widget.booking['patient_gender'] ?? 'N/A';
    // --- NEW: GET THE TOKEN NUMBER ---
    final tokenNumber = widget.booking['token_number']?.toString() ?? 'N/A';

    return AlertDialog(
      title: Text(translations.bookingDetails),
      content: _isLoading 
        ? ConstrainedBox( 
            constraints: const BoxConstraints(maxHeight: 150),
            child: const Center(child: CircularProgressIndicator()),
          )
        : SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatusBadge(status, translations),
            const SizedBox(height: 16),

            Text(
              doctorName,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text('$specName\n$facilityName, $facilityPlace',
                style: Theme.of(context).textTheme.titleMedium),
            
            const Divider(height: 24),

            _buildDetailRow(context, Icons.calendar_today, translations.appointmentDate, '$formattedDate - $formattedTime'),
            
            // --- NEW: SHOW THE TOKEN NUMBER ---
            const SizedBox(height: 8),
            _buildDetailRow(context, Icons.confirmation_number_outlined, translations.tokenNumber, '#$tokenNumber'),
            // --- END OF NEW ROW ---

            const Divider(height: 24),
            
            Text(
              translations.patientDetails.toUpperCase(),
              style:
                  TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey[600]),
            ),
            const SizedBox(height: 12),
            _buildDetailRow(context, Icons.person, translations.patientName, patientName),
            const SizedBox(height: 8),
            _buildDetailRow(context, Icons.cake, translations.patientAge, patientAge.toString()),
            const SizedBox(height: 8),
            _buildDetailRow(context, Icons.wc, translations.gender, patientGender),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(translations.close),
        ),
        if (status == 'Confirmed')
          ElevatedButton(
            onPressed: () => _cancelBooking(widget.booking['id'].toString(), translations),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red[700]),
            child: Text(translations.cancelBooking),
          ),
      ],
    );
  }

  Widget _buildDetailRow(BuildContext context, IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Theme.of(context).primaryColor),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600])),
            const SizedBox(height: 2),
            Text(value, style: Theme.of(context).textTheme.bodyLarge),
          ],
        )
      ],
    );
  }

  Widget _buildStatusBadge(String status, AppLocalizations translations) {
    Color color;
    String text;

    switch (status) {
      case 'Cancelled':
        color = Colors.red;
        text = translations.statusCancelled;
        break;
      case 'Completed':
        color = Colors.grey;
        text = translations.statusCompleted;
        break;
      case 'Confirmed': 
      default:
        color = Colors.green;
        text = translations.statusConfirmed; 
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }
}