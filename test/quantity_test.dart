import 'package:dayn/core/quantity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Quantity — ملي-وحدة وقاعدة التقريب', () {
    test('تحويل نص عشري إلى ملي-وحدة', () {
      expect(Quantity.fromDecimalString('1.5').milli, 1500);
      expect(Quantity.fromDecimalString('2').milli, 2000);
      expect(Quantity.fromDecimalString('0.25').milli, 250);
      expect(Quantity.fromDecimalString('1.250').milli, 1250);
      expect(Quantity.fromDecimalString('  3.5  ').milli, 3500);
    });

    test('أرقام عربية مشرقية وفاصلة عربية', () {
      expect(Quantity.fromDecimalString('١.٥').milli, 1500);
      expect(Quantity.fromDecimalString('1٫5').milli, 1500);
    });

    test('نص غير صالح يرمي FormatException', () {
      expect(() => Quantity.fromDecimalString('0'), throwsFormatException);
      expect(() => Quantity.fromDecimalString('-1'), throwsFormatException);
      expect(() => Quantity.fromDecimalString('abc'), throwsFormatException);
      expect(() => Quantity.fromDecimalString(''), throwsFormatException);
    });

    test('قاعدة التقريب: (كمية × سعر + 500) / 1000', () {
      // مثال §3.4: 1.5 كجم سكر بسعر 2000 قرش/كجم = 3000 قرش.
      expect(Quantity.lineTotalFor(1500, 2000), 3000);
      // 1 كجم بسعر 1000 قرش = 1000 قرش.
      expect(Quantity.lineTotalFor(1000, 1000), 1000);
      // 0.333 كجم بسعر 100 قرش = 33.3 قرش → 33 (تقريب لأسفل).
      expect(Quantity.lineTotalFor(333, 100), 33);
      // 0.335 كجم بسعر 100 قرش = 33.5 قرش → 34 (تقريب لأعلى).
      expect(Quantity.lineTotalFor(335, 100), 34);
      // 2.5 قطعة بسعر 750 قرش = 1875 قرش.
      expect(Quantity.lineTotalFor(2500, 750), 1875);
    });

    test('تنسيق بدون أصفار زائدة', () {
      expect(const Quantity(1500).format(), '1.5');
      expect(const Quantity(1000).format(), '1');
      expect(const Quantity(1250).format(), '1.25');
      expect(const Quantity(250).format(), '0.25');
      expect(const Quantity(1500).formatWithUnit('كجم'), '1.5 كجم');
    });
  });
}
