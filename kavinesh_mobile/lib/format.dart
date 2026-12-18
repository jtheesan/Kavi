import 'package:intl/intl.dart';

final _money = NumberFormat('#,##,##0.00', 'en_IN');
String inr(dynamic v) => '₹ ${_money.format(num.tryParse('$v') ?? 0)}';
double dbl(dynamic v) => double.tryParse('${v ?? 0}') ?? 0;

/// Website shows dates as d-m-Y
String dmy(dynamic v) {
  final s = '${v ?? ''}';
  final d = DateTime.tryParse(s);
  return d == null ? s : DateFormat('dd-MM-yyyy').format(d);
}

/// API expects yyyy-MM-dd
String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
double round2(double v) => (v * 100).round() / 100;
