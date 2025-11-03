// lib/screens/edit_sale_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
class EditSaleScreen extends StatefulWidget {
  final ApiService api;
  final String saleId;
  const EditSaleScreen({super.key, required this.api, required this.saleId});
  @override
  State<EditSaleScreen> createState() => _EditSaleScreenState();
}
class _ItemControllers {
  final TextEditingController quantity;
  final TextEditingController rate;
  final TextEditingController gst;
  final TextEditingController name;
  final TextEditingController unit;
  _ItemControllers({
    String? quantityText,
    String? rateText,
    String? gstText,
    String? nameText,
    String? unitText,
  })  : quantity = TextEditingController(text: quantityText ?? ''),
        rate = TextEditingController(text: rateText ?? ''),
        gst = TextEditingController(text: gstText ?? ''),
        name = TextEditingController(text: nameText ?? ''),
        unit = TextEditingController(text: unitText ?? '');
  void dispose() {
    quantity.dispose();
    rate.dispose();
    gst.dispose();
    name.dispose();
    unit.dispose();
  }
}
class _EditItem {
  Map<String, dynamic> data;
  late _ItemControllers ctrls;
  _EditItem(this.data) {
    ctrls = _ItemControllers(
      quantityText: (data['quantity'] ?? '').toString(),
      rateText: (data['rate'] ?? '').toString(),
      gstText: (data['gst_rate'] ?? '').toString(),
      nameText: (data['item_name'] ?? '').toString(),
      unitText: (data['unit'] ?? '').toString(),
    );
  }
  void dispose() => ctrls.dispose();
}
class _EditSaleScreenState extends State<EditSaleScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  final _invoiceCtl = TextEditingController();
  DateTime _saleDate = DateTime.now();
  final DateFormat _df = DateFormat('yyyy-MM-dd');
  // items as maps coming from backend (wrapped with _EditItem for controllers)
  List<_EditItem> _items = [];
  @override
  void initState() {
    super.initState();
    _load();
  }
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final payload = await widget.api.getSaleDetails(widget.saleId);
      final sale = payload['sale'] as Map<String, dynamic>? ?? {};
      final items = (payload['items'] as List?) ?? [];
      // Build _EditItem list (with controllers)
      final wrapped = items.map((e) {
        final m = Map<String, dynamic>.from(e);
        m['quantity'] = (m['quantity'] is num) ? m['quantity'] : int.tryParse(m['quantity']?.toString() ?? '0') ?? 0;
        m['rate'] = (m['rate'] is num) ? m['rate'] : double.tryParse(m['rate']?.toString() ?? '0') ?? 0.0;
        m['gst_rate'] = (m['gst_rate'] is num) ? m['gst_rate'] : double.tryParse(m['gst_rate']?.toString() ?? '0') ?? 0.0;
        return _EditItem(m);
      }).toList();
      // attach listeners once controllers created
      for (final ed in wrapped) {
        ed.ctrls.quantity.addListener(() {
          final v = ed.ctrls.quantity.text;
          final q = int.tryParse(v) ?? (double.tryParse(v)?.toInt() ?? 0);
          ed.data['quantity'] = q;
          _recalcAndSetState();
        });
        ed.ctrls.rate.addListener(() {
          final v = ed.ctrls.rate.text;
          final r = double.tryParse(v) ?? 0.0;
          ed.data['rate'] = r;
          _recalcAndSetState();
        });
        ed.ctrls.gst.addListener(() {
          final v = ed.ctrls.gst.text;
          final g = double.tryParse(v) ?? 0.0;
          ed.data['gst_rate'] = g;
          _recalcAndSetState();
        });
        ed.ctrls.name.addListener(() {
          ed.data['item_name'] = ed.ctrls.name.text;
        });
        ed.ctrls.unit.addListener(() {
          ed.data['unit'] = ed.ctrls.unit.text;
        });
      }
      setState(() {
        _invoiceCtl.text = sale['invoice_number']?.toString() ?? '';
        try {
          _saleDate = DateTime.parse(sale['sale_date'].toString());
        } catch (_) {
          _saleDate = DateTime.now();
        }
        _items = wrapped;
      });
    } catch (e) {
      setState(() => _error = 'Failed to load sale: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
  void _recalcAndSetState() {
    // small helper to refresh totals UI without heavy work
    if (mounted) setState(() {});
  }
  double _calcLineTotal(Map<String, dynamic> it) {
    final qty = (it['quantity'] is num) ? (it['quantity'] as num).toDouble() : double.tryParse(it['quantity']?.toString() ?? '0') ?? 0.0;
    final rate = (it['rate'] is num) ? (it['rate'] as num).toDouble() : double.tryParse(it['rate']?.toString() ?? '0') ?? 0.0;
    final gst = (it['gst_rate'] is num) ? (it['gst_rate'] as num).toDouble() : double.tryParse(it['gst_rate']?.toString() ?? '0') ?? 0.0;
    final base = qty * rate;
    final gstAmt = base * (gst / 100);
    return base + gstAmt;
  }
  double _calcTotal() {
    return _items.fold(0.0, (sum, ed) => sum + _calcLineTotal(ed.data));
  }
  Future<void> _save() async {
    if (_invoiceCtl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invoice number required')));
      return;
    }
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No items')));
      return;
    }
    setState(() => _saving = true);
    try {
      final payloadItems = _items.map((ed) {
        final it = ed.data;
        return {
          'product_id': it['product_id'] ?? it['productId'] ?? null,
          'quantity': (it['quantity'] is String) ? int.tryParse(it['quantity']) ?? 0 : (it['quantity'] ?? 0),
        };
      }).toList();
      await widget.api.updateSale(
        saleId: widget.saleId,
        invoiceNumber: _invoiceCtl.text.trim(),
        saleDate: _saleDate,
        items: payloadItems,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sale updated')));
      Navigator.of(context).pop(true);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete bill'),
        content: const Text('Are you sure you want to delete this bill? This will restore product stock.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteSale(widget.saleId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bill deleted')));
      Navigator.of(context).pop(true);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    }
  }
  @override
  void dispose() {
    _invoiceCtl.dispose();
    for (final it in _items) {
      it.dispose();
    }
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Bill'),
        actions: [
          IconButton(
            onPressed: _saving ? null : _save,
            icon: _saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save),
          ),
          IconButton(
            onPressed: _saving ? null : _delete,
            icon: const Icon(Icons.delete),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
                  TextField(
                    controller: _invoiceCtl,
                    decoration: const InputDecoration(labelText: 'Invoice number'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Sale date: '),
                      TextButton(
                        onPressed: () async {
                          final dt = await showDatePicker(context: context, initialDate: _saleDate, firstDate: DateTime(2000), lastDate: DateTime(2100));
                          if (dt != null) setState(() => _saleDate = dt);
                        },
                        child: Text(_df.format(_saleDate)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.centerLeft, child: const Text('Items', style: TextStyle(fontWeight: FontWeight.w600))),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _items.isEmpty
                        ? const Center(child: Text('No items'))
                        : ListView.separated(
                            itemCount: _items.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (_, i) {
                              final ed = _items[i];
                              final it = ed.data;
                              return Card(
                                margin: const EdgeInsets.symmetric(vertical: 6),
                                child: Padding(
                                  padding: const EdgeInsets.all(12.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(ed.ctrls.name.text.isNotEmpty ? ed.ctrls.name.text : (it['item_name']?.toString() ?? it['product_id']?.toString() ?? '-'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            flex: 2,
                                            child: TextField(
                                              keyboardType: const TextInputType.numberWithOptions(decimal: false),
                                              decoration: const InputDecoration(labelText: 'Quantity'),
                                              controller: ed.ctrls.quantity,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            flex: 2,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                TextField(
                                                  controller: ed.ctrls.rate,
                                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                  decoration: const InputDecoration(labelText: 'Rate'),
                                                ),
                                                const SizedBox(height: 6),
                                                TextField(
                                                  controller: ed.ctrls.unit,
                                                  decoration: const InputDecoration(labelText: 'Unit'),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            flex: 2,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                TextField(
                                                  controller: ed.ctrls.gst,
                                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                  decoration: const InputDecoration(labelText: 'GST %'),
                                                ),
                                                const SizedBox(height: 6),
                                                Text('Line Total: ₹${_calcLineTotal(it).toStringAsFixed(2)}'),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text('Total: ₹${_calcTotal().toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                ],
              ),
            ),
    );
  }
}
