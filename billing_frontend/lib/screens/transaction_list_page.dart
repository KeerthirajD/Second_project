// lib/pages/bill_transactions/transaction_list_page.dart
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'transaction_form_page.dart';
import 'summary_page.dart';
import 'package:intl/intl.dart';
class TransactionListPage extends StatefulWidget {
  final ApiService api;
  const TransactionListPage({Key? key, required this.api}) : super(key: key);
  @override
  _TransactionListPageState createState() => _TransactionListPageState();
}
class _TransactionListPageState extends State<TransactionListPage> {
  late ApiService api;
  late Future<List<Map<String, dynamic>>> _futureList;
  final DateFormat _fmt = DateFormat('yyyy-MM-dd');
  @override
  void initState() {
    super.initState();
    api = widget.api;
    _futureList = api.listBillTransactions();
  }
  void _refresh() {
    setState(() {
      _futureList = api.listBillTransactions();
    });
  }
  void _openCreate() async {
    final created = await Navigator.push(context, MaterialPageRoute(
      builder: (_) => TransactionFormPage(api: api),
    ));
    if (created == true) _refresh();
  }
  void _openSummary() {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => SummaryPage(api: api),
    ));
  }
  Color _statusColor(String s) {
    switch (s) {
      case 'settled':
        return Colors.green.shade600;
      case 'partial':
        return Colors.orange.shade700;
      case 'open':
      default:
        return Colors.red.shade600;
    }
  }
  Widget _statusChip(String s) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: _statusColor(s), borderRadius: BorderRadius.circular(12)),
      child: Text(s.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 12)),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bill Transactions'),
        actions: [
          IconButton(onPressed: _openSummary, icon: const Icon(Icons.pie_chart)),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openCreate,
        child: const Icon(Icons.add),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futureList,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final list = snap.data ?? [];
          if (list.isEmpty) return const Center(child: Text('No transactions found'));
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, i) {
              final tx = list[i];
              final id = tx['transaction_id'] ?? tx['_id'] ?? 'unknown';
              final inter = tx['inter_trans_id'] ?? '';
              final total = tx['total_amount'] ?? 0;
              final status = (tx['status'] ?? 'open').toString();
              final dateRaw = tx['date'] ?? tx['createdAt'] ?? tx['created_at'];
              String dateText = '';
              try {
                final dt = DateTime.parse(dateRaw.toString());
                dateText = _fmt.format(dt);
              } catch (_) {
                dateText = dateRaw?.toString() ?? '';
              }
              return ListTile(
                title: Row(children: [
                  Expanded(child: Text('ITX: $inter', style: const TextStyle(fontWeight: FontWeight.w600))),
                  const SizedBox(width: 8),
                  _statusChip(status),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.blueGrey.shade700, borderRadius: BorderRadius.circular(12)),
                    child: const Text('CASH', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                ]),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 6),
                  Text('Amount: ₹${total.toString()}'),
                  const SizedBox(height: 4),
                  Text('Date: $dateText', style: TextStyle(fontSize: 12, color: Colors.grey[700])),
                ]),
                trailing: IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: () async {
                    try {
                      final fresh = await api.getBillTransaction(id);
                      final updated = await Navigator.push(context, MaterialPageRoute(
                        builder: (_) => TransactionFormPage(api: api, transaction: fresh),
                      ));
                      if (updated == true) _refresh();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading transaction: $e')));
                      }
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
