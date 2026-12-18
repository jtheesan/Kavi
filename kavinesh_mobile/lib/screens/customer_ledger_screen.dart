import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/pick_sheet.dart';

class CustomerLedgerScreen extends StatefulWidget {
  const CustomerLedgerScreen({super.key});
  @override
  State<CustomerLedgerScreen> createState() => _CustomerLedgerScreenState();
}

class _CustomerLedgerScreenState extends State<CustomerLedgerScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  String? _err;
  int _cust = 0;
  String _custName = '';
  String _period = 'fy', _fy = '', _month = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _err = null; });
    try {
      final q = <String, String>{'period_type': _period};
      if (_cust > 0) q['customer_id'] = '$_cust';
      if (_fy.isNotEmpty) q['fy'] = _fy;
      if (_month.isNotEmpty) q['month'] = _month;
      final r = await Api.getRaw('reports/customer-ledger', query: q);
      if (!mounted) return;
      final sel = r['selected'] as Map;
      setState(() {
        _d = r;
        _cust = int.tryParse('${sel['customer_id']}') ?? 0;
        _fy = '${sel['fy']}';
        _month = '${sel['month']}';
        _custName = '${r['customer_name']}';
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  String _bal(num v) => '${dbl(v.abs()).toStringAsFixed(2)} ${v >= 0 ? 'Dr' : 'Cr'}';

  Widget _filters() {
    final opt = _d?['options'] as Map?;
    final fys = ((opt?['fys'] as List?) ?? []).map((e) => '$e').toList();
    final months = (opt?['months'] as List?) ?? [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          InkWell(
            onTap: opt == null ? null : () async {
              final r = await pickFromList(context, title: 'Select Customer', items: opt['customers'] as List, labelKey: 'customer_name');
              if (r != null) { _cust = int.parse('${r['id']}'); _load(); }
            },
            child: InputDecorator(decoration: const InputDecoration(labelText: 'Customer', suffixIcon: Icon(Icons.arrow_drop_down)), child: Text(_custName.isEmpty ? '-- Select --' : _custName)),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _period,
                decoration: const InputDecoration(labelText: 'Period'),
                items: const [DropdownMenuItem(value: 'fy', child: Text('Financial Year')), DropdownMenuItem(value: 'month', child: Text('Month'))],
                onChanged: (v) { setState(() => _period = v ?? 'fy'); _load(); },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _period == 'fy'
                  ? DropdownButtonFormField<String>(
                      value: fys.contains(_fy) ? _fy : null,
                      decoration: const InputDecoration(labelText: 'FY'),
                      items: fys.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                      onChanged: (v) { _fy = v ?? _fy; _load(); },
                    )
                  : DropdownButtonFormField<String>(
                      value: months.any((m) => '${m['key']}' == _month) ? _month : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Month'),
                      items: months.map<DropdownMenuItem<String>>((m) => DropdownMenuItem(value: '${m['key']}', child: Text('${m['label']}'))).toList(),
                      onChanged: (v) { _month = v ?? _month; _load(); },
                    ),
            ),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = (_d?['entries'] as List?) ?? [];
    final t = (_d?['totals'] as Map?) ?? {};
    const bold = TextStyle(fontWeight: FontWeight.w800);
    return Scaffold(
      appBar: AppBar(title: const Text('Customer Ledger')),
      body: ListView(padding: const EdgeInsets.all(10), children: [
        _filters(),
        if (_loading) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
        if (_err != null) Padding(padding: const EdgeInsets.all(12), child: Text(_err!)),
        if (!_loading && _d != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Text('${_d!['company']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('${_d!['customer_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${_d!['period_label']}'),
            ]),
          ),
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 40, dataRowMinHeight: 36, dataRowMaxHeight: 56, columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('DATE')), DataColumn(label: Text('BILL NO')), DataColumn(label: Text('PARTICULARS')),
                  DataColumn(label: Text('QTY'), numeric: true), DataColumn(label: Text('DEBIT'), numeric: true), DataColumn(label: Text('CREDIT'), numeric: true), DataColumn(label: Text('BALANCE'), numeric: true),
                ],
                rows: [
                  DataRow(cells: [
                    const DataCell(Text('')), const DataCell(Text('')), const DataCell(Text('Opening Balance', style: bold)), const DataCell(Text('')),
                    DataCell(Text(dbl(_d!['opening_balance']) > 0 ? dbl(_d!['opening_balance']).toStringAsFixed(2) : '')),
                    DataCell(Text(dbl(_d!['opening_balance']) < 0 ? dbl(_d!['opening_balance']).abs().toStringAsFixed(2) : '')),
                    DataCell(Text(_bal(dbl(_d!['opening_balance'])))),
                  ]),
                  for (final e in entries)
                    DataRow(cells: [
                      DataCell(Text(dmy(e['date']))),
                      DataCell(Text('${e['bill_no']}')),
                      DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Text('${e['particulars']}', overflow: TextOverflow.ellipsis, maxLines: 2))),
                      DataCell(Text(e['qty'] == null ? '' : '${dbl(e['qty'])}')),
                      DataCell(Text(dbl(e['debit']) > 0 ? dbl(e['debit']).toStringAsFixed(2) : '')),
                      DataCell(Text(dbl(e['credit']) > 0 ? dbl(e['credit']).toStringAsFixed(2) : '')),
                      DataCell(Text(_bal(dbl(e['balance'])))),
                    ]),
                  DataRow(color: WidgetStateProperty.all(const Color(0xFFEEF2FF)), cells: [
                    const DataCell(Text('')), const DataCell(Text('')), const DataCell(Text('TOTAL', style: bold)),
                    DataCell(Text('${dbl(t['qty'])}', style: bold)),
                    DataCell(Text(dbl(t['debit']).toStringAsFixed(2), style: bold)),
                    DataCell(Text(dbl(t['credit']).toStringAsFixed(2), style: bold)),
                    DataCell(Text(_bal(dbl(t['closing'])), style: bold)),
                  ]),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text('Closing Balance: ${_bal(dbl(t['closing']))}', textAlign: TextAlign.right,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: dbl(t['closing']) > 0 ? AppColors.rose : AppColors.teal)),
          ),
        ],
        const SizedBox(height: 30),
      ]),
    );
  }
}
