import 'package:dayn/core/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money — أعداد صحيحة بالقروش فقط', () {
    test('إنشاء من جنيهات', () {
      expect(Money.fromPounds(30).piasters, 3000);
      expect(Money.fromPounds(0), Money.zero);
    });

    test('جمع وطرح', () {
      expect((Money.fromPounds(50) - Money.fromPounds(20)).piasters, 3000);
      expect((Money(5000) + Money(2000)).piasters, 7000);
      expect((-Money(2000)).piasters, -2000);
    });

    test('مقارنات', () {
      expect(Money(3000) < Money(3001), isTrue);
      expect(Money(3000) <= Money(3000), isTrue);
      expect(Money(3001) > Money(3000), isTrue);
      expect(Money(0).isZero, isTrue);
      expect(Money(-5).isNegative, isTrue);
      expect(Money(5).isPositive, isTrue);
    });

    test('تنسيق بأرقام غربية وفواصل آلاف', () {
      expect(Money(3000).format(), '30 ج.س');
      expect(Money(125000).format(), '1,250 ج.س');
      expect(Money(100).format(), '1 ج.س');
      expect(Money(0).format(), '0 ج.س');
      expect(Money(150).format(), '1.50 ج.س');
      expect(Money(-3000).format(), '-30 ج.س');
      expect(Money.formatPiasters(5000), '50 ج.س');
    });

    test('مساواة', () {
      expect(Money(3000), Money(3000));
      expect(Money(3000) == Money(3001), isFalse);
    });
  });
}
