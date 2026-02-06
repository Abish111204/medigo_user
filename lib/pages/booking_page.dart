import 'dart:async';
import 'package:flutter/material.dart';
import 'package:medigo/l10n/generated/app_localizations.dart';
import '../supabase_service.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'booking_details_dialog.dart';

class BookingPage extends StatefulWidget {
  const BookingPage({super.key});

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  
  // Data Streams & Lists
  Stream<List<Map<String, dynamic>>>? _doctorBookingsStream;
  Map<String, Map<String, dynamic>> _doctorDetails = {};
  List<Map<String, dynamic>> _labOrders = [];
  List<Map<String, dynamic>> _shopOrders = [];
  
  // Subscriptions
  StreamSubscription? _labSubscription;
  StreamSubscription? _shopSubscription;

  // Filter State (Shared across tabs)
  String _currentFilter = 'Active'; // 'Active' or 'History'

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _initializeData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _labSubscription?.cancel();
    _shopSubscription?.cancel();
    super.dispose();
  }

  void _initializeData() {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;

    // 1. Doctor Stream
    _doctorBookingsStream = supabase
        .from('appointments')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('appointment_date', ascending: false);

    _doctorBookingsStream!.listen((bookings) {
      _fetchDoctorDetailsForBookings(bookings);
    });

    // 2. Lab Stream
    _labSubscription = supabase
        .from('lab_orders')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .listen((_) => _fetchLabOrders(userId));

    // 3. Shop Stream
    _shopSubscription = supabase
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .listen((_) => _fetchShopOrders(userId));
  }

  Future<void> _fetchLabOrders(String userId) async {
    try {
      final data = await supabase
          .from('lab_orders')
          .select('*, labs(name, place), lab_order_items(test_name)')
          .eq('user_id', userId)
          .order('booking_date', ascending: false);
      if (mounted) setState(() => _labOrders = List<Map<String, dynamic>>.from(data));
    } catch (e) { print("Lab Error: $e"); }
  }

  Future<void> _fetchShopOrders(String userId) async {
    try {
      final data = await supabase
          .from('orders')
          .select('*, shops(name, place), order_items(product_name, quantity, price)')
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      if (mounted) setState(() => _shopOrders = List<Map<String, dynamic>>.from(data));
    } catch (e) { print("Shop Error: $e"); }
  }

  Future<void> _fetchDoctorDetailsForBookings(List<Map<String, dynamic>> bookings) async {
     if(bookings.isEmpty) return;
     final doctorIds = bookings.map((b) => b['doctor_id']).toSet().toList();
     if(doctorIds.isEmpty) return;
     
     try {
       final docData = await supabase.from('doctors').select('id, name, facility_id').filter('id', 'in', doctorIds);
       final Map<String, Map<String, dynamic>> details = {};
       for(var d in docData) details[d['id'].toString()] = {'doctor_name': d['name']};
       if(mounted) setState(() { _doctorDetails = details; });
     } catch(e) { /* ignore */ }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text("My Activity"),
        elevation: 0,
        backgroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Theme.of(context).primaryColor,
          indicatorColor: Theme.of(context).primaryColor,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold),
          tabs: const [
            Tab(text: "Doctor"),
            Tab(text: "Lab Tests"),
            Tab(text: "Pharmacy"),
          ],
        ),
      ),
      body: Column(
        children: [
          // --- FILTER TOGGLE ---
          _buildFilterToggle(),
          
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildDoctorList(),
                _buildLabList(), 
                _buildShopOrderList(), 
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterToggle() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          _buildToggleOption("Active", _currentFilter == 'Active'),
          _buildToggleOption("History", _currentFilter == 'History'),
        ],
      ),
    );
  }

  Widget _buildToggleOption(String text, bool isSelected) {
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _currentFilter = text),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? Theme.of(context).primaryColor : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            text,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : Colors.grey.shade600,
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: DOCTOR LIST
  // ==========================================
  Widget _buildDoctorList() {
    return StreamBuilder(
      stream: _doctorBookingsStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final allBookings = snapshot.data!;
        
        // Filter
        final filtered = allBookings.where((b) {
          final status = b['status'] ?? 'Confirmed';
          if (_currentFilter == 'Active') {
            return status == 'Confirmed';
          } else {
            return status == 'Completed' || status == 'Cancelled';
          }
        }).toList();

        if (filtered.isEmpty) return _buildEmptyState(Icons.calendar_today, "No $_currentFilter Appointments");

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final b = filtered[index];
            final name = _doctorDetails[b['doctor_id'].toString()]?['doctor_name'] ?? 'Doctor';
            final status = b['status'] ?? 'Confirmed';
            final date = DateFormat('dd MMM yyyy • hh:mm a').format(DateTime.parse(b['appointment_date'] + ' ' + b['appointment_time']));

            return Card(
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: Colors.blue.shade50, child: const Icon(Icons.person, color: Colors.blue)),
                title: Text("Dr. $name", style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(date),
                trailing: _buildStatusChip(status),
                onTap: () => showDialog(context: context, builder: (ctx) => BookingDetailsDialog(booking: b, details: _doctorDetails[b['doctor_id'].toString()])),
              ),
            ).animate().fadeIn(delay: (index * 50).ms);
          },
        );
      },
    );
  }

  // ==========================================
  // TAB 2: LAB TESTS
  // ==========================================
  Widget _buildLabList() {
    // Filter
    final filtered = _labOrders.where((b) {
      final status = b['status'] ?? 'Pending';
      final isHistory = status == 'Result Sent' || status == 'Completed' || status == 'Cancelled';
      return _currentFilter == 'Active' ? !isHistory : isHistory;
    }).toList();

    if (filtered.isEmpty) return _buildEmptyState(Icons.science_outlined, "No $_currentFilter Lab Tests");

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final order = filtered[index];
        final status = order['status'] ?? 'Pending';
        final labName = order['labs']?['name'] ?? 'Lab';
        final items = order['lab_order_items'] as List? ?? [];
        final title = items.map((i) => i['test_name']).join(", ");
        
        // Show simplified card for History, detailed for Active
        if (_currentFilter == 'History') {
          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: Colors.teal.shade50, child: const Icon(Icons.science, color: Colors.teal)),
              title: Text(title.isEmpty ? "Lab Test" : title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text("$labName • ₹${order['total_amount']}"),
              trailing: _buildStatusChip(status),
            ),
          );
        }

        // Active Tracker View
        int currentStep = 0;
        if (status == 'Sample Collected') currentStep = 1;
        if (status == 'In Testing') currentStep = 2;
        
        return _buildTrackingCard(
          title: title.isEmpty ? "Lab Test" : title,
          subtitle: labName,
          status: status,
          currentStep: currentStep,
          steps: [
            {'icon': Icons.calendar_today, 'label': 'Booked'},
            {'icon': Icons.bloodtype, 'label': 'Sample'},
            {'icon': Icons.biotech, 'label': 'Testing'},
            {'icon': Icons.check_circle, 'label': 'Report'},
          ]
        );
      },
    );
  }

  // ==========================================
  // TAB 3: MEDICINE ORDERS
  // ==========================================
  Widget _buildShopOrderList() {
    // Filter
    final filtered = _shopOrders.where((o) {
      final status = o['status'] ?? 'Pending';
      final isHistory = status == 'Delivered' || status == 'Cancelled';
      return _currentFilter == 'Active' ? !isHistory : isHistory;
    }).toList();

    if (filtered.isEmpty) return _buildEmptyState(Icons.shopping_bag_outlined, "No $_currentFilter Orders");

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final order = filtered[index];
        final status = order['status'] ?? 'Pending';
        final shopName = order['shops']?['name'] ?? 'Pharmacy';
        final items = order['order_items'] as List? ?? [];
        final title = items.isNotEmpty ? "${items[0]['product_name']} ${items.length > 1 ? '+${items.length - 1} more' : ''}" : "Medicines";

        if (_currentFilter == 'History') {
          return Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: Colors.orange.shade50, child: const Icon(Icons.shopping_bag, color: Colors.orange)),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text("$shopName • ₹${order['total_amount']}"),
              trailing: _buildStatusChip(status),
            ),
          );
        }

        // Active Tracker
        int currentStep = 0;
        if (status == 'Confirmed') currentStep = 1;
        if (status == 'Shipped') currentStep = 2;

        return _buildTrackingCard(
          title: title,
          subtitle: shopName,
          status: status,
          currentStep: currentStep,
          steps: [
            {'icon': Icons.shopping_cart, 'label': 'Placed'},
            {'icon': Icons.thumb_up, 'label': 'Confirmed'},
            {'icon': Icons.local_shipping, 'label': 'Shipped'},
            {'icon': Icons.home, 'label': 'Delivered'},
          ]
        );
      },
    );
  }

  // --- HELPERS ---

  Widget _buildStatusChip(String status) {
    Color color = Colors.blue;
    if (status == 'Cancelled') color = Colors.red;
    if (status == 'Completed' || status == 'Delivered' || status == 'Result Sent') color = Colors.green;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
      child: Text(status, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildTrackingCard({required String title, required String subtitle, required String status, required int currentStep, required List<Map<String, dynamic>> steps}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(subtitle, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (int i = 0; i < steps.length; i++) ...[
                  _buildTrackerStep(steps[i]['icon'], steps[i]['label'], i, currentStep),
                  if (i < steps.length - 1) _buildTrackerLine(i, currentStep),
                ]
              ],
            ),
            const SizedBox(height: 12),
            Center(child: Text("Status: $status", style: TextStyle(color: Theme.of(context).primaryColor, fontWeight: FontWeight.bold))),
          ],
        ),
      ),
    ).animate().fadeIn().slideY(begin: 0.1, end: 0);
  }

  Widget _buildTrackerStep(IconData icon, String label, int index, int currentStep) {
    final bool isActive = index <= currentStep;
    return Column(
      children: [
        CircleAvatar(radius: 12, backgroundColor: isActive ? Colors.green : Colors.grey[300], child: Icon(icon, size: 12, color: Colors.white)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 10, color: isActive ? Colors.black : Colors.grey)),
      ],
    );
  }

  Widget _buildTrackerLine(int index, int currentStep) {
    return Expanded(child: Container(height: 2, color: index < currentStep ? Colors.green : Colors.grey[300]));
  }

  Widget _buildEmptyState(IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 50, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(message, style: TextStyle(color: Colors.grey.shade600)),
        ],
      ),
    );
  }
}