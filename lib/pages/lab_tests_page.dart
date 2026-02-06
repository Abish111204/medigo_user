import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:medigo/supabase_service.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart'; 

class LabTestsPage extends StatefulWidget {
  final Map<String, dynamic> lab;
  const LabTestsPage({super.key, required this.lab});

  @override
  State<LabTestsPage> createState() => _LabTestsPageState();
}

class _LabTestsPageState extends State<LabTestsPage> {
  List<Map<String, dynamic>> _tests = [];
  final Set<int> _selectedTestIds = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchTests();
  }

  Future<void> _fetchTests() async {
    try {
      final data = await supabase
          .from('lab_tests')
          .select()
          .eq('lab_id', widget.lab['id'])
          .eq('is_available', true);
      
      if (mounted) setState(() {
        _tests = List<Map<String, dynamic>>.from(data);
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toggleTest(int id) {
    setState(() {
      if (_selectedTestIds.contains(id)) {
        _selectedTestIds.remove(id);
      } else {
        _selectedTestIds.add(id);
      }
    });
  }

  // --- SCANNER LOGIC ---
  Future<void> _scanQR() async {
    final String? rawData = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SimpleScannerPage()),
    );

    if (rawData == null || rawData.isEmpty) return;

    // 1. CLEANUP INPUT
    String cleanData = rawData;
    if (cleanData.toLowerCase().startsWith('lab:')) {
      cleanData = cleanData.substring(4);
    }
    cleanData = cleanData.replaceAll('Rx:', '');

    // 2. SPLIT
    List<String> scannedItems = cleanData.split(RegExp(r'[\n,]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    List<String> foundTests = [];
    List<String> notFoundTests = [];
    Set<int> newSelections = {};

    for (var item in scannedItems) {
      if (item.toLowerCase().startsWith('mrn:')) continue;

      // 3. NORMALIZE STRINGS
      String searchKey = item.toLowerCase().replaceAll(RegExp(r'[\s-]'), '');

      final match = _tests.firstWhere(
        (t) {
          final dbKey = t['test_name'].toString().toLowerCase().replaceAll(RegExp(r'[\s-]'), '');
          return dbKey.contains(searchKey) || searchKey.contains(dbKey);
        },
        orElse: () => {},
      );

      if (match.isNotEmpty) {
        foundTests.add(match['test_name']);
        newSelections.add(match['id']);
      } else {
        notFoundTests.add(item);
      }
    }

    setState(() {
      _selectedTestIds.addAll(newSelections);
    });

    if (mounted) _showScanReportDialog(foundTests, notFoundTests);
  }

  void _showScanReportDialog(List<String> found, List<String> notFound) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Scan Results"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (found.isNotEmpty) ...[
              const Text("✅ Selected:", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
              Text(found.join(", "), style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 12),
            ],
            if (notFound.isNotEmpty) ...[
              const Text("❌ Not Available:", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
              Text(notFound.join(", "), style: const TextStyle(fontSize: 13)),
            ],
            if (found.isEmpty && notFound.isEmpty)
              const Text("No matching tests found."),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("OK"))],
      ),
    );
  }

  double get _totalAmount {
    double total = 0;
    for (var t in _tests) {
      if (_selectedTestIds.contains(t['id'])) {
        total += (t['price'] as num).toDouble();
      }
    }
    return total;
  }

  void _showCheckoutDialog() {
    if (_selectedTestIds.isEmpty) return;
    final selectedTests = _tests.where((t) => _selectedTestIds.contains(t['id'])).toList();

    showDialog(
      context: context,
      builder: (context) => _LabCheckoutDialog(
        lab: widget.lab, 
        tests: selectedTests, 
        total: _totalAmount
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.lab['name']),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanQR,
          )
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: Colors.teal.shade50,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.info_outline, size: 16, color: Colors.teal),
                SizedBox(width: 8),
                Text("Select tests or scan QR", style: TextStyle(color: Colors.teal, fontSize: 12)),
              ],
            ),
          ),
          Expanded(
            child: _isLoading 
              ? const Center(child: CircularProgressIndicator()) 
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _tests.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final t = _tests[index];
                    final isSelected = _selectedTestIds.contains(t['id']);
                    final bool needsRx = t['is_prescription_required'] ?? false;

                    return Card(
                      elevation: isSelected ? 3 : 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: isSelected ? Colors.teal : Colors.transparent, width: 2)
                      ),
                      child: InkWell(
                        onTap: () => _toggleTest(t['id']),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(child: Text(t['test_name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                                  Icon(isSelected ? Icons.check_circle : Icons.radio_button_unchecked, color: isSelected ? Colors.teal : Colors.grey)
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text("₹${t['price']}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 16)),
                                  const Spacer(),
                                  if (needsRx)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(4)),
                                      child: const Text("Rx Required", style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
                                    ),
                                ],
                              ),
                              if (t['description'] != null) ...[
                                const SizedBox(height: 8),
                                Text(t['description'], style: TextStyle(color: Colors.grey.shade600, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
          ),
          if (_selectedTestIds.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, -5))]),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("${_selectedTestIds.length} Tests Selected", style: const TextStyle(color: Colors.grey)),
                      Text("₹$_totalAmount", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black)),
                    ],
                  ),
                  ElevatedButton(
                    onPressed: _showCheckoutDialog,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white
                    ),
                    child: const Text("PROCEED"),
                  )
                ],
              ),
            )
        ],
      ),
    );
  }
}

// --- CHECKOUT DIALOG WITH 3-MINUTE GAP LOGIC ---
class _LabCheckoutDialog extends StatefulWidget {
  final Map<String, dynamic> lab;
  final List<Map<String, dynamic>> tests;
  final double total;

  const _LabCheckoutDialog({required this.lab, required this.tests, required this.total});

  @override
  State<_LabCheckoutDialog> createState() => _LabCheckoutDialogState();
}

class _LabCheckoutDialogState extends State<_LabCheckoutDialog> {
  final _nameCtrl = TextEditingController();
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  String? _selectedFolder;
  List<String> _folders = ['My Records']; 
  bool _isBooking = false;
  bool _isRxRequired = false;
  File? _prescriptionFile;
  Uint8List? _prescriptionBytes; 

  @override
  void initState() {
    super.initState();
    _fetchFolders();
    _isRxRequired = widget.tests.any((t) => t['is_prescription_required'] == true);
  }

  Future<void> _fetchFolders() async {
    try {
      final userId = supabase.auth.currentUser!.id;
      final data = await supabase.from('medical_records').select('patient_name').eq('user_id', userId);
      final Set<String> names = {'My Records', 'Family'};
      for(var r in data) { if(r['patient_name'] != null) names.add(r['patient_name']); }
      if(mounted) setState(() => _folders = names.toList());
    } catch(e){ /* ignore */ }
  }

  Future<void> _pickPrescription() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (result != null) {
      setState(() {
        if (kIsWeb) _prescriptionBytes = result.files.single.bytes;
        else _prescriptionFile = File(result.files.single.path!);
      });
    }
  }

  // --- NEW: CHECK AVAILABILITY LOGIC ---
  Future<bool> _checkSlotAvailability(DateTime date, TimeOfDay time) async {
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      
      // Fetch bookings for this lab on this date
      final response = await supabase
          .from('lab_orders')
          .select('booking_time')
          .eq('lab_id', widget.lab['id'])
          .eq('booking_date', dateStr)
          .neq('status', 'Cancelled'); // Ignore cancelled

      final newTimeMinutes = time.hour * 60 + time.minute;

      for (var booking in response) {
        final existingTimeStr = booking['booking_time'] as String; // Assuming stored as "HH:mm" or "HH:mm:ss" or "10:00 AM"
        
        // Parse Existing Time safely
        TimeOfDay? existingTime;
        try {
          if (existingTimeStr.contains("AM") || existingTimeStr.contains("PM")) {
             // Handle "10:00 AM" format
             // Simple parser for standard US format, or use DateFormat if needed
             final dt = DateFormat.jm().parse(existingTimeStr);
             existingTime = TimeOfDay.fromDateTime(dt);
          } else {
             // Handle "10:00" or "10:00:00"
             final parts = existingTimeStr.split(':');
             existingTime = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
          }
        } catch (e) {
          continue; // Skip invalid formats
        }

        final existingMinutes = existingTime!.hour * 60 + existingTime.minute;
        final diff = (newTimeMinutes - existingMinutes).abs();

        // 3 MINUTE GAP RULE
        if (diff < 3) {
          return false; // Conflict found
        }
      }
      return true; // Slot is free
    } catch (e) {
      print("Availability Check Error: $e");
      return true; // Fail safe: allow if check fails (or set to false if you want strictness)
    }
  }

  Future<void> _confirm() async {
    if (_nameCtrl.text.isEmpty || _selectedDate == null || _selectedTime == null || _selectedFolder == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please fill all details")));
      return;
    }

    if (_isRxRequired && _prescriptionFile == null && _prescriptionBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("⚠️ Prescription Required!"), backgroundColor: Colors.red));
      return;
    }

    setState(() => _isBooking = true);

    // 1. CHECK AVAILABILITY BEFORE BOOKING
    final isAvailable = await _checkSlotAvailability(_selectedDate!, _selectedTime!);
    if (!isAvailable) {
      setState(() => _isBooking = false);
      if (mounted) {
        showDialog(
          context: context, 
          builder: (ctx) => AlertDialog(
            title: const Text("Slot Unavailable"),
            content: const Text("This time slot is too close to another appointment.\nPlease leave at least a 3-minute gap."),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("OK"))],
          )
        );
      }
      return;
    }

    try {
      final userId = supabase.auth.currentUser!.id;
      
      String? rxPath;
      if (_prescriptionFile != null || _prescriptionBytes != null) {
        final fileName = "RX_${DateTime.now().millisecondsSinceEpoch}.jpg";
        rxPath = "$userId/$fileName";
        if (kIsWeb) {
          await supabase.storage.from('prescriptions').uploadBinary(rxPath, _prescriptionBytes!, fileOptions: const FileOptions(contentType: 'image/jpeg'));
        } else {
          await supabase.storage.from('prescriptions').upload(rxPath, _prescriptionFile!, fileOptions: const FileOptions(contentType: 'image/jpeg'));
        }
      }

      final orderRes = await supabase.from('lab_orders').insert({
        'user_id': userId,
        'lab_id': widget.lab['id'],
        'patient_name': _nameCtrl.text.trim(),
        'target_folder_name': _selectedFolder,
        'booking_date': DateFormat('yyyy-MM-dd').format(_selectedDate!),
        'booking_time': _selectedTime!.format(context), // Storing as localized string (e.g. 10:00 AM)
        'total_amount': widget.total,
        'status': 'Pending',
        'prescription_url': rxPath
      }).select().single();

      final orderId = orderRes['id'];

      final items = widget.tests.map((t) => {
        'order_id': orderId,
        'test_id': t['id'],
        'price': t['price'],
        'test_name': t['test_name']
      }).toList();

      await supabase.from('lab_order_items').insert(items);

      if(mounted) {
        Navigator.pop(context); // Dialog
        Navigator.pop(context); // Page
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Test Booked Successfully!"), backgroundColor: Colors.green));
      }
    } catch (e) {
      if(mounted) {
        setState(() => _isBooking = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Confirm Booking"),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: "Patient Name", border: OutlineInputBorder())),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final d = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 30)));
                    if(d != null) setState(() => _selectedDate = d);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: "Date", border: OutlineInputBorder()),
                    child: Text(_selectedDate == null ? "Select" : DateFormat('dd/MM').format(_selectedDate!)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
                    if(t != null) setState(() => _selectedTime = t);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: "Time", border: OutlineInputBorder()),
                    child: Text(_selectedTime == null ? "Select" : _selectedTime!.format(context)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _selectedFolder,
            decoration: const InputDecoration(labelText: "Result Folder", border: OutlineInputBorder()),
            items: _folders.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
            onChanged: (v) => setState(() => _selectedFolder = v),
          ),
          const SizedBox(height: 16),
          
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _isRxRequired ? Colors.red.shade50 : Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: _isRxRequired ? Border.all(color: Colors.red.shade200) : null,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(_isRxRequired ? Icons.assignment_late : Icons.upload_file, color: _isRxRequired ? Colors.red : Colors.blue),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_isRxRequired ? "Prescription Required" : "Upload Prescription (Optional)", style: TextStyle(fontWeight: FontWeight.bold, color: _isRxRequired ? Colors.red : Colors.blue[800]))),
                  ],
                ),
                const SizedBox(height: 10),
                if (_prescriptionFile != null || _prescriptionBytes != null)
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.check_circle, color: Colors.green), 
                    const SizedBox(width: 8), 
                    const Text("Attached", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                    IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () => setState(() { _prescriptionFile = null; _prescriptionBytes = null; }))
                  ])
                else
                  ElevatedButton(
                    onPressed: _pickPrescription,
                    style: ElevatedButton.styleFrom(backgroundColor: _isRxRequired ? Colors.red : Colors.blue, foregroundColor: Colors.white),
                    child: const Text("Select Image"),
                  )
              ],
            ),
          )
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
        ElevatedButton(
          onPressed: _isBooking ? null : _confirm,
          style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
          child: _isBooking ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white)) : const Text("Confirm Booking"),
        )
      ],
    );
  }
}

class SimpleScannerPage extends StatefulWidget {
  const SimpleScannerPage({super.key});
  @override
  State<SimpleScannerPage> createState() => _SimpleScannerPageState();
}

class _SimpleScannerPageState extends State<SimpleScannerPage> {
  bool _scanned = false;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Scan QR")),
      body: MobileScanner(
        onDetect: (capture) {
          if (_scanned) return;
          final List<Barcode> barcodes = capture.barcodes;
          if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
            setState(() => _scanned = true);
            Navigator.pop(context, barcodes.first.rawValue!);
          }
        },
      ),
    );
  }
}