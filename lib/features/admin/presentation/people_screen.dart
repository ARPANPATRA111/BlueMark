import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/app_user.dart';
import '../../../models/app_user_role.dart';
import '../../../models/tenant_student.dart';
import '../../../services/ble_protocol.dart';

/// Students roster for teachers; students + staff for admins.
class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key, required this.showStaff});

  final bool showStaff;

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  bool _staffTab = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final showingStaff = widget.showStaff && _staffTab;

    return LargeTitlePage(
      title: widget.showStaff ? l10n.people : l10n.students,
      actions: [
        if (!showingStaff)
          IconButton(
            tooltip: l10n.addStudent,
            icon: const Icon(Icons.person_add_alt_rounded),
            onPressed: () => _addStudent(context),
          ),
      ],
      children: [
        if (widget.showStaff)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SegmentedPicker<bool>(
              value: _staffTab,
              options: {false: l10n.students, true: l10n.staff},
              onChanged: (v) => setState(() => _staffTab = v),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TextField(
            decoration: InputDecoration(hintText: l10n.searchStudents, prefixIcon: const Icon(Icons.search_rounded)),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
        ),
        if (showingStaff) _StaffList(query: _query) else _StudentList(query: _query),
      ],
    );
  }

  Future<void> _addStudent(BuildContext context) async {
    final l10n = context.l10n;
    final formKey = GlobalKey<FormState>();
    final roll = TextEditingController();
    final name = TextEditingController();

    Future<void> save(BuildContext sheetContext) async {
      if (!(formKey.currentState?.validate() ?? false)) {
        return;
      }
      final normalized = BleProtocol.normalizeRoll(roll.text);
      try {
        final firebase = ref.read(firebaseServiceProvider);
        if (firebase.isEnabled) {
          await firebase.upsertRosterStudent(rollNumber: normalized, name: name.text);
          // Activate the student's phone now rather than at the next session.
          unawaited(ref.read(attendanceRepositoryProvider).prepareTeacher());
        }
        await ref.read(hiveServiceProvider).upsertRosterEntry(rollNumber: normalized, name: name.text);
        ref.invalidate(rosterProvider);
        if (sheetContext.mounted) {
          Navigator.of(sheetContext).pop();
        }
      } catch (error) {
        if (sheetContext.mounted) {
          showToast(sheetContext, errorText(l10n, error));
        }
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(header: true, child: Text(l10n.addStudent, style: sheetContext.text.headlineSmall)),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: name,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: l10n.name),
                    validator: (v) => (v ?? '').trim().length < 2 ? l10n.errNameShort : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: roll,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(labelText: l10n.rollNumber),
                    validator: (v) =>
                        BleProtocol.rollPattern.hasMatch(BleProtocol.normalizeRoll(v ?? '')) ? null : l10n.errRoll,
                    onFieldSubmitted: (_) => save(sheetContext),
                  ),
                  const SizedBox(height: 20),
                  PrimaryButton(label: l10n.save, onPressed: () => save(sheetContext)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudentList extends ConsumerWidget {
  const _StudentList({required this.query});

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(rosterProvider);
    final all = async.valueOrNull ?? const <TenantStudent>[];
    final students = all
        .where(
          (s) => query.isEmpty || s.rollNumber.toLowerCase().contains(query) || s.name.toLowerCase().contains(query),
        )
        .toList(growable: false);

    if (async.isLoading && all.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    if (students.isEmpty) {
      return EmptyState(icon: Icons.people_outline_rounded, title: l10n.noStudents);
    }
    final firebaseEnabled = ref.read(firebaseServiceProvider).isEnabled;
    return Section(
      dividerIndent: 64,
      children: [
        for (final s in students)
          AppTile(
            leading: InitialsAvatar(name: s.name.isEmpty ? s.rollNumber : s.name, size: 36),
            title: s.name.isEmpty ? s.rollNumber : s.name,
            subtitle: firebaseEnabled ? '${s.rollNumber} · ${s.isLinked ? l10n.linked : l10n.notLinked}' : s.rollNumber,
          ),
      ],
    );
  }
}

class _StaffList extends ConsumerWidget {
  const _StaffList({required this.query});

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final users = (ref.watch(tenantUsersProvider).valueOrNull ?? const <AppUser>[])
        .where((u) => u.role != AppUserRole.student)
        .where(
          (u) => query.isEmpty || u.displayName.toLowerCase().contains(query) || u.email.toLowerCase().contains(query),
        )
        .toList(growable: false);
    if (users.isEmpty) {
      return EmptyState(icon: Icons.badge_outlined, title: l10n.noStaff);
    }
    final me = ref.watch(currentUidProvider);
    return Section(
      dividerIndent: 64,
      children: [
        for (final u in users)
          AppTile(
            leading: InitialsAvatar(name: u.displayName, size: 36),
            title: u.displayName,
            subtitle: [l10n.roleLabel(u.role), if (!u.isActive) l10n.inactive].join(' · '),
            showChevron: u.uid != me,
            onTap: u.uid == me ? null : () => _manage(context, ref, u),
          ),
      ],
    );
  }

  Future<void> _manage(BuildContext context, WidgetRef ref, AppUser user) async {
    final l10n = context.l10n;
    final firebase = ref.read(firebaseServiceProvider);
    final actions = <(String, Future<void> Function())>[
      if (user.role == AppUserRole.pendingTeacher)
        (l10n.approve, () => firebase.updateUserRole(userId: user.uid, role: AppUserRole.teacher)),
      if (user.role == AppUserRole.teacher)
        (l10n.makeAdmin, () => firebase.updateUserRole(userId: user.uid, role: AppUserRole.admin)),
      if (user.role == AppUserRole.admin)
        (l10n.makeTeacher, () => firebase.updateUserRole(userId: user.uid, role: AppUserRole.teacher)),
      if (user.isActive)
        (
          user.role == AppUserRole.pendingTeacher ? l10n.decline : l10n.deactivate,
          () => firebase.setUserActive(userId: user.uid, isActive: false),
        )
      else
        (l10n.activate, () => firebase.setUserActive(userId: user.uid, isActive: true)),
    ];

    final picked = await showScrollableSheet<int>(
      context,
      builder: (sheetContext) => Section(
        header: '${user.displayName} · ${user.email}',
        children: [
          for (var i = 0; i < actions.length; i++)
            AppTile(
              title: actions[i].$1,
              destructive: i == actions.length - 1 && user.isActive,
              onTap: () => Navigator.of(sheetContext).pop(i),
            ),
        ],
      ),
    );
    if (picked == null) {
      return;
    }
    try {
      await actions[picked].$2();
    } catch (error) {
      if (context.mounted) {
        showToast(context, errorText(l10n, error));
      }
    }
  }
}
