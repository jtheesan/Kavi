import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pick_sheet.dart';

class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});
  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  String? _err;
  String _mode = 'all';
  String _month = '', _prodMonth = '', _custMonth = '', _product = '';
  DateTime? _from, _to;
  int _cust = 0;
  String _custName = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _err = null; });
    try {
      final q = <String, String>{'filter_by': _mode};
      if (_mode == 'month') q['month'] = _month;
      if (_mode == 'date_between') {
        if (_from != null) q['from_date'] = ymd(_from!);
        if (_to != null) q['to_date'] = ymd(_to!);
      }
      if (_mode == 'product') { q['product'] = _product; q['product_month'] = _prodMonth; }
      if (_mode == 'customer') { q['customer_id'] = '$_cust'; q['customer_month'] = _custMonth; }
      final r = await Api.getRaw('reports/sales', query: q);
      if (!mounted) return;
      setState(() {
        _d = r;
        if (_month.isEmpty) {
          final m = (r['options']['months'] as List);
          if (m.isNotEmpty) _month = '${m.first['key']}';
        }
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  Widget _monthDrop(String label, String value, ValueChanged<String> on, {bool allowAll = false}) {
    final months = (_d?['options']?['months'] as List?) ?? [];
    return DropdownButtonFormField<String>(
      value: months.any((m) => '${m['key']}' == value) ? value : (allowAll ? '' : null),
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        if (allowAll) const DropdownMenuItem(value: '', child: Text('All Months')),
        ...months.map<DropdownMenuItem<String>>((m) => DropdownMenuItem(value: '${m['key']}', child: Text('${m['label']}'))),
      ],
      onChanged: (v) => on(v ?? ''),
    );
  }

  Widget _filters() {
    final opt = _d?['options'] as Map?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          DropdownButtonFormField<String>(
            value: _mode,
            decoration: const InputDecoration(labelText: 'Filter By'),
            items: const [
              DropdownMenuItem(value: 'all', child: Text('All')),
              DropdownMenuItem(value: 'month', child: Text('Month')),
              DropdownMenuItem(value: 'date_between', child: Text('Date Between')),
              DropdownMenuItem(value: 'product', child: Text('Product')),
              DropdownMenuItem(value: 'customer', child: Text('Customer')),
            ],
            onChanged: (v) => setState(() => _mode = v ?? 'all'),
          ),
          if (_mode == 'month') ...[const SizedBox(height: 10), _monthDrop('Month', _month, (v) => _month = v)],
          if (_mode == 'date_between') ...[
            const SizedBox(height: 10),
            DateField(label: 'From Date', value: _from, onChanged: (d) => setState(() => _from = d)),
            const SizedBox(height: 10),
            DateField(label: 'To Date', value: _to, onChanged: (d) => setState(() => _to = d)),
          ],
          if (_mode == 'product') ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: ((opt?['products'] as List?) ?? []).contains(_product) ? _product : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Product'),
              items: ((opt?['products'] as List?) ?? []).map<DropdownMenuItem<String>>((p) => DropdownMenuItem(value: '$p', child: Text('$p', overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) => setState(() => _product = v ?? ''),
            ),
            const SizedBox(height: 10),
            _monthDrop('Month', _prodMonth, (v) => _prodMonth = v, allowAll: true),
          ],
          if (_mode == 'customer') ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () async {
                final r = await pickFromList(context, title: 'Select Customer', items: (opt?['customers'] as List?) ?? [], labelKey: 'customer_name');
                if (r != null) setState(() { _cust = int.parse('${r['id']}'); _custName = '${r['customer_name']}'; });
              },
              child: InputDecorator(decoration: const InputDecoration(labelText: 'Customer', suffixIcon: Icon(Icons.arrow_drop_down)), child: Text(_custName.isEmpty ? 'All Customers' : _custName)),
            ),
            const SizedBox(height: 10),
            _monthDrop('Month', _custMonth, (v) => _custMonth = v, allowAll: true),
          ],
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _load, icon: const Icon(Icons.search), label: const Text('Show Report'))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = (_d?['rows'] as List?) ?? [];
    final t = (_d?['totals'] as Map?) ?? {};
    return Scaffold(
      appBar: AppBar(title: const Text('Sales Report')),
      body: ListView(padding: const EdgeInsets.all(10), children: [
        _filters(),
        if (_loading) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
        if (_err != null) Padding(padding: const EdgeInsets.all(12), child: Text(_err!)),
        if (!_loading && _d != null) ...[
          if ('${_d!['warning']}'.isNotEmpty) Padding(padding: const EdgeInsets.all(6), child: Text('${_d!['warning']}', style: const TextStyle(color: AppColors.amber))),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Text('${_d!['company']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('${_d!['title']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 40, dataRowMinHeight: 36, dataRowMaxHeight: 52, columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('BILL NO')), DataColumn(label: Text('DATE')), DataColumn(label: Text('CUSTOMER')), DataColumn(label: Text('DETAILS')),
                  DataColumn(label: Text('QTY'), numeric: true), DataColumn(label: Text('AMOUNT'), numeric: true), DataColumn(label: Text('TAX'), numeric: true), DataColumn(label: Text('TOTAL'), numeric: true),
                ],
                rows: [
                  for (final r in rows)
                    DataRow(cells: [
                      DataCell(Text(r['first'] == true ? '${r['invoice_no']}' : '')),
                      DataCell(Text(r['first'] == true ? dmy(r['invoice_date']) : '')),
                      DataCell(Text(r['first'] == true ? '${r['customer_name']}' : '')),
                      DataCell(Text('${r['product_name']}')),
                      DataCell(Text('${dbl(r['qty'])}')),
                      DataCell(Text(dbl(r['amount']).toStringAsFixed(2))),
                      DataCell(Text(dbl(r['tax']).toStringAsFixed(2))),
                      DataCell(Text(dbl(r['total']).toStringAsFixed(2))),
                    ]),
                  DataRow(color: WidgetStateProperty.all(const Color(0xFFEEF2FF)), cells: [
                    const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.w800))), const DataCell(Text('')), const DataCell(Text('')), const DataCell(Text('')),
                    DataCell(Text('${dbl(t['qty'])}', style: const TextStyle(fontWeight: FontWeight.w800))),
                    DataCell(Text(dbl(t['amount']).toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w800))),
                    DataCell(Text(dbl(t['tax']).toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w800))),
                    DataCell(Text(dbl(t['total']).toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w800))),
                  ]),
                ],
              ),
            ),
          ),
          if (rows.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No sales found for this filter.'))),
        ],
        const SizedBox(height: 30),
      ]),
    );
  }
}
