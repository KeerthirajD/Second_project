//lib/screens/edit_product_screen.dart
import 'package:flutter/material.dart';
import '../models/product_model.dart';
import '../services/api_service.dart';
class EditProductScreen extends StatefulWidget {
  final ApiService api;
  final Product product;
  const EditProductScreen({super.key, required this.api, required this.product});
  @override
  State<EditProductScreen> createState() => _EditProductScreenState();
}
class _EditProductScreenState extends State<EditProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _skuController;
  late TextEditingController _unitController;
  late TextEditingController _gstController;
  late TextEditingController _priceController;
  late TextEditingController _stockController;
  late String _productType;
  @override
  void initState() {
    super.initState();
    final p = widget.product;
  print('EDITING PRODUCT:');
  print('   product_id: ${p.product_id}');
  print('   name: ${p.name}');
  print('   Full object: ${p.toJson()}');
    _nameController  = TextEditingController(text: p.name);
    _skuController   = TextEditingController(text: p.productSku ?? '');
    _unitController  = TextEditingController(text: p.unit);
    _gstController   = TextEditingController(text: p.gstRate?.toString() ?? '');
    _priceController = TextEditingController(text: p.sellingPrice?.toString() ?? '');
    _stockController = TextEditingController(text: p.currentStock?.toString() ?? '');
    _productType = p.productType;
  }
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final updated = Product(
      product_id: widget.product.product_id, // keep same id
      productSku: _skuController.text.trim().isEmpty ? null : _skuController.text.trim(),
      name: _nameController.text.trim(),
      unit: _unitController.text.trim(),
      productType: _productType,
      gstRate: _gstController.text.trim().isEmpty ? null : double.tryParse(_gstController.text.trim()),
      sellingPrice: _priceController.text.trim().isEmpty ? null : double.tryParse(_priceController.text.trim()),
      currentStock: _stockController.text.trim().isEmpty ? null : int.tryParse(_stockController.text.trim()),
      // keep other optional fields null for now
      partNo: null,
      internalSku: null,
      blumsmartUniversalSku: null,
      hsnCode: null,
      purchaseRate: null,
      mrp: null,
      openingStock: null,
      holdStock: null,
    );
    try {
      await widget.api.updateProduct(widget.product.product_id, updated);
      if (!mounted) return;
      Navigator.pop(context, true); // signal success
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update failed: $e')),
      );
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Product')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Text('ID: ${widget.product.product_id}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Product Name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter product name' : null,
              ),
              TextFormField(
                controller: _skuController,
                decoration: const InputDecoration(labelText: 'SKU'),
              ),
              TextFormField(
                controller: _unitController,
                decoration: const InputDecoration(labelText: 'Unit (pcs/kg/ltr)'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter unit' : null,
              ),
              DropdownButtonFormField<String>(
                value: _productType,
                decoration: const InputDecoration(labelText: 'Product Type'),
                items: const [
                  DropdownMenuItem(value: 'product', child: Text('Product')),
                  DropdownMenuItem(value: 'service', child: Text('Service')),
                  DropdownMenuItem(value: 'expense',  child: Text('Expense')),
                  DropdownMenuItem(value: 'asset',   child: Text('Asset')),
                ],
                onChanged: (val) => setState(() => _productType = val!),
              ),
              TextFormField(
                controller: _priceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Selling Price'),
              ),
              TextFormField(
                controller: _gstController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'GST Rate (%)'),
              ),
              TextFormField(
                controller: _stockController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Current Stock'),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _save,
                child: const Text('Save Changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
