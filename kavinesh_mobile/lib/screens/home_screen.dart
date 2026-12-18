import 'package:flutter/material.dart';
import '../api.dart';
import '../format.dart';
import '../theme.dart';
import 'login_screen.dart';
import 'master_list_screen.dart';
import 'gst_screen.dart';
import 'invoice_list_screen.dart';
import 'company_screen.dart';
import 'accounts_screen.dart';
import 'coming_soon_screen.dart';
import 'invoice_form_screen.dart';
import 'sales_collection_screen.dart';
import 'receive_money_screen.dart';
import 'sales_report_screen.dart';
import 'customer_ledger_screen.dart';
import 'web_page_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _d;
  String? _err;
  String _company = 'KAVINESH POLYMERS PVT LTD';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Api.get('dashboard');
      final c = await Api.get('company');
      if (!mounted) return;
      setState(() {
        _d = Map<String, dynamic>.from(d as Map);
        final n = (c is Map ? c['company_name'] : null)?.toString().trim() ?? '';
        if (n.isNotEmpty) _company = n.toUpperCase();
        _err = null;
      });
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    }
  }

  void _open(Widget w) {
    Navigator.of(context).pop();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => w)).then((_) => _load());
  }

  Widget _tile(String t, Widget Function() page, {IconData icon = Icons.chevron_right}) =>
      ListTile(dense: true, leading: Icon(icon, size: 20), title: Text(t), onTap: () => _open(page()));

  Widget _web(String t, String page) => _tile(t, () => WebPageScreen(title: t, page: page));

  @override
  Widget build(BuildContext context) {
    final u = Api.user ?? {};
    return Scaffold(
      appBar: AppBar(title: Text(_company, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
      ]),
      drawer: Drawer(
        child: ListView(padding: EdgeInsets.zero, children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: AppColors.nav),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
              Text(_company, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Welcome, ${u['full_name'] ?? ''} (${u['role'] ?? ''})', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          ListTile(leading: const Icon(Icons.dashboard_outlined), title: const Text('Dashboard'), onTap: () => Navigator.pop(context)),
          ExpansionTile(leading: const Icon(Icons.inventory_2_outlined), title: const Text('Masters'), children: [
            _tile('Product Master', () => const MasterListScreen(kind: MasterKind.products)),
            _tile('Customer Master', () => const MasterListScreen(kind: MasterKind.customers)),
            _tile('Supplier Master', () => const MasterListScreen(kind: MasterKind.suppliers)),
            _tile('GST Master', () => const GstScreen()),
            _web('Accounts Master', 'accounts.php'),
            _tile('Unit Master', () => const MasterListScreen(kind: MasterKind.units)),
            _tile('User Master', () => const MasterListScreen(kind: MasterKind.users)),
          ]),
          ExpansionTile(leading: const Icon(Icons.point_of_sale), title: const Text('Sales'), children: [
            _tile('Sales Invoice', () => const InvoiceFormScreen()),
            _tile('Invoice History', () => const InvoiceListScreen()),
            _tile('Sales Collection', () => const SalesCollectionScreen()),
            _web('Combined / Edit Receipts', 'sales_collection.php'),
            _tile('Receive Money', () => const ReceiveMoneyScreen()),
            _tile('Sales Report', () => const SalesReportScreen()),
            _tile('Customer Ledger', () => const CustomerLedgerScreen()),
          ]),
          ExpansionTile(leading: const Icon(Icons.shopping_cart_outlined), title: const Text('Purchase'), children: [
            _web('Purchase Entry', 'purchase.php'),
            _web('Purchase History', 'purchase_list.php'),
            _web('Spend Money', 'spend_money.php'),
            _web('Purchase Report', 'purchase_report.php'),
          ]),
          ExpansionTile(leading: const Icon(Icons.account_balance_outlined), title: const Text('Accounts'), children: [
            _web('Journal Entry', 'journal_entry.php'),
            _web('Ledger Account', 'account_ledger.php'),
            _web('Trial Balance', 'trial_balance.php'),
            _web('Profit & Loss Acc', 'profit_loss.php'),
            _web('Balance Sheet', 'balance_sheet.php'),
            _web('Bank Reconciliation', 'bank_reconciliation.php'),
            _web('GST Report', 'gst_details_report.php'),
          ]),
          const Divider(),
          ListTile(leading: const Icon(Icons.business), title: const Text('Company Profile'), onTap: () => _open(const WebPageScreen(title: 'Company Profile', page: 'company_profile.php'))),
          ListTile(
            leading: const Icon(Icons.logout, color: AppColors.rose),
            title: const Text('Logout', style: TextStyle(color: AppColors.rose)),
            onTap: () async {
              await Api.logout();
              if (!context.mounted) return;
              Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
            },
          ),
        ]),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Overview', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (_err != null) Card(color: const Color(0xFFFEE2E2), child: Padding(padding: const EdgeInsets.all(12), child: Text(_err!))),
          if (_d == null && _err == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (_d != null) ...[
            _stat('Total Customers', '${_d!['customers']}', AppColors.indigo, Icons.groups_outlined),
            _stat('Total Suppliers', '${_d!['suppliers']}', AppColors.teal, Icons.local_shipping_outlined),
            _stat('Invoices Issued', '${_d!['invoices']}', AppColors.amber, Icons.receipt_long_outlined),
            _stat('Total Revenue', inr(_d!['revenue']), AppColors.sky, Icons.trending_up),
            _stat('Total Outstanding', inr(_d!['outstanding']), AppColors.rose, Icons.pending_actions_outlined),
          ],
        ]),
      ),
    );
  }

  Widget _stat(String label, String value, Color c, IconData icon) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w500)),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
            ]),
          ),
          Icon(icon, color: Colors.white54, size: 36),
        ]),
      );
}
