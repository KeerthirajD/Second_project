// lib/main.dart
import 'package:flutter/material.dart';
import 'services/api_service.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/sale_bill_screen.dart';
import 'screens/sales_list_screen.dart';
import 'screens/company_select_screen.dart';
import 'screens/company_create_screen.dart';
import 'widgets/sidebar.dart';
import 'screens/company_user_screen.dart';
import 'screens/company_user_create.dart';
import 'screens/edit_sale_screen.dart';
import 'screens/purchase_bill_screen.dart';
import 'screens/product_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BillingApp());
}

class BillingApp extends StatefulWidget {
  const BillingApp({super.key});
  @override
  State<BillingApp> createState() => _BillingAppState();
}

class _BillingAppState extends State<BillingApp> {
  final ApiService api = ApiService();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await api.loadToken();
    api.setUseBillTransactionsApi(false); // 🔹 disabled since we dropped allocate-to-bill
    if (api.isLoggedIn && api.userRole == "admin") {
      try {
        final comps = await api.getCompanies();
        if (comps.isNotEmpty) {
          api.setCompanies(comps);
          if ((api.selectedCompanyId == null || api.selectedCompanyId!.isEmpty) && comps.length == 1) {
            await api.setCompanyAndSave(comps.first.id, comps.first.name);
          }
        }
      } catch (e) {
        print("Failed to preload companies: $e");
      }
    }
    setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Billing Manager',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      initialRoute: '/',
      home: _getHomeScreen(),
      onGenerateRoute: (settings) {
        final name = settings.name ?? '/';
        switch (name) {
          case '/':
            return MaterialPageRoute(builder: (_) => _getHomeScreen());
          case '/login':
            return MaterialPageRoute(builder: (_) => LoginScreen(api: api));
          case '/register':
            return MaterialPageRoute(builder: (_) => RegisterScreen(api: api));
          case '/companyselect':
            return MaterialPageRoute(builder: (_) => CompanySelectScreen(api: api));
          case '/companycreate':
            return MaterialPageRoute(builder: (_) => CompanyCreateScreen(api: api));
          case '/companyUserLogin':
            return MaterialPageRoute(builder: (_) => CompanyUserScreen(api: api));
          case '/createCompanyUser':
            return MaterialPageRoute(builder: (_) => CompanyUserCreateScreen(api: api));
          case '/companyUsers':
            return MaterialPageRoute(builder: (_) => Shell(api: api, child: CompanyUserScreen(api: api)));
          case '/dashboard':
            return MaterialPageRoute(builder: (_) => Shell(api: api, child: DashboardScreen(api: api)));
          case '/saleBill':
            return MaterialPageRoute(builder: (_) => Shell(api: api, child: SaleBillScreen(api: api)));
          case '/salesList':
          case '/sales':
            return MaterialPageRoute(builder: (_) => Shell(api: api, child: SalesListScreen(api: api)));
          case '/sale_edit':
            final args = settings.arguments as Map<String, String>?;
            final saleId = args?['saleId'] ?? '';
            return MaterialPageRoute(builder: (_) => EditSaleScreen(api: api, saleId: saleId));
          case '/purchaseBill':
            return MaterialPageRoute(builder: (_) => Shell(api: api, child: PurchaseBillScreen(api: api)));
          case '/products':
            return MaterialPageRoute(builder: (_) => Shell(api: api, child: ProductScreen(api: api)));
          default:
            return MaterialPageRoute(builder: (_) => _getHomeScreen());
        }
      },
      onUnknownRoute: (settings) =>
          MaterialPageRoute(builder: (context) => _getHomeScreen()),
    );
  }

  Widget _getHomeScreen() {
    if (!api.isLoggedIn) {
      return LoginScreen(api: api);
    }
    if (api.selectedCompanyId != null && api.selectedCompanyId!.isNotEmpty) {
      return Shell(api: api, child: DashboardScreen(api: api));
    }
    if (api.companies.isNotEmpty) {
      return CompanySelectScreen(api: api);
    } else {
      return CompanyCreateScreen(api: api);
    }
  }
}

class Shell extends StatelessWidget {
  final ApiService api;
  final Widget child;

  const Shell({super.key, required this.api, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Billing Manager')),
      drawer: SideBar(
        api: api,
        onItemSelected: (route) async {
          Navigator.pop(context);
          if (route.isEmpty) return;
          final normalizedRoute = route.startsWith('/') ? route : '/$route';
          if (normalizedRoute == '/logout') {
            await api.logout();
            if (context.mounted) {
              Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
            }
            return;
          }
          final currentRoute = ModalRoute.of(context)?.settings.name;
          if (currentRoute == normalizedRoute) return;
          if (context.mounted) {
            Navigator.pushReplacementNamed(context, normalizedRoute);
          }
        },
      ),
      body: child,
    );
  }
}
