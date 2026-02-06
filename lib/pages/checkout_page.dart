import 'dart:io';
import 'package:flutter/material.dart';
import 'package:medigo/supabase_service.dart';
import 'package:medigo/main.dart'; // For navigatorKey
import 'package:file_picker/file_picker.dart'; 
import 'package:supabase_flutter/supabase_flutter.dart'; // Ensure this is imported for FileOptions

class CheckoutPage extends StatefulWidget {
  final int shopId;
  final String shopName;
  final List<Map<String, dynamic>> selectedItems;

  const CheckoutPage({
    super.key,
    required this.shopId,
    required this.shopName,
    required this.selectedItems,
  });

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _formKey = GlobalKey<FormState>();
  final _addressController = TextEditingController();
  final _noteController = TextEditingController();
  
  String _paymentMethod = 'COD';
  bool _isLoading = false;
  late List<Map<String, dynamic>> _cartItems;
  
  // --- NEW: PRESCRIPTION STATE ---
  bool _isRxRequired = false;
  File? _prescriptionFile;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _cartItems = widget.selectedItems.map((item) {
      final qty = item['quantity'] ?? 1; 
      return {...item, 'quantity': qty}; 
    }).toList();

    // Check for restricted items
    _isRxRequired = _cartItems.any((item) => item['is_prescription_required'] == true);
  }

  double get _totalPrice {
    double total = 0;
    for (var item in _cartItems) {
      total += (item['price'] as num) * (item['quantity'] as int);
    }
    return total;
  }

  Future<void> _pickPrescription() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image);
    if (result != null && result.files.single.path != null) {
      setState(() {
        _prescriptionFile = File(result.files.single.path!);
      });
    }
  }

  Future<String?> _uploadEvidence() async {
    if (_prescriptionFile == null) return null;
    try {
      final userId = supabase.auth.currentUser!.id;
      final fileName = "${userId}_${DateTime.now().millisecondsSinceEpoch}.jpg";
      final path = "user_uploads/$fileName";

      await supabase.storage.from('prescriptions').upload(
        path, 
        _prescriptionFile!,
        // --- FIX: Removed 'const' keyword here ---
        fileOptions: const FileOptions(contentType: 'image/jpeg'), 
      );
      
      // Return the path
      return path;
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Upload Failed: $e")));
      return null;
    }
  }

  Future<void> _processOrder() async {
    if (!_formKey.currentState!.validate()) return;

    // --- Validation Check ---
    if (_isRxRequired && _prescriptionFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("⚠️ Prescription Required! Please upload an image."),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        )
      );
      return;
    }

    if (_paymentMethod == 'Online') {
      await _simulateOnlinePayment();
    } else {
      await _placeOrder(paymentStatus: 'Pending');
    }
  }

  Future<void> _simulateOnlinePayment() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 24),
              const Text("Processing Payment...", style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );

    await Future.delayed(const Duration(seconds: 3));
    if (!mounted) return;
    Navigator.pop(context); 

    await _placeOrder(paymentStatus: 'Paid');
  }

  Future<void> _placeOrder({required String paymentStatus}) async {
    setState(() => _isLoading = true);
    final userId = supabase.auth.currentUser!.id;

    try {
      // 1. Upload if needed
      String? evidencePath;
      if (_isRxRequired) {
        evidencePath = await _uploadEvidence();
        if (evidencePath == null) {
          setState(() => _isLoading = false);
          return; // Upload failed
        }
      }

      // 2. Create Order
      final orderResponse = await supabase
          .from('orders')
          .insert({
            'user_id': userId,
            'shop_id': widget.shopId,
            'total_amount': _totalPrice,
            'status': 'Pending', 
            'description': _noteController.text.trim(),
            'delivery_address': _addressController.text.trim(),
            'payment_method': _paymentMethod,
            'payment_status': paymentStatus,
            'is_prescription_verified': false, 
            'prescription_url': evidencePath // Save the path
          })
          .select()
          .single();

      final orderId = orderResponse['id'];

      // 3. Add Items
      final List<Map<String, dynamic>> orderItems = _cartItems.map((item) {
        return {
          'order_id': orderId,
          'product_id': item['id'], 
          'product_name': item['name'],
          'quantity': item['quantity'],
          'price': item['price'],
        };
      }).toList();

      await supabase.from('order_items').insert(orderItems);

      if (mounted) {
        _showSuccessDialog();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error placing order: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Icon(Icons.check_circle, color: Colors.green, size: 60),
        content: const Text(
          "Order Placed Successfully!", 
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx); 
              Navigator.pop(context); 
              Navigator.pop(context); 
            },
            child: const Text("OK"),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Secure Checkout")),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // --- PRESCRIPTION WARNING ---
                    if (_isRxRequired)
                      Container(
                        margin: const EdgeInsets.only(bottom: 24),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.red.shade200)),
                        child: Column(
                          children: [
                            const Row(children: [Icon(Icons.warning_amber, color: Colors.red), SizedBox(width: 8), Expanded(child: Text("Cart contains restricted items. Prescription required.", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)))]),
                            const SizedBox(height: 10),
                            _prescriptionFile == null
                              ? ElevatedButton.icon(
                                  onPressed: _pickPrescription,
                                  icon: const Icon(Icons.upload_file),
                                  label: const Text("Upload Prescription"),
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                                )
                              : Row(
                                  children: [
                                    const Icon(Icons.check_circle, color: Colors.green),
                                    const SizedBox(width: 8),
                                    const Text("Image Selected", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                                    const Spacer(),
                                    IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _prescriptionFile = null))
                                  ],
                                )
                          ],
                        ),
                      ),

                    // Order Summary
                    const Text("Order Summary", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Card(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _cartItems.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (context, index) {
                          final item = _cartItems[index];
                          final isRx = item['is_prescription_required'] == true;
                          return ListTile(
                            title: Row(
                              children: [
                                Text(item['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                                if(isRx) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.medical_services, size: 14, color: Colors.red))
                              ],
                            ),
                            subtitle: Text("₹${item['price']}"),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text("Qty: ", style: TextStyle(color: Colors.grey.shade600)),
                                DropdownButton<int>(
                                  value: item['quantity'],
                                  underline: const SizedBox(),
                                  items: List.generate(20, (i) => i + 1).map((q) => DropdownMenuItem(value: q, child: Text(q.toString()))).toList(),
                                  onChanged: (val) {
                                    setState(() => item['quantity'] = val!);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Delivery Address
                    const Text("Delivery Details", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _addressController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: "Full Address",
                        hintText: "House No, Street, City, Pincode",
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => v!.isEmpty ? "Address is required" : null,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteController,
                      decoration: const InputDecoration(
                        labelText: "Delivery Note (Optional)",
                        border: OutlineInputBorder(),
                      ),
                    ),
                    
                    const SizedBox(height: 24),

                    // Payment Method
                    const Text("Payment Method", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: [
                          RadioListTile(
                            value: 'COD',
                            groupValue: _paymentMethod,
                            title: const Text("Cash on Delivery"),
                            secondary: const Icon(Icons.money, color: Colors.green),
                            onChanged: (val) => setState(() => _paymentMethod = val.toString()),
                          ),
                          RadioListTile(
                            value: 'Online',
                            groupValue: _paymentMethod,
                            title: const Text("Online Payment (UPI / Card)"),
                            secondary: const Icon(Icons.credit_card, color: Colors.blue),
                            onChanged: (val) => setState(() => _paymentMethod = val.toString()),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Checkout Bar
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10, offset: const Offset(0, -5))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text("Total Payable", style: TextStyle(color: Colors.grey)),
                    Text("₹${_totalPrice.toStringAsFixed(2)}", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  ],
                ),
                ElevatedButton(
                  onPressed: _isLoading ? null : _processOrder,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                    backgroundColor: Theme.of(context).primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  child: _isLoading 
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white))
                    : Text(_paymentMethod == 'Online' ? "PAY & ORDER" : "PLACE ORDER", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          )
        ],
      ),
    );
  }
}