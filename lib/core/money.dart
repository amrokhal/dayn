/// قيمة مالية — تُحفظ دائمًا كعدد صحيح بالقروش (1 جنيه = 100 قرش).
///
/// لا يُستخدم `double` أبدًا للمال في أي طبقة (قاعدة NFR-02 / §3.1).
/// العرض بالأرقام الغربية (0-9) حسب إجابة المستخدم (2026-11-28).
class Money {
  /// المبلغ بالقروش. قد يكون سالبًا في قيود الدفتر (دفعة / عكس).
  final int piasters;

  const Money(this.piasters);

  /// إنشاء من جنيهات صحيحة (مثال: 30 جنيهًا = 3000 قرش).
  ///
  /// ضرب محمي من الفيض (المرحلة 9): `pounds * 100` كان يلتف بصمت
  /// عند تجاوز 64 بت.
  factory Money.fromPounds(int pounds) {
    if (pounds.abs() > maxPounds) {
      throw ArgumentError('المبلغ يتجاوز الحد الأقصى: $pounds جنيهًا');
    }
    return Money(pounds * 100);
  }

  /// أكبر عدد جنيهات يتحول إلى قروش دون فيض (64 بت).
  static const int maxPounds = 92233720368547758;

  static const Money zero = Money(0);

  Money operator +(Money other) => Money(piasters + other.piasters);

  Money operator -(Money other) => Money(piasters - other.piasters);

  Money operator -() => Money(-piasters);

  bool operator <(Money other) => piasters < other.piasters;

  bool operator <=(Money other) => piasters <= other.piasters;

  bool operator >(Money other) => piasters > other.piasters;

  bool operator >=(Money other) => piasters >= other.piasters;

  bool get isZero => piasters == 0;

  bool get isPositive => piasters > 0;

  bool get isNegative => piasters < 0;

  /// تنسيق للعرض: أرقام غربية بفواصل آلاف + «ج.س».
  /// مثال: 3000 قرش ← «30 ج.س» — 125000 قرش ← «1,250 ج.س».
  String format() {
    final abs = piasters.abs();
    final pounds = abs ~/ 100;
    final cents = abs % 100;
    final grouped = _groupThousands(pounds);
    final sign = piasters < 0 ? '-' : '';
    if (cents == 0) {
      return '$sign$grouped ج.س';
    }
    return '$sign$grouped.${cents.toString().padLeft(2, '0')} ج.س';
  }

  static String _groupThousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  /// تنسيق سريع من قروش خام.
  static String formatPiasters(int piasters) => Money(piasters).format();

  @override
  bool operator ==(Object other) =>
      other is Money && other.piasters == piasters;

  @override
  int get hashCode => piasters.hashCode;

  @override
  String toString() => 'Money($piasters piasters)';
}
