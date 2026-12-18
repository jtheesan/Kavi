import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pick_sheet.dart';
import 'invoice_list_screen.dart' show confirmDialog;

class ReceiveMoneyScreen extends StatefulWidget {
  const ReceiveMoneyScreen({super.key});
  @override
  State<ReceiveMoneyScreen> createState() => _ReceiveMoneyScreenState();
}

class _ReceiveMoneyScreenState extends State<ReceiveMoneyScreen> {
  List _list = [];
  bool _loading = true;
  String? _err;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _err = null; });
    try {
      final d = await Api.get('receive', query: {'q': _q});
      if (mounted) setState(() { _list = d as List; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  Future<void> _add() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const ReceiveMoneyForm()));
    if (ok == true) _load();
  }

  Future<void> _delete(Map r) async {
    if (!await confirmDialog(context, 'Delete voucher?', '${r['voucher_no']}  •  ${inr(r['amount'])}\nLinked account balances will be reversed.')) return;
    try {
      final res = await Api.delete('receive', int.parse('${r['id']}'));
      if (mounted) toast(context, '${res['message']}');
      _load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Receive Money')),
        floatingActionButton: FloatingActionButton.extended(
            backgroundColor: AppColors.indigo, foregroundColor: Colors.white, onPressed: _add, icon: const Icon(Icons.add), label: const Text('New Receipt')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search voucher / customer / remarks', filled: true, fillColor: Colors.white),
              onChanged: (v) => _q = v,
              onSubmitted: (_) => _load(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _err != null
                    ? Center(child: Text(_err!))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: _list.isEmpty
                            ? ListView(children: const [Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No entries found.')))])
                            : ListView.builder(
                                padding: const EdgeInsets.only(bottom: 90),
                                itemCount: _list.length,
                                itemBuilder: (c, i) {
                                  final r = _list[i] as Map;
                                  final income = '${r['entry_type']}' == 'income';
                                  final who = income ? '${r['from_name'] ?? ''}' : '${r['customer_name'] ?? ''}';
                                  return Card(
                                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    child: ListTile(
                                      isThreeLine: true,
                                      title: Text('${r['voucher_no']}  •  ${dmy(r['txn_date'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                      subtitle: Text('${income ? 'Other Income / Capital' : 'Customer Receipt'}${who.isNotEmpty && who != '0' ? '  •  $who' : ''}\n'
                                          '${r['bank_account_name'] ?? ''} → ${r['target_account_name'] ?? ''}'
                                          '${'${r['remarks'] ?? ''}'.isEmpty ? '' : '\n${r['remarks']}'}'),
                                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                                        Text(inr(r['amount']), style: const TextStyle(fontWeight: FontWeight.w700)),
                                        InkWell(onTap: () => _delete(r), child: const Padding(padding: EdgeInsets.only(top: 4), child: Icon(Icons.delete_outline, color: AppColors.rose, size: 20))),
                                      ]),
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ]),
      );
}

class ReceiveMoneyForm extends StatefulWidget {
  const ReceiveMoneyForm({super.key});
  @override
  State<ReceiveMoneyForm> createState() => _ReceiveMoneyFormState();
}

class _ReceiveMoneyFormState extends State<ReceiveMoneyForm> {
  Map<String, dynamic>? _init;
  bool _saving = false;
  String? _err;
  String _type = 'customer_receipt';
  final _voucher = TextEditingController();
  final _from = TextEditingController();
  final _ref = TextEditingController();
  final _amount = TextEditingController();
  final _remarks = TextEditingController();
  DateTime _date = DateTime.now();
  int _bank = 0, _target = 0, _customerId = 0, _invoiceId = 0;
  String _customerName = '';
  String _method = 'Bank Transfer';

  @override
  void initState() {
    super.initState();
    Api.get('receive/init').then((d) {
      final m = Map<String, dynamic>.from(d as Map);
      final bank = m['bank_accounts'] as List, inc = m['income_accounts'] as List;
      if (!mounted) return;
      setState(() {
        _init = m;
        _voucher.text = '${m['next_voucher_no']}';
        if (bank.isNotEmpty) _bank = int.parse('${bank.first['id']}');
        if (inc.isNotEmpty) _target = int.parse('${inc.first['id']}');
      });
    }).catchError((e) {
      if (mounted) setState(() => _err = e.toString());
    });
  }

  Future<void> _pickCustomer() async {
    final r = await pickFromList(context, title: 'Select Customer', items: _init!['customers'], labelKey: 'customer_name');
    if (r != null) setState(() { _customerId = int.parse('${r['id']}'); _customerName = '${r['customer_name']}'; _invoiceId = 0; });
  }

  Future<void> _save() async {
    setState(() { _saving = true; _err = null; });
    try {
      final r = await Api.post('receive', {
        'entry_type': _type, 'voucher_no': _voucher.text.trim(), 'txn_date': ymd(_date),
        'customer_id': _type == 'customer_receipt' ? _customerId : 0, 'from_name': _from.text.trim(),
        'invoice_id': _type == 'customer_receipt' ? _invoiceId : 0, 'bank_account_id': _bank,
        'target_account_id': _target, 'payment_method': _method, 'reference_no': _ref.text.trim(),
        'amount': dbl(_amount.text), 'remarks': _remarks.text.trim(),
      });
      if (!mounted) return;
      toast(context, '${r['message']}');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _accDrop(String label, int value, List accts, ValueChanged<int> on) => DropdownButtonFormField<int>(
        value: accts.any((a) => int.tryParse('${a['id']}') == value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: accts.map<DropdownMenuItem<int>>((a) => DropdownMenuItem(value: int.parse('${a['id']}'), child: Text(accLabel(a as Map), overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (v) => on(v ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final i = _init;
    return Scaffold(
      appBar: AppBar(title: const Text('Receive Money')),
      body: i == null
          ? Center(child: _err != null ? Text(_err!) : const CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_err != null) ErrorBox(_err!),
              DropdownButtonFormField<String>(
                value: _type,
                decoration: const InputDecoration(labelText: 'Entry Type'),
                items: const [
                  DropdownMenuItem(value: 'customer_receipt', child: Text('Customer Receipt')),
                  DropdownMenuItem(value: 'income', child: Text('Other Income / Capital Entry')),
                ],
                onChanged: (v) => setState(() => _type = v ?? 'customer_receipt'),
              ),
              const SizedBox(height: 12),
              TextField(controller: _voucher, decoration: const InputDecoration(labelText: 'Receipt / Voucher No')),
              const SizedBox(height: 12),
              DateField(label: 'Date', value: _date, onChanged: (d) => setState(() => _date = d)),
              const SizedBox(height: 12),
              _accDrop('Bank / Cash Account', _bank, i['bank_accounts'] as List, (v) => setState(() => _bank = v)),
              const SizedBox(height: 12),
              if (_type == 'customer_receipt') ...[
                InkWell(
                  onTap: _pickCustomer,
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Customer', suffixIcon: Icon(Icons.arrow_drop_down)),
                    child: Text(_customerName.isEmpty ? '-- Select Customer --' : _customerName),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: 0,
                  key: ValueKey('inv$_customerId'),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Linked Invoice (optional)'),
                  items: [
                    const DropdownMenuItem(value: 0, child: Text('-- General Customer Receipt --')),
                    ...(i['invoices'] as List).where((v) => _customerId == 0 || '${v['customer_id']}' == '$_customerId').map<DropdownMenuItem<int>>(
                        (v) => DropdownMenuItem(value: int.parse('${v['id']}'), child: Text('${v['invoice_no']} - ${inr(v['grand_total'])}', overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (v) => _invoiceId = v ?? 0,
                ),
              ] else ...[
                TextField(controller: _from, decoration: const InputDecoration(labelText: 'Received From')),
                const SizedBox(height: 12),
                _accDrop('Income / Capital Account', _target, i['income_accounts'] as List, (v) => setState(() => _target = v)),
              ],
              const SizedBox(height: 12),
              TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount (₹)')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _method,
                decoration: const InputDecoration(labelText: 'Payment Method'),
                items: (i['payment_methods'] as List).map((m) => DropdownMenuItem(value: '$m', child: Text('$m'))).toList(),
                onChanged: (v) => setState(() => _method = v ?? _method),
              ),
              const SizedBox(height: 12),
              TextField(controller: _ref, decoration: const InputDecoration(labelText: 'Reference No')),
              const SizedBox(height: 12),
              TextField(controller: _remarks, maxLines: 2, decoration: const InputDecoration(labelText: 'Remarks')),
              const SizedBox(height: 18),
              FilledButton(onPressed: _saving ? null : _save, child: const Text('Save Receipt')),
            ]),
    );
  }
}
