/// هروب أحرف LIKE الخاصة (`%` و`_` و`\`) في نص بحث يكتبه المستخدم.
///
/// كل استعلامات DAYN ممرّرة (bound parameters) فلا حقن SQL، لكن `%` أو `_`
/// في نص البحث كانت تُفسَّر كأحرف بدل — مثلًا البحث عن «%» كان يطابق كل
/// الزبائن. تُستخدم مع `ESCAPE '\'` في جملة `LIKE`.
String escapeLikePattern(String input) {
  return input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
