import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'api.dart';
import 'format.dart';

const _ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
const _tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];

String _below1000(int n) {
  final parts = <String>[];
  if (n >= 100) { parts.add('${_ones[n ~/ 100]} Hundred'); n %= 100; }
  if (n >= 20) { parts.add(_tens[n ~/ 10] + (n % 10 > 0 ? ' ${_ones[n % 10]}' : '')); }
  else if (n > 0) { parts.add(_ones[n]); }
  return parts.join(' ');
}

/// Indian numbering: Crore / Lakh / Thousand
String amountInWords(num value) {
  var rupees = value.floor();
  final paise = ((value - rupees) * 100).round();
  if (rupees == 0 && paise == 0) return 'Zero Rupees Only';
  final parts = <String>[];
  final crore = rupees ~/ 10000000; rupees %= 10000000;
  final lakh = rupees ~/ 100000; rupees %= 100000;
  final thousand = rupees ~/ 1000; rupees %= 1000;
  if (crore > 0) parts.add('${_below1000(crore)} Crore');
  if (lakh > 0) parts.add('${_below1000(lakh)} Lakh');
  if (thousand > 0) parts.add('${_below1000(thousand)} Thousand');
  if (rupees > 0) parts.add(_below1000(rupees));
  var s = parts.isEmpty ? 'Zero' : parts.join(' ');
  s = 'Rupees $s';
  if (paise > 0) s += ' and ${_below1000(paise)} Paise';
  return '$s Only';
}

String _n(dynamic v) => dbl(v).toStringAsFixed(2);

Future<Uint8List> buildInvoicePdf(Map inv, Map company) async {
  final doc = pw.Document();
  final igst = dbl(inv['igst_amount']) > 0;
  final items = (inv['items'] as List?) ?? [];
  String c(String k) => '${company[k] ?? ''}'.trim();
  pw.Widget cell(String t, {bool bold = false, pw.TextAlign align = pw.TextAlign.left}) =>
      pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text(t, textAlign: align, style: pw.TextStyle(fontSize: 9, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)));
  pw.Widget kv(String l, String v, {bool bold = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text(l, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        pw.Text(v, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      ]));

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    build: (ctx) => [
      pw.Center(child: pw.Text(c('company_name').toUpperCase(), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold))),
      if (c('company_tagline').isNotEmpty) pw.Center(child: pw.Text(c('company_tagline'), style: const pw.TextStyle(fontSize: 9))),
      if (c('address').isNotEmpty) pw.Center(child: pw.Text(c('address'), style: const pw.TextStyle(fontSize: 9), textAlign: pw.TextAlign.center)),
      pw.Center(child: pw.Text([
        if (c('gst_no').isNotEmpty) 'GSTIN: ${c('gst_no')}',
        if (c('pan_no').isNotEmpty) 'PAN: ${c('pan_no')}',
        if (c('phone').isNotEmpty) 'Ph: ${c('phone')}',
        if (c('email').isNotEmpty) c('email'),
      ].join('   |   '), style: const pw.TextStyle(fontSize: 9))),
      pw.SizedBox(height: 8),
      pw.Center(child: pw.Text('TAX INVOICE', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold))),
      pw.SizedBox(height: 8),
      pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
        padding: const pw.EdgeInsets.all(8),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Bill To:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            pw.Text('${inv['customer_name'] ?? ''}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            if ('${inv['customer_address'] ?? ''}'.isNotEmpty) pw.Text('${inv['customer_address']}', style: const pw.TextStyle(fontSize: 9)),
            if ('${inv['customer_gst'] ?? ''}'.isNotEmpty) pw.Text('GSTIN: ${inv['customer_gst']}', style: const pw.TextStyle(fontSize: 9)),
          ])),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Invoice No: ${inv['invoice_no']}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.Text('Date: ${dmy(inv['invoice_date'])}', style: const pw.TextStyle(fontSize: 10)),
            if ('${inv['vehicle_no'] ?? ''}'.isNotEmpty) pw.Text('Vehicle: ${inv['vehicle_no']}', style: const pw.TextStyle(fontSize: 10)),
          ]),
        ]),
      ),
      pw.SizedBox(height: 8),
      pw.Table(
        border: pw.TableBorder.all(width: 0.5),
        columnWidths: {0: const pw.FixedColumnWidth(28), 1: const pw.FlexColumnWidth(4), 2: const pw.FlexColumnWidth(1.4), 3: const pw.FlexColumnWidth(1), 4: const pw.FlexColumnWidth(1), 5: const pw.FlexColumnWidth(1.3), 6: const pw.FlexColumnWidth(1.6)},
        children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [
            cell('S.No', bold: true), cell('Description', bold: true), cell('HSN', bold: true), cell('Qty', bold: true, align: pw.TextAlign.right),
            cell('Unit', bold: true), cell('Rate', bold: true, align: pw.TextAlign.right), cell('Amount', bold: true, align: pw.TextAlign.right),
          ]),
          for (int i = 0; i < items.length; i++)
            pw.TableRow(children: [
              cell('${i + 1}'), cell('${items[i]['item_description']}'), cell('${items[i]['hsn_code'] ?? ''}'),
              cell('${dbl(items[i]['qty']).round()}', align: pw.TextAlign.right), cell('${items[i]['unit'] ?? ''}'),
              cell(_n(items[i]['rate']), align: pw.TextAlign.right), cell(_n(items[i]['amount']), align: pw.TextAlign.right),
            ]),
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.SizedBox(width: 230, child: pw.Column(children: [
          kv('Sub Total', _n(inv['sub_total'])),
          if (!igst) kv('SGST (${dbl(inv['sgst_percent'])}%)', _n(inv['sgst_amount'])),
          if (!igst) kv('CGST (${dbl(inv['cgst_percent'])}%)', _n(inv['cgst_amount'])),
          if (igst) kv('IGST (${dbl(inv['igst_percent'])}%)', _n(inv['igst_amount'])),
          pw.Divider(thickness: 0.6),
          kv('Grand Total (Rs.)', _n(inv['grand_total']), bold: true),
        ])),
      ),
      pw.SizedBox(height: 6),
      pw.Text('Amount in words: ${amountInWords(dbl(inv['grand_total']))}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 10),
      if (c('bank_name').isNotEmpty || c('account_no').isNotEmpty)
        pw.Container(
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.5)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Bank Details', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            pw.Text('Bank: ${c('bank_name')}   Branch: ${c('bank_branch')}', style: const pw.TextStyle(fontSize: 9)),
            pw.Text('A/c No: ${c('account_no')}   IFSC: ${c('ifsc_code')}', style: const pw.TextStyle(fontSize: 9)),
          ]),
        ),
      if (c('invoice_footer_note').isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: pw.Text(c('invoice_footer_note'), style: const pw.TextStyle(fontSize: 8))),
      pw.SizedBox(height: 30),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('For ${c('company_name')}\n\n\nAuthorised Signatory', textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 9))),
    ],
  ));
  return doc.save();
}

/// Opens the system print / share sheet (Save as PDF, WhatsApp, Print...).
Future<void> shareInvoicePdf(Map inv) async {
  final company = Map<String, dynamic>.from(await Api.get('company') as Map);
  final bytes = await buildInvoicePdf(inv, company);
  final name = '${inv['invoice_no']}'.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  await Printing.sharePdf(bytes: bytes, filename: 'Invoice_$name.pdf');
}
