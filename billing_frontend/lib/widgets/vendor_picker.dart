import 'package:flutter/material.dart';
import '../services/api_service.dart';

class VendorPicker extends StatefulWidget {
  final ApiService api;
  final String? initialVendorId;                 // optional preselected vendor_id
  final ValueChanged<String?> onChanged;         // returns vendor_id (or null)
  final String label;
  final bool isRequired;

  const VendorPicker({
    super.key,
    required this.api,
    required this.onChanged,
    this.initialVendorId,
    this.label = 'Vendor',
    this.isRequired = true,
  });

  @override
  State<VendorPicker> createState() => _VendorPickerState();
}

class _VendorPickerState extends State<VendorPicker> {
  List<Map<String, dynamic>> _vendors = [];
  String? _selectedVendorId;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedVendorId = widget.initialVendorId;
    _loadVendors();
  }

  Future<void> _loadVendors() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.api.getVendors(limit: 200);
      // force all vendor_ids to string
      for (final v in items) {
        v['vendor_id'] = (v['vendor_id'] ?? v['_id'] ?? '').toString();
      }

      // if initial id isn’t in list, clear it to avoid Dropdown “value not in items” error
      final ids = items.map((e) => e['vendor_id'] as String).toSet();
      if (_selectedVendorId != null && !ids.contains(_selectedVendorId)) {
        _selectedVendorId = null;
      }

      setState(() {
        _vendors = items;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to load vendors: $e';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return InputDecorator(
        decoration: InputDecoration(labelText: widget.label),
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    if (_error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: Theme.of(context).inputDecorationTheme.labelStyle),
          const SizedBox(height: 6),
          Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 6),
          ElevatedButton(onPressed: _loadVendors, child: const Text('Retry')),
        ],
      );
    }

    return DropdownButtonFormField<String>(
      value: _selectedVendorId,
      isExpanded: true,
      items: _vendors.map((v) {
        final vid = v['vendor_id'] as String;
        final name = (v['name'] ?? 'Vendor') as String;
        final code = vid.isNotEmpty ? ' ($vid)' : '';
        return DropdownMenuItem<String>(
          value: vid,
          child: Text('$name$code', overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: (val) {
        setState(() => _selectedVendorId = val);
        widget.onChanged(val);
      },
      validator: (val) {
        if (!widget.isRequired) return null;
        if (val == null || val.isEmpty) return 'Select ${widget.label.toLowerCase()}';
        return null;
      },
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: IconButton(
          onPressed: _loadVendors,
          tooltip: 'Reload',
          icon: const Icon(Icons.refresh),
        ),
      ),
    );
  }
}
