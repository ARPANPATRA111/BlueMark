import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/app_user.dart';
import '../../../models/app_user_role.dart';

final _statsProvider = FutureProvider.autoDispose<({int students, int staff, int sessions})>((ref) {
  ref.watch(currentUidProvider);
  return ref.read(firebaseServiceProvider).fetchTenantStats();
});

/// Admin home: what needs attention first (approvals), then the numbers.
class AdminOverviewScreen extends ConsumerStatefulWidget {
  const AdminOverviewScreen({super.key});

  @override
  ConsumerState<AdminOverviewScreen> createState() => _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends ConsumerState<AdminOverviewScreen> {
  @override
  void initState() {
    super.initState();
    // Backfill the institution document and provision student keys so new
    // students can check in without waiting for a teacher.
    unawaited(ref.read(firebaseServiceProvider).ensureTenantDocument().catchError((Object _) {}));
    unawaited(ref.read(attendanceRepositoryProvider).prepareTeacher());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final stats = ref.watch(_statsProvider).valueOrNull;
    final users = ref.watch(tenantUsersProvider).valueOrNull ?? const <AppUser>[];
    final pending = users.where((u) => u.role == AppUserRole.pendingTeacher && u.isActive).toList(growable: false);

    return LargeTitlePage(
      title: l10n.overview,
      onRefresh: () async {
        ref.invalidate(_statsProvider);
        await ref.read(attendanceRepositoryProvider).prepareTeacher();
      },
      children: [
        if (pending.isNotEmpty)
          Section(
            header: l10n.pendingApprovals,
            dividerIndent: 64,
            children: [for (final u in pending) _PendingTile(user: u)],
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Row(
            children: [
              _Stat(label: l10n.statStudents, value: stats?.students),
              const SizedBox(width: 10),
              _Stat(label: l10n.statStaff, value: stats?.staff),
              const SizedBox(width: 10),
              _Stat(label: l10n.statSessions, value: stats?.sessions),
            ],
          ),
        ),
        if (user != null)
          Section(
            header: l10n.institutionCode,
            footer: l10n.shareCodeHint,
            children: [
              AppTile(
                leading: const IconBadge(Icons.apartment_rounded),
                title: user.tenantId,
                trailing: Text(l10n.copy, style: TextStyle(color: context.colors.accent)),
                semanticLabel: '${l10n.institutionCode}: ${user.tenantId}. ${l10n.copy}',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: user.tenantId));
                  showToast(context, l10n.copied);
                },
              ),
            ],
          ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int? value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(color: colors.cell, borderRadius: BorderRadius.circular(AppTheme.radius)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value?.toString() ?? '—', style: context.text.headlineMedium),
              ),
              const SizedBox(height: 2),
              Text(label, style: context.text.bodySmall, maxLines: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingTile extends ConsumerWidget {
  const _PendingTile({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AppTile(
      leading: InitialsAvatar(name: user.displayName, size: 36),
      title: user.displayName,
      subtitle: user.email,
      trailing: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(44, 36), padding: const EdgeInsets.symmetric(horizontal: 14)),
        onPressed: () async {
          try {
            await ref.read(firebaseServiceProvider).updateUserRole(userId: user.uid, role: AppUserRole.teacher);
          } catch (error) {
            if (context.mounted) {
              showToast(context, errorText(l10n, error));
            }
          }
        },
        child: Text(l10n.approve),
      ),
    );
  }
}
