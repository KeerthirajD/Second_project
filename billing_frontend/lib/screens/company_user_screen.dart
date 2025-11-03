import 'package:flutter/material.dart';
import '../services/api_service.dart';
class CompanyUserScreen extends StatefulWidget {
  final ApiService api;
  const CompanyUserScreen({super.key, required this.api});
  @override
  State<CompanyUserScreen> createState() => _CompanyUserScreenState();
}
class _CompanyUserScreenState extends State<CompanyUserScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  Future<void> _loadUsers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await widget.api.getCompanyUsers();
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
      print("Error loading company users: $e");
    }
  }
  Future<void> _refreshUsers() async {
    await _loadUsers();
  }
  void _navigateToCreateUser() async {
    final result = await Navigator.pushNamed(context, '/createCompanyUser');
    if (result == true) {
      _refreshUsers();
    }
  }
  void _navigateToDashboard() {
    Navigator.pushReplacementNamed(context, '/dashboard');
  }
  @override
  void initState() {
    super.initState();
    _loadUsers();
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Company Users"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshUsers,
            tooltip: 'Refresh',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _navigateToCreateUser,
        child: const Icon(Icons.add),
        tooltip: 'Add New User',
      ),
      body: _buildBody(),
    );
  }
  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Failed to load users',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _refreshUsers,
              child: const Text('Try Again'),
            ),
          ],
        ),
      );
    }
    if (widget.api.companyUsers.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.people_outline, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text(
              'No users found',
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            const Text(
              'Add your first company user to get started',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _navigateToCreateUser,
              child: const Text('Add User'),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refreshUsers,
      child: ListView.separated(
        itemCount: widget.api.companyUsers.length,
        separatorBuilder: (_, __) => const Divider(),
        itemBuilder: (context, index) {
          final user = widget.api.companyUsers[index];
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.green,
              child: Text(
                user['name']?.toString().substring(0, 1).toUpperCase() ?? 'U',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            title: Text(user['name'] ?? 'No Name'),
            subtitle: Text(user['email'] ?? 'No Email'),
            trailing: Chip(
              label: Text(
                (user['role'] ?? 'staff').toString().toUpperCase(),
                style: const TextStyle(fontSize: 12, color: Colors.white),
              ),
              backgroundColor: _getRoleColor(user['role']),
            ),
            onTap: _navigateToDashboard, // Navigate to dashboard when tapped
          );
        },
      ),
    );
  }
  Color _getRoleColor(String? role) {
    switch (role?.toLowerCase()) {
      case 'admin':
        return Colors.red;
      case 'manager':
        return Colors.orange;
      case 'staff':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}