import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:medigo/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:medigo/pages/checkout_page.dart';
import 'package:flutter_animate/flutter_animate.dart';

class ShopInventoryPage extends StatefulWidget {
  final Map<String, dynamic> shop;

  const ShopInventoryPage({super.key, required this.shop});

  @override
  State<ShopInventoryPage> createState() => _ShopInventoryPageState();
}

class _ShopInventoryPageState extends State<ShopInventoryPage> {
  bool _isLoading = true;
  bool _isUploading = false;
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  
  final TextEditingController _searchController = TextEditingController();
  final Map<int, int> _cart = {};
  
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _fetchProducts();
    _searchController.addListener(_filterProducts);
  }

  Future<void> _fetchProducts() async {
    try {
      final data = await supabase
          .from('shop_products')
          .select('*, is_prescription_required') 
          .eq('shop_id', widget.shop['id'])
          .eq('is_available', true)
          .order('name');

      if (mounted) {
        setState(() {
          _products = List<Map<String, dynamic>>.from(data);
          _filteredProducts = _products;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filterProducts() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredProducts = _products.where((p) {
        final matchesName = p['name'].toString().toLowerCase().contains(query);
        final matchesCategory = _selectedCategory == 'All' || 
            (p['category'] ?? 'Tablets').toString() == _selectedCategory; 
        return matchesName && matchesCategory;
      }).toList();
    });
  }

  void _incrementItem(int productId) {
    setState(() => _cart[productId] = (_cart[productId] ?? 0) + 1);
  }

  void _decrementItem(int productId) {
    setState(() {
      if (_cart.containsKey(productId)) {
        if (_cart[productId]! > 1) {
          _cart[productId] = _cart[productId]! - 1;
        } else {
          _cart.remove(productId);
        }
      }
    });
  }

  int _getItemQuantity(int productId) => _cart[productId] ?? 0;

  double get _totalCartValue {
    double total = 0;
    _cart.forEach((id, qty) {
      final product = _products.firstWhere((p) => p['id'] == id);
      total += (product['price'] as num) * qty;
    });
    return total;
  }

  void _goToCheckout() {
    final selectedItems = _products.where((p) => _cart.containsKey(p['id'])).toList();
    final cartItems = selectedItems.map((item) {
      return {...item, 'quantity': _cart[item['id']]};
    }).toList();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CheckoutPage(
          shopId: widget.shop['id'],
          shopName: widget.shop['name'],
          selectedItems: cartItems, // Use cartItems
        ),
      ),
    );
  }

  // --- IMPROVED SCANNER LOGIC (FIXED) ---
  Future<void> _scanQR() async {
    final String? rawData = await Navigator.push(
      context, 
      MaterialPageRoute(builder: (context) => const SimpleScannerPage())
    );

    if (rawData != null && rawData.isNotEmpty) {
      _processPrescriptionData(rawData);
    }
  }

  void _processPrescriptionData(String rawData) {
    List<Map<String, dynamic>> medicines = [];
    String doctorName = "Unknown Doctor";

    // 1. Initial Split by Newline
    final List<String> lines = rawData.split(RegExp(r'[\n|]')); 

    for (var line in lines) {
      String cleanLine = line.trim();
      if (cleanLine.isEmpty) continue;

      if (cleanLine.startsWith('Doc:')) {
        doctorName = cleanLine.substring(4).trim();
        continue;
      }
      
      // Ignore non-medicine headers
      String lower = cleanLine.toLowerCase();
      if (lower.startsWith('mrn') || 
          lower.startsWith('id') || 
          lower.startsWith('date') ||
          lower.startsWith('lab:')) {
        continue;
      }

      // 2. REMOVE "Rx:" PREFIX ONCE
      String content = cleanLine.replaceAll(RegExp(r'^Rx:?', caseSensitive: false), '').trim();
      if (content.isEmpty) continue;

      // 3. SPLIT BY COMMA (Crucial Fix for "paracitamol,dolo,dolo")
      // This splits "paracitamol<100>[1],dolo<200>[2]" into separate items
      List<String> items = content.split(',');

      for (var item in items) {
        String name = item.trim();
        if (name.isEmpty) continue;

        int qty = 1;

        // Extract Quantity [x]
        final qtyMatch = RegExp(r'\[(\d+)\]').firstMatch(name);
        if (qtyMatch != null) {
          qty = int.tryParse(qtyMatch.group(1)!) ?? 1;
        }

        // Clean Name: Remove <Dosage> and [Qty]
        name = name.replaceAll(RegExp(r'\[.*?\]'), ''); // Remove [1]
        name = name.replaceAll(RegExp(r'<.*?>'), '');   // Remove <100>
        name = name.trim();

        if (name.isNotEmpty) {
          medicines.add({
            'name': name,     
            'qty': qty,       
            'raw': item.trim() // Show the specific part (e.g. "dolo<200>[2]")
          });
        }
      }
    }

    if (medicines.isNotEmpty) {
      Navigator.push(
        context, 
        MaterialPageRoute(
          builder: (context) => ScannedPrescriptionPage(
            shopId: widget.shop['id'], 
            shopName: widget.shop['name'], 
            doctorName: doctorName,
            medicines: medicines,
            products: _products, 
          )
        )
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("No valid medicines found in QR.")));
    }
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'], withData: true);
    if (result == null) return;
    _uploadPrescriptionFile(result);
  }

  Future<void> _uploadPrescriptionFile(FilePickerResult result) async {
    setState(() => _isUploading = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_rx.${result.files.single.extension}';
      final path = 'user_uploads/$fileName'; 
      final fileBytes = result.files.single.bytes;
      final mimeType = result.files.single.extension == 'pdf' ? 'application/pdf' : 'image/jpeg';

      if (kIsWeb && fileBytes != null) {
        await supabase.storage.from('prescriptions').uploadBinary(path, fileBytes, fileOptions: FileOptions(contentType: mimeType));
      } else if (result.files.single.path != null) {
        await supabase.storage.from('prescriptions').upload(path, File(result.files.single.path!), fileOptions: FileOptions(contentType: mimeType));
      }

      await supabase.from('orders').insert({
        'user_id': userId,
        'shop_id': widget.shop['id'],
        'status': 'Pending', 
        'total_amount': 0.0,
        'description': 'Manual Prescription Upload',
        'is_prescription_verified': false,
        'prescription_url': path 
      });

      if(mounted) showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text("Sent!"), content: const Text("Prescription uploaded for review."), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("OK"))]));
    } catch (e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    } finally {
      if(mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.primaryColor;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverAppBar(
            expandedHeight: 100,
            floating: false,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(title: Text(widget.shop['name'])),
          ),
        ],
        body: Column(
          children: [
            _buildPrescriptionBanner(theme.primaryColor),
            Expanded(
              child: _isLoading 
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _filteredProducts.length,
                    itemBuilder: (context, index) => _buildProductCard(_filteredProducts[index], theme),
                  ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _cart.isNotEmpty ? _buildBottomBar(theme.primaryColor) : null,
    );
  }

  Widget _buildPrescriptionBanner(Color color) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.blue.shade100)),
      child: Row(
        children: [
          const Icon(Icons.description_outlined, color: Colors.blue, size: 30),
          const SizedBox(width: 16),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text("Quick Order", style: TextStyle(fontWeight: FontWeight.bold)), Text("Scan QR or Upload Rx", style: TextStyle(fontSize: 12, color: Colors.grey))])),
          InkWell(onTap: _scanQR, child: const Column(children: [Icon(Icons.qr_code_scanner, color: Colors.blue), Text("Scan", style: TextStyle(fontSize: 10, color: Colors.blue))])),
          const SizedBox(width: 16),
          InkWell(onTap: _isUploading ? null : _pickImage, child: _isUploading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator()) : const Column(children: [Icon(Icons.upload_file, color: Colors.blue), Text("Upload", style: TextStyle(fontSize: 10, color: Colors.blue))])),
        ],
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> p, ThemeData theme) {
    final qty = _getItemQuantity(p['id']);
    final imageUrl = p['image_url']; // Ensure this column exists in Supabase
    final isRx = p['is_prescription_required'] == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        // --- FIXED IMAGE DISPLAY ---
        leading: Container(
          width: 60, height: 60, 
          decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
          child: (imageUrl != null && imageUrl.toString().isNotEmpty)
            ? Image.network(imageUrl, fit: BoxFit.cover, errorBuilder: (c,e,s) => const Icon(Icons.medication, color: Colors.grey))
            : const Icon(Icons.medication, color: Colors.grey),
        ),
        title: Row(
          children: [
            Expanded(child: Text(p['name'], style: const TextStyle(fontWeight: FontWeight.bold))),
            if (isRx) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.assignment_late, color: Colors.red, size: 16))
          ],
        ),
        subtitle: Text("₹${p['price']}", style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
        trailing: qty == 0 
          ? ElevatedButton(onPressed: () => _incrementItem(p['id']), child: const Text("ADD"))
          : Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.remove), onPressed: () => _decrementItem(p['id'])),
              Text("$qty", style: const TextStyle(fontWeight: FontWeight.bold)),
              IconButton(icon: const Icon(Icons.add), onPressed: () => _incrementItem(p['id'])),
            ]),
      ),
    );
  }

  Widget _buildBottomBar(Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text("₹${_totalCartValue.toStringAsFixed(2)}", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ElevatedButton(onPressed: _goToCheckout, style: ElevatedButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white), child: const Text("View Cart"))
        ],
      ),
    );
  }
}

// --- SCANNER CLASS ---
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
      body: MobileScanner(onDetect: (capture) {
        if (_scanned) return;
        if (capture.barcodes.isNotEmpty && capture.barcodes.first.rawValue != null) {
          setState(() => _scanned = true);
          Navigator.pop(context, capture.barcodes.first.rawValue!);
        }
      }),
    );
  }
}

// --- RESULT PAGE (FIXED MATCHING) ---
class ScannedPrescriptionPage extends StatefulWidget {
  final int shopId;
  final String shopName;
  final String doctorName;
  final List<Map<String, dynamic>> medicines; 
  final List<Map<String, dynamic>> products; 

  const ScannedPrescriptionPage({super.key, required this.shopId, required this.shopName, required this.doctorName, required this.medicines, required this.products});

  @override
  State<ScannedPrescriptionPage> createState() => _ScannedPrescriptionPageState();
}

class _ScannedPrescriptionPageState extends State<ScannedPrescriptionPage> {
  final Set<int> _selectedIndices = {}; 

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < widget.medicines.length; i++) {
      if (_findProductMatch(i) != null) {
        _selectedIndices.add(i);
      }
    }
  }

  Map<String, dynamic>? _findProductMatch(int index) {
    final med = widget.medicines[index];
    final String searchName = med['name'].toString().toLowerCase().replaceAll(RegExp(r'\s+'), ''); 

    try {
      return widget.products.firstWhere((p) {
        final pName = p['name'].toString().toLowerCase().replaceAll(RegExp(r'\s+'), '');
        // Bi-directional match: "Dolo" matches "Dolo 650", and "Dolo 650" matches "Dolo"
        return pName.contains(searchName) || searchName.contains(pName);
      });
    } catch (e) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Prescription Items")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text("Doctor: ${widget.doctorName}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 16),
          
          ...widget.medicines.asMap().entries.map((entry) {
            final index = entry.key;
            final med = entry.value;
            final match = _findProductMatch(index);
            final bool isAvailable = match != null;
            final imageUrl = match?['image_url'];

            return Card(
              elevation: 0,
              color: isAvailable ? Colors.white : Colors.red.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: isAvailable ? Colors.grey.shade200 : Colors.red.shade100),
              ),
              child: CheckboxListTile(
                value: _selectedIndices.contains(index),
                onChanged: isAvailable ? (val) {
                  setState(() {
                    if (val!) _selectedIndices.add(index);
                    else _selectedIndices.remove(index);
                  });
                } : null,
                title: Text(med['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text("Prescribed: ${med['raw']}", style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                    const SizedBox(height: 8),
                    
                    if (isAvailable) ...[
                      // --- MATCH FOUND UI (WITH IMAGE) ---
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                        child: Row(
                          children: [
                            Container(
                              width: 40, height: 40,
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                              child: (imageUrl != null && imageUrl.isNotEmpty)
                                ? Image.network(imageUrl, fit: BoxFit.cover, errorBuilder: (c,e,s)=>const Icon(Icons.medication, color: Colors.green))
                                : const Icon(Icons.medication, color: Colors.green),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text("Match: ${match['name']}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  Text("₹${match['price']}", style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                            const Icon(Icons.check_circle, color: Colors.green),
                          ],
                        ),
                      )
                    ] else
                      // NOT FOUND UI
                      Row(
                        children: const [
                          Icon(Icons.error_outline, size: 16, color: Colors.red),
                          SizedBox(width: 4),
                          Text("Not in stock", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                        ],
                      )
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _selectedIndices.isEmpty ? null : () {
              final List<Map<String, dynamic>> cartItems = [];
              for (int i in _selectedIndices) {
                final med = widget.medicines[i];
                final product = _findProductMatch(i);
                
                if (product != null) {
                  cartItems.add({
                    'id': product['id'],
                    'name': product['name'],
                    'price': product['price'],
                    'quantity': med['qty'] ?? 1,
                    'is_prescription_required': product['is_prescription_required'] ?? false
                  });
                }
              }

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => CheckoutPage(
                    shopId: widget.shopId, 
                    shopName: widget.shopName, 
                    selectedItems: cartItems
                  )
                )
              );
            },
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16), 
              backgroundColor: Theme.of(context).primaryColor, 
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            child: const Text("Proceed to Buy Selected"),
          )
        ],
      ),
    );
  }
}