import 'package:flutter/material.dart';
import '../api.dart';
import '../theme.dart';

class CompanyScreen extends StatelessWidget {
  const CompanyScreen({super.key});
  static const _rows = [
    ['Company Name', 'company_name'], ['Tagline', 'company_tagline'], ['GST No', 'gst_no'], ['PAN No', 'pan_no'], ['CIN No', 'cin_no'],
    ['State', 'state_name'], ['State Code', 'state_code'], ['Phone', 'phone'], ['Email', 'email'], ['Website', 'website'], ['Address', 'address'],
    ['Bank Name', 'bank_name'], ['Account No', 'account_no'], ['IFSC Code', 'ifsc_code'], ['Branch', 'bank_branch'], ['Invoice Footer Note', 'invoice_footer_note'],
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Company Profile')),
        body: FutureBuilder(
          future: Api.get('company'),
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return Center(child: Text('${s.error}'));
            final d = Map<String, dynamic>.from(s.data as Map);
            return ListView(padding: const EdgeInsets.all(12), children: [
              for (final r in _rows)
                if ('${d[r[1]] ?? ''}'.trim().isNotEmpty)
                  Card(child: ListTile(dense: true, title: Text(r[0], style: const TextStyle(color: Colors.black54, fontSize: 12)), subtitle: Text('${d[r[1]]}', style: const TextStyle(fontSize: 15, color: Colors.black87)))),
            ]);
          },
        ),
      );
}
