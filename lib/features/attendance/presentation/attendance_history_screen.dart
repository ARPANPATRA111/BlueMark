import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/attendance_record.dart';

/// Records taken on this device, newest first, grouped by day.
class AttendanceHistoryScreen extends ConsumerWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final records = ref.watch(attendanceHistoryProvider).valueOrNull ?? const <AttendanceRecord>[];

    final groups = <String, List<AttendanceRecord>>{};
    for (final record in records) {
      groups.putIfAbsent(DateFormatters.dayLabel(context, record.createdAt), () => []).add(record);
    }

    return LargeTitlePage(
      title: l10n.history,
      onRefresh: () => ref.read(attendanceRepositoryProvider).syncPendingRecords(),
      children: [
        if (records.isEmpty) EmptyState(icon: Icons.history_rounded, title: l10n.noHistory),
        for (final entry in groups.entries)
          Section(
            header: entry.key,
            children: [
              for (final record in entry.value)
                AppTile(
                  title: record.classLabel,
                  subtitle: '${DateFormatters.time(context, record.createdAt)} · ${l10n.presentCount(record.presentCount)}',
                  trailing: _SyncBadge(synced: record.synced),
                  showChevron: true,
                  onTap: () => _showRecord(context, record),
                ),
            ],
          ),
      ],
    );
  }

  void _showRecord(BuildContext context, AttendanceRecord record) {
    final l10n = context.l10n;
    final students = [...record.students]..sort((a, b) => a.name.compareTo(b.name));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.75,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Semantics(
                header: true,
                child: Text(record.classLabel, style: sheetContext.text.headlineSmall),
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormatters.dateTime(sheetContext, record.createdAt)} · ${l10n.presentCount(record.presentCount)}',
                style: sheetContext.text.bodySmall,
              ),
              const SizedBox(height: 16),
              Section(
                dividerIndent: 64,
                children: [
                  for (final s in students)
                    AppTile(
                      leading: InitialsAvatar(name: s.name, size: 36),
                      title: s.name,
                      subtitle: s.isManual ? '${s.rollNumber} · ${l10n.manual}' : s.rollNumber,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.synced});

  final bool synced;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    return Tooltip(
      message: synced ? l10n.synced : l10n.notSynced,
      child: Semantics(
        label: synced ? l10n.synced : l10n.notSynced,
        child: Icon(
          synced ? Icons.cloud_done_outlined : Icons.cloud_upload_outlined,
          color: synced ? colors.tertiaryLabel : colors.warning,
          size: 20,
        ),
      ),
    );
  }
}
