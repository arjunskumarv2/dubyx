import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../models/customer.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import 'package:iconsax/iconsax.dart';
import 'package:url_launcher/url_launcher.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _api = ApiService();
  List<Customer> _customers = [];
  bool _loading = true;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      // Approved customers plus the ones this salesman added that are
      // waiting for (or were refused) supervisor approval
      final data = await _api.get('/customers', params: {'includePending': 'true'});
      setState(() {
        _customers = (data as List).map((c) => Customer.fromJson(c)).toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  List<Customer> get _filtered => _search.isEmpty
    ? _customers
    : _customers.where((c) =>
        c.shopName.toLowerCase().contains(_search.toLowerCase()) ||
        (c.arabicShopName ?? '').contains(_search) ||
        c.ownerName.toLowerCase().contains(_search.toLowerCase()) ||
        c.phone.contains(_search)).toList();

  int get _pendingCount => _customers.where((c) => c.isPending).length;

  void _showCreateModal({Customer? existing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CreateCustomerSheet(
        existing: existing,
        onCreated: (saved) {
          _load();
          Navigator.pop(ctx);
          final pending = saved['approvalStatus'] == 'PENDING';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(pending
              ? 'Sent to your supervisor for approval. You can take orders once it is approved.'
              : (existing == null ? 'Customer added' : 'Customer updated')),
            backgroundColor: pending ? AppTheme.warning : AppTheme.success,
            duration: const Duration(seconds: 4),
          ));
        },
        api: _api,
      ),
    );
  }

  void _showRejected(Customer c) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${c.shopName} was not approved'),
        content: Text(
          'Supervisor\'s reason:\n${c.rejectionReason ?? 'No reason given'}\n\nCorrect the details and send it again for approval.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton(
            onPressed: () { Navigator.pop(ctx); _showCreateModal(existing: c); },
            child: const Text('Edit & resubmit'),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(Customer c) {
    if (c.isApproved) return const SizedBox.shrink();
    final color = c.isPending ? AppTheme.warning : AppTheme.error;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(c.isPending ? Iconsax.clock : Iconsax.close_circle, size: 11, color: color),
        const SizedBox(width: 4),
        Text(c.isPending ? 'Waiting for approval' : 'Rejected · tap to fix',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Customers')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateModal,
        backgroundColor: AppTheme.primary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add Customer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: Column(children: [
        if (_pendingCount > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Icon(Iconsax.clock, size: 18, color: AppTheme.warning),
              const SizedBox(width: 10),
              Expanded(child: Text(
                '$_pendingCount customer${_pendingCount == 1 ? '' : 's'} waiting for supervisor approval',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              )),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: const InputDecoration(
              hintText: 'Search customers...',
              prefixIcon: Icon(Icons.search, size: 18, color: AppTheme.textGray),
            ),
          ),
        ),
        Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : RefreshIndicator(
            onRefresh: _load,
            color: AppTheme.primary,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              itemCount: _filtered.length,
              itemBuilder: (ctx, i) {
                final c = _filtered[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                  onTap: c.isRejected ? () => _showRejected(c) : null,
                  child: Opacity(
                  opacity: c.isApproved ? 1 : 0.85,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Container(
                        width: 44, height: 44,
                        decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                        child: Center(child: Text(c.shopName[0].toUpperCase(), style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800, fontSize: 18))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.shopName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                        if (c.arabicShopName != null && c.arabicShopName!.isNotEmpty)
                          Text(c.arabicShopName!, style: const TextStyle(fontFamily: 'Segoe UI', fontSize: 13, color: AppTheme.textGray), textDirection: TextDirection.rtl),
                        Text(c.ownerName, style: const TextStyle(color: AppTheme.textGray, fontSize: 12)),
                        Row(children: [
                          const Icon(Iconsax.location, size: 11, color: AppTheme.textGray),
                          const SizedBox(width: 2),
                          Flexible(child: Text('${c.area}${c.route != null ? ' • ${c.route}' : ''}', style: const TextStyle(color: AppTheme.textGray, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        ]),
                        if (c.vatNumber != null && c.vatNumber!.isNotEmpty)
                          Text('VAT ${c.vatNumber}', style: const TextStyle(color: AppTheme.textGray, fontSize: 11)),
                        _statusChip(c),
                      ])),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        IconButton(
                          onPressed: () => launchUrl(Uri.parse('tel:${c.phone}')),
                          icon: const Icon(Iconsax.call, size: 18, color: AppTheme.primary),
                          visualDensity: VisualDensity.compact,
                        ),
                        Text('SAR ${c.creditLimit.toStringAsFixed(0)}', style: const TextStyle(fontSize: 10, color: AppTheme.textGray)),
                        const Text('Credit', style: TextStyle(fontSize: 9, color: AppTheme.textGray)),
                      ]),
                    ]),
                  ),
                  ),
                  ),
                );
              },
            ),
          )),
      ]),
    );
  }
}

class _CreateCustomerSheet extends StatefulWidget {
  final void Function(Map<String, dynamic> saved) onCreated;
  final ApiService api;
  final Customer? existing;
  const _CreateCustomerSheet({required this.onCreated, required this.api, this.existing});

  @override
  State<_CreateCustomerSheet> createState() => _CreateCustomerSheetState();
}

class _CreateCustomerSheetState extends State<_CreateCustomerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameCtrl = TextEditingController();
  final _arabicShopCtrl = TextEditingController();
  final _ownerCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _routeCtrl = TextEditingController();
  final _creditCtrl = TextEditingController(text: '0');
  final _vatCtrl = TextEditingController();
  final _crCtrl = TextEditingController();
  bool _saving = false;
  bool _translating = false;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    if (c != null) {
      _shopNameCtrl.text = c.shopName;
      _arabicShopCtrl.text = c.arabicShopName ?? '';
      _ownerCtrl.text = c.ownerName;
      _phoneCtrl.text = c.phone;
      _emailCtrl.text = c.email ?? '';
      _addressCtrl.text = c.address;
      _areaCtrl.text = c.area;
      _routeCtrl.text = c.route ?? '';
      _creditCtrl.text = c.creditLimit.toStringAsFixed(0);
      _vatCtrl.text = c.vatNumber ?? '';
      _crCtrl.text = c.crNumber ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [_shopNameCtrl, _arabicShopCtrl, _ownerCtrl, _phoneCtrl, _emailCtrl, _addressCtrl, _areaCtrl, _routeCtrl, _creditCtrl, _vatCtrl, _crCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Saudi VAT number: 15 digits, starting and ending with 3. Optional —
  /// a shop without one gets a simplified tax invoice.
  String? _validateVat(String? v) {
    final s = (v ?? '').replaceAll(' ', '');
    if (s.isEmpty) return null;
    return RegExp(r'^3\d{13}3$').hasMatch(s) ? null : '15 digits, starts and ends with 3';
  }

  String? _validateCr(String? v) {
    final s = (v ?? '').replaceAll(' ', '');
    if (s.isEmpty) return null;
    return RegExp(r'^\d{10}$').hasMatch(s) ? null : 'CR number is 10 digits';
  }

  String? _validatePhone(String? v) {
    final s = (v ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (s.isEmpty) return 'Required';
    return RegExp(r'^(\+?966|0)?5\d{8}$').hasMatch(s) ? null : 'Saudi mobile, e.g. 05XXXXXXXX';
  }

  Future<void> _autoTranslate() async {
    final text = _shopNameCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _translating = true);
    try {
      final uri = Uri.parse(
        'https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=ar&dt=t&q=${Uri.encodeComponent(text)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body);
        final translated = (json[0] as List).map((part) => part[0] as String).join('');
        setState(() => _arabicShopCtrl.text = translated);
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Translation failed'), backgroundColor: AppTheme.error));
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'shopName': _shopNameCtrl.text.trim(),
        'arabicShopName': _arabicShopCtrl.text.trim().isEmpty ? null : _arabicShopCtrl.text.trim(),
        'ownerName': _ownerCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'email': _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'area': _areaCtrl.text.trim(),
        'route': _routeCtrl.text.trim().isEmpty ? null : _routeCtrl.text.trim(),
        'creditLimit': double.tryParse(_creditCtrl.text) ?? 0,
        'vatNumber': _vatCtrl.text.replaceAll(' ', '').isEmpty ? null : _vatCtrl.text.replaceAll(' ', ''),
        'crNumber': _crCtrl.text.replaceAll(' ', '').isEmpty ? null : _crCtrl.text.replaceAll(' ', ''),
      };
      final saved = widget.existing == null
        ? await widget.api.post('/customers', body)
        : await widget.api.put('/customers/${widget.existing!.id}', body);
      widget.onCreated(Map<String, dynamic>.from(saved as Map));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppTheme.error));
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(color: AppTheme.primary, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            child: Row(children: [
              const Icon(Iconsax.shop_add, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(widget.existing == null ? 'Add New Customer' : 'Edit & Resubmit', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16))),
              IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context), visualDensity: VisualDensity.compact),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

                  // Shop name + Arabic
                  _label('Shop Name *'),
                  TextFormField(
                    controller: _shopNameCtrl,
                    decoration: _inputDecor('Al Noor Trading'),
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 10),
                  _label('Arabic Shop Name (اسم المحل)'),
                  Row(children: [
                    Expanded(child: TextFormField(
                      controller: _arabicShopCtrl,
                      decoration: _inputDecor('اسم المحل بالعربية'),
                      textDirection: TextDirection.rtl,
                    )),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _translating ? null : _autoTranslate,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.gold,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _translating
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(Icons.translate, color: Colors.white, size: 16),
                              Text('Auto', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)),
                            ]),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),

                  _label('Owner Name *'),
                  TextFormField(
                    controller: _ownerCtrl,
                    decoration: _inputDecor('Owner full name'),
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 10),

                  Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _label('Phone *'),
                      TextFormField(
                        controller: _phoneCtrl,
                        decoration: _inputDecor('05XXXXXXXX'),
                        keyboardType: TextInputType.phone,
                        validator: _validatePhone,
                      ),
                    ])),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _label('Email'),
                      TextFormField(
                        controller: _emailCtrl,
                        decoration: _inputDecor('email@shop.com'),
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ])),
                  ]),
                  const SizedBox(height: 10),

                  _label('Address *'),
                  TextFormField(
                    controller: _addressCtrl,
                    decoration: _inputDecor('Street, Building, Zone'),
                    validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 10),

                  Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _label('Area *'),
                      TextFormField(
                        controller: _areaCtrl,
                        decoration: _inputDecor('e.g. Industrial Area'),
                        validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                      ),
                    ])),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _label('Route'),
                      TextFormField(
                        controller: _routeCtrl,
                        decoration: _inputDecor('Route name'),
                      ),
                    ])),
                  ]),
                  const SizedBox(height: 10),

                  _label('VAT Number (الرقم الضريبي)'),
                  TextFormField(
                    controller: _vatCtrl,
                    decoration: _inputDecor('3XXXXXXXXXXXXX3').copyWith(
                      helperText: 'Leave empty if the shop is not VAT registered',
                      helperStyle: const TextStyle(fontSize: 10),
                      counterText: '',
                    ),
                    keyboardType: TextInputType.number,
                    maxLength: 15,
                    validator: _validateVat,
                  ),
                  const SizedBox(height: 10),

                  _label('CR Number (السجل التجاري)'),
                  TextFormField(
                    controller: _crCtrl,
                    decoration: _inputDecor('10 digits').copyWith(counterText: ''),
                    keyboardType: TextInputType.number,
                    maxLength: 10,
                    validator: _validateCr,
                  ),
                  const SizedBox(height: 10),

                  _label('Credit Limit (SAR)'),
                  TextFormField(
                    controller: _creditCtrl,
                    decoration: _inputDecor('0'),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.save_outlined, size: 18),
                      label: Text(_saving ? 'Saving...' : (widget.existing == null ? 'Save Customer' : 'Send for Approval')),
                      style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  SizedBox(height: 8 + MediaQuery.of(context).padding.bottom),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textGray)),
  );

  InputDecoration _inputDecor(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: AppTheme.background,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    isDense: true,
  );
}
