import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/student_attendance_status.dart';

/// Student's attendance history, grouped by day. Opens instantly from cache.
class StudentTimelineScreen extends ConsumerWidget {
  const StudentTimelineScreen({super.key, required this.rollNumber});

  final String rollNumber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(studentTimelineProvider(rollNumber));
    final items = async.valueOrNull ?? const <StudentAttendanceStatus>[];

    final groups = <String, List<StudentAttendanceStatus>>{};
    for (final item in items) {
      groups.putIfAbsent(DateFormatters.dayLabel(context, item.markedAt), () => []).add(item);
    }

    return LargeTitlePage(
      title: l10n.myAttendance,
      onRefresh: () async => ref.invalidate(studentTimelineProvider(rollNumber)),
      children: [
        if (items.isEmpty && !async.isLoading)
          EmptyState(icon: Icons.event_available_outlined, title: l10n.noHistory),
        for (final entry in groups.entries)
          Section(
            header: entry.key,
            dividerIndent: 58,
            children: [
              for (final item in entry.value)
                AppTile(
                  leading: IconBadge(Icons.check_rounded, color: context.colors.success),
                  title: item.classLabel,
                  subtitle: [
                    DateFormatters.time(context, item.markedAt),
                    if (item.teacherName.isNotEmpty) item.teacherName,
                  ].join(' · '),
                ),
            ],
          ),
      ],
    );
  }
}
