import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';

import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/app_user_role.dart';
import '../admin/presentation/admin_overview_screen.dart';
import '../admin/presentation/people_screen.dart';
import '../attendance/presentation/attendance_history_screen.dart';
import '../settings/settings_screen.dart';
import '../teacher/presentation/classes_screen.dart';

/// Bottom tab bar for teachers and admins. Students never see tabs.
class StaffShell extends ConsumerStatefulWidget {
  const StaffShell({super.key, required this.role});

  final AppUserRole role;

  @override
  ConsumerState<StaffShell> createState() => _StaffShellState();
}

class _StaffShellState extends ConsumerState<StaffShell> {
  int _index = 0;

  /// Tabs are built on first visit, so their data streams don't all start
  /// (and read Firestore) at sign-in.
  final Set<int> _visited = <int>{0};

  @override
  void initState() {
    super.initState();
    // Refresh the roster/key cache and activate newly signed-up students in
    // the background, so the first attendance of the day starts instantly.
    unawaited(ref.read(attendanceRepositoryProvider).prepareTeacher());
  }

  bool get _isAdmin => widget.role == AppUserRole.admin;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tabs = <({String label, IconData icon, IconData selectedIcon, Widget page})>[
      if (_isAdmin)
        (
          label: l10n.overview,
          icon: Icons.space_dashboard_outlined,
          selectedIcon: Icons.space_dashboard_rounded,
          page: const AdminOverviewScreen(),
        ),
      (
        label: l10n.classes,
        icon: Icons.class_outlined,
        selectedIcon: Icons.class_rounded,
        page: const ClassesScreen(),
      ),
      (
        label: l10n.history,
        icon: Icons.history_rounded,
        selectedIcon: Icons.history_rounded,
        page: const AttendanceHistoryScreen(),
      ),
      (
        label: _isAdmin ? l10n.people : l10n.students,
        icon: Icons.people_outline_rounded,
        selectedIcon: Icons.people_rounded,
        page: PeopleScreen(showStaff: _isAdmin),
      ),
      (
        label: l10n.settings,
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        page: SettingsScreen(role: widget.role),
      ),
    ];
    final index = _index.clamp(0, tabs.length - 1);

    return Scaffold(
      body: IndexedStack(
        index: index,
        children: [
          for (var i = 0; i < tabs.length; i++) _visited.contains(i) ? tabs[i].page : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.colors.separator, width: 0.5)),
        ),
        // Tab labels stay legible but can't grow past 1.3× and get clipped;
        // screen readers still announce the full label.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => setState(() {
            _index = i;
            _visited.add(i);
          }),
          destinations: [
            for (final tab in tabs)
              NavigationDestination(
                icon: Icon(tab.icon),
                selectedIcon: Icon(tab.selectedIcon),
                label: tab.label,
              ),
          ],
          ),
        ),
      ),
    );
  }
}
