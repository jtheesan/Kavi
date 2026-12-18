import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';

Color statusColor(String s) => s == 'Paid' ? AppColors.teal : (s == 'Partial' ? AppColors.amber : AppColors.rose);

class InvoiceListScreen extends StatefulWidget {
  const InvoiceListScreen({super.key});
  @override
  State<InvoiceListScreen> createState() => _InvoiceListScreenState();
}

class _InvoiceListScreenState extends State<InvoiceListScreen> {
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
      final d = await Api.get('invoices', query: {'q': _q});
      if (mounted) setState(() { _list = d as List; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Invoice History')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search invoice no / customer', filled: true, fillColor: Colors.white),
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
                        child: ListView.builder(
                          itemCount: _list.length,
                          itemBuilder: (c, i) {
                            final r = _list[i] as Map;
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              child: ListTile(
                                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => InvoiceDetailScreen(id: int.parse('${r['id']}')))),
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
        ]),
      );
}

class InvoiceDetailScreen extends StatelessWidget {
  final int id;
  const InvoiceDetailScreen({super.key, required this.id});

  Widget _row(String l, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Invoice')),
        body: FutureBuilder(
          future: Api.get('invoices', query: {'id': '$id'}),
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return Center(child: Text('${s.error}'));
            final d = Map<String, dynamic>.from(s.data as Map);
            final items = (d['items'] as List?) ?? [];
            final pays = (d['payments'] as List?) ?? [];
            final igst = dbl(d['igst_amount']) > 0;
            return ListView(padding: const EdgeInsets.all(14), children: [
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
                  subtitle: Text('HSN ${it['hsn_code'] ?? '-'}  •  ${it['qty']} ${it['unit'] ?? ''} × ${inr(it['rate'])}'),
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
                const Padding(padding: EdgeInsets.fromLTRB(4, 10, 4, 4), child: Text('Payments', style: TextStyle(fontWeight: FontWeight.w700))),
                for (final p in pays)
                  Card(child: ListTile(
                    title: Text(inr(p['amount'])),
                    subtitle: Text('${dmy(p['payment_date'])}  •  ${p['payment_mode']}${'${p['reference_no'] ?? ''}'.isEmpty ? '' : '  •  ${p['reference_no']}'}'),
                  )),
              ],
            ]);
          },
        ),
      );
}
