import 'package:flutter/material.dart';
import '../format.dart';

String accLabel(Map a) => '[${a['account_code'] ?? ''}] ${a['account_name']}';

Future<DateTime?> pickDate(BuildContext c, DateTime initial) =>
    showDatePicker(context: c, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100));

/// Read-only looking field that opens a date picker.
class DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  const DateField({super.key, required this.label, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () async {
          final d = await pickDate(context, value ?? DateTime.now());
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today, size: 18)),
          child: Text(value == null ? '-' : dmy(ymd(value!))),
        ),
      );
}

class ErrorBox extends StatelessWidget {
  final String text;
  const ErrorBox(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(color: Color(0xFF991B1B))),
      );
}
