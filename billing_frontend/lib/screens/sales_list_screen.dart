// lib/screens/sales_list_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../widgets/cash_payment_dialog.dart'; // keep if you created the separate file

class SalesListScreen extends StatefulWidget {
  final ApiService api;
  const SalesListScreen({super.key, required this.api});

  @override
  State<SalesListScreen> createState() => _SalesListScreenState();
}

class _SalesListScreenState extends State<SalesListScreen> {
  late Future<List<Map<String, dynamic>>> _salesFuture;

  // Safely convert dynamic API values (num/String/null) to double
  double _asDouble(dynamic value, {double fallback = 0.0}) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value.toString());
    return parsed ?? fallback;
  }

  @override
  void initState() {
    super.initState();
    _salesFuture = widget.api.getSales();
  }

  void _refresh() {
    setState(() {
      _salesFuture = widget.api.getSales();
    });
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

  Future<void> _openItems(String saleId, String invoiceNumber) async {
    try {
      final items = await widget.api.getSaleItems(saleId);
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Items — Invoice $invoiceNumber',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text('No items found'),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.7,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          for (final it in items) ...[
                            ListTile(
                              title: Text(
                                  (it['item_name'] ?? '-')?.toString() ?? '-'),
                              subtitle: Text(
                                  'Qty: ${(it['quantity'] ?? 0)} ${(it['unit'] ?? '-')?.toString() ?? '-'} • Rate: ₹${(it['rate'] ?? 0)} • GST: ${(it['gst_rate'] ?? 0)}%'),
                              trailing: Text('₹${(it['total_amount'] ?? 0)}'),
                            ),
                            const Divider(height: 1),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load items: $e')),
      );
    }
  }

  Future<void> _openSaleDetails(String saleId) async {
    try {
      final data = await widget.api.getSaleDetails(saleId); // { sale, items }
      if (!mounted) return;
      final sale = Map<String, dynamic>.from(data['sale'] ?? {});
      final items = List<Map<String, dynamic>>.from(data['items'] ?? []);

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) {
          String fmtDate(dynamic v) {
            try {
              final dt = DateTime.parse(v.toString());
              return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
            } catch (_) {
              return '-';
            }
          }

          double _computeOutstanding(Map<String, dynamic> s) {
            final backendOutstanding = s['outstanding_amount'];
            final total = _asDouble(s['total_amount']);
            final allocs =
                List<Map<String, dynamic>>.from(s['allocations'] ?? []);
            final paid = allocs.fold<double>(
                0.0, (p, a) => p + _asDouble(a['applied_amount']));
            final derived =
                (total - paid).clamp(0, double.infinity).toDouble();
            return backendOutstanding != null
                ? _asDouble(backendOutstanding)
                : derived;
          }

          final outstanding = _computeOutstanding(sale);

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (_, controller) {
              return Container(
                color: const Color(0xFFF5F6FA),
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    // Header card
                    Card(
                      elevation: 3,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Invoice: ${sale['invoice_number'] ?? '-'}',
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700)),
                                Text(fmtDate(sale['sale_date'])),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text('Company: ${sale['company_name'] ?? '-'}'),
                            const SizedBox(height: 6),
                            Text('Created by: ${sale['created_by'] ?? '-'}'),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Edit bill'),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  Navigator.pushNamed(context, '/sale_edit',
                                          arguments: {'saleId': saleId})
                                      .then((changed) {
                                    if (changed == true) _refresh();
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Items card
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding:
                            const EdgeInsets.fromLTRB(12, 10, 12, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Items',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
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
                              final total =
                                  (it['total_amount'] ?? 0).toString();
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                subtitle: Text(
                                    'Qty: $qty $unit • Rate: ₹$rate • GST: $gst%'),
                                trailing: Text('₹$total',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Totals card
                    Card(
                      elevation: 2,
                      color: const Color(0xFFEEF7FF),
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
                                const Text('Total GST'),
                                Text('₹${(sale['total_gst'] ?? 0).toString()}'),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('CGST'),
                                Text('₹${(sale['total_cgst'] ?? 0).toString()}'),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('SGST'),
                                Text('₹${(sale['total_sgst'] ?? 0).toString()}'),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('IGST'),
                                Text('₹${(sale['total_igst'] ?? 0).toString()}'),
                              ],
                            ),
                            const Divider(height: 20),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Grand Total',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700)),
                                Text(
                                    '₹${(sale['total_amount'] ?? 0).toString()}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Outstanding',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700)),
                                Text('₹${outstanding.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Payments (allocations) card with REMOVE
                    if ((sale['allocations'] is List) &&
                        (sale['allocations'] as List).isNotEmpty)
                      Card(
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding:
                              const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Payments',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 8),
                              ...List<Map<String, dynamic>>.from(
                                      sale['allocations'])
                                  .reversed
                                  .map((al) {
                                final amt =
                                    (al['applied_amount'] ?? 0).toString();
                                final dt =
                                    al['created_at']?.toString();
                                String when;
                                try {
                                  final d = DateTime.parse(dt ?? '');
                                  when =
                                      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
                                } catch (_) {
                                  when = '-';
                                }

                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text('₹$amt',
                                            style: const TextStyle(
                                                fontWeight:
                                                    FontWeight.w600)),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.redAccent,
                                          size: 20,
                                        ),
                                        tooltip: 'Remove payment',
                                        onPressed: () async {
                                          await _removeAllocation(al);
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

                    // Record payment in detail
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text("Record Payment",
                                style:
                                    TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              icon: const Icon(Icons.payments),
                              label:
                                  const Text('Record Cash Payment'),
                              onPressed: outstanding <= 0.0001
                                  ? null
                                  : () async {
                                      final amount =
                                          await showCashPaymentDialog(
                                        context,
                                        invoiceNumber:
                                            sale['invoice_number']
                                                    ?.toString() ??
                                                '-',
                                        maxAmount: outstanding,
                                      );
                                      if (amount == null) return;

                                      final confirm =
                                          await showDialog<bool>(
                                        context: context,
                                        builder: (_) => AlertDialog(
                                          title: const Text(
                                              'Confirm Payment'),
                                          content: Text(
                                              'Record ₹${amount.toStringAsFixed(2)} for this invoice?'),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(
                                                        context, false),
                                                child:
                                                    const Text('Cancel')),
                                            ElevatedButton(
                                                onPressed: () =>
                                                    Navigator.pop(
                                                        context, true),
                                                child: const Text(
                                                    'Confirm')),
                                          ],
                                        ),
                                      );
                                      if (confirm != true) return;

                                      try {
                                        await widget.api.recordCashPayment(
                                          billId: saleId,
                                          amount: amount,
                                          notes: 'Recorded in detail',
                                          billType: 'sale',
                                        );
                                        if (mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                  const SnackBar(
                                                      content: Text(
                                                          'Payment recorded')));
                                          Navigator.pop(context); // close
                                          _refresh();
                                        }
                                      } catch (e) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(SnackBar(
                                                  content: Text(
                                                      'Error: $e')));
                                        }
                                      }
                                    },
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
        SnackBar(content: Text('Failed to load sale details: $e')),
      );
    }
  }

  String _fmtDate(dynamic iso) {
    try {
      final dt = DateTime.parse(iso.toString());
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return '-';
    }
  }

  Color _statusColor(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'settled':
        return Colors.green;
      case 'partial':
        return Colors.amber[700]!;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales'),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      backgroundColor: const Color(0xFFF5F6FA),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _salesFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final sales = snap.data ?? [];
          if (sales.isEmpty) {
            return const Center(child: Text('No sales found'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: sales.length,
            itemBuilder: (_, i) {
              final s = sales[i];
              final saleId = (s['sale_id'] ?? '') as String;
              final invoice = (s['invoice_number'] ?? '-') as String;
              final date = _fmtDate(s['sale_date']);
              final total = _asDouble(s['total_amount']);
              final outstanding = _asDouble(s['outstanding_amount'] ?? total);
              final status = (s['status'] ??
                      (outstanding <= 0.0001
                          ? 'settled'
                          : (outstanding < total ? 'partial' : 'open')))
                  .toString();

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 8),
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
                      color: const Color(0xFFEEF7FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.receipt_long,
                        color: Color(0xFF1976D2)),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text('Invoice: $invoice',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600)),
                      ),
                      Chip(
                        backgroundColor: _statusColor(status),
                        label: Text('₹${outstanding.toStringAsFixed(2)}',
                            style: const TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Date: $date'),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('₹${total.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      PopupMenuButton<String>(
                        onSelected: (choice) async {
                          if (choice == 'details') {
                            await _openSaleDetails(saleId);
                          } else if (choice == 'pay') {
                            if (outstanding <= 0.0001) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'This invoice is already settled.'),
                                ),
                              );
                              return;
                            }
                            final amount = await showCashPaymentDialog(
                              context,
                              invoiceNumber: invoice,
                              maxAmount: outstanding,
                            );
                            if (amount == null) return;

                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: const Text('Confirm Payment'),
                                content: Text(
                                    'Record ₹${amount.toStringAsFixed(2)} for invoice $invoice?'),
                                actions: [
                                  TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Cancel')),
                                  ElevatedButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Confirm')),
                                ],
                              ),
                            );
                            if (confirm != true) return;

                            try {
                              await widget.api.recordCashPayment(
                                billId: saleId,
                                amount: amount,
                                notes: 'Recorded from list',
                                billType: 'sale',
                              );
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Payment recorded')),
                              );
                              _refresh();
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Failed: $e')),
                              );
                            }
                          }
                        },
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(
                              value: 'details', child: Text('View details')),
                          PopupMenuItem(
                              value: 'pay', child: Text('Record payment')),
                        ],
                      ),
                    ],
                  ),
                  onTap: () => _openSaleDetails(saleId),
                  onLongPress: () => _openItems(saleId, invoice),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
