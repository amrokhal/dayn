import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/strings_ar.dart';
import '../../services/backup_service.dart';
import '../providers/providers.dart';
import '../providers/screen_providers.dart';
import '../widgets/common.dart';

/// الإعدادات (المسار `/settings`).
///
/// - العملة ثابتة: الجنيه السوداني (SDG).
/// - اللغة: العربية فقط.
/// - النسخ الاحتياطي: تصدير ملف قاعدة البيانات ومشاركته ليحفظه المستخدم
///   في مكان آمن (التنزيلات، Drive، واتساب...).
/// - الاستعادة: اختيار ملف نسخة، تأكيد الاستبدال، تحقق كامل من الملف
///   قبل استبدال قاعدة البيانات الحالية (المرحلة 7).
/// - لا PIN ولا اسم دكان إطلاقًا (قرار المستخدم 2026-11-28).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// تصدير نسخة احتياطية ومشاركتها عبر ورقة مشاركة النظام.
  Future<void> _backup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final dbPath = await BackupService.databasePath();
      final tempDir = await getTemporaryDirectory();
      final file = await BackupService.exportBackup(
        dbPath: dbPath,
        destinationDir: tempDir,
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: StringsAr.backupDone,
        ),
      );
    } on BackupValidationException {
      _showMessage(StringsAr.backupError);
    } catch (_) {
      _showMessage(StringsAr.backupError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// استعادة نسخة احتياطية: اختيار الملف، تأكيد، تحقق، استبدال.
  Future<void> _restore() async {
    if (_busy) return;
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['db'],
    );
    if (picked == null || picked.path == null) return;
    final backupPath = picked.path!;

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(StringsAr.restoreConfirmTitle),
        content: Text(StringsAr.restoreConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(StringsAr.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(StringsAr.restore),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      final dbPath = await BackupService.databasePath();
      // التحقق أولًا قبل لمس قاعدة البيانات الحالية.
      await BackupService.validateBackupFile(backupPath);
      // إغلاق قاعدة البيانات المفتوحة قبل استبدال ملفها.
      final db = await ref.read(databaseProvider.future);
      await db.close();
      await BackupService.restoreBackup(
        backupPath: backupPath,
        dbPath: dbPath,
      );
      ref.invalidate(databaseProvider);
      bumpRefreshTick(ref);
      _showMessage(StringsAr.restoreDone);
    } on BackupValidationException {
      _showMessage(StringsAr.backupInvalid);
    } catch (_) {
      _showMessage(StringsAr.restoreError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(StringsAr.settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.attach_money),
                  title: Text(StringsAr.currency),
                  subtitle: Text(StringsAr.currencyValue),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.language),
                  title: Text(StringsAr.language),
                  subtitle: Text(StringsAr.languageValue),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          BigButton(
            label: StringsAr.backup,
            icon: Icons.backup,
            onPressed: _busy ? null : _backup,
          ),
          const SizedBox(height: 12),
          BigButton(
            label: StringsAr.restore,
            icon: Icons.restore,
            onPressed: _busy ? null : _restore,
          ),
          const SizedBox(height: 24),
          Text(StringsAr.about, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    StringsAr.appName,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    StringsAr.appDescription,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${StringsAr.version}: ${StringsAr.versionValue}',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
