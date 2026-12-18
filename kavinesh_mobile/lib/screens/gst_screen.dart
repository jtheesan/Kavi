import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';

class GstScreen extends StatefulWidget {
  const GstScreen({super.key});
  @override
  State<GstScreen> createState() => _GstScreenState();
}

class _GstScreenState extends State<GstScreen> {
  final _s = TextEditingController(), _c = TextEditingController(), _i = TextEditingController();
  bool _loading = true, _saving = false;

  @override
  void initState() {
    super.initState();
    Api.get('gst').then((d) {
      _s.text = '${dbl(d['sgst_percent'])}';
      _c.text = '${dbl(d['cgst_percent'])}';
      _i.text = '${dbl(d['igst_percent'])}';
      if (mounted) setState(() => _loading = false);
    }).catchError((e) {
      if (mounted) { toast(context, e.toString(), error: true); setState(() => _loading = false); }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final r = await Api.post('gst', {'sgst_percent': dbl(_s.text), 'cgst_percent': dbl(_c.text), 'igst_percent': dbl(_i.text)});
      if (mounted) toast(context, r['message'] ?? 'Saved');
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _f(String l, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l, suffixText: '%')),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('GST Master')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                _f('SGST %', _s), _f('CGST %', _c), _f('IGST %', _i),
                FilledButton(onPressed: _saving ? null : _save, child: const Text('Save GST Master')),
              ]),
      );
}
