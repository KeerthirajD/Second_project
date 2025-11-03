// lib/widgets/sidebar.dart
import 'package:flutter/material.dart';
import 'dart:async';
import '../services/api_service.dart';
class SideBar extends StatefulWidget {
  final void Function(String route) onItemSelected;
  final ApiService api;
  const SideBar({super.key, required this.onItemSelected, required this.api});
  @override
  State<SideBar> createState() => _SideBarState();
}
class _SideBarState extends State<SideBar> {
  List<CompanyInfo> _companies = [];
  String? _selectedCompanyId;
  String? _loadError;
  bool _loadingCompanies = false;
  Timer? _refreshTimer;
  String get role => widget.api.userRole ?? 'user';
  String get selectedCompanyName => widget.api.selectedCompanyName ?? 'No company selected';
  @override
  void initState() {
    super.initState();
    _selectedCompanyId = widget.api.selectedCompanyId;
    if (widget.api.companies.isNotEmpty) {
      _companies = widget.api.companies;
      _selectedCompanyId = widget.api.selectedCompanyId;
    } else if (role == 'admin') {
      // If admin but no companies loaded, try to refresh
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _refreshCompanies();
      });
    }
    // Set up periodic check for companies during hot reload
    _refreshTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (role == 'admin' && _companies.isEmpty && !_loadingCompanies) {
        print('SideBar timer: Checking for companies...');
        print('SideBar timer: isLoggedIn=${widget.api.isLoggedIn}, userRole=${widget.api.userRole}');
        _refreshCompanies();
      }
    });
  }
  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }
  @override
  void didUpdateWidget(SideBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    print('SideBar didUpdateWidget: api.companies.length = ${widget.api.companies.length}, _companies.length = ${_companies.length}');
    // Refresh companies when widget updates (during hot reload)
    if (widget.api.companies.isNotEmpty) {
      setState(() {
        _companies = widget.api.companies;
        _selectedCompanyId = widget.api.selectedCompanyId;
      });
    } else if (role == 'admin' && _companies.isEmpty) {
      // If no companies loaded and user is admin, try to refresh
      print('SideBar: No companies found, refreshing...');
      _refreshCompanies();
    }
  }
  // Method to manually refresh companies
  Future<void> _refreshCompanies() async {
    if (_loadingCompanies) return;
    print('SideBar: Starting _refreshCompanies...');
    setState(() {
      _loadingCompanies = true;
      _loadError = null;
    });
    try {
      print('SideBar: Calling api.getCompanies()...');
      final comps = await widget.api.getCompanies();
      print('SideBar: Got ${comps.length} companies from API');
      widget.api.setCompanies(comps);
      if (mounted) {
        setState(() {
          _companies = comps;
          _selectedCompanyId = widget.api.selectedCompanyId;
          _loadError = null;
        });
        print('SideBar: Updated state with ${_companies.length} companies');
        // Stop timer if companies are loaded
        if (comps.isNotEmpty) {
          print('SideBar: Companies loaded, stopping timer');
          _refreshTimer?.cancel();
          _refreshTimer = null;
        }
      }
    } catch (e) {
      print('SideBar: Error in _refreshCompanies: $e');
      if (mounted) {
        setState(() {
          _loadError = _friendlyError(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loadingCompanies = false);
      }
    }
  }
// Add this method to provide a user-friendly error message
String _friendlyError(Object error) {
  final msg = error.toString();
  if (msg.contains('SocketException')) {
    return 'Network error. Please check your internet connection.';
  }
  if (msg.contains('TimeoutException')) {
    return 'Request timed out. Please try again.';
  }
  return 'Failed to load companies. Please try again later.';
}
  Future<void> _onCompanyChanged(String? companyId) async {
    if (companyId == null) return;
    final comp = _companies.firstWhere(
      (c) => c.id == companyId,
      orElse: () => CompanyInfo(id: companyId, name: companyId),
    );
    try {
      await widget.api.setCompanyAndSave(comp.id, comp.name);
      if (!mounted) return;
      setState(() => _selectedCompanyId = comp.id);
      Navigator.of(context).pop();
      if (context.mounted) {
        Navigator.pushReplacementNamed(context, '/dashboard');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to switch company: $e')),
      );
    }
  }
  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color.fromARGB(255, 255, 240, 156), Color.fromARGB(255, 255, 176, 124)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
              ),
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white54),
                    child: const Icon(Icons.business, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Admin Panel',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(selectedCompanyName, style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.sync_alt, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              role == 'admin'
                                  ? (_selectedCompanyId != null ? selectedCompanyName : 'No companies loaded')
                                  : (selectedCompanyName.isNotEmpty ? selectedCompanyName : 'No company selected'),
                              style: const TextStyle(fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: _loadingCompanies
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.refresh),
                            onPressed: role == 'admin' ? _refreshCompanies : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      if (role == 'admin')
                        _loadingCompanies
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Center(child: CircularProgressIndicator()))
                            : (_loadError != null
                                ? Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                        color: Colors.red.shade50, borderRadius: BorderRadius.circular(8)),
                                    child: Text(_loadError!, style: const TextStyle(color: Colors.red)),
                                  )
                                : (_companies.isEmpty
                                    ? Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        child: Row(
                                          children: [
                                            const Expanded(child: Text('No companies loaded. Tap refresh to load.')),
                                            TextButton.icon(
                                              onPressed: _refreshCompanies,
                                              icon: const Icon(Icons.refresh),
                                              label: const Text('Load'),
                                            ),
                                          ]
                                        ),
                                      )
                                    : DropdownButtonFormField<String>(
                                        value: _selectedCompanyId,
                                        isExpanded: true,
                                        hint: const Text('Select company'),
                                        items: _companies
                                            .map((c) =>
                                                DropdownMenuItem<String>(value: c.id, child: Text(c.name)))
                                            .toList(),
                                        onChanged: (v) => _onCompanyChanged(v),
                                        decoration: const InputDecoration(
                                            border: InputBorder.none,
                                            contentPadding: EdgeInsets.symmetric(horizontal: 4)),
                                      )))
                      else
                        Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(selectedCompanyName,
                                style: const TextStyle(color: Colors.black54))),
                    ],
                  ),
                ),
              ),
            ),
            // Main menu
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                      leading: const Icon(Icons.dashboard, color: Colors.black),
                      title: const Text('Dashboard',
                          style: TextStyle(color: Color.fromARGB(255, 4, 116, 208))),
                      onTap: () => widget.onItemSelected('/dashboard')),
                  ListTile(
                      leading: const Icon(Icons.inventory_2, color: Colors.black),
                      title: Text(role == "admin" ? 'Products' : 'My Products',
                          style: const TextStyle(color: Color.fromARGB(255, 4, 116, 208))),
                      onTap: () => widget.onItemSelected('/products')),
                  ListTile(
                      leading: const Icon(Icons.receipt_long, color: Colors.black),
                      title: Text(role == "admin" ? 'Sales List' : 'My Sales',
                          style: const TextStyle(color: Color.fromARGB(255, 4, 116, 208))),
                      onTap: () => widget.onItemSelected('/salesList')),
                  ListTile(
                      leading: const Icon(Icons.add_shopping_cart, color: Colors.black),
                      title: Text(role == "admin" ? 'Create Sale Bill' : 'New Sale',
                          style: const TextStyle(color: Color.fromARGB(255, 4, 116, 208))),
                      onTap: () => widget.onItemSelected('/saleBill')),
                  if (role == "admin")
                    ListTile(
                        leading: const Icon(Icons.people, color: Colors.black),
                        title: const Text('Company Users',
                            style: TextStyle(color: Color.fromARGB(255, 4, 116, 208))),
                        onTap: () => widget.onItemSelected('/companyUsers')),
                  // Removed Bill-Transactions and standalone Purchases list per new structure
ListTile(
  leading: const Icon(Icons.add_card, color: Colors.black),
  title: const Text('Create Purchase Bill', style: TextStyle(color: Color.fromARGB(255, 4, 116, 208))),
  onTap: () => widget.onItemSelected('/purchaseBill'),
),


                ],
              ),
            ),

            // Logout
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                children: [
                  const Divider(),
                  ListTile(
                      leading: const Icon(Icons.logout, color: Colors.black),
                      title: const Text('Logout',
                          style: TextStyle(color: Colors.redAccent)),
                      onTap: () => widget.onItemSelected('/logout')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
