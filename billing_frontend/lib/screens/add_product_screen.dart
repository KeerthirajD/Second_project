// billing_frontend/lib/screens/add_product_screen.dart
import 'package:flutter/material.dart';
import '../models/product_model.dart';
import '../services/api_service.dart';
class AddProductScreen extends StatefulWidget {
  final ApiService api;
  const AddProductScreen({super.key, required this.api});
  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}
class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _skuController = TextEditingController();
  final TextEditingController _unitController = TextEditingController();
  final TextEditingController _gstController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();
  final TextEditingController _lowThresholdCtl = TextEditingController();    // NEW
  final TextEditingController _highThresholdCtl = TextEditingController();   // NEW
  String _productType = "product";
  void _saveProduct() async {
    if (_formKey.currentState!.validate()) {
      final product = Product(
        product_id: "", // backend will generate
        productSku: _skuController.text,
        name: _nameController.text,
        unit: _unitController.text,
        productType: _productType,
        gstRate: double.tryParse(_gstController.text),
        sellingPrice: double.tryParse(_priceController.text),
        currentStock: int.tryParse(_stockController.text),
        partNo: null,
        internalSku: null,
        blumsmartUniversalSku: null,
        hsnCode: null,
        purchaseRate: null,
        mrp: null,
        openingStock: null,
        holdStock: null,
        lowStockThreshold: int.tryParse(_lowThresholdCtl.text),
        highStockThreshold: int.tryParse(_highThresholdCtl.text),
      );
      try {
        await widget.api.createProduct(product);
        Navigator.pop(context, true); // return success
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to save product: $e")),
        );
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Add Product")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: "Product Name"),
                validator: (value) =>
                    value == null || value.isEmpty ? "Enter product name" : null,
              ),
              TextFormField(
                controller: _skuController,
                decoration: const InputDecoration(labelText: "SKU"),
              ),
              TextFormField(
                controller: _unitController,
                decoration: const InputDecoration(labelText: "Unit (pcs/kg/ltr)"),
                validator: (value) =>
                    value == null || value.isEmpty ? "Enter unit" : null,
              ),
              DropdownButtonFormField<String>(
                value: _productType,
                decoration: const InputDecoration(labelText: "Product Type"),
                items: const [
                  DropdownMenuItem(value: "product", child: Text("Product")),
                  DropdownMenuItem(value: "service", child: Text("Service")),
                  DropdownMenuItem(value: "expense", child: Text("Expense")),
                  DropdownMenuItem(value: "asset", child: Text("Asset")),
                ],
                onChanged: (val) => setState(() => _productType = val!),
              ),
              TextFormField(
                controller: _priceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: "Selling Price"),
              ),
              TextFormField(
                controller: _gstController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: "GST Rate (%)"),
              ),
              TextFormField(
                controller: _stockController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: "Current Stock"),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _lowThresholdCtl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: "Low stock threshold"),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _highThresholdCtl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: "High stock threshold"),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _saveProduct,
                child: const Text("Save Product"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
