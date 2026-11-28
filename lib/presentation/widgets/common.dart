import 'package:flutter/material.dart';

import '../../l10n/strings_ar.dart';

/// مكونات مشتركة لشاشات DAYN (المرحلة 3).
///
/// كل النصوص من [StringsAr] — لا نصوص عربية مكتوبة هنا مباشرة.

/// زر كبير: ارتفاع أدنى 56 وحجم خط 18.
class BigButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final child = Text(
      label,
      style: const TextStyle(fontSize: 18, fontFamily: 'Tajawal'),
    );
    if (icon != null) {
      return ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: child,
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
        ),
      );
    }
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
      ),
      child: child,
    );
  }
}

/// حالة فارغة: أيقونة + رسالة.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const EmptyState({super.key, required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// عرض خطأ مع زر إعادة المحاولة.
class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              child: Text(StringsAr.retry),
            ),
          ],
        ),
      ),
    );
  }
}

/// تنسيق تاريخ قصير بالأرقام الغربية: يوم/شهر/سنة.
String formatDaynDate(DateTime date) =>
    '${date.day}/${date.month}/${date.year}';

/// تحويل نص مبلغ بالجنيه إلى قروش (عدد صحيح).
///
/// يقبل الأرقام الغربية والمشرقية (٠-٩)، والنقطة أو الفاصلة كفاصل عشري.
/// يُعيد القروش مقرّبة لأقرب قرش، أو `null` عند إدخال غير صالح أو سالب.
int? parsePoundsToPiasters(String text) {
  var s = text.trim();
  if (s.isEmpty) return null;
  const eastern = '٠١٢٣٤٥٦٧٨٩';
  const western = '0123456789';
  for (var i = 0; i < eastern.length; i++) {
    s = s.replaceAll(eastern[i], western[i]);
  }
  s = s.replaceAll('٫', '.').replaceAll(',', '.');
  final value = double.tryParse(s);
  // حدود أمان (المرحلة 9): قيم غير منتهية مثل `1e400`، وقيم ضخمة كانت
  // تُقصّ بصمت إلى أقصى `int` عند `.round()`. الحد 9e16 جنيهًا
  // (= 9e18 قرشًا، دون أقصى `int` بقليل).
  if (value == null || !value.isFinite || value < 0 || value > 9e16) {
    return null;
  }
  return (value * 100).round();
}
