import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_text.dart';
import '../../core/widgets/ui.dart';
import '../../l10n/app_localizations.dart';
import '../../models/app_runtime_settings.dart';
import '../../models/app_user_role.dart';

/// One settings screen for every role; sections appear only where relevant.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, required this.role});

  final AppUserRole role;

  bool get _isStaff => role == AppUserRole.admin || role == AppUserRole.teacher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.colors;
    final settings = ref.watch(settingsProvider);
    final firebase = ref.watch(firebaseServiceProvider);
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final languageCode = settings.localeCode;

    return LargeTitlePage(
      title: l10n.settings,
      children: [
        if (!firebase.isEnabled)
          StatusCard(icon: Icons.info_outline_rounded, title: l10n.demoBadge, message: l10n.demoBody),
        if (user != null)
          Section(
            header: l10n.account,
            children: [
              AppTile(
                leading: InitialsAvatar(name: user.displayName, size: 40, color: colors.accent),
                title: user.displayName,
                subtitle: user.email,
              ),
              AppTile(
                title: l10n.institution,
                trailing: Text(user.tenantId),
                semanticLabel: '${l10n.institution}: ${user.tenantId}. ${l10n.copy}',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: user.tenantId));
                  showToast(context, l10n.copied);
                },
              ),
              AppTile(title: l10n.role, trailing: Text(l10n.roleLabel(user.role))),
            ],
          ),
        if (_isStaff) ...[
          Section(
            header: l10n.detectionRange,
            footer: l10n.rangeHint,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SegmentedPicker<DetectionRange>(
                  value: settings.range,
                  options: {
                    DetectionRange.near: l10n.rangeNear,
                    DetectionRange.room: l10n.rangeRoom,
                    DetectionRange.hall: l10n.rangeHall,
                  },
                  onChanged: (value) =>
                      ref.read(settingsProvider.notifier).update((s) => s.copyWith(range: value)),
                ),
              ),
            ],
          ),
          Section(
            header: l10n.attendance,
            footer: l10n.requireClassCodeHint,
            children: [
              MergeSemantics(
                child: AppTile(
                  title: l10n.requireClassCode,
                  trailing: Switch.adaptive(
                    value: settings.requireClassCode,
                    onChanged: (v) =>
                        ref.read(settingsProvider.notifier).update((s) => s.copyWith(requireClassCode: v)),
                  ),
                ),
              ),
              AppTile(
                title: l10n.duplicateWarning,
                trailing: Text(_windowLabel(l10n, settings.duplicateWindowMinutes)),
                showChevron: true,
                onTap: () => _pickDuplicateWindow(context, ref, settings.duplicateWindowMinutes),
              ),
            ],
          ),
        ],
        if (role == AppUserRole.student)
          Section(
            footer: l10n.autoCheckInHint,
            children: [
              MergeSemantics(
                child: AppTile(
                  title: l10n.autoCheckIn,
                  trailing: Switch.adaptive(
                    value: settings.autoCheckIn,
                    onChanged: (v) => ref.read(settingsProvider.notifier).update((s) => s.copyWith(autoCheckIn: v)),
                  ),
                ),
              ),
            ],
          ),
        Section(
          children: [
            AppTile(
              leading: IconBadge(Icons.language_rounded, color: colors.accent),
              title: l10n.language,
              trailing: Text(
                languageCode.isEmpty ? l10n.systemDefault : AppLocalizations.languageNames[languageCode] ?? languageCode,
              ),
              showChevron: true,
              onTap: () => showLanguagePicker(context, ref),
            ),
          ],
        ),
        if (role == AppUserRole.admin && firebase.isEnabled)
          Section(
            header: l10n.security,
            footer: l10n.rotateKeyBody,
            children: [
              AppTile(
                leading: IconBadge(Icons.key_rounded, color: colors.warning),
                title: l10n.rotateKey,
                onTap: () => _rotateKey(context, ref),
              ),
            ],
          ),
        Section(
          header: l10n.about,
          footer: l10n.privacyNote,
          children: [
            if (!firebase.isEnabled)
              AppTile(
                title: l10n.switchRole,
                showChevron: true,
                onTap: () {
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  ref.read(appRoleProvider.notifier).setRole(AppUserRole.unknown);
                },
              )
            else
              AppTile(
                title: l10n.signOut,
                destructive: true,
                onTap: () => _signOut(context, ref),
              ),
          ],
        ),
      ],
    );
  }

  String _windowLabel(AppLocalizations l10n, int minutes) => minutes <= 0 ? l10n.off : l10n.minutes(minutes);

  Future<void> _pickDuplicateWindow(BuildContext context, WidgetRef ref, int current) async {
    final l10n = context.l10n;
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Section(
            header: l10n.duplicateWarning,
            children: [
              for (final option in AppRuntimeSettings.duplicateWindowOptions)
                _CheckTile(
                  label: _windowLabel(l10n, option),
                  selected: option == current,
                  onTap: () => Navigator.of(context).pop(option),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(duplicateWindowMinutes: picked));
    }
  }

  Future<void> _rotateKey(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final ok = await confirm(
      context,
      title: l10n.rotateKey,
      message: l10n.rotateKeyBody,
      confirmLabel: l10n.rotateKey,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (!ok || !context.mounted) {
      return;
    }
    try {
      final key = await ref.read(firebaseServiceProvider).rotateTenantKey();
      await ref.read(hiveServiceProvider).saveTenantKey(key.key, key.version);
      // Re-provision students now so phones pick up new codes quickly.
      await ref.read(attendanceRepositoryProvider).prepareTeacher();
      if (context.mounted) {
        showToast(context, l10n.rotateKeyDone);
      }
    } catch (error) {
      if (context.mounted) {
        showToast(context, errorText(l10n, error));
      }
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final ok = await confirm(
      context,
      title: l10n.signOut,
      message: '',
      confirmLabel: l10n.signOut,
      cancelLabel: l10n.cancel,
      destructive: true,
    );
    if (!ok) {
      return;
    }
    await ref.read(bleServiceProvider).stopCheckIn();
    await ref.read(hiveServiceProvider).clearUserData();
    ref.read(studentProfileProvider.notifier).state = null;
    if (context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    await ref.read(firebaseServiceProvider).signOut();
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: AppTile(
        title: label,
        trailing: selected ? Icon(Icons.check_rounded, color: context.colors.accent) : null,
        onTap: onTap,
      ),
    );
  }
}

/// Language list shown in each language's own name. Usable before sign-in.
Future<void> showLanguagePicker(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final current = ref.read(settingsProvider).localeCode;
  final picked = await showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Section(
          header: l10n.language,
          children: [
            _CheckTile(label: l10n.systemDefault, selected: current.isEmpty, onTap: () => Navigator.of(context).pop('')),
            for (final entry in AppLocalizations.languageNames.entries)
              _CheckTile(
                label: entry.value,
                selected: current == entry.key,
                onTap: () => Navigator.of(context).pop(entry.key),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked != null) {
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(localeCode: picked));
  }
}
