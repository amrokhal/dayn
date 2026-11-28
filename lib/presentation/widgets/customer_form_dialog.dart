import 'package:flutter/material.dart';

import '../../l10n/strings_ar.dart';

/// حوار إضافة/تعديل زبون (يُستخدم في قائمة الزبائن وشاشة التفاصيل).
///
/// يملك المتحكمات في [State] ويتخلص منها في [State.dispose] فقط.
///
/// لا يجوز إنشاء المتحكمات خارج الحوار والتخلص منها بعد عودة `showDialog`،
/// لأن الحوار يبقى في الشجرة أثناء حركة الخروج، وأي إعادة بناء فيها
/// تلمس المتحكم بعد التخلص منه فيرمي «used after being disposed».
/// (اكتُشف هذا الخطأ باختبارات المرحلة 4 — كان الحوار القديم يتخلص من
/// المتحكمات فور `pop` فتظهر استثناءات أثناء حركة الإغلاق).
class CustomerFormDialog extends StatefulWidget {
  final String title;
  final String? initialName;
  final String? initialPhone;
  final String? initialNotes;

  /// يُستدعى عند الحفظ بالاسم (غير فارغ) والهاتف والملاحظات
  /// (`null` عند التفريغ). يرمي عند فشل الحفظ.
  final Future<void> Function(String name, String? phone, String? notes)
      onSave;

  const CustomerFormDialog({
    super.key,
    required this.title,
    this.initialName,
    this.initialPhone,
    this.initialNotes,
    required this.onSave,
  });

  @override
  State<CustomerFormDialog> createState() => _CustomerFormDialogState();
}

class _CustomerFormDialogState extends State<CustomerFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _notesController;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName ?? '');
    _phoneController =
        TextEditingController(text: widget.initialPhone ?? '');
    _notesController =
        TextEditingController(text: widget.initialNotes ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(StringsAr.errorEmptyCustomerName)),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final phone = _phoneController.text.trim();
      final notes = _notesController.text.trim();
      await widget.onSave(
        name,
        phone.isEmpty ? null : phone,
        notes.isEmpty ? null : notes,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(StringsAr.errorInvalidInput)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('customer-form-name'),
              controller: _nameController,
              // حد الطول يطابق مستودع الزبائن (المرحلة 9)؛ بلا عدّاد ظاهر.
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: StringsAr.name,
                border: OutlineInputBorder(),
                counterText: '',
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('customer-form-phone'),
              controller: _phoneController,
              maxLength: 30,
              decoration: InputDecoration(
                labelText: '${StringsAr.phone} (${StringsAr.optional})',
                border: const OutlineInputBorder(),
                counterText: '',
              ),
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('customer-form-notes'),
              controller: _notesController,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: '${StringsAr.notes} (${StringsAr.optional})',
                border: const OutlineInputBorder(),
                counterText: '',
              ),
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(StringsAr.cancel),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(StringsAr.save),
        ),
      ],
    );
  }
}
