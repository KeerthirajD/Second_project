import 'package:flutter/material.dart';
import '../services/api_service.dart';
class CompanyCreateScreen extends StatefulWidget {
  final ApiService api;
  const CompanyCreateScreen({super.key, required this.api});
  @override
  State<CompanyCreateScreen> createState() => _CompanyCreateScreenState();
}
class _CompanyCreateScreenState extends State<CompanyCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _gst = TextEditingController();
  final _address = TextEditingController();
  bool _loading = false;
  String? _error;
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Create once and use the returned CompanyInfo
      final created = await widget.api.createCompany(
        name: _name.text.trim(),
        gstNumber: _gst.text.trim(),
        address: _address.text.trim(),
      );
      // Debug: print what server returned (helps diagnosing Unknown/id issues)
      print("createCompany returned -> id: '${created.id}', name: '${created.name}'");
      // If server returned an id, persist it
      if (created.id.isNotEmpty) {
        await widget.api.setCompanyAndSave(created.id, created.name);
      } else {
        // Defensive: try to refresh authoritative list from server, then find by name
        try {
          final fresh = await widget.api.getCompanies();
          widget.api.setCompanies(fresh);
          final match = fresh.firstWhere(
            (c) => c.name == created.name || c.name.toLowerCase() == _name.text.trim().toLowerCase(),
            orElse: () => CompanyInfo(id: '', name: ''),
          );

          if (match.id.isNotEmpty) {
            await widget.api.setCompanyAndSave(match.id, match.name);
          } else {
            // Nothing found — surface an error so user (and you) notice the server didn't persist expected fields
            throw Exception("Company created but server did not return an ID; please refresh the app or check backend logs.");
          }
        } catch (e) {
          throw Exception("Company created but unable to confirm on server: $e");
        }
      }
      if (!mounted) return;
      // Navigate to selection page (use the same route name as main.dart)
      Navigator.pushReplacementNamed(context, '/companyselect');
    } catch (e) {
      setState(() => _error = e.toString());
      print("Company create error: $e");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
  @override
  void dispose() {
    _name.dispose();
    _gst.dispose();
    _address.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Create Company"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pushReplacementNamed(context, '/companyselect');
          },
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: "Company Name"),
                validator: (v) => v == null || v.trim().isEmpty ? "Required" : null,
              ),
              TextFormField(
                controller: _gst,
                decoration: const InputDecoration(labelText: "GST Number"),
                validator: (v) => v == null || v.trim().isEmpty ? "Required" : null,
              ),
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(labelText: "Address"),
                validator: (v) => v == null || v.trim().isEmpty ? "Required" : null,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text("Create Company"),
              )
            ],
          ),
        ),
      ),
    );
  }
}
