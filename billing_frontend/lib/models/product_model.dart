// billing_frontend/lib/models/product_model.dart
class Product {
  final String product_id;
  final String? productSku;
  final String? partNo;
  final String? internalSku;
  final String? blumsmartUniversalSku;
  final String name;
  final String productType;
  final String? hsnCode;
  final String unit;
  final double? gstRate;
  final double? sellingPrice;
  final double? purchaseRate;
  final double? mrp;
  final int? openingStock;
  final int? currentStock;
  final int? holdStock;
  final int? lowStockThreshold;     // NEW
  final int? highStockThreshold;    // NEW

  Product({
    required this.product_id,
    this.productSku,
    this.partNo,
    this.internalSku,
    this.blumsmartUniversalSku,
    required this.name,
    required this.productType,
    this.hsnCode,
    required this.unit,
    this.gstRate,
    this.sellingPrice,
    this.purchaseRate,
    this.mrp,
    this.openingStock,
    this.currentStock,
    this.holdStock,
    this.lowStockThreshold,
    this.highStockThreshold,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    //Debug print
    print('Product jSON Recieved');
    json.forEach((key, value) {
      print('$key: $value');
    });
    print('   _id exists: ${json.containsKey('_id')}');
    print('   product_id exists: ${json.containsKey('product_id')}');
    print('   _id value: ${json['_id']}');
    print('   product_id value: ${json['product_id']}');

    return Product(
      product_id: json['product_id']?.toString() ?? '', // ensure string
      productSku: json['product_sku'],
      partNo: json['part_no'],
      internalSku: json['internal_sku'],
      blumsmartUniversalSku: json['blumsmart_universal_sku'],
      name: json['name'] ?? '',
      productType: json['product_type'] ?? 'product',
      hsnCode: json['hsn_code'],
      unit: json['unit'] ?? '',
      gstRate: (json['gst_rate'] as num?)?.toDouble(),
      sellingPrice: (json['selling_price'] as num?)?.toDouble(),
      purchaseRate: (json['purchase_rate'] as num?)?.toDouble(),
      mrp: (json['mrp'] as num?)?.toDouble(),
      openingStock: json['opening_stock'],
      currentStock: json['current_stock'],
      holdStock: json['hold_stock'],
      lowStockThreshold: (json['low_stock_threshold'] as num?)?.toInt(),
      highStockThreshold: (json['high_stock_threshold'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "product_id": product_id,
      "product_sku": productSku,
      "part_no": partNo,
      "internal_sku": internalSku,
      "blumsmart_universal_sku": blumsmartUniversalSku,
      "name": name,
      "product_type": productType,
      "hsn_code": hsnCode,
      "unit": unit,
      "gst_rate": gstRate,
      "selling_price": sellingPrice,
      "purchase_rate": purchaseRate,
      "mrp": mrp,
      "opening_stock": openingStock,
      "current_stock": currentStock,
      "hold_stock": holdStock,
      "low_stock_threshold": lowStockThreshold,
      "high_stock_threshold": highStockThreshold,
    };
  }
}

