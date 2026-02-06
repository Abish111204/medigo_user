import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import 'package:medigo/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:medigo/pages/prescription_detail_page.dart';

class MedicalRecordsPage extends StatefulWidget {
  const MedicalRecordsPage({super.key});

  @override
  State<MedicalRecordsPage> createState() => _MedicalRecordsPageState();
}

class _MedicalRecordsPageState extends State<MedicalRecordsPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  
  bool _isLoadingFiles = true;
  Map<String, List<Map<String, dynamic>>> _folders = {};
  String? _currentFolder;

  bool _isLoadingRx = true;
  List<Map<String, dynamic>> _prescriptions = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchRecords();
    _fetchPrescriptions();
  }

  Future<void> _fetchRecords() async {
    setState(() => _isLoadingFiles = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('medical_records')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      
      final records = (data as List).cast<Map<String, dynamic>>();
      final Map<String, List<Map<String, dynamic>>> grouped = {};
      
      for (var record in records) {
        final name = record['patient_name'] ?? 'Medical Records';
        if (!grouped.containsKey(name)) grouped[name] = [];
        grouped[name]!.add(record);
      }

      if (mounted) {
        setState(() {
          _folders = grouped;
          _isLoadingFiles = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingFiles = false);
    }
  }

  Future<void> _fetchPrescriptions() async {
    setState(() => _isLoadingRx = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('prescriptions')
          .select('*, doctors(name)')
          .eq('patient_id', userId)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _prescriptions = List<Map<String, dynamic>>.from(data);
          _isLoadingRx = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingRx = false);
    }
  }

  Future<void> _viewFile(String filePath) async {
    try {
      final signedUrl = await supabase.storage.from('medical_records').createSignedUrl(filePath, 3600);
      await launchUrl(Uri.parse(signedUrl), mode: LaunchMode.externalApplication);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open file')));
    }
  }

  Future<void> _deleteRecord(String id, String filePath) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Record?"),
        content: const Text("This file will be permanently deleted."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Delete", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await supabase.storage.from('medical_records').remove([filePath]);
      await supabase.from('medical_records').delete().eq('id', id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Deleted successfully"), backgroundColor: Colors.red));
        _fetchRecords();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  Future<void> _deletePrescription(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Prescription?"),
        content: const Text("This digital record will be removed."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Delete", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await supabase.from('prescriptions').delete().eq('id', id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Prescription deleted"), backgroundColor: Colors.red));
        _fetchPrescriptions();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  Future<void> _uploadFile() async {
    // 1. Fetch User Name for Default Folder Name
    String defaultName = 'Medical Records';
    try {
      final userId = supabase.auth.currentUser!.id;
      final profile = await supabase.from('profiles').select('first_name, last_name').eq('id', userId).single();
      defaultName = "${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}".trim();
      if (defaultName.isEmpty) defaultName = 'Medical Records';
    } catch (e) { /* use default */ }

    final patientCtrl = TextEditingController(text: _currentFolder ?? defaultName); 
    final descCtrl = TextEditingController();

    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
      withData: true,
    );

    if (result == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Upload Details"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("File: ${result.files.single.name}", style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextField(
              controller: patientCtrl, 
              decoration: const InputDecoration(labelText: "Folder Name", hintText: "e.g. Abish", border: OutlineInputBorder())
            ),
            const SizedBox(height: 12),
            TextField(controller: descCtrl, decoration: const InputDecoration(labelText: "Description", border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Upload")),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final fileBytes = result.files.single.bytes;
      final fileName = result.files.single.name;
      final userId = supabase.auth.currentUser!.id;
      final filePath = '$userId/${DateTime.now().millisecondsSinceEpoch}_$fileName';
      
      final ext = result.files.single.extension?.toLowerCase();
      String contentType = 'application/octet-stream';
      if (ext == 'pdf') contentType = 'application/pdf';
      else if (['jpg', 'jpeg'].contains(ext)) contentType = 'image/jpeg';
      else if (ext == 'png') contentType = 'image/png';

      if (kIsWeb) {
        await supabase.storage.from('medical_records').uploadBinary(filePath, fileBytes!, fileOptions: FileOptions(contentType: contentType));
      } else if (result.files.single.path != null) {
        await supabase.storage.from('medical_records').upload(filePath, File(result.files.single.path!), fileOptions: FileOptions(contentType: contentType));
      }

      await supabase.from('medical_records').insert({
        'user_id': userId,
        'file_name': fileName,
        'file_path': filePath,
        'description': descCtrl.text.trim(),
        'patient_name': patientCtrl.text.trim().isEmpty ? defaultName : patientCtrl.text.trim(),
      });

      _fetchRecords();
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Uploaded!"), backgroundColor: Colors.green));

    } catch (e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Medical Records"),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Theme.of(context).primaryColor,
          indicatorColor: Theme.of(context).primaryColor,
          tabs: const [
            Tab(text: "Files & Folders"),
            Tab(text: "Smart Prescriptions"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFilesTab(),
          _buildPrescriptionsTab(),
        ],
      ),
      floatingActionButton: _tabController.index == 0 ? FloatingActionButton.extended(
        onPressed: _uploadFile,
        icon: const Icon(Icons.upload_file),
        label: const Text("Upload"),
      ) : null,
    );
  }

  Widget _buildFilesTab() {
    if (_currentFolder != null) {
      return Column(
        children: [
          ListTile(
            leading: const Icon(Icons.arrow_back),
            title: Text(_currentFolder!, style: const TextStyle(fontWeight: FontWeight.bold)),
            onTap: () => setState(() => _currentFolder = null),
          ),
          const Divider(height: 1),
          Expanded(child: _buildFileList(_folders[_currentFolder!] ?? [])),
        ],
      );
    }

    if (_isLoadingFiles) return const Center(child: CircularProgressIndicator());
    if (_folders.isEmpty) return const Center(child: Text("No records uploaded."));

    return GridView.builder(
      padding: const EdgeInsets.all(20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 16, mainAxisSpacing: 16, childAspectRatio: 1.1),
      itemCount: _folders.keys.length,
      itemBuilder: (context, index) {
        final folderName = _folders.keys.elementAt(index);
        return GestureDetector(
          onTap: () => setState(() => _currentFolder = folderName),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(16), 
              border: Border.all(color: Colors.blue.shade100)
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.folder, size: 50, color: Colors.blue),
                const SizedBox(height: 12),
                Text(folderName, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text("${_folders[folderName]?.length} Files", style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFileList(List<Map<String, dynamic>> files) {
    return ListView.builder(
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        final isRx = (file['file_name'].toString().contains('.pdf'));
        
        return ListTile(
          leading: Icon(isRx ? Icons.picture_as_pdf : Icons.description, color: isRx ? Colors.red : Colors.grey),
          title: Text(file['description'] ?? file['file_name']),
          subtitle: Text(DateFormat('MMM d, yyyy').format(DateTime.parse(file['created_at']))),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(icon: const Icon(Icons.visibility, color: Colors.blue), onPressed: () => _viewFile(file['file_path'])),
              IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _deleteRecord(file['id'].toString(), file['file_path'])),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPrescriptionsTab() {
    if (_isLoadingRx) return const Center(child: CircularProgressIndicator());
    if (_prescriptions.isEmpty) return const Center(child: Text("No digital prescriptions found."));

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _prescriptions.length,
      itemBuilder: (context, index) {
        final rx = _prescriptions[index];
        final doctorName = rx['doctors']?['name'] ?? 'Unknown Doctor';
        final date = DateFormat('MMM d, yyyy').format(DateTime.parse(rx['created_at']));
        final itemsCount = (rx['medicines'] as List).length;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 2,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            leading: CircleAvatar(backgroundColor: Colors.purple.shade50, child: const Icon(Icons.qr_code_2, color: Colors.purple)),
            title: Text("Dr. $doctorName", style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("$date • $itemsCount Medicines"),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _deletePrescription(rx['id'].toString())),
                const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
              ],
            ),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => PrescriptionDetailPage(prescription: rx))),
          ),
        ).animate().fadeIn(delay: (index * 50).ms).slideX();
      },
    );
  }
}