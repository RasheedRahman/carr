import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_service.dart';

class DriverRatesScreen extends StatefulWidget {
  const DriverRatesScreen({super.key});

  @override
  State<DriverRatesScreen> createState() => _DriverRatesScreenState();
}

class _DriverRatesScreenState extends State<DriverRatesScreen> {
  final _localFields = <String, TextEditingController>{
    'base_fare': TextEditingController(),
    'per_km': TextEditingController(),
    'per_minute': TextEditingController(),
    'surge_max': TextEditingController(),
  };
  final _cityFields = <String, TextEditingController>{
    'base_fare': TextEditingController(),
    'per_km': TextEditingController(),
    'per_minute': TextEditingController(),
    'surge_max': TextEditingController(),
  };
  Map<String, dynamic>? _payload;
  bool _busy = false;
  bool _loading = true;
  String? _msg;
  bool _error = false;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (DriverApiService.token != null)
          'Authorization': 'Bearer ${DriverApiService.token}',
      };

  bool get _editable => _payload?['rates_editable'] == true;
  String get _category => (_payload?['vehicle_category'] as String?) ?? 'sedan';
  bool get isLocalOnly => _category == 'bike' || _category == 'auto';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [..._localFields.values, ..._cityFields.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? _entry(String rideType) {
    final card = (_payload?['rate_card'] as Map?)?.cast<String, dynamic>();
    final companyCard =
        (_payload?['company_rate_card'] as Map?)?.cast<String, dynamic>();
    final key = '${_category}_$rideType';
    if (_editable) {
      return (card?[key] as Map?)?.cast<String, dynamic>();
    }
    return (companyCard?[key] as Map?)?.cast<String, dynamic>();
  }

  void _setFields(Map<String, TextEditingController> fields, String rideType) {
    final entry = _entry(rideType);
    final legacyPrefix = rideType == 'local' ? 'local' : 'city';
    for (final field in fields.entries) {
      final key = switch (field.key) {
        'base_fare' => 'rate_base_fare_$legacyPrefix',
        'per_km' => 'rate_per_km_$legacyPrefix',
        'per_minute' => 'rate_per_min_$legacyPrefix',
        'surge_max' => 'rate_surge_max_$legacyPrefix',
        _ => '',
      };
      final value = entry?[field.key] ?? _payload?[key];
      field.value.text = value == null
          ? ''
          : double.tryParse(value.toString())?.toString() ?? value.toString();
    }
  }

  Future<void> _load() async {
    try {
      final res = await http.get(
        Uri.parse('${DriverApiService.baseUrl}/drivers/me/rates'),
        headers: _headers,
      );
      if (res.statusCode == 200 && mounted) {
        final payload = (jsonDecode(res.body) as Map).cast<String, dynamic>();
        setState(() {
          _payload = payload;
          _setFields(_localFields, 'local');
          _setFields(_cityFields, 'city_to_city');
          _loading = false;
        });
      } else if (mounted) {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    Map<String, double> values(Map<String, TextEditingController> fields) => {
          for (final field in fields.entries)
            field.key: double.tryParse(field.value.text.trim()) ?? 0,
        };
    final local = values(_localFields);
    final city = values(_cityFields);
    final body = <String, dynamic>{
      'rates': {
        '${_category}_local': local,
        if (!isLocalOnly) '${_category}_city_to_city': city,
      },
      'rate_base_fare_local': local['base_fare'],
      'rate_per_km_local': local['per_km'],
      'rate_per_min_local': local['per_minute'],
      'rate_surge_max_local': local['surge_max'],
      'rate_base_fare_city': city['base_fare'],
      'rate_per_km_city': city['per_km'],
      'rate_per_min_city': city['per_minute'],
      'rate_surge_max_city': city['surge_max'],
    };
    try {
      final res = await http.patch(
        Uri.parse('${DriverApiService.baseUrl}/drivers/me/rates'),
        headers: _headers,
        body: jsonEncode(body),
      );
      if (!mounted) return;
      setState(() {
        _error = res.statusCode != 200;
        _msg = res.statusCode == 200
            ? 'Rates saved'
            : DriverApiService.errorDetail(
                res, 'Failed to save (${res.statusCode})');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _msg = 'Failed to save';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, TextEditingController controller) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            enabled: _editable,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              filled: !_editable,
              fillColor: _editable ? null : const Color(0xFFF3F4F6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, Map<String, TextEditingController> fields) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 12),
            Row(children: [
              _field('Base fare', fields['base_fare']!),
              const SizedBox(width: 8),
              _field('Per km', fields['per_km']!),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _field('Per minute', fields['per_minute']!),
              const SizedBox(width: 8),
              _field('Surge max', fields['surge_max']!),
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final managedBy = _payload?['managed_by'] ?? 'self';
    final companyName = _payload?['company_name'];
    return Scaffold(
      appBar: AppBar(title: const Text('My Rates')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: [
          if (!_editable) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFDBA74)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lock_outline, color: Color(0xFFEA580C)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Your rates are managed by ${companyName ?? 'your company'}. '
                      'Contact them to update pricing. These are the effective rates '
                      'for city-managed rides.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: Color(0xFF9A3412),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Effective for ${_category.toUpperCase()} rides. '
                'Leave values as-is to keep current effective rates.',
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
              ),
            ),
          _section('Local rides', _localFields),
          if (!isLocalOnly) _section('City to city', _cityFields),
          if (_editable)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(managedBy == 'self'
                        ? 'Save My Rates'
                        : 'Save My Rates'),
              ),
            ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _msg!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: _error ? Colors.red : Colors.green,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
