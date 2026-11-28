/// كمية — تُحفظ دائمًا كعدد صحيح بالملي-وحدة (×1000).
///
/// مثال: 1.250 كجم = 1250. لا يُستخدم `double` للكميات المالية (§3.1).
///
/// قاعدة التقريب لإجمالي السطر (من §3.2):
/// `line_total = (quantity_milli * unit_price + 500) / 1000`
/// (تقريب لأقرب قرش، والقسمة صحيحة تقطع الكسر في SQLite وDart معًا).
class Quantity {
  /// الكمية ×1000. يجب أن تكون > 0 في أصناف الفواتير (قاعدة F-09).
  final int milli;

  const Quantity(this.milli);

  /// تحويل نص عشري إلى ملي-وحدة.
  /// يقبل «1.5» و«2» و«0.25» و«1.250»، والأرقام العربية المشرقية (١.٥)
  /// والفاصلة العشرية العربية «٫». يُرمى [FormatException] عند إدخال غير صالح.
  ///
  /// حدود أمان (المرحلة 9): قيم غير منتهية مثل `1e400` (تصبح `Infinity`)
  /// كانت ترمي `UnsupportedError` خامًا بدل [FormatException]، والقيم
  /// المنتهية الضخمة كانت تُقصّ بصمت إلى أقصى `int` عند `.round()`.
  /// الكمية القصوى 1,000,000 وحدة كاملة — أعلى بكثير من أي كمية دكان.
  static const int maxMilli = 1000000000;

  factory Quantity.fromDecimalString(String input) {
    var s = input.trim();
    // تحويل الأرقام العربية المشرقية إلى غربية.
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    const western = '0123456789';
    for (var i = 0; i < eastern.length; i++) {
      s = s.replaceAll(eastern[i], western[i]);
    }
    s = s.replaceAll('٫', '.').replaceAll(',', '.');
    final value = double.tryParse(s);
    if (value == null || !value.isFinite || value <= 0) {
      throw FormatException('كمية غير صالحة: $input');
    }
    // الفحص قبل الضرب: `value * 1000` لقيمة ضخمة منتهية (مثل 1e300)
    // يصبح `Infinity` فيرمي `.round()` خطأً خامًا.
    if (value > maxMilli / 1000) {
      throw FormatException('كمية غير صالحة: $input');
    }
    // تقريب لأقرب ملي-وحدة (3 خانات عشرية كحد أقصى).
    final milli = (value * 1000).round();
    if (milli <= 0 || milli > maxMilli) {
      throw FormatException('كمية غير صالحة: $input');
    }
    return Quantity(milli);
  }

  /// الكمية كعدد عشري للعرض فقط (لا يُستخدم في الحسابات المالية).
  double get asDecimal => milli / 1000;

  /// إجمالي السطر بالقروش لسعر وحدة معطى (بالقروش)، مع التقريب لأقرب قرش.
  int lineTotal(int unitPricePiasters) =>
      lineTotalFor(milli, unitPricePiasters);

  /// قاعدة التقريب المشتركة بين كود التطبيق وقيود SQLite.
  ///
  /// ضرب محمي من الفيض (المرحلة 9): ضرب `int` في Dart يلتف بصمت عند
  /// تجاوز 64 بت، فكان إجمالي سطر بكمية وسعر ضخمين يُحسب خطأً بدل الرفض.
  /// يُرمى [ArgumentError] عند الفيض؛ حالة الاستخدام تحوّله إلى
  /// [InvalidInputException] (انظر `AddPurchaseUseCase`).
  static int lineTotalFor(int quantityMilli, int unitPricePiasters) {
    if (quantityMilli > 0 &&
        unitPricePiasters >
            (maxInt64 - 500) ~/ quantityMilli) {
      throw ArgumentError(
        'إجمالي السطر يتجاوز الحد الأقصى: '
        '$quantityMilli × $unitPricePiasters',
      );
    }
    return (quantityMilli * unitPricePiasters + 500) ~/ 1000;
  }

  /// أكبر قيمة `int` في Dart (64 بت موقّعة).
  static const int maxInt64 = 9223372036854775807;

  /// تنسيق للعرض بدون أصفار زائدة: 1500 ← «1.5»، 1000 ← «1»، 1250 ← «1.25».
  String format() {
    final whole = milli ~/ 1000;
    final fraction = milli % 1000;
    if (fraction == 0) {
      return whole.toString();
    }
    final frac = fraction.toString().padLeft(3, '0');
    return '$whole.${frac.replaceAll(RegExp(r'0+$'), '')}';
  }

  /// تنسيق مع الوحدة الحرة: «1.5 كجم».
  String formatWithUnit(String unit) => '${format()} $unit';

  @override
  bool operator ==(Object other) =>
      other is Quantity && other.milli == milli;

  @override
  int get hashCode => milli.hashCode;

  @override
  String toString() => 'Quantity($milli milli)';
}
