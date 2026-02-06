import 'package:flutter/material.dart';
import 'package:medigo/supabase_service.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:medigo/pages/lab_tests_page.dart'; // We will create this next

class LabsPage extends StatefulWidget {
  const LabsPage({super.key});

  @override
  State<LabsPage> createState() => _LabsPageState();
}

class _LabsPageState extends State<LabsPage> {
  List<Map<String, dynamic>> _labs = [];
  bool _isLoading = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchLabs();
  }

  Future<void> _fetchLabs({String? query}) async {
    setState(() => _isLoading = true);
    try {
      var dbQuery = supabase.from('labs').select();
      
      if (query != null && query.isNotEmpty) {
        dbQuery = dbQuery.ilike('place', '%$query%');
      }

      final data = await dbQuery;
      
      if (mounted) {
        setState(() {
          _labs = List<Map<String, dynamic>>.from(data);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _launchCall(String? phone) async {
    if (phone == null) return;
    final url = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(url)) await launchUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      body: Column(
        children: [
          // Search Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)]
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: "Search Labs by Location...",
                prefixIcon: const Icon(Icons.biotech, color: Colors.teal),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => _fetchLabs(query: _searchController.text.trim()),
                ),
                border: InputBorder.none,
              ),
              onSubmitted: (val) => _fetchLabs(query: val.trim()),
            ),
          ),

          // Labs List
          Expanded(
            child: _isLoading 
              ? const Center(child: CircularProgressIndicator()) 
              : _labs.isEmpty 
                  ? const Center(child: Text("No labs found."))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _labs.length,
                      itemBuilder: (context, index) {
                        final lab = _labs[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 16),
                          elevation: 3,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          child: InkWell(
                            onTap: () {
                              Navigator.push(
                                context, 
                                MaterialPageRoute(builder: (context) => LabTestsPage(lab: lab))
                              );
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Container(
                                    height: 60, width: 60,
                                    decoration: BoxDecoration(
                                      color: Colors.teal.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(Icons.science_outlined, color: Colors.teal, size: 30),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(lab['name'] ?? 'Unknown Lab', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            const Icon(Icons.location_on, size: 14, color: Colors.grey),
                                            const SizedBox(width: 4),
                                            Text(lab['place'] ?? 'No Address', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.call, color: Colors.green),
                                    onPressed: () => _launchCall(lab['phone_number']),
                                  )
                                ],
                              ),
                            ),
                          ),
                        ).animate().fadeIn(delay: (index * 50).ms).slideX();
                      },
                    ),
          ),
        ],
      ),
    );
  }
}