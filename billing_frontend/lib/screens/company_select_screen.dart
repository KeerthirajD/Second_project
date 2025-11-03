// lib/screens/company_select_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
class CompanySelectScreen extends StatelessWidget {
  final ApiService api;
  const CompanySelectScreen({super.key, required this.api});
  Future<void> _selectCompany(BuildContext context, CompanyInfo company) async {
    try {
      await api.setCompanyAndSave(company.id, company.name);
      await api.loadToken();

      if (context.mounted) {
        Navigator.pushReplacementNamed(context, '/dashboard');
      }
    } catch (e) {
      print("Error selecting company: $e");
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Failed to select company: $e")),
        );
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    final role = api.userRole ?? "user"; // "admin" or "companyUser"
    return Scaffold(
      appBar: AppBar(
        title: Text(
          role == "admin"
              ? "Select Company"          // Admins see this
              : "Choose Your Workspace",  // Company users see this
        ),
      ),
      body: api.companies.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text("No companies found"),
                  const SizedBox(height: 20),
                  if (role == "admin")
                    ElevatedButton(
                      onPressed: () {
                        Navigator.pushReplacementNamed(context, '/companycreate');
                      },
                      child: const Text("Create New Company"),
                    ),
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Expanded(
                    child: role == "admin"
                        ? ListView.separated(
                            itemCount: api.companies.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (_, index) {
                              final company = api.companies[index];
                              return ListTile(
                                leading: const Icon(Icons.business_sharp, color: Colors.green), // 🏢 admin
                                title: Text(company.name),
                                subtitle: Text("ID: ${company.id}"),
                                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                                onTap: () => _selectCompany(context, company),
                              );
                            },
                          )
                        : ListView.builder(
                            itemCount: api.companies.length,
                            itemBuilder: (_, index) {
                              final company = api.companies[index];
                              return ListTile(
                                leading: const Icon(Icons.person, color: Colors.green), // 👤 user
                                title: Text(company.name),
                                subtitle: const Text("Workspace Access"), // ✅ shown last for users
                                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                                onTap: () => _selectCompany(context, company),
                              );
                            },
                          ),
                  ),
                  if (role == "admin")
                    ElevatedButton(
                      onPressed: () {
                        Navigator.pushNamed(context, '/companycreate');
                      },
                      child: const Text("Create New Company"),
                    ),
                ],
              ),
            ),
    );
  }
}
