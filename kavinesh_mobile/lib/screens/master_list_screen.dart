import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';

class FieldDef {
  final String key, label;
  final bool required, number, multiline, password;
  final List<String>? options;
  const FieldDef(this.key, this.label, {this.required = false, this.number = false, this.multiline = false, this.password = false, this.options});
}

enum MasterKind { products, customers, suppliers, units, users }

class MasterConfig {
  final String route, title, singular, titleKey;
  final String Function(Map) subtitle;
  final List<FieldDef> fields;
  const MasterConfig(this.route, this.title, this.singular, this.titleKey, this.subtitle, this.fields);
}

final Map<MasterKind, MasterConfig> masterConfigs = {
  MasterKind.products: MasterConfig('products', 'Product Master', 'Product', 'item_description',
      (r) => 'HSN: ${r['hsn_code'] ?? '-'}  •  ${r['unit'] ?? ''}  •  ${inr(r['rate'])}', const [
    FieldDef('item_description', 'Item Description', required: true),
    FieldDef('hsn_code', 'HSN Code'),
    FieldDef('unit', 'Unit'),
    FieldDef('rate', 'Rate', number: true),
  ]),
  MasterKind.customers: MasterConfig('customers', 'Customer Master', 'Customer', 'customer_name',
      (r) => [r['gst_no'], r['phone']].where((e) => '${e ?? ''}'.isNotEmpty).join('  •  '), const [
    FieldDef('customer_name', 'Customer / Company Name', required: true),
    FieldDef('gst_no', 'GST No'),
    FieldDef('phone', 'Phone'),
    FieldDef('email', 'Email'),
    FieldDef('address', 'Address', multiline: true),
  ]),
  MasterKind.suppliers: MasterConfig('suppliers', 'Supplier Master', 'Supplier', 'supplier_name',
      (r) => [r['gst_no'], r['phone']].where((e) => '${e ?? ''}'.isNotEmpty).join('  •  '), const [
    FieldDef('supplier_name', 'Supplier Name', required: true),
    FieldDef('gst_no', 'GST No'),
    FieldDef('phone', 'Phone'),
    FieldDef('email', 'Email'),
    FieldDef('address', 'Address', multiline: true),
  ]),
  MasterKind.units: MasterConfig('units', 'Unit Master', 'Unit', 'unit_name',
      (r) => '${r['unit_description'] ?? ''}', const [
    FieldDef('unit_name', 'Unit Name', required: true),
    FieldDef('unit_description', 'Description'),
  ]),
  MasterKind.users: MasterConfig('users', 'User Master', 'User', 'full_name',
      (r) => '${r['username']}  •  ${r['role']}', const [
    FieldDef('full_name', 'Full Name', required: true),
    FieldDef('username', 'Username', required: true),
    FieldDef('password', 'Password (leave blank to keep)', password: true),
    FieldDef('role', 'Role', options: ['Staff', 'Admin']),
  ]),
};

class MasterListScreen extends StatefulWidget {
  final MasterKind kind;
  const MasterListScreen({super.key, required this.kind});
  @override
  State<MasterListScreen> createState() => _MasterListScreenState();
}

class _MasterListScreenState extends State<MasterListScreen> {
  late final MasterConfig cfg = masterConfigs[widget.kind]!;
  List _all = [];
  String _q = '';
  bool _loading = true;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _err = null; });
    try {
      final d = await Api.get(cfg.route);
      if (mounted) setState(() { _all = d as List; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  Future<void> _edit([Map? row]) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => MasterFormScreen(cfg: cfg, row: row)));
    if (saved == true) _load();
  }

  Future<void> _delete(Map r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${cfg.singular}?'),
        content: Text('${r[cfg.titleKey]}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete', style: TextStyle(color: AppColors.rose))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await Api.delete(cfg.route, int.parse('${r['id']}'));
      if (mounted) toast(context, res['message'] ?? 'Deleted');
      _load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = _all.where((r) => (r as Map).values.join(' ').toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(cfg.title)),
      floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.indigo, foregroundColor: Colors.white,
          onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text('Add ${cfg.singular}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(_err!)))
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: TextField(
                        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search', filled: true, fillColor: Colors.white),
                        onChanged: (v) => setState(() => _q = v)),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: list.isEmpty
                          ? ListView(children: const [Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No records found.')))])
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 90),
                              itemCount: list.length,
                              itemBuilder: (c, i) {
                                final r = list[i] as Map;
                                return Card(
                                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  child: ListTile(
                                    title: Text('${r[cfg.titleKey]}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                    subtitle: Text(cfg.subtitle(r)),
                                    onTap: () => _edit(r),
                                    trailing: IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.rose), onPressed: () => _delete(r)),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ]),
    );
  }
}

class MasterFormScreen extends StatefulWidget {
  final MasterConfig cfg;
  final Map? row;
  const MasterFormScreen({super.key, required this.cfg, this.row});
  @override
  State<MasterFormScreen> createState() => _MasterFormScreenState();
}

class _MasterFormScreenState extends State<MasterFormScreen> {
  final Map<String, TextEditingController> _c = {};
  final Map<String, String> _opt = {};
  bool _saving = false;
  String? _err;
  List<String> _units = [];

  @override
  void initState() {
    super.initState();
    for (final f in widget.cfg.fields) {
      final v = widget.row?[f.key];
      _c[f.key] = TextEditingController(text: f.password ? '' : (v == null ? '' : '$v'));
      if (f.options != null) _opt[f.key] = (v == null || '$v'.isEmpty) ? f.options!.first : '$v';
    }
    if (widget.cfg.route == 'products') {
      Api.get('units').then((d) {
        if (mounted) setState(() => _units = (d as List).map((e) => '${e['unit_name']}').toList());
      }).catchError((_) {});
    }
  }

  Future<void> _save() async {
    final body = <String, dynamic>{};
    for (final f in widget.cfg.fields) {
      body[f.key] = f.options != null ? _opt[f.key] : _c[f.key]!.text.trim();
      if (f.required && '${body[f.key]}'.isEmpty) {
        setState(() => _err = 'Please enter ${f.label}.');
        return;
      }
    }
    setState(() { _saving = true; _err = null; });
    try {
      final id = widget.row == null ? null : '${widget.row!['id']}';
      await Api.post(widget.cfg.route, body, query: id == null ? null : {'id': id});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.row != null;
    return Scaffold(
      appBar: AppBar(title: Text('${editing ? 'Edit' : 'Add'} ${widget.cfg.singular}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_err != null)
          Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(8)), child: Text(_err!)),
        for (final f in widget.cfg.fields)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: f.options != null
                ? DropdownButtonFormField<String>(
                    value: _opt[f.key], decoration: InputDecoration(labelText: f.label),
                    items: f.options!.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
                    onChanged: (v) => setState(() => _opt[f.key] = v!))
                : (f.key == 'unit' && _units.isNotEmpty)
                    ? DropdownButtonFormField<String>(
                        value: _units.contains(_c[f.key]!.text) ? _c[f.key]!.text : null,
                        decoration: InputDecoration(labelText: f.label),
                        items: _units.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
                        onChanged: (v) => _c[f.key]!.text = v ?? '')
                    : TextField(
                        controller: _c[f.key], obscureText: f.password, maxLines: f.multiline ? 3 : 1,
                        keyboardType: f.number ? const TextInputType.numberWithOptions(decimal: true) : null,
                        decoration: InputDecoration(labelText: f.label + (f.required ? ' *' : ''))),
          ),
        FilledButton(onPressed: _saving ? null : _save, child: Text(editing ? 'Update ${widget.cfg.singular}' : 'Save ${widget.cfg.singular}')),
      ]),
    );
  }
}
