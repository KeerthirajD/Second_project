// lib/screens/purchase_list_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'purchase_bill_screen.dart';

class PurchaseListScreen extends StatefulWidget {
  final ApiService api;
  const PurchaseListScreen({super.key, required this.api});

  @override
  State<PurchaseListScreen> createState() => _PurchaseListScreenState();
}

class _PurchaseListScreenState extends State<PurchaseListScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.api.getPurchases();
  }

  void _refresh() {
    setState(() => _future = widget.api.getPurchases());
  }

  // ---------- NEW: helpers for removing payments ----------
  String? _extractAllocationId(Map<String, dynamic> alloc) {
    return (alloc['_id'] ??
            alloc['allocation_id'] ??
            alloc['id'] ??
            alloc['payment_id'])
        ?.toString();
  }

  Future<void> _removeAllocation(Map<String, dynamic> alloc) async {
    final allocId = _extractAllocationId(alloc);
    if (allocId == null || allocId.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot determine allocation id')),
        );
      }
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove payment'),
        content: const Text(
          'Are you sure you want to remove this payment/allocation? '
          'This will adjust outstanding amounts.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove')),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await widget.api.deletePayment(allocId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment removed')),
      );
      _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to remove payment: $e')),
      );
    }
  }
  // --------------------------------------------------------

  String _fmtDate(dynamic iso) {
    try {
      final dt = DateTime.parse(iso.toString());
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return '-';
    }
  }

  Future<void> _pay(String purchaseId, double maxAmount) async {
    final controller =
        TextEditingController(text: maxAmount.toStringAsFixed(0));
    final amt = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pay Cash'),
        content: TextField(
          controller: controller,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: 'Amount'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final v = double.tryParse(controller.text);
              Navigator.pop(ctx, v);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    if (amt == null || amt <= 0) return;
    if (amt > maxAmount + 0.0001) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'Amount exceeds outstanding (₹${maxAmount.toStringAsFixed(2)})')),
      );
      return;
    }

    try {
      await widget.api.recordCashPayment(
          billType: 'purchase', billId: purchaseId, amount: amt);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment recorded')));
      _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _openPurchaseDetails(
      String purchaseId, String invoiceNo) async {
    try {
      final data =
          await widget.api.getPurchaseDetails(purchaseId); // { purchase, items } or { ... }
      if (!mounted) return;

      final purchase = Map<String, dynamic>.from(
        (data['purchase'] is Map) ? data['purchase'] : data,
      );
      final items = List<Map<String, dynamic>>.from(
        (data['items'] is List)
            ? (data['items'] as List)
                .map((e) => Map<String, dynamic>.from(e))
            : const [],
      );

      String fmt(dynamic v) {
        try {
          final dt = DateTime.parse(v.toString());
          return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        } catch (_) {
          return '-';
        }
      }

      // ignore: use_build_context_synchronously
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            maxChildSize: 0.95,
            minChildSize: 0.5,
            builder: (_, controller) {
              final total =
                  (purchase['total_amount'] ?? 0).toDouble();
              final outstanding =
                  (purchase['outstanding_amount'] ?? total).toDouble();

              return Container(
                color: const Color(0xFFF5F6FA),
                child: ListView(
                  controller: controller,
                  padding:
                      const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    // Header
                    Card(
                      elevation: 3,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Invoice: ${purchase['invoice_number'] ?? invoiceNo}',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700),
                                ),
                                Text(fmt(purchase['purchase_date'] ??
                                    purchase['date'])),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                                'Vendor/Company: ${purchase['company_name'] ?? '-'}'),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Items
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                            12, 10, 12, 6),
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            const Text('Items',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            if (items.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Text('No items available'),
                              )
                            else
                              ...items.map((it) {
                                final name =
                                    (it['item_name'] ?? '-')?.toString() ??
                                        '-';
                                final qty =
                                    (it['quantity'] ?? 0).toString();
                                final unit =
                                    (it['unit'] ?? '-')?.toString() ??
                                        '-';
                                final rate =
                                    (it['rate'] ?? 0).toString();
                                final gst =
                                    (it['gst_rate'] ?? 0).toString();
                                final lineTotal =
                                    (it['total_amount'] ?? 0)
                                        .toString();
                                return ListTile(
                                  dense: true,
                                  contentPadding:
                                      EdgeInsets.zero,
                                  title: Text(name,
                                      style: const TextStyle(
                                          fontWeight:
                                              FontWeight.w600)),
                                  subtitle: Text(
                                      'Qty: $qty $unit • Rate: ₹$rate • GST: $gst%'),
                                  trailing: Text('₹$lineTotal',
                                      style: const TextStyle(
                                          fontWeight:
                                              FontWeight.w700)),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Payments list (if any) + REMOVE
                    if ((purchase['allocations'] is List) &&
                        (purchase['allocations'] as List).isNotEmpty)
                      Card(
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                              12, 10, 12, 6),
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              const Text('Payments',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight:
                                          FontWeight.w700)),
                              const SizedBox(height: 8),
                              ...List<Map<String, dynamic>>.from(
                                      purchase['allocations'])
                                  .reversed
                                  .map((al) {
                                final amt =
                                    (al['applied_amount'] ?? 0)
                                        .toString();
                                final dt =
                                    al['created_at']?.toString();
                                String when;
                                try {
                                  final d =
                                      DateTime.parse(dt ?? '');
                                  when =
                                      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
                                } catch (_) {
                                  when = '-';
                                }

                                return ListTile(
                                  dense: true,
                                  contentPadding:
                                      EdgeInsets.zero,
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text('₹$amt',
                                            style: const TextStyle(
                                                fontWeight:
                                                    FontWeight
                                                        .w600)),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.redAccent,
                                          size: 20,
                                        ),
                                        tooltip: 'Remove payment',
                                        onPressed: () async {
                                          await _removeAllocation(
                                              al);
                                        },
                                      ),
                                    ],
                                  ),
                                  subtitle: Text('Date: $when'),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 12),

                    // Totals + Pay
                    Card(
                      elevation: 2,
                      color: const Color(0xFFFEF9E7),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Grand Total',
                                    style: TextStyle(
                                        fontWeight:
                                            FontWeight.w700)),
                                Text('₹${total.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight:
                                            FontWeight.w800)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Outstanding'),
                                Text(
                                  '₹${outstanding.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    color: (outstanding <=
                                            0.0001)
                                        ? Colors.green
                                        : Colors.redAccent,
                                    fontWeight:
                                        FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 20),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.call_made),
                                label: const Text('Pay Cash'),
                                onPressed: (outstanding <=
                                        0.0001)
                                    ? null
                                    : () async {
                                        Navigator.pop(ctx);
                                        await _pay(purchaseId,
                                            outstanding);
                                      },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load purchase: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchases'),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        PurchaseBillScreen(api: widget.api)),
              ).then((changed) {
                if (changed == true) _refresh();
              });
            },
            icon: const Icon(Icons.add),
            tooltip: 'Create Purchase Bill',
          ),
        ],
      ),
      backgroundColor: const Color(0xFFF5F6FA),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final items = snap.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No purchases found'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final p = items[i];
              final id = (p['purchase_id'] ?? '') as String;
              final inv = (p['invoice_number'] ?? '-') as String;
              final date = _fmtDate(p['purchase_date']);
              final total = (p['total_amount'] ?? 0).toDouble();
              final outstanding =
                  (p['outstanding_amount'] ?? total).toDouble();
              final settled = outstanding <= 0.0001;

              return Card(
                margin:
                    const EdgeInsets.symmetric(vertical: 8),
                elevation: 3,
                shadowColor: Colors.black12,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3CD),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.shopping_cart,
                        color: Color(0xFF8A6D3B)),
                  ),
                  title: Text('Invoice: $inv',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Date: $date'),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        mainAxisAlignment:
                            MainAxisAlignment.center,
                        crossAxisAlignment:
                            CrossAxisAlignment.end,
                        children: [
                          Text('₹${total.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            settled
                                ? 'Settled'
                                : 'Due ₹${outstanding.toStringAsFixed(0)}',
                            style: TextStyle(
                                color: settled
                                    ? Colors.green
                                    : Colors.redAccent,
                                fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed:
                            settled ? null : () => _pay(id, outstanding),
                        icon: const Icon(Icons.call_made, size: 18),
                        label: const Text('Pay'),
                      ),
                    ],
                  ),
                  onTap: () => _openPurchaseDetails(id, inv),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
