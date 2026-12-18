import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';

/// Record a customer receipt against one invoice (same rules as Sales Collection on the website).
class PaymentFormScreen extends StatefulWidget {
  final int invoiceId;
  final String invoiceNo;
  final double balance;
  const PaymentFormScreen({super.key, required this.invoiceId, required this.invoiceNo, required this.balance});
  @override
  State<PaymentFormScreen> createState() => _PaymentFormScreenState();
}

class _PaymentFormScreenState extends State<PaymentFormScreen> {
  late final _amount = TextEditingController(text: widget.balance.toStringAsFixed(2));
  final _ref = TextEditingController();
  final _remarks = TextEditingController();
  DateTime _date = DateTime.now();
  String _mode = 'NEFT / RTGS';
  int _dep = 0;
  Map<String, dynamic>? _init;
  bool _saving = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    Api.get('sales/init').then((d) {
      if (!mounted) return;
      setState(() {
        _init = Map<String, dynamic>.from(d as Map);
        _dep = int.tryParse('${_init!['default_deposit_account_id']}') ?? 0;
      });
    }).catchError((e) {
      if (mounted) setState(() => _err = e.toString());
    });
  }

  Future<void> _save() async {
    final amt = dbl(_amount.text);
    if (amt <= 0) { toast(context, 'Please enter a valid receipt amount.', error: true); return; }
    setState(() => _saving = true);
    try {
      final r = await Api.post('payments', {
        'invoice_id': widget.invoiceId, 'amount': amt, 'payment_date': ymd(_date), 'payment_mode': _mode,
        'reference_no': _ref.text.trim(), 'remarks': _remarks.text.trim(), 'deposit_account_id': _dep,
      });
      if (!mounted) return;
      toast(context, '${r['message']}');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dep = (_init?['deposit_accounts'] as List?) ?? [];
    final modes = ((_init?['payment_modes'] as List?) ?? ['Cash', 'NEFT / RTGS', 'UPI', 'Cheque', 'Card']).map((e) => '$e').toList();
    return Scaffold(
      appBar: AppBar(title: Text('Receive Payment - ${widget.invoiceNo}')),
      body: _err != null
          ? Center(child: Text(_err!))
          : _init == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Text('Pending balance: ${inr(widget.balance)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 14),
                  TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Receipt Amount (₹)')),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
                      if (d != null) setState(() => _date = d);
                    },
                    child: InputDecorator(decoration: const InputDecoration(labelText: 'Receipt Date', suffixIcon: Icon(Icons.calendar_today, size: 18)), child: Text(dmy(ymd(_date)))),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: modes.contains(_mode) ? _mode : modes.first,
                    decoration: const InputDecoration(labelText: 'Payment Mode'),
                    items: modes.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                    onChanged: (v) => setState(() => _mode = v ?? _mode),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: dep.any((a) => int.tryParse('${a['id']}') == _dep) ? _dep : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Deposit To Account'),
                    items: dep.map<DropdownMenuItem<int>>((a) => DropdownMenuItem(value: int.parse('${a['id']}'), child: Text('[${a['account_code']}] ${a['account_name']}', overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) => setState(() => _dep = v ?? 0),
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: _ref, decoration: const InputDecoration(labelText: 'Reference No / Cheque No')),
                  const SizedBox(height: 12),
                  TextField(controller: _remarks, decoration: const InputDecoration(labelText: 'Remarks')),
                  const SizedBox(height: 18),
                  FilledButton(onPressed: _saving ? null : _save, child: const Text('Record Receipt')),
                ]),
    );
  }
}
