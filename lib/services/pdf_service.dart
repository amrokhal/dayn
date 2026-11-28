import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/money.dart';
import '../domain/entities/ledger_entry.dart';
import '../l10n/strings_ar.dart';

/// خطوط PDF العربية (Amiri المضمّن في التطبيق — SIL OFL).
///
/// لماذا Amiri وليس Tajawal (خط الواجهة)؟ فُحص في المرحلة 7 أن حزمة
/// `pdf` مع Tajawal تُخرج نصًا مستخرجًا (copy/search) منحرفًا (+4 نقاط
/// شفرة) رغم أن العرض المرئي سليم، بينما Amiri يعطي استخراجًا صحيحًا
/// بصيغ العرض التقديمية وعرضًا مرئيًا سليمًا. الواجهة تبقى بخط Tajawal.
/// تُحمَّل الخطوط من الأصول عبر [PdfFonts.load]، وتُمرَّر لخدمة PDF
/// حتى تبقى الخدمة قابلة للاختبار ببايتات خط تُمرَّر مباشرة.
class PdfFonts {
  final pw.Font regular;
  final pw.Font bold;

  const PdfFonts({required this.regular, required this.bold});

  static Future<PdfFonts> load() async {
    final regularData =
        await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Amiri-Bold.ttf');
    return PdfFonts(
      regular: pw.Font.ttf(regularData),
      bold: pw.Font.ttf(boldData),
    );
  }
}

/// صف في كشف الحساب (للعرض في جدول PDF).
class StatementRow {
  final DateTime date;
  final String label;
  final int amountPiasters;
  final int runningBalancePiasters;
  final String? note;

  const StatementRow({
    required this.date,
    required this.label,
    required this.amountPiasters,
    required this.runningBalancePiasters,
    this.note,
  });
}

/// زبون مدين في ملخص التقرير.
class DebtorSummary {
  final String name;
  final int balancePiasters;

  const DebtorSummary({required this.name, required this.balancePiasters});
}

/// بيانات ملخص التقرير (نسخة بسيطة من ReportsData بلا اعتماد على طبقة العرض).
class SummaryReportData {
  final int totalOutstandingPiasters;
  final int totalPaymentsPiasters;
  final int debtorCount;
  final List<DebtorSummary> debtors;
  final int monthPurchasesPiasters;
  final int monthPaymentsPiasters;
  final int todayPurchasesPiasters;
  final int todayPaymentsPiasters;

  const SummaryReportData({
    required this.totalOutstandingPiasters,
    required this.totalPaymentsPiasters,
    required this.debtorCount,
    required this.debtors,
    required this.monthPurchasesPiasters,
    required this.monthPaymentsPiasters,
    required this.todayPurchasesPiasters,
    required this.todayPaymentsPiasters,
  });
}

/// توليد ملفات PDF عربية RTL بخط Amiri المضمّن.
///
/// تحقَّق في المرحلة 7 بأن حزمة `pdf` (3.13) تشكّل الحروف العربية
/// وترتبها RTL بشكل صحيح مع Amiri، وأن النص المستخرج من الملف سليم
/// (بصيغ العرض التقديمية) — فُحص ذلك بملف PDF تجريبي عُرض كصورة
/// وفُحص نصه المستخرج قبل بناء هذه الخدمة.
class PdfService {
  PdfService._();

  static String formatPdfDate(DateTime date) =>
      '${date.day}/${date.month}/${date.year}';

  static String _entryLabel(String entryType) {
    switch (entryType) {
      case 'purchase':
        return StringsAr.invoice;
      case 'payment':
        return StringsAr.payment;
      case 'correction':
        return StringsAr.correction;
      case 'reversal':
        return StringsAr.reversal;
      default:
        return entryType;
    }
  }

  /// صفوف كشف الحساب بترتيب زمني تصاعدي (الأقدم أولًا) مع الرصيد الجاري
  /// بعد كل معاملة، محسوبًا من الصفر.
  ///
  /// القيود الملغاة (`isVoid`) تُستبعد من الجدول والرصيد الجاري حتى
  /// يتطابق الرصيد الأخير مع الرصيد الحالي دائمًا.
  static List<StatementRow> statementRows(List<LedgerEntry> entries) {
    final active = entries.where((e) => !e.isVoid).toList()
      ..sort((a, b) {
        final byDate = a.occurredAt.compareTo(b.occurredAt);
        return byDate != 0
            ? byDate
            : a.createdAt.compareTo(b.createdAt);
      });
    var running = 0;
    final rows = <StatementRow>[];
    for (final entry in active) {
      running += entry.amountPiasters;
      rows.add(
        StatementRow(
          date: entry.occurredAt,
          label: _entryLabel(entry.entryType),
          amountPiasters: entry.amountPiasters,
          runningBalancePiasters: running,
          note: entry.note,
        ),
      );
    }
    return rows;
  }

  static pw.TextStyle _regular(PdfFonts fonts, {double size = 12}) =>
      pw.TextStyle(font: fonts.regular, fontSize: size);

  static pw.TextStyle _bold(PdfFonts fonts, {double size = 12}) =>
      pw.TextStyle(font: fonts.bold, fontSize: size);

  static pw.Widget _header(PdfFonts fonts, String title) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(title, style: _bold(fonts, size: 22)),
        pw.SizedBox(height: 4),
        pw.Text(
          StringsAr.appName,
          style: _regular(fonts, size: 14),
        ),
        pw.Divider(thickness: 2),
        pw.SizedBox(height: 8),
      ],
    );
  }

  static pw.Widget _footer(PdfFonts fonts, DateTime generatedAt) {
    // التذييل يُبنى خارج Directionality محتوى الصفحة، لذا يحتاج
    // اتجاه RTL خاصًا به وإلا ظهر النص العربي معكوسًا.
    return pw.Directionality(
      textDirection: pw.TextDirection.rtl,
      child: pw.Text(
        '${StringsAr.statementGeneratedAt}: ${formatPdfDate(generatedAt)}',
        style: _regular(fonts, size: 10),
      ),
    );
  }

  /// كشف حساب زبون كامل (PDF).
  static Future<Uint8List> customerStatement({
    required PdfFonts fonts,
    required String customerName,
    String? customerPhone,
    required int balancePiasters,
    required int totalPurchasesPiasters,
    required int totalPaymentsPiasters,
    required List<LedgerEntry> entries,
    required DateTime generatedAt,
  }) async {
    final rows = statementRows(entries);
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        // مستند طويل مشروع (كشف بمئات الصفوف / ملخص بمئات المدينين)
        // يحتاج أكثر من حد الحزمة الافتراضي (20 صفحة) — الحد هنا
        // صمام أمان ضد حلقة لا نهائية فقط، لا حد حقيقي (المرحلة 9).
        maxPages: 200,
        footer: (context) => _footer(fonts, generatedAt),
        // مهم: جدول المعاملات عنصر مباشر في `build` لا داخل `Column`
        // (المرحلة 9): الجدول داخل عمود لا ينقسم عبر الصفحات، فكشف
        // بأكثر من ~20 صفًا كان يرمي `PdfTooBigPageException`.
        // كعنصر مباشر ينقسم `pw.Table` تلقائيًا عبر الصفحات.
        // (صف الترويسة يظهر في الصفحة الأولى فقط — قيد موثّق.)
        build: (context) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _header(fonts, StringsAr.customerStatement),
                pw.Text(customerName, style: _bold(fonts, size: 18)),
                if (customerPhone != null && customerPhone.isNotEmpty)
                  pw.Text(
                    '${StringsAr.phone}: $customerPhone',
                    style: _regular(fonts, size: 12),
                  ),
                pw.SizedBox(height: 12),
                _totalsTable(fonts, [
                  (
                    label: StringsAr.currentBalance,
                    value: Money.formatPiasters(balancePiasters),
                  ),
                  (
                    label: StringsAr.totalPurchases,
                    value: Money.formatPiasters(totalPurchasesPiasters),
                  ),
                  (
                    label: StringsAr.totalPayments,
                    value: Money.formatPiasters(totalPaymentsPiasters),
                  ),
                ]),
                pw.SizedBox(height: 16),
                if (rows.isEmpty)
                  pw.Text(
                    StringsAr.noHistoryYet,
                    style: _regular(fonts, size: 12),
                  ),
              ],
            ),
          ),
          if (rows.isNotEmpty)
            pw.Directionality(
              textDirection: pw.TextDirection.rtl,
              child: _statementTable(fonts, rows),
            ),
        ],
      ),
    );
    return doc.save();
  }

  static pw.Widget _totalsTable(
    PdfFonts fonts,
    List<({String label, String value})> totals,
  ) {
    // ملاحظة: حزمة pdf تطبّق مفاتيح columnWidths على الأعمدة بالترتيب
    // المرئي (من اليسار)، لا بالترتيب المنطقي؛ في RTL العمود الأيمن
    // (التسمية) هو المفتاح 1، والأيسر (القيمة) هو المفتاح 0.
    return pw.Table(
      border: pw.TableBorder.all(),
      columnWidths: const {
        0: pw.FlexColumnWidth(1),
        1: pw.FlexColumnWidth(2),
      },
      children: totals
          .map(
            (t) => pw.TableRow(
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Text(t.label, style: _regular(fonts, size: 13)),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Text(
                    t.value,
                    style: _bold(fonts, size: 13),
                    textAlign: pw.TextAlign.left,
                  ),
                ),
              ],
            ),
          )
          .toList(),
    );
  }

  static pw.Widget _statementTable(PdfFonts fonts, List<StatementRow> rows) {
    // الأعمدة بالترتيب المرئي (من اليسار): الرصيد الجاري، المبلغ،
    // البيان، التاريخ — انظر ملاحظة _totalsTable عن مفاتيح الأعمدة.
    return pw.Table(
      border: pw.TableBorder.all(),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.2),
        1: pw.FlexColumnWidth(1),
        2: pw.FlexColumnWidth(1.4),
        3: pw.FlexColumnWidth(1.2),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey300),
          children: [
            _cell(fonts, StringsAr.date, bold: true),
            _cell(fonts, StringsAr.statementEntry, bold: true),
            _cell(fonts, StringsAr.amount, bold: true),
            _cell(fonts, StringsAr.runningBalance, bold: true),
          ],
        ),
        ...rows.map(
          (row) => pw.TableRow(
            children: [
              _cell(fonts, formatPdfDate(row.date)),
              _cell(
                fonts,
                row.note != null && row.note!.isNotEmpty
                    ? '${row.label} — ${row.note}'
                    : row.label,
              ),
              _cell(
                fonts,
                '${row.amountPiasters > 0 ? '+' : '−'}'
                '${Money.formatPiasters(row.amountPiasters.abs())}',
                color: row.amountPiasters > 0
                    ? PdfColors.red800
                    : PdfColors.green800,
              ),
              _cell(
                fonts,
                Money.formatPiasters(row.runningBalancePiasters),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _cell(
    PdfFonts fonts,
    String text, {
    bool bold = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        style: bold
            ? _bold(fonts, size: 11).copyWith(color: color)
            : _regular(fonts, size: 11).copyWith(color: color),
      ),
    );
  }

  /// ملخص التقرير العام (PDF): إجمالي الديون، ملخص اليوم والشهر، المدينون.
  static Future<Uint8List> summaryReport({
    required PdfFonts fonts,
    required SummaryReportData data,
    required DateTime generatedAt,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        // مستند طويل مشروع (كشف بمئات الصفوف / ملخص بمئات المدينين)
        // يحتاج أكثر من حد الحزمة الافتراضي (20 صفحة) — الحد هنا
        // صمام أمان ضد حلقة لا نهائية فقط، لا حد حقيقي (المرحلة 9).
        maxPages: 200,
        footer: (context) => _footer(fonts, generatedAt),
        // جدول المدينين عنصر مباشر في `build` لا داخل `Column`
        // (المرحلة 9 — نفس سبب إصلاح كشف الحساب: الجدول داخل عمود
        // لا ينقسم عبر الصفحات).
        build: (context) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _header(fonts, StringsAr.summaryReportTitle),
                _totalsTable(fonts, [
                  (
                    label: StringsAr.totalOutstanding,
                    value: Money.formatPiasters(
                      data.totalOutstandingPiasters,
                    ),
                  ),
                  (
                    label: StringsAr.debtorsCount,
                    value: '${data.debtorCount}',
                  ),
                  (
                    label: StringsAr.totalPaymentsReceived,
                    value: Money.formatPiasters(
                      data.totalPaymentsPiasters,
                    ),
                  ),
                ]),
                pw.SizedBox(height: 16),
                pw.Text(StringsAr.thisMonth, style: _bold(fonts, size: 16)),
                pw.SizedBox(height: 6),
                _totalsTable(fonts, [
                  (
                    label: StringsAr.monthPurchases,
                    value: Money.formatPiasters(
                      data.monthPurchasesPiasters,
                    ),
                  ),
                  (
                    label: StringsAr.monthPayments,
                    value: Money.formatPiasters(data.monthPaymentsPiasters),
                  ),
                ]),
                pw.SizedBox(height: 16),
                pw.Text(StringsAr.today, style: _bold(fonts, size: 16)),
                pw.SizedBox(height: 6),
                _totalsTable(fonts, [
                  (
                    label: StringsAr.todayPurchases,
                    value: Money.formatPiasters(
                      data.todayPurchasesPiasters,
                    ),
                  ),
                  (
                    label: StringsAr.todayPayments,
                    value: Money.formatPiasters(data.todayPaymentsPiasters),
                  ),
                ]),
                pw.SizedBox(height: 16),
                pw.Text(StringsAr.debtors, style: _bold(fonts, size: 16)),
                pw.SizedBox(height: 6),
                if (data.debtors.isEmpty)
                  pw.Text(StringsAr.noDebtors, style: _regular(fonts)),
              ],
            ),
          ),
          if (data.debtors.isNotEmpty)
            pw.Directionality(
              textDirection: pw.TextDirection.rtl,
              child: pw.Table(
                border: pw.TableBorder.all(),
                // بالترتيب المرئي (من اليسار): الرصيد، الاسم.
                columnWidths: const {
                  0: pw.FlexColumnWidth(1),
                  1: pw.FlexColumnWidth(2),
                },
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.grey300,
                    ),
                    children: [
                      _cell(fonts, StringsAr.name, bold: true),
                      _cell(fonts, StringsAr.balance, bold: true),
                    ],
                  ),
                  ...data.debtors.map(
                    (d) => pw.TableRow(
                      children: [
                        _cell(fonts, d.name),
                        _cell(
                          fonts,
                          Money.formatPiasters(d.balancePiasters),
                          color: PdfColors.red800,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return doc.save();
  }
}
