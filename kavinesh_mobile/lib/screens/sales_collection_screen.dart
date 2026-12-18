import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';
import 'invoice_list_screen.dart';

/// Sales Collection: pending invoices (tap to receive payment) + all receipts.
class SalesCollectionScreen extends StatelessWidget {
  const SalesCollectionScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Sales Collection'),
            bottom: const TabBar(
              indicatorColor: Colors.white, labelColor: Colors.white, unselectedLabelColor: Colors.white70,
              tabs: [Tab(text: 'Invoices'), Tab(text: 'Receipts')],
            ),
          ),
          body: const TabBarView(children: [InvoiceListBody(pendingOnly: true), ReceiptsList()]),
        ),
      );
}

class ReceiptsList extends StatefulWidget {
  const ReceiptsList({super.key});
  @override
  State<ReceiptsList> createState() => _ReceiptsListState();
}

class _ReceiptsListState extends State<ReceiptsList> {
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
      final d = await Api.get('payments', query: {'q': _q});
      if (mounted) setState(() { _list = d as List; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  Future<void> _delete(Map p) async {
    if (!await confirmDialog(context, 'Delete receipt?', '${inr(p['amount'])} • ${p['invoice_no']}')) return;
    try {
      final r = await Api.delete('payments', int.parse('${p['id']}'));
      if (mounted) toast(context, '${r['message']}');
      _load();
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search customer / invoice / reference', filled: true, fillColor: Colors.white),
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
                          ? ListView(children: const [Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No receipts found.')))])
                          : ListView.builder(
                              itemCount: _list.length,
                              itemBuilder: (c, i) {
                                final p = _list[i] as Map;
                                return Card(
                                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  child: ListTile(
                                    title: Text('${inr(p['amount'])}  •  ${p['invoice_no'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                    subtitle: Text('${p['customer_name'] ?? ''}\n${dmy(p['payment_date'])}  •  ${p['payment_mode']}  •  ${p['deposit_account_name'] ?? ''}'),
                                    isThreeLine: true,
                                    trailing: IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.rose), onPressed: () => _delete(p)),
                                  ),
                                );
                              },
                            ),
                    ),
        ),
      ]);
}
