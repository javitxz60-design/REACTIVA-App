import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../models/models.dart';
import '../presentation/widgets/charts.dart' show expensesByCategory;

class Report {
  Report({required this.settings, required this.span, required this.rows, this.services, this.products});
  final ClinicSettings? settings;
  final DateSpan span;
  final List<LedgerEntry> rows;
  final List<Breakdown>? services, products; // null si hay filtros aplicados

  List<(String, int)> get summary {
    final t = Totals(rows);
    return [
      ('Ingresos totales', t.income),
      ('Ingresos por servicios', t.serviceIncome),
      ('Ingresos por productos', t.salesIncome),
      ('Costo de productos vendidos', t.cogs),
      ('Utilidad de productos', t.productProfit),
      ('Gastos operativos', t.expenses),
      ('Ganancia neta', t.net),
      ('Compras de mercadería', t.purchases),
    ];
  }

  Map<String, List<Breakdown>> get sections => {
        if (services != null) 'Ingresos por servicios': services!,
        if (products != null) 'Ventas por producto': products!,
        'Gastos por categoría': expensesByCategory(rows),
      };
}

/// Las fuentes básicas del PDF solo admiten Latin-1.
String latin1Safe(String s) => String.fromCharCodes(
    s.replaceAll('…', '...').replaceAll(RegExp('[–—]'), '-').runes.map((r) => r > 255 ? 63 : r));

Future<void> _share(List<int> bytes, String name) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  await Share.shareXFiles([XFile(file.path)], subject: 'Reporte Reactiva');
}

String _fileName(String ext) {
  final d = today();
  return 'reporte_reactiva_${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}.$ext';
}

Future<void> sharePdf(Report r) async {
  final s = r.settings;
  final doc = pw.Document();
  pw.Widget table(List<String> headers, List<List<String>> data) => pw.TableHelper.fromTextArray(
        headers: headers,
        data: [for (final row in data) row.map(latin1Safe).toList()],
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0755C9)),
        cellStyle: const pw.TextStyle(fontSize: 9),
      );
  doc.addPage(pw.MultiPage(
    maxPages: 500,
    pageFormat: PdfPageFormat.a4,
    footer: (c) => pw.Text(latin1Safe('${s?.footer ?? ''}   Página ${c.pageNumber} de ${c.pagesCount}'),
        style: const pw.TextStyle(fontSize: 8)),
    build: (_) => [
      pw.Text(latin1Safe(s?.name ?? 'Reactiva'), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      for (final line in [s?.taxId, s?.address, s?.phone, s?.email])
        if (line != null && line.isNotEmpty) pw.Text(latin1Safe(line)),
      pw.SizedBox(height: 6),
      pw.Text('Reporte financiero: ${r.span.label}'),
      if (r.services == null) pw.Text('Incluye solo los movimientos filtrados.'),
      pw.SizedBox(height: 10),
      table(['Concepto', 'Valor'], [for (final (k, v) in r.summary) [k, Money.format(v)]]),
      for (final e in r.sections.entries)
        if (e.value.isNotEmpty) ...[
          pw.SizedBox(height: 10),
          table([e.key, 'Valor'], [for (final b in e.value) [b.name, Money.format(b.total)]]),
        ],
      pw.SizedBox(height: 14),
      table(['Fecha', 'Tipo', 'Descripción', 'Método', 'Importe'], [
        for (final m in r.rows)
          [fmtDateTime(m.occurredAt), m.kindLabel, m.description, m.paymentMethod, Money.format(m.signed)]
      ]),
    ],
  ));
  await _share(await doc.save(), _fileName('pdf'));
}

Future<void> shareExcel(Report r) async {
  final book = Excel.createExcel();
  final summary = book['Resumen'];
  summary.appendRow([TextCellValue(r.settings?.name ?? 'Reactiva'), TextCellValue(r.span.label)]);
  for (final (k, v) in r.summary) {
    summary.appendRow([TextCellValue(k), DoubleCellValue(v / 100)]);
  }
  for (final e in r.sections.entries) {
    summary.appendRow([TextCellValue('')]);
    summary.appendRow([TextCellValue(e.key)]);
    for (final b in e.value) {
      summary.appendRow([TextCellValue(b.name), DoubleCellValue(b.total / 100)]);
    }
  }
  final moves = book['Movimientos'];
  moves.appendRow([
    for (final h in ['Fecha', 'Tipo', 'Descripción', 'Categoría', 'Método', 'Importe']) TextCellValue(h)
  ]);
  for (final m in r.rows) {
    moves.appendRow([
      TextCellValue(fmtDateTime(m.occurredAt)),
      TextCellValue(m.kindLabel),
      TextCellValue(m.description),
      TextCellValue(m.category),
      TextCellValue(m.paymentMethod),
      DoubleCellValue(m.signed / 100),
    ]);
  }
  book.setDefaultSheet('Resumen');
  book.delete('Sheet1');
  await _share(book.encode()!, _fileName('xlsx'));
}
