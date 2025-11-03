import 'package:flutter/material.dart';
import '../services/api_service.dart';
/// Make Payment = settle a PURCHASE bill (target) by adjusting against open SALE bills (sources).
class MakePaymentScreen extends StatefulWidget {
  final ApiService api;
  /// The PURCHASE bill being paid (target)
  final String purchaseId;
  final double targetBalance;
  /// Optional counterparty id (to filter sources if your schema stores it)
  final String? counterpartyId;
  const MakePaymentScreen({
    super.key,
    required this.api,
    required this.purchaseId,
    required this.targetBalance,
    this.counterpartyId,
  });
  @override
  State<MakePaymentScreen> createState() => _MakePaymentScreenState();
}
class _SourceLine {
  final String billId;       // source sale id
  final double maxAvailable; // outstanding
  final TextEditingController amountCtrl = TextEditingController();
  _SourceLine({required this.billId, required this.maxAvailable}) {
    amountCtrl.text = '0';
  }
}
class _MakePaymentScreenState extends State<MakePaymentScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<_SourceLine> _sources = [];
  @override
  void initState() {
    super.initState();
    _loadSources();
  }
  double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '0') ?? 0;
  }
  Future<void> _loadSources() async {
    setState(() { _loading = true; _error = null; _sources = []; });
    try {
      // Opposite of PURCHASE is SALE
      final list = await widget.api.listOpenBills('sale');
      // Optional filter by party id if available on bills:
      // final partyId = widget.counterpartyId;
      // final filtered = (partyId == null || partyId.isEmpty)
      //     ? list
      //     : list.where((b) => (b['customer_id']?.toString() ?? b['cust_vendor_id']?.toString() ?? '') == partyId).toList();
      final filtered = list; // keep global if no party field
      final items = filtered.map((b) {
        final id = (b['sale_id'] ?? b['id'] ?? '').toString();
        final outstanding = _toDouble(b['outstanding_amount']);
        return _SourceLine(billId: id, maxAvailable: outstanding);
      }).where((x) => x.billId.isNotEmpty && x.maxAvailable > 0).toList();
      setState(() => _sources = items);
    } catch (e) {
      setState(() => _error = 'Failed to load open sale bills: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
  double _sumSelected() {
    double s = 0;
    for (final it in _sources) {
      s += double.tryParse(it.amountCtrl.text) ?? 0;
    }
    return s;
  }
  Future<void> _save() async {
    final total = _sumSelected();
    if (total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter at least one amount')));
      return;
    }
    if (total > widget.targetBalance + 0.0001) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Total exceeds purchase bill balance')));
      return;
    }
    for (final it in _sources) {
      final v = double.tryParse(it.amountCtrl.text) ?? 0;
      if (v > it.maxAvailable + 0.0001) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Amount on ${it.billId} exceeds available ${it.maxAvailable.toStringAsFixed(2)}')),
        );
        return;
      }
    }
    final selected = <Map<String, dynamic>>[];
    for (final it in _sources) {
      final v = double.tryParse(it.amountCtrl.text) ?? 0;
      if (v <= 0) continue;
      selected.add({
        'bill_type': 'sale',       // SOURCE type
        'bill_id': it.billId,      // SOURCE id
        'applied_amount': v,
      });
    }
    setState(() => _saving = true);
    try {
      await widget.api.createBillToBillViaDedicatedApi(
        date: DateTime.now(),
        targetBillType: 'purchase',     // TARGET is the purchase bill
        targetBillId: widget.purchaseId,
        sources: selected,              // list of source sales
        totalAmount: total,
        notes: 'Make Payment (bill-to-bill)',
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    final total = _sumSelected().toStringAsFixed(2);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Make Payment (Purchase)'),
        actions: [
          TextButton(
            onPressed: _loading || _saving ? null : _save,
            child: _saving
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Target PURCHASE: ${widget.purchaseId}'),
                  Text('Balance: ₹${widget.targetBalance.toStringAsFixed(2)}'),
                  const SizedBox(height: 12),
                  if (_error != null) Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
                  Expanded(
                    child: _sources.isEmpty
                        ? const Center(child: Text('No open SALE bills available to adjust.'))
                        : ListView.separated(
                            itemCount: _sources.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final it = _sources[i];
                              return Row(
                                children: [
                                  Expanded(child: Text('SALE ${it.billId}')),
                                  Text('Avail: ₹${it.maxAvailable.toStringAsFixed(2)}'),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 110,
                                    child: TextFormField(
                                      controller: it.amountCtrl,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      decoration: const InputDecoration(labelText: 'Apply'),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Total: ₹$total', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ElevatedButton(onPressed: _saving ? null : _save, child: const Text('Apply')),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}
