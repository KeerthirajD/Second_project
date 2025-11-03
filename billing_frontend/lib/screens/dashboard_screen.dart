import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'sales_list_screen.dart';
class DashboardScreen extends StatefulWidget {
  final ApiService api;
  const DashboardScreen({super.key, required this.api});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}
class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_DashboardData> _futureData;
  @override
  void initState() {
    super.initState();
    _futureData = _loadData();
  }
  Future<_DashboardData> _loadData() async {
    try {
      final products = await widget.api.getProducts();
      final sales = await widget.api.getSales();
      // sort by sale_date desc (defensive parse)
      sales.sort((a, b) {
        final ad = DateTime.tryParse((a['sale_date'] ?? '').toString()) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = DateTime.tryParse((b['sale_date'] ?? '').toString()) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });
      // compute totals from sales client-side (since ApiService may not expose getDashboardStats)
      final totalAmount = sales.fold<double>(
        0.0,
        (sum, s) => sum + _toDouble(s['total_amount']),
      );
      return _DashboardData(
        productCount: products.length,
        totalSalesCount: sales.length,
        totalAmount: totalAmount,
        recentSales: sales.take(5).toList(),
      );
    } catch (e) {
      debugPrint("Error loading dashboard data: $e");
      return _DashboardData.empty();
    }
  }
  double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '0') ?? 0.0;
  }
  String _fmtDate(dynamic iso) {
    try {
      final dt = DateTime.parse(iso.toString());
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return '-';
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: FutureBuilder<_DashboardData>(
        future: _futureData,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data ?? _DashboardData.empty();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(child: _StatCard(title: 'Total Products', value: data.productCount.toString())),
                  const SizedBox(width: 12),
                  Expanded(child: _StatCard(title: 'Total Sales', value: data.totalSalesCount.toString())),
                ],
              ),
              const SizedBox(height: 24),
              _StatCard(title: 'Sales Amount (₹)', value: data.totalAmount.toStringAsFixed(2)),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Recent Sales', style: Theme.of(context).textTheme.titleLarge),
                  TextButton(
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SalesListScreen(api: widget.api)));
                    },
                    child: const Text('View All'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (data.recentSales.isEmpty)
                const Text('No sales yet.')
              else
                ...data.recentSales.map((s) {
                  final invoice = (s['invoice_number'] ?? '-') as String;
                  final total = _toDouble(s['total_amount']).toStringAsFixed(2);
                  final date = _fmtDate(s['sale_date']);
                  return ListTile(
                    title: Text('Invoice: $invoice'),
                    subtitle: Text('Date: $date'),
                    trailing: Text('₹$total'),
                  );
                }),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      if (widget.api.selectedCompanyId == null || widget.api.selectedCompanyId!.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a company first.')));
                        return;
                      }
                      Navigator.pushReplacementNamed(context, '/billTransactions');
                    },
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Bill Transactions'),
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      if (widget.api.selectedCompanyId == null || widget.api.selectedCompanyId!.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select a company first.')));
                        return;
                      }
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SalesListScreen(api: widget.api)));
                    },
                    icon: const Icon(Icons.receipt_long),
                    label: const Text('Sales'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  const _StatCard({required this.title, required this.value});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
class _DashboardData {
  final int productCount;
  final int totalSalesCount;
  final double totalAmount;
  final List<Map<String, dynamic>> recentSales;
  _DashboardData({
    required this.productCount,
    required this.totalSalesCount,
    required this.totalAmount,
    required this.recentSales,
  });
  factory _DashboardData.empty() => _DashboardData(
        productCount: 0,
        totalSalesCount: 0,
        totalAmount: 0.0,
        recentSales: const [],
      );
}
