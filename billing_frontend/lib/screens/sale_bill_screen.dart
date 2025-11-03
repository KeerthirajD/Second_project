// lib/screens/sale_bill_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../models/product_model.dart';

class SaleBillScreen extends StatefulWidget {
  final ApiService api;
  const SaleBillScreen({super.key, required this.api});

  @override
  State<SaleBillScreen> createState() => _SaleBillScreenState();
}

class _SaleBillScreenState extends State<SaleBillScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _invoiceController = TextEditingController();
  final TextEditingController _cashPaidCtl = TextEditingController(text: '0');

  DateTime _date = DateTime.now();
  late Future<List<Product>> _productsFuture;
  final List<_SaleItem> _items = [_SaleItem()];

  @override
  void initState() {
    super.initState();
    _productsFuture = widget.api.getProducts();
  }

  @override
  void dispose() {
    _invoiceController.dispose();
    _cashPaidCtl.dispose();
    super.dispose();
  }

  double get _totalGst => _items.fold(0.0, (sum, i) => sum + i.gstAmount);
  double get _grandTotal => _items.fold(0.0, (sum, i) => sum + i.total);

  Color _stockColorFor(Product? p) {
    if (p == null) return Colors.grey;
    final stock = (p.currentStock ?? 0);
    final lowT = p.lowStockThreshold ?? 5;
    final highT = p.highStockThreshold ?? 20;
    if (stock <= lowT) return Colors.redAccent;
    if (stock <= highT) return Colors.orangeAccent;
    return Colors.green;
  }

  Future<String?> _createSaleAndReturnId() async {
    final totalAmount = _grandTotal;
    final totalGst = _totalGst;
    final companyName = widget.api.selectedCompanyName ?? "Unknown Company";
    final companyId = widget.api.selectedCompanyId ?? "";

    final items = _items
        .where((i) => i.product != null && (i.quantity ?? 0) > 0)
        .map((i) {
      final baseAmount = (i.quantity ?? 0) * (i.rate ?? 0);
      final gstAmount = baseAmount * ((i.gst ?? 0) / 100);
      final totalAmountLine = baseAmount + gstAmount;
      return {
        "product_id": i.product!.product_id,
        "item_name": i.product!.name,
        "unit": i.unit ?? i.product!.unit,
        "quantity": i.quantity ?? 0,
        "rate": i.rate ?? i.product!.sellingPrice,
        "amount": baseAmount,
        "gst_rate": i.gst ?? i.product!.gstRate,
        "hsn_code": i.product!.hsnCode,
        "product_type": i.product!.productType,
        "gst_amount": gstAmount,
        "total_amount": totalAmountLine,
        "company_name": companyName,
        "company_id": companyId,
      };
    }).toList();

    final created = await widget.api.createSale(
      invoiceNumber: _invoiceController.text.trim().isEmpty
          ? 'INV-S-${DateTime.now().millisecondsSinceEpoch}'
          : _invoiceController.text.trim(),
      saleDate: _date,
      items: items,
      companyName: companyName,
      totalAmount: totalAmount,
      totalGst: totalGst,
    );

    // Robust extraction of ID from returned object
    if (created.isEmpty) return null;
    String? saleId = (created['sale_id'] ?? created['_id'] ?? created['id'])?.toString();
    if (saleId == null) {
      // search nested maps
      for (final v in created.values) {
        if (v is Map) {
          saleId = (v['sale_id'] ?? v['_id'] ?? v['id'])?.toString();
          if (saleId != null) break;
        }
      }
    }
    return saleId;
  }

  Future<void> _saveBill({bool payNow = false}) async {
    if (!_formKey.currentState!.validate()) return;

    final hasValidItem = _items.any((i) =>
        i.product != null && (i.quantity ?? 0) > 0 && (i.rate ?? 0) >= 0);
    if (!hasValidItem) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add at least one valid item')));
      return;
    }

    double paidNow = 0;
    if (payNow) {
      paidNow = double.tryParse(_cashPaidCtl.text.trim()) ?? 0.0;
      if (paidNow <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Enter a valid paid amount')));
        return;
      }
      if (paidNow > _grandTotal + 0.0001) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Paid amount cannot exceed grand total')));
        return;
      }
    }

    try {
      final saleId = await _createSaleAndReturnId();

      if (saleId == null || saleId.isEmpty) {
        // Backend did not return id. Inform user and navigate to list.
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sale created (id not returned). Refresh list.')));
        Navigator.pushReplacementNamed(context, '/salesList');
        return;
      }

      if (payNow && paidNow > 0) {
        await widget.api.recordCashPayment(
          billType: 'sale',
          billId: saleId,
          amount: paidNow,
          notes: 'Paid on create',
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sale saved successfully')));
      Navigator.pushReplacementNamed(context, '/salesList');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving bill: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Sale Bill')),
      backgroundColor: const Color(0xFFF5F6FA),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              // Invoice + Date
              Card(
                elevation: 4,
                color: Colors.white,
                shadowColor: Colors.black12,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Bill Details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _invoiceController,
                        decoration: const InputDecoration(labelText: 'Invoice Number', border: OutlineInputBorder()),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: InputDecorator(
                              decoration: const InputDecoration(labelText: 'Date', border: OutlineInputBorder()),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('${_date.toLocal()}'.split(' ')[0]),
                                  IconButton(
                                    icon: const Icon(Icons.calendar_today),
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2100),
                                        initialDate: _date,
                                      );
                                      if (picked != null) setState(() => _date = picked);
                                    },
                                  )
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Items
              const Text('Items', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),

              FutureBuilder<List<Product>>(
                future: _productsFuture,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 20), child: CircularProgressIndicator()));
                  }
                  if (snap.hasError) return Text('Failed to load products: ${snap.error}');
                  final products = snap.data ?? [];
                  return Column(
                    children: _items.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final it = entry.value;
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        color: Colors.white,
                        elevation: 3,
                        shadowColor: Colors.black12,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<Product>(
                                      value: it.product,
                                      items: products.map((p) => DropdownMenuItem<Product>(
                                        value: p,
                                        child: Row(
                                          children: [
                                            Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 8),
                                              decoration: BoxDecoration(color: _stockColorFor(p), shape: BoxShape.circle),
                                            ),
                                            Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis)),
                                            const SizedBox(width: 8),
                                            if (p.currentStock != null)
                                              Text('(${p.currentStock})', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                                          ],
                                        ),
                                      )).toList(),
                                      hint: const Text('Select product'),
                                      onChanged: (p) {
                                        setState(() {
                                          it.product = p;
                                          it.unit = p?.unit;
                                          it.rate = p?.sellingPrice ?? 0;
                                          it.gst = p?.gstRate ?? 0;
                                        });
                                      },
                                      validator: (p) => p == null ? 'Select product' : null,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Remove item',
                                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                    onPressed: () => setState(() => _items.removeAt(idx)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: it.quantity?.toString() ?? '',
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Quantity', border: OutlineInputBorder()),
                                      onChanged: (v) => setState(() => it.quantity = double.tryParse(v) ?? 0),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: InputDecorator(
                                      decoration: const InputDecoration(labelText: 'Unit', border: OutlineInputBorder()),
                                      child: Text(it.unit ?? '-'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: InputDecorator(
                                      decoration: const InputDecoration(labelText: 'Rate', border: OutlineInputBorder()),
                                      child: Text('₹${(it.rate ?? 0).toStringAsFixed(2)}'),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: InputDecorator(
                                      decoration: const InputDecoration(labelText: 'GST %', border: OutlineInputBorder()),
                                      child: Text('${(it.gst ?? 0).toStringAsFixed(2)}%'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Align(
                                alignment: Alignment.centerRight,
                                child: Text('Line Total: ₹${it.total.toStringAsFixed(2)}',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),

              TextButton.icon(icon: const Icon(Icons.add), label: const Text('Add Item'), onPressed: () => setState(() => _items.add(_SaleItem()))),
              const SizedBox(height: 8),

              // Cash paid now
              Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        const Text('Cash paid now (optional)'),
                        Text('Grand: ₹${_grandTotal.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _cashPaidCtl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Enter amount received now', border: OutlineInputBorder()),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Summary + actions
              Card(
                elevation: 4,
                color: const Color(0xFFEEF7FF),
                shadowColor: Colors.black12,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        const Text('Total GST'), Text('₹${_totalGst.toStringAsFixed(2)}'),
                      ]),
                      const SizedBox(height: 8),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        const Text('Grand Total', style: TextStyle(fontWeight: FontWeight.w700)),
                        Text('₹${_grandTotal.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _saveBill(payNow: false),
                              icon: const Icon(Icons.save),
                              label: const Text('Save Bill'),
                              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _saveBill(payNow: true),
                              icon: const Icon(Icons.attach_money),
                              label: const Text('Save & Receive Cash'),
                              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                            ),
                          ),
                        ],
                      )
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaleItem {
  Product? product;
  double? quantity;
  String? unit;
  double? rate;
  double? gst;

  double get _base => (quantity ?? 0) * (rate ?? 0);
  double get gstAmount => _base * ((gst ?? 0) / 100);
  double get total => _base + gstAmount;
}
