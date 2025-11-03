// lib/pages/bill_transactions/transaction_form_page.dart
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'package:uuid/uuid.dart';
class TransactionFormPage extends StatefulWidget {
  final ApiService api;
  final Map<String, dynamic>? transaction; // if null -> create, else update
  const TransactionFormPage({Key? key, required this.api, this.transaction}) : super(key: key);
  @override
  _TransactionFormPageState createState() => _TransactionFormPageState();
}
class _TransactionFormPageState extends State<TransactionFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _uuid = const Uuid();
  late ApiService api;
  // controllers
  late TextEditingController interCtl;
  late TextEditingController totalCtl;
  late TextEditingController amountPaidCtl;
  String txnType = 'purchase_to_sale';
  DateTime selectedDate = DateTime.now();
  List<Map<String, dynamic>> allocations = [];
  bool loading = false;
  // bill lists
  List<Map<String, dynamic>> openSales = [];
  List<Map<String, dynamic>> openPurchases = [];
  @override
  void initState() {
    super.initState();
    api = widget.api;
    interCtl = TextEditingController(text: widget.transaction?['inter_trans_id'] ?? '');
    totalCtl = TextEditingController(text: widget.transaction?['total_amount']?.toString() ?? '');
    amountPaidCtl = TextEditingController(text: widget.transaction?['amount_paid']?.toString() ?? '0');
    txnType = widget.transaction?['txn_type'] ?? 'purchase_to_sale';
    selectedDate = widget.transaction?['date'] != null
        ? DateTime.tryParse(widget.transaction!['date'].toString()) ?? DateTime.now()
        : DateTime.now();
    allocations = (widget.transaction?['allocations'] as List<dynamic>?)?.map((e) {
          final m = Map<String, dynamic>.from(e);
          m['allocation_id'] = (m['allocation_id'] != null && (m['allocation_id'] as String).isNotEmpty)
              ? m['allocation_id']
              : _uuid.v4();
          m['is_target'] = m['is_target'] ?? false;
          return m;
        }).toList() ??
        [];
    if (allocations.isEmpty) {
      allocations = [
        {
          'allocation_id': _uuid.v4(),
          'source_bill_id': '',
          'source_bill_type': 'purchase',
          'target_bill_id': '',
          'target_bill_type': 'sale',
          'adjusted_amount': 0.0,
          'notes': '',
          'is_target': false
        },
        {
          'allocation_id': _uuid.v4(),
          'source_bill_id': '',
          'source_bill_type': 'purchase',
          'target_bill_id': '',
          'target_bill_type': 'sale',
          'adjusted_amount': 0.0,
          'notes': '',
          'is_target': true
        }
      ];
    } else {
      if (!allocations.any((a) => a['is_target'] == true)) {
        allocations.last['is_target'] = true;
      }
    }
    _loadBills();
  }
  Future<void> _loadBills() async {
    try {
      final sales = await api.listOpenBills("sale");
      final purchases = await api.listOpenBills("purchase");
      setState(() {
        openSales = sales;
        openPurchases = purchases;
      });
    } catch (e) {
      debugPrint("Failed to load open bills: $e");
    }
  }
  @override
  void dispose() {
    interCtl.dispose();
    totalCtl.dispose();
    amountPaidCtl.dispose();
    super.dispose();
  }
  double get allocationsTotal {
    double sum = 0.0;
    for (final a in allocations) {
      sum += (a['adjusted_amount'] is num)
          ? (a['adjusted_amount'] as num).toDouble()
          : double.tryParse(a['adjusted_amount']?.toString() ?? '0') ?? 0.0;
    }
    return sum;
  }
  void _setTarget(int idx) {
    setState(() {
      for (int i = 0; i < allocations.length; i++) {
        allocations[i]['is_target'] = i == idx;
      }
    });
  }
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => selectedDate = picked);
  }
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (api.selectedCompanyId == null || api.selectedCompanyId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a company first.')));
      return;
    }
    final totalAmount = double.tryParse(totalCtl.text) ?? 0.0;
    final amountPaid = double.tryParse(amountPaidCtl.text) ?? 0.0;
    final allocTotal = allocationsTotal;
    if ((allocTotal - totalAmount).abs() > 0.001) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Sum of allocations (${allocTotal.toStringAsFixed(2)}) must equal Total Amount (${totalAmount.toStringAsFixed(2)}).')));
      return;
    }
    setState(() => loading = true);
    try {
      if (widget.transaction == null) {
        final targetIdx = allocations.indexWhere((a) => a['is_target'] == true);
        if (targetIdx < 0) throw Exception('Please mark one allocation as the target bill.');
        if (allocations.length < 2) throw Exception('At least one source allocation and one target allocation are required.');
        final target = allocations[targetIdx];
        final sources = List<Map<String, dynamic>>.from(allocations)..removeAt(targetIdx);
        final sourcesForApi = sources
            .map((s) => {
                  'bill_type': s['source_bill_type']?.toString() ?? 'purchase',
                  'bill_id': s['source_bill_id']?.toString() ?? '',
                  'applied_amount': (s['adjusted_amount'] is num)
                      ? (s['adjusted_amount'] as num).toDouble()
                      : double.tryParse(s['adjusted_amount']?.toString() ?? '0') ?? 0.0,
                })
            .toList();
        final targetBillType = target['target_bill_type']?.toString() ?? 'sale';
        final targetBillId = target['target_bill_id']?.toString() ?? '';
        await api.createBillToBillViaDedicatedApi(
          date: selectedDate,
          targetBillType: targetBillType,
          targetBillId: targetBillId,
          sources: sourcesForApi,
          totalAmount: totalAmount,
          notes: null,
        );
      } else {
        final txId = widget.transaction!['transaction_id'] ?? widget.transaction!['_id'];
        final allocsNormalized = allocations
            .map((a) => {
                  'allocation_id': (a['allocation_id'] != null && (a['allocation_id'] as String).isNotEmpty)
                      ? a['allocation_id']
                      : _uuid.v4(),
                  'source_bill_id': a['source_bill_id']?.toString() ?? '',
                  'source_bill_type': a['source_bill_type'] ?? 'purchase',
                  'target_bill_id': a['target_bill_id']?.toString() ?? '',
                  'target_bill_type': a['target_bill_type'] ?? 'sale',
                  'adjusted_amount': (a['adjusted_amount'] is num)
                      ? (a['adjusted_amount'] as num).toDouble()
                      : double.tryParse(a['adjusted_amount']?.toString() ?? '0') ?? 0.0,
                  'notes': a['notes'] ?? '',
                })
            .toList();
        final payload = <String, dynamic>{
          'inter_trans_id': interCtl.text.trim(),
          'txn_type': txnType,
          'payment_mode': 'cash',
          'total_amount': totalAmount,
          'amount_paid': amountPaid,
          'allocations': allocsNormalized,
          'date': selectedDate.toIso8601String(),
          'notes': widget.transaction?['notes'] ?? ''
        };
        await api.updateBillTransaction(txId, payload);
      }
      if (context.mounted) Navigator.pop(context, true);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _allocationCard(int idx) {
    final a = allocations[idx];
    final isTarget = a['is_target'] == true;

    final sourceList = a['source_bill_type'] == 'sale' ? openSales : openPurchases;
    final targetList = a['target_bill_type'] == 'sale' ? openSales : openPurchases;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(children: [
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: a['source_bill_id'].isNotEmpty ? a['source_bill_id'] : null,
                items: sourceList
                    .map((b) => DropdownMenuItem(
                          value: b['id'].toString(),
                          child: Text("${b['invoice_number']} (${b['outstanding_amount']})"),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => a['source_bill_id'] = v ?? ''),
                decoration: const InputDecoration(labelText: 'Source Bill'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: a['target_bill_id'].isNotEmpty ? a['target_bill_id'] : null,
                items: targetList
                    .map((b) => DropdownMenuItem(
                          value: b['id'].toString(),
                          child: Text("${b['invoice_number']} (${b['outstanding_amount']})"),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => a['target_bill_id'] = v ?? ''),
                decoration: const InputDecoration(labelText: 'Target Bill'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: a['source_bill_type'] ?? 'purchase',
                items: ['purchase', 'sale'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (v) => setState(() => a['source_bill_type'] = v),
                decoration: const InputDecoration(labelText: 'Source Type'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: a['target_bill_type'] ?? 'sale',
                items: ['purchase', 'sale'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (v) => setState(() => a['target_bill_type'] = v),
                decoration: const InputDecoration(labelText: 'Target Type'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextFormField(
                initialValue: a['adjusted_amount']?.toString(),
                decoration: const InputDecoration(labelText: 'Adjusted Amount'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (v) {
                  a['adjusted_amount'] = double.tryParse(v) ?? 0.0;
                  setState(() {});
                },
                validator: (v) => (v == null || double.tryParse(v) == null) ? 'number' : null,
              ),
            ),
            const SizedBox(width: 8),
            Column(children: [
              const Text('Target'),
              Checkbox(
                  value: isTarget,
                  onChanged: (v) {
                    if (v == true) {
                      _setTarget(idx);
                    } else {
                      final otherTargetExists = allocations.any((el) => el != a && el['is_target'] == true);
                      if (!otherTargetExists) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('At least one target required.')));
                        }
                      } else {
                        a['is_target'] = false;
                        setState(() {});
                      }
                    }
                  })
            ])
          ]),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: a['notes'] ?? '',
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
            onChanged: (v) => a['notes'] = v,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                if (allocations.length <= 1) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Need at least one allocation.')));
                  }
                  return;
                }
                setState(() => allocations.removeAt(idx));
              },
              icon: const Icon(Icons.delete, color: Colors.red),
              label: const Text('Remove', style: TextStyle(color: Colors.red)),
            ),
          )
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isUpdate = widget.transaction != null;
    return Scaffold(
      appBar: AppBar(title: Text(isUpdate ? 'Update Transaction' : 'Create Transaction')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: interCtl,
                    decoration: const InputDecoration(labelText: 'Inter Trans ID'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'required' : null,
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today),
                    label: Text('${selectedDate.toLocal().toIso8601String().substring(0, 10)}'))
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: txnType,
                    items: ['purchase_to_sale', 'sale_to_purchase']
                        .map((s) => DropdownMenuItem(child: Text(s), value: s))
                        .toList(),
                    onChanged: (v) => setState(() => txnType = v!),
                    decoration: const InputDecoration(labelText: 'Txn Type'),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextFormField(
                controller: totalCtl,
                decoration: const InputDecoration(labelText: 'Total Amount'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) => (v == null || double.tryParse(v) == null) ? 'required number' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: amountPaidCtl,
                decoration: const InputDecoration(labelText: 'Amount Paid'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 12),
              Align(
                  alignment: Alignment.centerLeft,
                  child: const Text('Allocations', style: TextStyle(fontWeight: FontWeight.bold))),
              const SizedBox(height: 6),
              Row(children: [
                Text('Allocations total: ${allocationsTotal.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 12),
                const Expanded(child: Text('(Total must match Total Amount above)')),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                    onPressed: () {
                      setState(() => allocations.add({
                            'allocation_id': _uuid.v4(),
                            'source_bill_id': '',
                            'source_bill_type': 'purchase',
                            'target_bill_id': '',
                            'target_bill_type': 'sale',
                            'adjusted_amount': 0.0,
                            'notes': '',
                            'is_target': false
                          }));
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add allocation'))
              ]),
              const SizedBox(height: 8),
              ...List.generate(allocations.length, (i) => _allocationCard(i)),
              const SizedBox(height: 12),
              Row(children: [
                const Spacer(),
                ElevatedButton(
                  onPressed: loading ? null : _submit,
                  child: loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(isUpdate ? 'Update' : 'Create'),
                )
              ])
            ]),
          ),
        ),
      ),
    );
  }
}
