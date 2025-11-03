// lib/services/api_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product_model.dart';
import 'package:uuid/uuid.dart';

class CompanyInfo {
  final String id;
  final String name;
  final String? role;

  CompanyInfo({required this.id, required this.name, this.role});

  factory CompanyInfo.fromJson(Map<String, dynamic> json) {
    return CompanyInfo(
      id: json['company_id']?.toString() ?? '',
      name: json['company_name']?.toString() ?? 'Unknown',
      role: json['role']?.toString(),
    );
  }

  @override
  String toString() => name;
}

class ApiService {
  final String baseUrl = "http://localhost:5000/api";

  String? _token;
  String? _companyId;
  String? _companyName;
  String? _userRole;
  final List<CompanyInfo> _companies = [];
  final List<Map<String, dynamic>> _companyUsers = [];
  bool _useBillTransactionsApi = true;

  List<CompanyInfo> get companies => List.unmodifiable(_companies);
  List<Map<String, dynamic>> get companyUsers => List.unmodifiable(_companyUsers);
  String? get selectedCompanyId => _companyId;
  String? get selectedCompanyName => _companyName;
  String? get userRole => _userRole;
  bool get isLoggedIn => _token?.isNotEmpty == true;
  bool get useBillTransactionsApi => _useBillTransactionsApi;
  void setUseBillTransactionsApi(bool v) => _useBillTransactionsApi = v;

  void setCompanies(List<CompanyInfo> companies) {
    _companies..clear()..addAll(companies);
  }

  Future<void> refreshCompanies() async {
    if (isLoggedIn && userRole == "admin") {
      try {
        final comps = await getCompanies();
        setCompanies(comps);
      } catch (_) {}
    }
  }

  Map<String, String> _authHeadersOptionalCompany() {
    final headers = <String, String>{"Content-Type": "application/json"};
    if (_token?.isNotEmpty == true) headers["Authorization"] = "Bearer $_token";
    if (_companyId?.isNotEmpty == true) {
      headers["company_id"] = _companyId!;
      headers["x-company-id"] = _companyId!;
    }
    return headers;
  }

  Map<String, String> get headers {
    if (_token == null || _token!.isEmpty) {
      throw Exception("Not authenticated. Please log in first.");
    }
    final h = <String, String>{
      "Authorization": "Bearer $_token",
      "Content-Type": "application/json",
    };
    if (_companyId?.isNotEmpty == true) {
      h["company_id"] = _companyId!;
      h["x-company-id"] = _companyId!;
    }
    return h;
  }

  void _validateCompanySelected() {
    if (_companyId == null || _companyId!.isEmpty) {
      throw Exception("No company selected. Please select a company first.");
    }
  }

  Future<http.Response> _guarded(Future<http.Response> Function() call) async {
    final res = await call();
    if (res.statusCode == 401) {
      await logout();
      throw Exception("Unauthorized (401). Please log in again.");
    }
    return res;
  }

  // ---------- persistence ----------
  Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
    _companyId = prefs.getString('company_id');
    _companyName = prefs.getString('company_name');
    _userRole = prefs.getString('user_role');
  }

  Future<void> _saveToken(String? t, {String? role, String? companyId, String? companyName}) async {
    final prefs = await SharedPreferences.getInstance();
    if (t == null || t.isEmpty) {
      await prefs.remove('auth_token');
      await prefs.remove('user_role');
      await prefs.remove('company_id');
      await prefs.remove('company_name');
      _token = null; _userRole = null; _companyId = null; _companyName = null;
    } else {
      await prefs.setString('auth_token', t);
      _token = t;
      if (role != null) { await prefs.setString('user_role', role); _userRole = role; }
      if (companyId != null) { await prefs.setString('company_id', companyId); _companyId = companyId; }
      if (companyName != null) { await prefs.setString('company_name', companyName); _companyName = companyName; }
    }
  }

  Future<void> setCompanyAndSave(String companyId, String companyName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('company_id', companyId);
    await prefs.setString('company_name', companyName);
    _companyId = companyId;
    _companyName = companyName;
  }

  Future<void> logout() async {
    await _saveToken(null);
    _companies.clear();
  }

  // ---------- auth ----------
  Future<void> register({required String name, required String email, required String password}) async {
    final res = await http.post(
      Uri.parse("$baseUrl/auth/register-admin"),
      headers: const {"Content-Type": "application/json"},
      body: jsonEncode({"name": name, "email": email, "password": password}),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception("Register failed: ${res.statusCode} ${res.body}");
    }
  }

  Future<void> login({required String email, required String password}) async {
    final res = await http.post(
      Uri.parse("$baseUrl/auth/login"),
      headers: const {"Content-Type": "application/json"},
      body: jsonEncode({"email": email, "password": password}),
    );
    if (res.statusCode != 200) throw Exception("Login failed: ${res.statusCode} ${res.body}");
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final token = map["token"]?.toString();
    final role  = map["role"]?.toString() ?? "admin";
    if (token == null || token.isEmpty) throw Exception("Login failed: token missing");
    await _saveToken(token, role: role, companyId: map["company_id"]?.toString(), companyName: map["company_name"]?.toString());
    await loadToken();

    _companies.clear();
    if (role == "admin") {
      final comps = (map["companies"] as List?) ?? [];
      for (final c in comps) {
        if (c is Map<String, dynamic>) _companies.add(CompanyInfo.fromJson(Map<String, dynamic>.from(c)));
      }
    }
  }

  Future<void> registerAndLogin({required String name, required String email, required String password}) async {
    try { await register(name: name, email: email, password: password); } catch (_) {}
    await login(email: email, password: password);
  }

  Future<void> createCompanyUser({
    required String name,
    required String email,
    required String password,
    required String role,
  }) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.post(
      Uri.parse("$baseUrl/company-users"),
      headers: headers,
      body: jsonEncode({"name": name, "email": email, "password": password, "role": role}),
    ));
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception("Failed to create company user: ${res.statusCode} ${res.body}");
    }
  }

  Future<void> getCompanyUsers() async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/company-users"), headers: headers));
    if (res.statusCode != 200) throw Exception("Failed to load company users: ${res.statusCode} ${res.body}");
    final data = jsonDecode(res.body);
    _companyUsers
      ..clear()
      ..addAll(
        data is List
            ? data.map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e))
            : (data is Map && data['users'] is List)
                ? (data['users'] as List).map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e))
                : <Map<String, dynamic>>[],
      );
  }

  Future<void> companyUserLogin({
    required String email,
    required String password,
    required String companyIdForLogin,
  }) async {
    final res = await http.post(
      Uri.parse("$baseUrl/auth/company-user-login"),
      headers: const {"Content-Type": "application/json"},
      body: jsonEncode({"email": email, "password": password, "company_id": companyIdForLogin}),
    );
    if (res.statusCode != 200) throw Exception("Company user login failed: ${res.statusCode} ${res.body}");
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final token = map["token"]?.toString();
    final role  = map["role"]?.toString() ?? "companyUser";
    final companyId = map["company_id"]?.toString() ?? companyIdForLogin;
    final companyName = map["company_name"]?.toString() ?? _companyName;
    if (token == null || token.isEmpty) throw Exception("Company user login failed: token missing");
    await _saveToken(token, role: role, companyId: companyId, companyName: companyName);
    await loadToken();
  }

  // ---------- companies ----------
  Future<CompanyInfo> createCompany({required String name, required String gstNumber, required String address}) async {
    final res = await _guarded(() => http.post(
      Uri.parse("$baseUrl/companies"),
      headers: _authHeadersOptionalCompany(),
      body: jsonEncode({"company_name": name, "gst_number": gstNumber, "address": address}),
    ));
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception("Failed to create company: ${res.statusCode} ${res.body}");
    }
    try {
      final parsed = jsonDecode(res.body);
      Map<String, dynamic>? companyMap;
      if (parsed is Map<String, dynamic>) {
        if (parsed['company'] is Map<String, dynamic>) {
          companyMap = Map<String, dynamic>.from(parsed['company']);
        } else if (parsed['data'] is Map<String, dynamic> && parsed['data']['company'] is Map<String, dynamic>) {
          companyMap = Map<String, dynamic>.from(parsed['data']['company']);
        } else {
          companyMap = Map<String, dynamic>.from(parsed);
        }
      }
      if (companyMap != null) {
        final company = CompanyInfo.fromJson(companyMap);
        final idx = _companies.indexWhere((c) => c.id == company.id && c.id.isNotEmpty);
        if (idx != -1) { _companies[idx] = company; } else { _companies.add(company); }
        return company;
      }
    } catch (_) {}
    final fallback = CompanyInfo(id: '', name: name);
    _companies.add(fallback);
    try {
      final fresh = await getCompanies();
      setCompanies(fresh);
      return _companies.firstWhere(
        (c) => c.name == name || (c.id.isNotEmpty && c.name == name),
        orElse: () => fallback,
      );
    } catch (_) { return fallback; }
  }

  Future<List<CompanyInfo>> getCompanies() async {
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/companies"), headers: _authHeadersOptionalCompany()));
    if (res.statusCode == 403) return [];
    if (res.statusCode != 200) throw Exception("Failed to fetch companies: ${res.statusCode} ${res.body}");
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (map["companies"] as List?) ?? [];
    return list.map((c) => CompanyInfo.fromJson(Map<String, dynamic>.from(c))).toList();
  }

  // ---------- products ----------
  Future<List<Product>> getProducts() async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/products"), headers: headers));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as List;
      return data.map((e) => Product.fromJson(e)).toList();
    }
    throw Exception("Failed to load products: ${res.statusCode} ${res.body}");
  }

  Future<void> createProduct(Product product) async {
    _validateCompanySelected();
    final body = product.toJson();
    final v = body['product_id'];
    if (v == null || (v is String && v.trim().isEmpty)) body.remove('product_id');
    final res = await _guarded(() => http.post(Uri.parse("$baseUrl/products"), headers: headers, body: jsonEncode(body)));
    if (res.statusCode != 201 && res.statusCode != 200) throw Exception("Failed to create product: ${res.statusCode} ${res.body}");
  }

  Future<void> updateProduct(String productId, Product product) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.put(Uri.parse("$baseUrl/products/$productId"), headers: headers, body: jsonEncode(product.toJson())));
    if (res.statusCode != 200) throw Exception("Failed to update product: ${res.statusCode} ${res.body}");
  }

  Future<void> deleteProduct(String productId) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.delete(Uri.parse("$baseUrl/products/$productId"), headers: headers));
    if (res.statusCode != 200) throw Exception("Failed to delete product: ${res.statusCode} ${res.body}");
  }

  // ---------- customers & vendors ----------
  Future<List<Map<String, dynamic>>> getCustomers() async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/customers"), headers: headers));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      if (data is List) return data.map((e) => Map<String, dynamic>.from(e)).toList();
      if (data is Map && data['customers'] is List) {
        return (data['customers'] as List).map((e) => Map<String, dynamic>.from(e)).toList();
      }
      return [];
    }
    throw Exception("Failed to load customers: ${res.statusCode} ${res.body}");
  }

  // NEW: quick-add customer
  Future<Map<String, dynamic>> createCustomer(Map<String, dynamic> payload) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.post(
      Uri.parse("$baseUrl/customers"),
      headers: headers,
      body: jsonEncode(payload),
    ));
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception("Create customer failed: ${res.statusCode} ${res.body}");
    }
    final map = jsonDecode(res.body);
    if (map is Map<String, dynamic>) return Map<String, dynamic>.from(map);
    return {};
  }

  Future<List<Map<String, dynamic>>> getVendors({String? q, int limit = 50, int skip = 0}) async {
    _validateCompanySelected();
    final qp = <String, String>{ 'limit': '$limit', 'skip': '$skip' };
    if (q != null && q.trim().isNotEmpty) qp['q'] = q.trim();
    final uri = Uri.parse("$baseUrl/vendors").replace(queryParameters: qp);
    final res = await _guarded(() => http.get(uri, headers: headers));
    if (res.statusCode != 200) throw Exception("Failed to list vendors: ${res.statusCode} ${res.body}");
    final map = jsonDecode(res.body);
    if (map is List) return map.map<Map<String,dynamic>>((e)=>Map<String,dynamic>.from(e)).toList();
    if (map is Map && map['items'] is List) return (map['items'] as List).map((e)=>Map<String,dynamic>.from(e)).toList();
    return [];
  }

  Future<Map<String, dynamic>> createVendor(Map<String, dynamic> payload) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.post(Uri.parse("$baseUrl/vendors"), headers: headers, body: jsonEncode(payload)));
    if (res.statusCode != 201 && res.statusCode != 200) throw Exception("Create vendor failed: ${res.statusCode} ${res.body}");
    return Map<String,dynamic>.from(jsonDecode(res.body));
  }

  Future<Map<String, dynamic>> updateVendor(String vendorIdOrDbId, Map<String, dynamic> payload) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.put(Uri.parse("$baseUrl/vendors/$vendorIdOrDbId"), headers: headers, body: jsonEncode(payload)));
    if (res.statusCode != 200) throw Exception("Update vendor failed: ${res.statusCode} ${res.body}");
    return Map<String,dynamic>.from(jsonDecode(res.body));
  }

  Future<void> deleteVendor(String vendorIdOrDbId) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.delete(Uri.parse("$baseUrl/vendors/$vendorIdOrDbId"), headers: headers));
    if (res.statusCode != 200) throw Exception("Delete vendor failed: ${res.statusCode} ${res.body}");
  }

  // ---------- sales ----------
  Future<List<Map<String, dynamic>>> getSales() async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/sales"), headers: headers));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as List;
      return data.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    throw Exception("Failed to load sales: ${res.statusCode} ${res.body}");
  }

  Future<void> createSale({
    required String invoiceNumber,
    required DateTime saleDate,
    required List<Map<String, dynamic>> items,
    required String companyName,
    double? totalAmount,
    double? totalGst,
    String? customerId,
  }) async {
    _validateCompanySelected();
    if (items.isEmpty) throw Exception("Cannot create sale with no items.");
    final salePayload = {
      "invoice_number": invoiceNumber,
      "sale_date": saleDate.toIso8601String(),
      "company_name": companyName,
      "total_amount": totalAmount ?? 0,
      "total_gst": totalGst ?? 0,
      if (customerId != null && customerId.isNotEmpty) "cust_vendor_id": customerId,
    };
    final res = await _guarded(() => http.post(
      Uri.parse("$baseUrl/sales"),
      headers: headers,
      body: jsonEncode({"sale": salePayload, "items": items}),
    ));
    if (res.statusCode != 201 && res.statusCode != 200) throw Exception("Failed to create sale: ${res.statusCode} ${res.body}");
  }

  Future<void> deleteSale(String saleId) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.delete(Uri.parse("$baseUrl/sales/$saleId"), headers: headers));
    if (res.statusCode != 200) throw Exception("Failed to delete sale: ${res.statusCode} ${res.body}");
  }

  Future<Map<String, dynamic>> getSaleDetails(String saleId) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/sales/$saleId"), headers: headers));
    if (res.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(res.body));
    throw Exception("Failed to load sale details: ${res.statusCode} ${res.body}");
  }

  Future<void> updateSale({required String saleId, required String invoiceNumber, required DateTime saleDate, required List<Map<String, dynamic>> items}) async {
    _validateCompanySelected();
    if (items.isEmpty) throw Exception("Cannot update sale with no items.");
    final res = await _guarded(() => http.put(
      Uri.parse("$baseUrl/sales/$saleId"),
      headers: headers,
      body: jsonEncode({"sale": {"invoice_number": invoiceNumber, "sale_date": saleDate.toIso8601String()}, "items": items}),
    ));
    if (res.statusCode != 200) throw Exception("Failed to update sale: ${res.statusCode} ${res.body}");
  }

  Future<Map<String, dynamic>> getSalesSummary() async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/sales/summary"), headers: headers));
    if (res.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(res.body));
    throw Exception("Failed to load sales summary: ${res.statusCode} ${res.body}");
  }

  Future<List<Map<String, dynamic>>> getSaleItems(String saleId) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/sales/$saleId/items"), headers: headers));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as List;
      return data.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    throw Exception("Failed to load sale items: ${res.statusCode} ${res.body}");
  }

  // ---------- purchases ----------
  Future<List<Map<String, dynamic>>> getPurchases() async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/purchases"), headers: headers));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as List;
      return data.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    throw Exception("Failed to load purchases: ${res.statusCode} ${res.body}");
  }

  Future<Map<String, dynamic>> createPurchase({
    required String invoiceNumber,
    required DateTime purchaseDate,
    required List<Map<String, dynamic>> items,
    required String companyName,
    double? totalAmount,
    double? totalGst,
    String? vendorId,
  }) async {
    _validateCompanySelected();
    final purchasePayload = {
      "invoice_number": invoiceNumber,
      "purchase_date": purchaseDate.toIso8601String(),
      "company_name": companyName,
      "total_amount": totalAmount ?? 0,
      "total_gst": totalGst ?? 0,
      if (vendorId != null && vendorId.isNotEmpty) "vendor_id": vendorId,
    };
    final res = await _guarded(() => http.post(
      Uri.parse("$baseUrl/purchases"),
      headers: headers,
      body: jsonEncode({"purchase": purchasePayload, "items": items}),
    ));
    if (res.statusCode != 201 && res.statusCode != 200) throw Exception("Failed to create purchase: ${res.statusCode} ${res.body}");
    final map = jsonDecode(res.body);
    if (map is Map<String, dynamic>) return Map<String, dynamic>.from(map['purchase'] ?? map);
    return {};
  }

  Future<Map<String, dynamic>> getPurchaseDetails(String purchaseId) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/purchases/$purchaseId"), headers: headers));
    if (res.statusCode != 200) throw Exception("Failed to load purchase details: ${res.statusCode} ${res.body}");
    final map = jsonDecode(res.body);
    if (map is Map<String, dynamic>) return Map<String, dynamic>.from(map);
    return {};
  }
  // ---------- payments ----------
  Future<void> recordCashPayment({
    required String billType, // 'sale' or 'purchase'
    required String billId,
    required double amount,
    String? notes,
  }) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.post(
      Uri.parse("$baseUrl/payments"),
      headers: headers,
      body: jsonEncode({"bill_type": billType, "bill_id": billId, "amount": amount, if (notes != null) "notes": notes}),
    ));
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception("Failed to record cash payment: ${res.statusCode} ${res.body}");
    }
  }
  // ---------- bill-transactions ----------
  Future<void> createBillToBillViaDedicatedApi({
    required DateTime date,
    required String targetBillType,
    required String targetBillId,
    required List<Map<String, dynamic>> sources,
    required double totalAmount,
    String? notes,
  }) async {
    _validateCompanySelected();
    final txnType = targetBillType == 'sale' ? 'purchase_to_sale' : 'sale_to_purchase';
    final allocations = sources.map((s) => {
      'source_bill_id': s['bill_id'].toString(),
      'source_bill_type': s['bill_type'].toString(),
      'target_bill_id': targetBillId,
      'target_bill_type': targetBillType,
      'adjusted_amount': (s['applied_amount'] as num).toDouble(),
      'notes': '',
    }).toList();
    final body = {
      'inter_trans_id': const Uuid().v4(),
      'txn_type': txnType,
      'date': date.toIso8601String(),
      'payment_mode': 'cash',
      'total_amount': totalAmount,
      'notes': notes ?? '',
      'allocations': allocations,
    };
    final res = await _guarded(() => http.post(Uri.parse("$baseUrl/bill-transactions"), headers: headers, body: jsonEncode(body)));
    if (res.statusCode != 201 && res.statusCode != 200) throw Exception("Failed to create bill-to-bill: ${res.statusCode} ${res.body}");
  }

  Future<List<Map<String, dynamic>>> listBillTransactions() async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/bill-transactions"), headers: headers));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as List;
      return data.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    throw Exception("Failed to list bill-transactions: ${res.statusCode} ${res.body}");
  }

  Future<Map<String, dynamic>> getBillTransaction(String transactionId) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/bill-transactions/$transactionId"), headers: headers));
    if (res.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(res.body));
    throw Exception("Failed to get bill-transaction: ${res.statusCode} ${res.body}");
  }

  Future<void> updateBillTransaction(String transactionId, Map<String, dynamic> payload) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.put(Uri.parse("$baseUrl/bill-transactions/$transactionId"), headers: headers, body: jsonEncode(payload)));
    if (res.statusCode != 200) throw Exception("Failed to update bill-transaction: ${res.statusCode} ${res.body}");
  }

  Future<Map<String, dynamic>> getBillTransactionsSummary({Map<String, String>? queryParams}) async {
    _validateCompanySelected();
    var url = "$baseUrl/bill-transactions/summary";
    if (queryParams != null && queryParams.isNotEmpty) {
      final qs = queryParams.entries.map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}').join('&');
      url = '$url?$qs';
    }
    final res = await _guarded(() => http.get(Uri.parse(url), headers: headers));
    if (res.statusCode == 200) return Map<String, dynamic>.from(jsonDecode(res.body));
    throw Exception("Failed to load bill-transactions summary: ${res.statusCode} ${res.body}");
  }

  Future<List<Map<String, dynamic>>> listOpenBills(String type) async {
    _validateCompanySelected();
    final res = await _guarded(() => http.get(Uri.parse("$baseUrl/bill-transactions/bills/$type/open"), headers: headers));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as List;
      return data.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    throw Exception("Failed to list open bills: ${res.statusCode} ${res.body}");
  }
  Future<Map<String, dynamic>> deletePayment(String allocationId) async {
  _validateCompanySelected();
  final res = await _guarded(() => http.delete(
    Uri.parse("$baseUrl/payments/$allocationId"),
    headers: headers,
  ));
  if (res.statusCode != 200) {
    throw Exception("Delete payment failed: ${res.statusCode} ${res.body}");
  }
  return Map<String, dynamic>.from(jsonDecode(res.body));
}
}
