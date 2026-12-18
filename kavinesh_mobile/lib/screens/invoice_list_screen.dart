import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';
import 'invoice_form_screen.dart';
import 'payment_form_screen.dart';
import '../invoice_pdf.dart';

Color statusColor(String s) => s == 'Paid' ? AppColors.teal : (s == 'Partial' ? AppColors.amber : AppColors.rose);

Future<bool> confirmDialog(BuildContext context, String title, String body) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete', style: TextStyle(color: AppColors.rose))),
      ],
    ),
  );
  return ok == true;
}

/// Invoice History (all invoices) - also used for the "Pending" tab of Sales Collection.
class InvoiceListScreen extends StatelessWidget {
  const InvoiceListScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Invoice History')),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.indigo, foregroundColor: Colors.white,
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InvoiceFormScreen())),
          icon: const Icon(Icons.add), label: const Text('New Invoice'),
        ),
        body: const InvoiceListBody(),
      );
}

class InvoiceListBody extends StatefulWidget {
  final bool pendingOnly;
  const InvoiceListBody({super.key, this.pendingOnly = false});
  @override
  State<InvoiceListBody> createState() => _InvoiceListBodyState();
}

class _InvoiceListBodyState extends State<InvoiceListBody> {
  List _list = [];
  bool _loading = true;
  String? _err;
  String _q = '';
  String _status = 'All';

  @override
  void initState() {
    super.initState();
    if (widget.pendingOnly) _status = 'Pending';
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _err = null; });
    try {
      final d = await Api.get('invoices', query: {'q': _q});
      if (mounted) setState(() { _list = d as List; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  bool _match(Map r) {
    final s = '${r['status']}';
    switch (_status) {
      case 'Pending': return s != 'Paid';
      case 'Unpaid': return s == 'Unpaid';
      case 'Partial': return s == 'Partial';
      case 'Paid': return s == 'Paid';
      default: return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _list.where((r) => _match(r as Map)).toList();
    final filters = widget.pendingOnly ? ['Pending', 'Unpaid', 'Partial', 'Paid', 'All'] : ['All', 'Unpaid', 'Partial', 'Paid'];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search invoice no / customer', filled: true, fillColor: Colors.white),
          onChanged: (v) => _q = v,
          onSubmitted: (_) => _load(),
        ),
      ),
      SizedBox(
        height: 44,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
          for (final f in filters)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: ChoiceChip(label: Text(f), selected: _status == f, onSelected: (_) => setState(() => _status = f)),
            ),
        ]),
      ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _err != null
                ? Center(child: Text(_err!))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: shown.isEmpty
                        ? ListView(children: const [Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No invoices found.')))])
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 90),
                            itemCount: shown.length,
                            itemBuilder: (c, i) {
                              final r = shown[i] as Map;
                              return Card(
                                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                child: ListTile(
                                  onTap: () async {
                                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => InvoiceDetailScreen(id: int.parse('${r['id']}'))));
                                    _load();
                                  },
                                  title: Text('${r['invoice_no']}  •  ${dmy(r['invoice_date'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text('${r['customer_name'] ?? ''}\nTotal ${inr(r['grand_total'])}  •  Balance ${inr(r['balance'])}'),
                                  isThreeLine: true,
                                  trailing: Chip(
                                    label: Text('${r['status']}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                                    backgroundColor: statusColor('${r['status']}'),
                                    padding: EdgeInsets.zero,
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
      ),
    ]);
  }
}

class InvoiceDetailScreen extends StatefulWidget {
  final int id;
  const InvoiceDetailScreen({super.key, required this.id});
  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  Map<String, dynamic>? _d;
  String? _err;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Api.get('invoices', query: {'id': '${widget.id}'});
      if (mounted) setState(() { _d = Map<String, dynamic>.from(d as Map); _err = null; });
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    }
  }

  Future<void> _edit() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => InvoiceFormScreen(invoiceId: widget.id)));
    if (ok == true) { _changed = true; _load(); }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Delete invoice?', '${_d!['invoice_no']} will be deleted and the linked account balances reversed.')) return;
    try {
      final r = await Api.delete('invoices', widget.id);
      if (!mounted) return;
      toast(context, '${r['message']}');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Future<void> _receive() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => PaymentFormScreen(invoiceId: widget.id, invoiceNo: '${_d!['invoice_no']}', balance: dbl(_d!['balance']))));
    if (ok == true) { _changed = true; _load(); }
  }

  Future<void> _deletePayment(Map p) async {
    if (!await confirmDialog(context, 'Delete receipt?', '${inr(p['amount'])} on ${dmy(p['payment_date'])}')) return;
    try {
      final r = await Api.delete('payments', int.parse('${p['id']}'));
      if (!mounted) return;
      toast(context, '${r['message']}');
      _changed = true;
      _load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  Widget _row(String l, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) Navigator.pop(context, _changed); },
      child: Scaffold(
        appBar: AppBar(title: const Text('Invoice'), actions: [
          if (d != null) IconButton(tooltip: 'Print / Share PDF', icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: () async {
            try { await shareInvoicePdf(d); } catch (e) { if (context.mounted) toast(context, 'Could not create PDF: $e', error: true); }
          }),
          if (d != null) IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
          if (d != null) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ]),
        floatingActionButton: (d != null && dbl(d['balance']) > 0.009)
            ? FloatingActionButton.extended(
                backgroundColor: AppColors.teal, foregroundColor: Colors.white,
                onPressed: _receive, icon: const Icon(Icons.payments_outlined), label: const Text('Receive Payment'))
            : null,
        body: _err != null
            ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(_err!)))
            : d == null
                ? const Center(child: CircularProgressIndicator())
                : _body(d),
      ),
    );
  }

  Widget _body(Map<String, dynamic> d) {
    final items = (d['items'] as List?) ?? [];
    final pays = (d['payments'] as List?) ?? [];
    final igst = dbl(d['igst_amount']) > 0;
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 90), children: [
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${d['invoice_no']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        Text('Date: ${dmy(d['invoice_date'])}'),
        if ('${d['vehicle_no'] ?? ''}'.isNotEmpty) Text('Vehicle: ${d['vehicle_no']}'),
        const Divider(),
        Text('${d['customer_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
        if ('${d['customer_gst'] ?? ''}'.isNotEmpty) Text('GST: ${d['customer_gst']}'),
        if ('${d['customer_address'] ?? ''}'.isNotEmpty) Text('${d['customer_address']}'),
      ]))),
      const Padding(padding: EdgeInsets.fromLTRB(4, 10, 4, 4), child: Text('Items', style: TextStyle(fontWeight: FontWeight.w700))),
      for (final it in items)
        Card(child: ListTile(
          title: Text('${it['item_description']}'),
          subtitle: Text('HSN ${it['hsn_code'] ?? '-'}  •  ${dbl(it['qty']).round()} ${it['unit'] ?? ''} × ${inr(it['rate'])}'),
          trailing: Text(inr(it['amount']), style: const TextStyle(fontWeight: FontWeight.w600)),
        )),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [
        _row('Sub Total', inr(d['sub_total'])),
        if (!igst) _row('SGST (${dbl(d['sgst_percent'])}%)', inr(d['sgst_amount'])),
        if (!igst) _row('CGST (${dbl(d['cgst_percent'])}%)', inr(d['cgst_amount'])),
        if (igst) _row('IGST (${dbl(d['igst_percent'])}%)', inr(d['igst_amount'])),
        const Divider(),
        _row('Grand Total', inr(d['grand_total']), bold: true),
        _row('Received', inr(d['paid_total'])),
        _row('Balance', inr(d['balance']), bold: true),
      ]))),
      if (pays.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.fromLTRB(4, 10, 4, 4), child: Text('Receipts', style: TextStyle(fontWeight: FontWeight.w700))),
        for (final p in pays)
          Card(child: ListTile(
            title: Text(inr(p['amount'])),
            subtitle: Text('${dmy(p['payment_date'])}  •  ${p['payment_mode']}${'${p['reference_no'] ?? ''}'.isEmpty ? '' : '  •  ${p['reference_no']}'}'),
            trailing: IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.rose), onPressed: () => _deletePayment(p as Map)),
          )),
      ],
    ]);
  }
}
