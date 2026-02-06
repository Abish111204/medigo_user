import 'package:flutter/material.dart';
import 'package:medigo/supabase_service.dart';
import 'package:medigo/main.dart'; 

class CartPage extends StatefulWidget {
  final int shopId;
  final String shopName;
  final List<Map<String, dynamic>> cartItems; // Renamed from selectedItems

  const CartPage({
    super.key,
    required this.shopId,
    required this.shopName,
    required this.cartItems,
  });

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final _formKey = GlobalKey<FormState>();
  final _addressController = TextEditingController();
  final _noteController = TextEditingController();
  String _paymentMethod = 'COD';
  bool _isLoading = false;
  late List<Map<String, dynamic>> _items;

  @override
  void initState() {
    super.initState();
    // Deep copy to allow modification
    _items = List.from(widget.cartItems.map((item) => Map<String, dynamic>.from(item)));
  }

  double get _totalPrice {
    double total = 0;
    for (var item in _items) {
      total += (item['price'] as num) * (item['quantity'] as int);
    }
    return total;
  }

  Future<void> _processOrder() async {
    if (!_formKey.currentState!.validate()) return;
    if (_items.isEmpty) return;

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
      builder: (ctx) => const Dialog(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text("Processing Payment..."),
            ],
          ),
        ),
      ),
    );

    await Future.delayed(const Duration(seconds: 3)); // Fake network delay
    if (!mounted) return;
    Navigator.pop(context); // Close dialog
    await _placeOrder(paymentStatus: 'Paid');
  }

  Future<void> _placeOrder({required String paymentStatus}) async {
    setState(() => _isLoading = true);
    final userId = supabase.auth.currentUser!.id;

    try {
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
          })
          .select()
          .single();

      final orderId = orderResponse['id'];

      final List<Map<String, dynamic>> orderItemsData = _items.map((item) {
        return {
          'order_id': orderId,
          'product_id': item['id'], 
          'product_name': item['name'],
          'quantity': item['quantity'],
          'price': item['price'],
        };
      }).toList();

      await supabase.from('order_items').insert(orderItemsData);

      if (mounted) {
        // Success Dialog
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Icon(Icons.check_circle, color: Colors.green, size: 50),
            content: const Text("Order Placed Successfully!", textAlign: TextAlign.center),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx); 
                  Navigator.pop(context); // Pop Cart
                  Navigator.pop(context); // Pop Shop Inventory
                },
                child: const Text("OK"),
              )
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Checkout")),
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
                    const Text("Items", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    ..._items.map((item) => Card(
                      child: ListTile(
                        dense: true,
                        title: Text(item['name']),
                        subtitle: Text("₹${item['price']} x ${item['quantity']}"),
                        trailing: Text("₹${((item['price'] as num) * (item['quantity'] as int)).toStringAsFixed(1)}", style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    )),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _addressController,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: "Delivery Address", border: OutlineInputBorder()),
                      validator: (v) => v!.isEmpty ? "Required" : null,
                    ),
                    const SizedBox(height: 24),
                    const Text("Payment Method", style: TextStyle(fontWeight: FontWeight.bold)),
                    RadioListTile(
                      value: 'COD',
                      groupValue: _paymentMethod,
                      title: const Text("Cash on Delivery"),
                      onChanged: (val) => setState(() => _paymentMethod = val.toString()),
                    ),
                    RadioListTile(
                      value: 'Online',
                      groupValue: _paymentMethod,
                      title: const Text("Online Payment"),
                      onChanged: (val) => setState(() => _paymentMethod = val.toString()),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Total: ₹${_totalPrice.toStringAsFixed(2)}", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ElevatedButton(
                  onPressed: _isLoading ? null : _processOrder,
                  style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).primaryColor, foregroundColor: Colors.white),
                  child: const Text("PLACE ORDER"),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}