import 'package:flutter/material.dart';
import '../services/api_service.dart';
/// Receive Payment = settle a SALE bill (target) by adjusting against open PURCHASE bills (sources).
class ReceivePaymentScreen extends StatefulWidget {
  final ApiService api;
  /// The SALE bill being paid/settled (target)
  final String saleId;
  final double targetBalance;
  /// Optional: if you already store party info on bills, pass the party id (customer/vendor)
  /// so we can filter the candidates locally. If not, leave null.
  final String? counterpartyId;
  const ReceivePaymentScreen({
    super.key,
    required this.api,
    required this.saleId,
    required this.targetBalance,
    this.counterpartyId,
  });
  @override
  State<ReceivePaymentScreen> createState() => _ReceivePaymentScreenState();
}
class _SourceLine {
  final String billId;       // source bill id (purchase)
  final double maxAvailable; // source outstanding
  final TextEditingController amountCtrl = TextEditingController();
  _SourceLine({required this.billId, required this.maxAvailable}) {
    amountCtrl.text = '0';
  }
}
class _ReceivePaymentScreenState extends State<ReceivePaymentScreen> {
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
      // Opposite type of SALE is PURCHASE
      final list = await widget.api.listOpenBills('purchase');
      // Optional: party-based filter if your bills carry vendor_id/customer_id.
      // Example filter (commented because your schema may vary):
      // final partyId = widget.counterpartyId;
      // final filtered = (partyId == null || partyId.isEmpty)
      //     ? list
      //     : list.where((b) => (b['vendor_id']?.toString() ?? '') == partyId).toList();
      final filtered = list; // keep global if no party field
      final items = filtered.map((b) {
        final id = (b['purchase_id'] ?? b['id'] ?? '').toString();
        final outstanding = _toDouble(b['outstanding_amount']);
        return _SourceLine(billId: id, maxAvailable: outstanding);
      }).where((x) => x.billId.isNotEmpty && x.maxAvailable > 0).toList();
      setState(() => _sources = items);
    } catch (e) {
      setState(() => _error = 'Failed to load open purchase bills: $e');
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Total exceeds sale bill balance')));
      return;
    }
    // Validate per-line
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
        'bill_type': 'purchase',     // SOURCE type
        'bill_id': it.billId,        // SOURCE id
        'applied_amount': v,
      });
    }
    setState(() => _saving = true);
    try {
      await widget.api.createBillToBillViaDedicatedApi(
        date: DateTime.now(),
        targetBillType: 'sale',        // TARGET is the sale bill
        targetBillId: widget.saleId,
        sources: selected,             // list of source purchases
        totalAmount: total,            // must equal sum of sources
        notes: 'Receive Payment (bill-to-bill)',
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
        title: const Text('Receive Payment (Sale)'),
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
                  Text('Target SALE: ${widget.saleId}'),
                  Text('Balance: ₹${widget.targetBalance.toStringAsFixed(2)}'),
                  const SizedBox(height: 12),
                  if (_error != null) Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
                  Expanded(
                    child: _sources.isEmpty
                        ? const Center(child: Text('No open PURCHASE bills available to adjust.'))
                        : ListView.separated(
                            itemCount: _sources.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final it = _sources[i];
                              return Row(
                                children: [
                                  Expanded(child: Text('PURCHASE ${it.billId}')),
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
