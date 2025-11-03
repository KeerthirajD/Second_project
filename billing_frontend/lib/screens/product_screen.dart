// billing_frontend/lib/screens/product_screen.dart
import 'package:flutter/material.dart';
import '../models/product_model.dart';
import '../services/api_service.dart';
import 'add_product_screen.dart';
import 'edit_product_screen.dart';
class ProductScreen extends StatefulWidget {
  final ApiService api;
  const ProductScreen({super.key, required this.api});
  @override
  State<ProductScreen> createState() => _ProductScreenState();
}
class _ProductScreenState extends State<ProductScreen> {
  late Future<List<Product>> productsFuture;
  @override
  void initState() {
    super.initState();
    productsFuture = widget.api.getProducts();
  }
  void refreshProducts() {
    setState(() {
      productsFuture = widget.api.getProducts();
    });
  }
  Color _stockColor(int stock, {int? low, int? high}) {
    final lowT = low ?? 5;
    final highT = high ?? 20;
    if (stock <= lowT) return Colors.redAccent; // low
    if (stock <= highT) return Colors.orange;    // medium
    return Colors.green;                          // high
  }
  String _stockLabel(int stock, {int? low, int? high}) {
    final lowT = low ?? 5;
    final highT = high ?? 20;
    if (stock <= lowT) return "Low";
    if (stock <= highT) return "Medium";
    return "High";
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Products")),
      body: FutureBuilder<List<Product>>(
        future: productsFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text("Error: ${snap.error}"));
          }
          final products = snap.data ?? [];
          if (products.isEmpty) {
            return const Center(child: Text("No products found"));
          }
          return ListView.builder(
            itemCount: products.length,
            itemBuilder: (context, i) {
              final p = products[i];
              final stock = (p.currentStock ?? 0).toInt();
              final color = _stockColor(stock, low: p.lowStockThreshold, high: p.highStockThreshold);
              final label = _stockLabel(stock, low: p.lowStockThreshold, high: p.highStockThreshold);
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: color.withOpacity(0.15),
                  child: Icon(Icons.inventory_2, color: color),
                ),
                title: Text(p.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("SKU: ${p.productSku ?? '-'} | Unit: ${p.unit}"),
                    Text("Selling Price: ₹${(p.sellingPrice ?? 0).toStringAsFixed(2)}"),
                    Row(
                      children: [
                        Text("GST: ${p.gstRate ?? 0}%"),
                        const SizedBox(width: 12),
                        Chip(
                          backgroundColor: color.withOpacity(0.12),
                          label: Text(
                            "Stock: $stock  — $label",
                            style: TextStyle(color: color, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      onPressed: () async {
                        final changed = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EditProductScreen(api: widget.api, product: p),
                          ),
                        );
                        if (changed == true) refreshProducts();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (_) => AlertDialog(
                            title: const Text('Confirm delete'),
                            content: const Text('Are you sure you want to delete this product?'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          try {
                            await widget.api.deleteProduct(p.product_id);
                            if (!mounted) return;
                            refreshProducts();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Product deleted')),
                            );
                          } catch (e) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Delete failed: $e')),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        child: const Icon(Icons.add),
        onPressed: () async {
          final added = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => AddProductScreen(api: widget.api)),
          );
          if (added == true) refreshProducts();
        },
      ),
    );
  }
}
