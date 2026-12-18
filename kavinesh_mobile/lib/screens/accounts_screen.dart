import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  List _all = [];
  String _q = '';
  bool _loading = true;
  String? _err;

  @override
  void initState() {
    super.initState();
    Api.get('accounts').then((d) {
      if (mounted) setState(() { _all = d as List; _loading = false; });
    }).catchError((e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _all.where((a) => '${a['account_code']} ${a['account_name']} ${a['acc_category']}'.toLowerCase().contains(_q.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts Master')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err != null
              ? Center(child: Text(_err!))
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search accounts', filled: true, fillColor: Colors.white),
                        onChanged: (v) => setState(() => _q = v)),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (c, i) {
                        final a = list[i];
                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          child: ListTile(
                            title: Text('[${a['account_code']}] ${a['account_name']}'),
                            subtitle: Text('${a['acc_category']} • ${a['acc_sub_category']} • ${a['acc_type']}'),
                            trailing: Text(inr(a['opening_balance']), style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        );
                      },
                    ),
                  ),
                ]),
    );
  }
}
