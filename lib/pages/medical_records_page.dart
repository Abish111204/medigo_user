// Used for web file upload
import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

class MedicalRecordsPage extends StatefulWidget {
  const MedicalRecordsPage({super.key});

  @override
  State<MedicalRecordsPage> createState() => _MedicalRecordsPageState();
}

class _MedicalRecordsPageState extends State<MedicalRecordsPage> {
  late Future<List<Map<String, dynamic>>> _recordsFuture;

  @override
  void initState() {
    super.initState();
    _recordsFuture = _fetchRecords();
  }

  Future<List<Map<String, dynamic>>> _fetchRecords() async {
    final userId = supabase.auth.currentUser!.id;
    final data = await supabase
        .from('medical_records')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return (data as List).cast<Map<String, dynamic>>();
  }

  Future<void> _viewFile(String filePath, AppLocalizations translations) async {
    try {
      // --- THIS IS THE FIX ---
      // We change getPublicUrl() to createSignedUrl()
      // This creates a secure, temporary link that expires in 1 hour (3600 seconds)
      final signedUrl = await supabase.storage
          .from('medical_records')
          .createSignedUrl(filePath, 3600);
      // --- END OF FIX ---

      final uri = Uri.parse(signedUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        throw 'Could not launch $signedUrl';
      }
    } catch (e) {
      if (mounted) {
         ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error viewing file: ${e.toString()}'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }
  Future<void> _deleteRecord(String recordId, String filePath, AppLocalizations translations) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(translations.deleteRecordWarningTitle),
          content: Text(translations.deleteRecordWarningMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(translations.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                translations.delete,
                style: TextStyle(color: Colors.red[700]),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        // 1. Delete from Storage
        await supabase.storage
            .from('medical_records')
            .remove([filePath]);

        // 2. Delete from Table
        await supabase
            .from('medical_records')
            .delete()
            .eq('id', recordId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Record deleted'),
            backgroundColor: Colors.green,
          ));
          setState(() {
            _recordsFuture = _fetchRecords(); // Refresh list
          });
        }
      } catch (e) {
         if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Error deleting record: ${e.toString()}'),
            backgroundColor: Colors.red,
          ));
        }
      }
    }
  }

  Future<void> _showUploadDialog() async {
    final translations = AppLocalizations.of(context)!;
    final descriptionController = TextEditingController();
    
    // 1. Pick file first
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
      withData: true, // This is crucial for web!
    );

    if (result == null) return; // User cancelled picker

    final fileBytes = result.files.first.bytes;
    final fileName = result.files.first.name;

    if (fileBytes == null) return; // Failed to get file

    // 2. Show dialog to add description
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(translations.uploadNewRecord),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${translations.file}: $fileName'),
              const SizedBox(height: 16),
              TextField(
                controller: descriptionController,
                decoration: InputDecoration(
                  labelText: translations.fileDescription,
                ),
              ),
            ],
          ),
          actions: [
             TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(translations.cancel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(translations.upload),
            ),
          ],
        );
      },
    );

    // 3. If user confirmed, upload file
    if (confirmed == true && mounted) {
      final description = descriptionController.text.trim();
      final userId = supabase.auth.currentUser!.id;
      final filePath = '$userId/${DateTime.now().millisecondsSinceEpoch}_$fileName';

      // --- FIX: Map extension to a valid MIME type ---
      final extension = result.files.first.extension?.toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'pdf': 'application/pdf',
      };
      // Use the correct MIME type, or a default 'binary' type if unknown
      final contentType = mimeTypes[extension] ?? 'application/octet-stream';
      // --- END OF FIX ---

      try {
        // 1. Upload to Storage
        await supabase.storage
            .from('medical_records')
            .uploadBinary(
              filePath, 
              fileBytes,
              // --- FIX: Use the correct contentType variable ---
              fileOptions: FileOptions(contentType: contentType),
            );

        // 2. Save metadata to Table
        await supabase.from('medical_records').insert({
          'user_id': userId,
          'file_name': fileName,
          'file_path': filePath,
          'description': description.isEmpty ? null : description,
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(translations.recordUploadedSuccess),
            backgroundColor: Colors.green,
          ));
          setState(() {
            _recordsFuture = _fetchRecords(); // Refresh list
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Error uploading file: ${e.toString()}'),
            backgroundColor: Colors.red,
          ));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final translations = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(translations.myMedicalRecords),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _recordsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          final records = snapshot.data!;
          if (records.isEmpty) {
            return Center(
              child: Text(
                translations.noRecordsFound,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16.0),
            itemCount: records.length,
            itemBuilder: (context, index) {
              final record = records[index];
              final createdAt = DateTime.parse(record['created_at']);
              final formattedDate = DateFormat('yyyy-MM-dd').format(createdAt);
              
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(
                    record['description'] ?? record['file_name'],
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${translations.upload}: $formattedDate\n${record['file_name']}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(Icons.open_in_new, color: Theme.of(context).primaryColor),
                        tooltip: translations.view,
                        onPressed: () => _viewFile(record['file_path'], translations),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete_outline, color: Colors.red[700]),
                        tooltip: translations.delete,
                        onPressed: () => _deleteRecord(record['id'], record['file_path'], translations),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.upload_file_outlined),
        label: Text(translations.uploadNewRecord),
        onPressed: _showUploadDialog,
      ),
    );
  }
}