import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/pick_sheet.dart';
import 'invoice_list_screen.dart';

class _Item {
  final desc = TextEditingController();
  final hsn = TextEditingController();
  final qty = TextEditingController(text: '1');
  final rate = TextEditingController();
  String unit = '';
  int get q => int.tryParse(qty.text.trim()) ?? 0;
  double get r => double.tryParse(rate.text.trim()) ?? 0;
  double get amount => round2(q * r);
  void dispose() { desc.dispose(); hsn.dispose(); qty.dispose(); rate.dispose(); }
}

/// Create (invoiceId == null) or amend an invoice. Same fields, GST rules and postings as the website.
class InvoiceFormScreen extends StatefulWidget {
  final int? invoiceId;
  const InvoiceFormScreen({super.key, this.invoiceId});
  @override
  State<InvoiceFormScreen> createState() => _InvoiceFormScreenState();
}

class _InvoiceFormScreenState extends State<InvoiceFormScreen> {
  Map<String, dynamic>? _init;
  bool _loading = true, _saving = false;
  String? _err;

  int _customerId = 0;
  String _customerName = '';
  final _no = TextEditingController();
  final _vehicle = TextEditingController();
  DateTime _date = DateTime.now();
  String _mode = 'cgst_sgst';
  int _salesAcc = 0;
  final List<_Item> _items = [];

  bool get _editing => widget.invoiceId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _no.dispose();
    _vehicle.dispose();
    for (final i in _items) { i.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final init = Map<String, dynamic>.from(await Api.get('sales/init') as Map);
      final units = (init['units'] as List).map((e) => '$e').toList();
      _init = init;
      _salesAcc = int.tryParse('${init['default_sales_account_id']}') ?? 0;
      if (_editing) {
        final d = Map<String, dynamic>.from(await Api.get('invoices/edit-data', query: {'id': '${widget.invoiceId}'}) as Map);
        _no.text = '${d['invoice_no']}';
        _vehicle.text = '${d['vehicle_no'] ?? ''}';
        _date = DateTime.tryParse('${d['invoice_date']}') ?? DateTime.now();
        _customerId = int.tryParse('${d['customer_id']}') ?? 0;
        _customerName = ((init['customers'] as List).firstWhere((c) => '${c['id']}' == '$_customerId', orElse: () => {'customer_name': ''}))['customer_name'];
        _mode = '${d['gst_mode']}';
        final sa = int.tryParse('${d['sales_account_id']}') ?? 0;
        if (sa > 0) _salesAcc = sa;
        for (final it in (d['items'] as List)) {
          final row = _Item();
          row.desc.text = '${it['item_description']}';
          row.hsn.text = '${it['hsn_code'] ?? ''}';
          row.qty.text = '${(double.tryParse('${it['qty']}') ?? 1).round()}';
          row.rate.text = '${dbl(it['rate'])}';
          row.unit = units.contains('${it['unit']}') ? '${it['unit']}' : (units.isNotEmpty ? units.first : '');
          _items.add(row);
        }
      } else {
        _no.text = '${init['next_invoice_no']}';
      }
      if (_items.isEmpty) _items.add(_Item()..unit = units.isNotEmpty ? units.first : '');
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  // ----- totals (same maths as the website) -----
  double get _sub => round2(_items.fold(0.0, (s, i) => s + i.amount));
  double get _sgstP => _mode == 'igst' ? 0 : dbl(_init!['gst']['sgst']);
  double get _cgstP => _mode == 'igst' ? 0 : dbl(_init!['gst']['cgst']);
  double get _igstP => _mode == 'igst' ? dbl(_init!['gst']['igst']) : 0;
  double get _sgst => round2(_sub * _sgstP / 100);
  double get _cgst => round2(_sub * _cgstP / 100);
  double get _igst => round2(_sub * _igstP / 100);
  double get _grand => (_sub + _sgst + _cgst + _igst).roundToDouble();

  Future<void> _pickCustomer() async {
    final r = await pickFromList(context, title: 'Select Customer', items: _init!['customers'], labelKey: 'customer_name');
    if (r != null) setState(() { _customerId = int.parse('${r['id']}'); _customerName = '${r['customer_name']}'; });
  }

  Future<void> _pickProduct(_Item row) async {
    final r = await pickFromList(context, title: 'Select Product', items: _init!['products'], labelKey: 'item_description', subKey: 'hsn_code');
    if (r == null) return;
    final units = (_init!['units'] as List).map((e) => '$e').toList();
    setState(() {
      row.desc.text = '${r['item_description']}';
      row.hsn.text = '${r['hsn_code'] ?? ''}';
      row.rate.text = '${dbl(r['rate'])}';
      if (units.contains('${r['unit']}')) row.unit = '${r['unit']}';
      if (row.q <= 0) row.qty.text = '1';
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    if (_customerId <= 0) { toast(context, 'Please select a customer.', error: true); return; }
    final items = _items.where((i) => i.desc.text.trim().isNotEmpty).toList();
    if (items.isEmpty) { toast(context, 'Please add at least one item.', error: true); return; }
    for (final i in items) {
      if (i.q <= 0) { toast(context, 'Quantity must be at least 1 for ${i.desc.text.trim()}.', error: true); return; }
    }
    setState(() => _saving = true);
    try {
      final res = await Api.post(
        'invoices',
        {
          'invoice_no': _no.text.trim(),
          'invoice_date': ymd(_date),
          'customer_id': _customerId,
          'vehicle_no': _vehicle.text.trim(),
          'gst_mode': _mode,
          'sales_account_id': _salesAcc,
          'items': items.map((i) => {'item_description': i.desc.text.trim(), 'hsn_code': i.hsn.text.trim(), 'qty': i.q, 'unit': i.unit, 'rate': i.r}).toList(),
        },
        query: _editing ? {'id': '${widget.invoiceId}'} : null,
      );
      if (!mounted) return;
      toast(context, '${res['message']}');
      if (_editing) {
        Navigator.pop(context, true);
      } else {
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => InvoiceDetailScreen(id: int.parse('${res['id']}'))));
      }
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _tot(String l, double v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w400, fontSize: bold ? 16 : 14)),
          Text(inr(v), style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500, fontSize: bold ? 16 : 14)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final title = _editing ? 'Amend Invoice' : 'Issue Tax Invoice';
    if (_loading) return Scaffold(appBar: AppBar(title: Text(title)), body: const Center(child: CircularProgressIndicator()));
    if (_err != null) return Scaffold(appBar: AppBar(title: Text(title)), body: Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(_err!))));
    final units = (_init!['units'] as List).map((e) => '$e').toList();
    final salesAccts = (_init!['sales_accounts'] as List);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          InkWell(
            onTap: _pickCustomer,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Select Customer *', suffixIcon: Icon(Icons.arrow_drop_down)),
              child: Text(_customerName.isEmpty ? '-- Choose Customer --' : _customerName),
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: _no, decoration: const InputDecoration(labelText: 'Invoice Number')),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            child: InputDecorator(decoration: const InputDecoration(labelText: 'Invoice Date', suffixIcon: Icon(Icons.calendar_today, size: 18)), child: Text(dmy(ymd(_date)))),
          ),
          const SizedBox(height: 12),
          TextField(controller: _vehicle, decoration: const InputDecoration(labelText: 'Transport / Vehicle No.', hintText: 'e.g. TN-00-AB-0000')),
          if (salesAccts.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: salesAccts.any((a) => int.tryParse('${a['id']}') == _salesAcc) ? _salesAcc : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Sales Account'),
              items: salesAccts.map<DropdownMenuItem<int>>((a) => DropdownMenuItem(value: int.parse('${a['id']}'), child: Text('[${a['account_code']}] ${a['account_name']}', overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) => setState(() => _salesAcc = v ?? 0),
            ),
          ],
        ]))),
        const Padding(padding: EdgeInsets.fromLTRB(4, 10, 4, 4), child: Text('Items', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
        for (int idx = 0; idx < _items.length; idx++) _itemCard(idx, units),
        OutlinedButton.icon(
          onPressed: () => setState(() => _items.add(_Item()..unit = units.isNotEmpty ? units.first : '')),
          icon: const Icon(Icons.add), label: const Text('Add Item'),
        ),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          DropdownButtonFormField<String>(
            value: _mode,
            decoration: const InputDecoration(labelText: 'GST Type'),
            items: const [
              DropdownMenuItem(value: 'cgst_sgst', child: Text('SGST + CGST (Default)')),
              DropdownMenuItem(value: 'igst', child: Text('IGST (Inter-state)')),
            ],
            onChanged: (v) => setState(() => _mode = v ?? 'cgst_sgst'),
          ),
          const SizedBox(height: 10),
          _tot('Sub Total', _sub),
          if (_mode != 'igst') _tot('SGST (${_sgstP.toStringAsFixed(2)}%)', _sgst),
          if (_mode != 'igst') _tot('CGST (${_cgstP.toStringAsFixed(2)}%)', _cgst),
          if (_mode == 'igst') _tot('IGST (${_igstP.toStringAsFixed(2)}%)', _igst),
          const Divider(),
          _tot('Grand Total', _grand, bold: true),
        ]))),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check),
          label: Text(_editing ? 'Save Amended Invoice' : 'Generate Invoice'),
        ),
        const SizedBox(height: 30),
      ]),
    );
  }

  Widget _itemCard(int idx, List<String> units) {
    final it = _items[idx];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text('Item ${idx + 1}', style: const TextStyle(fontWeight: FontWeight.w600))),
            TextButton.icon(onPressed: () => _pickProduct(it), icon: const Icon(Icons.inventory_2_outlined, size: 18), label: const Text('From Master')),
            if (_items.length > 1)
              IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.rose), onPressed: () => setState(() { _items.removeAt(idx).dispose(); })),
          ]),
          TextField(controller: it.desc, decoration: const InputDecoration(labelText: 'Product Description'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: it.hsn, decoration: const InputDecoration(labelText: 'HSN Code'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: it.qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty'), onChanged: (_) => setState(() {}))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: units.contains(it.unit) ? it.unit : null,
                decoration: const InputDecoration(labelText: 'Unit'),
                items: units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                onChanged: (v) => setState(() => it.unit = v ?? ''),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: it.rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Rate (₹)'), onChanged: (_) => setState(() {}))),
          ]),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: Text('Amount: ${inr(it.amount)}', style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      ),
    );
  }
}
