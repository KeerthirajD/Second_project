// lib/pages/bill_transactions/summary_page.dart
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
class SummaryPage extends StatefulWidget {
  final ApiService api;
  const SummaryPage({Key? key, required this.api}) : super(key: key);
  @override
  _SummaryPageState createState() => _SummaryPageState();
}
class _SummaryPageState extends State<SummaryPage> {
  late ApiService api;
  Map<String, dynamic>? summary;
  bool loading = true;
  @override
  void initState() {
    super.initState();
    api = widget.api;
    _load();
  }
  Future<void> _load() async {
    setState((){ loading = true; });
    try {
      final s = await api.getBillTransactionsSummary();
      setState(()=> summary = s);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      setState(()=> loading = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Transactions Summary'),
        actions: [IconButton(icon: Icon(Icons.refresh), onPressed: _load)],
      ),
      body: loading
        ? Center(child: CircularProgressIndicator())
        : summary == null
          ? Center(child: Text('No data'))
          : Padding(
              padding: EdgeInsets.all(12),
              child: Column(
                children: [
                  Text('Filters: ${summary!['filters'] ?? {}}', style: TextStyle(fontSize: 12)),
                  SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      children: [
                        Text('Overall', style: TextStyle(fontWeight: FontWeight.bold)),
                        ListTile(
                          title: Text('Count: ${summary!['overall']?['count'] ?? 0}'),
                          subtitle: Text('Total: ${summary!['overall']?['totalAmount'] ?? 0} — Paid: ${summary!['overall']?['totalPaid'] ?? 0} — Outstanding: ${summary!['overall']?['outstanding'] ?? 0}'),
                        ),
                        Divider(),
                        Text('By Status', style: TextStyle(fontWeight: FontWeight.bold)),
                        ...(summary!['byStatus'] as List<dynamic>? ?? []).map((b) {
                          return ListTile(
                            title: Text('${b['status']} (${b['count']})'),
                            subtitle: Text('Total ${b['totalAmount']} • Paid ${b['totalPaid']} • Outstanding ${b['outstanding']}'),
                          );
                        }).toList()
                      ],
                    ),
                  )
                ],
              ),
            ),
    );
  }
}
