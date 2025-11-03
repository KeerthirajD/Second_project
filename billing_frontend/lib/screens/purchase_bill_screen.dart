// lib/screens/purchase_bill_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
class PurchaseBillScreen extends StatefulWidget {
  final ApiService api;
  const PurchaseBillScreen({super.key, required this.api});
  @override
  State<PurchaseBillScreen> createState() => _PurchaseBillScreenState();
}
class _PurchaseBillScreenState extends State<PurchaseBillScreen> {
  final _formKey = GlobalKey<FormState>();
  final _invoiceCtl = TextEditingController();
  final _date = ValueNotifier<DateTime>(DateTime.now());
  final _companyNameCtl = TextEditingController();
  final _totalCtl = TextEditingController(text: '0');
  final _gstCtl = TextEditingController(text: '0');
  final _initialPaidCtl = TextEditingController(text: '0');
  // Vendors
  List<Map<String, dynamic>> _vendors = [];
  String? _selectedVendorId;
  bool _loadingVendors = false;
  // quick-add inputs
  final _newVendorNameCtl = TextEditingController();
  final _newVendorPhoneCtl = TextEditingController();
  final _newVendorGstinCtl = TextEditingController();
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    _loadVendors();
  }
  @override
  void dispose() {
    _invoiceCtl.dispose();
    _companyNameCtl.dispose();
    _totalCtl.dispose();
    _gstCtl.dispose();
    _initialPaidCtl.dispose();
    _date.dispose();
    _newVendorNameCtl.dispose();
    _newVendorPhoneCtl.dispose();
    _newVendorGstinCtl.dispose();
    super.dispose();
  }
  Future<void> _loadVendors() async {
    setState(() => _loadingVendors = true);
    try {
      final items = await widget.api.getVendors(limit: 200);
      if (mounted) setState(() => _vendors = items);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load vendors: $e')));
    } finally {
      if (mounted) setState(() => _loadingVendors = false);
    }
  }
  Future<void> _quickAddVendor() async {
    _newVendorNameCtl.clear();
    _newVendorPhoneCtl.clear();
    _newVendorGstinCtl.clear();
    final added = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Vendor'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _newVendorNameCtl, decoration: const InputDecoration(labelText: 'Name *')),
            TextField(controller: _newVendorPhoneCtl, decoration: const InputDecoration(labelText: 'Phone')),
            TextField(controller: _newVendorGstinCtl, decoration: const InputDecoration(labelText: 'GSTIN')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final name = _newVendorNameCtl.text.trim();
              if (name.isEmpty) return;
              try {
                final payload = {
                  "name": name,
                  if (_newVendorPhoneCtl.text.trim().isNotEmpty) "phone": _newVendorPhoneCtl.text.trim(),
                  if (_newVendorGstinCtl.text.trim().isNotEmpty) "gstin": _newVendorGstinCtl.text.trim(),
                };
                final vendor = await widget.api.createVendor(payload);
                if (mounted) Navigator.pop(ctx, vendor);
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (added != null) {
      await _loadVendors();
      final id = (added['vendor_id'] ?? added['_id'] ?? '').toString();
      if (mounted) setState(() => _selectedVendorId = id.isEmpty ? null : id);
    }
  }
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.value,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) _date.value = picked;
  }
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedVendorId == null || _selectedVendorId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a Vendor')));
      return;
    }
    setState(() => _saving = true);
    try {
      final inv = _invoiceCtl.text.trim();
      final compName = _companyNameCtl.text.trim();
      final total = double.tryParse(_totalCtl.text) ?? 0;
      final gst = double.tryParse(_gstCtl.text) ?? 0;
      final created = await widget.api.createPurchase(
        invoiceNumber: inv.isEmpty ? 'INV-P-${DateTime.now().millisecondsSinceEpoch}' : inv,
        purchaseDate: _date.value,
        items: const [], // items wiring later if needed
        companyName: compName.isEmpty ? (widget.api.selectedCompanyName ?? 'Company') : compName,
        totalAmount: total,
        totalGst: gst,
        vendorId: _selectedVendorId,
      );
      final initialPaid = double.tryParse(_initialPaidCtl.text) ?? 0;
      if (initialPaid > 0) {
        final purchaseId = (created['purchase_id'] ?? created['id'] ?? '').toString();
        if (purchaseId.isNotEmpty) {
          await widget.api.recordCashPayment(billType: 'purchase', billId: purchaseId, amount: initialPaid);
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    final comp = widget.api.selectedCompanyName ?? 'Company';
    return Scaffold(
      appBar: AppBar(title: const Text('Create Purchase Bill')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text('Company: $comp', style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _invoiceCtl,
                decoration: const InputDecoration(labelText: 'Invoice Number'),
                validator: (v) => (v==null || v.trim().isEmpty) ? 'required' : null,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ValueListenableBuilder<DateTime>(
                      valueListenable: _date,
                      builder: (_, d, __) => OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today),
                        label: Text('${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Vendor + quick add
              Row(
                children: [
                  Expanded(
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Vendor', border: OutlineInputBorder()),
                      child: _loadingVendors
                          ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator())
                          : DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _selectedVendorId,
                                hint: const Text('Select vendor'),
                                isExpanded: true,
                                items: _vendors.map((v) {
                                  final id = (v['vendor_id'] ?? v['id'] ?? '').toString();
                                  final name = (v['name'] ?? v['vendor_name'] ?? 'Vendor').toString();
                                  return DropdownMenuItem(value: id, child: Text('$name ($id)'));
                                }).toList(),
                                onChanged: (v) => setState(() => _selectedVendorId = v),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Add Vendor',
                    child: ElevatedButton.icon(
                      onPressed: _quickAddVendor,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Add'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),
              TextFormField(
                controller: _companyNameCtl,
                decoration: const InputDecoration(labelText: 'Vendor / Company Name (optional)'),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _totalCtl,
                decoration: const InputDecoration(labelText: 'Total Amount'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) => (v==null || double.tryParse(v)==null) ? 'number required' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _gstCtl,
                decoration: const InputDecoration(labelText: 'Total GST'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const Divider(height: 24),
              TextFormField(
                controller: _initialPaidCtl,
                decoration: const InputDecoration(labelText: 'Initial Cash Paid (optional)'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Create'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
