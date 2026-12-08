import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/class_room.dart';
import 'live_attendance_screen.dart';

/// Accessible colours (white text ≥ 4.5:1) for class badges.
const List<Color> _classPalette = <Color>[
  Color(0xFF0070E0),
  Color(0xFF248A3D),
  Color(0xFFC93400),
  Color(0xFF8944AB),
  Color(0xFFD30F45),
  Color(0xFF0071A4),
  Color(0xFF3634A3),
];

Color classColor(String id) {
  var hash = 0;
  for (final unit in id.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return _classPalette[hash % _classPalette.length];
}

class ClassesScreen extends ConsumerWidget {
  const ClassesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final classes = ref.watch(classRoomsProvider);
    final pending = ref.watch(pendingSyncCountProvider);

    return LargeTitlePage(
      title: l10n.classes,
      onRefresh: () => ref.read(attendanceRepositoryProvider).syncPendingRecords(),
      actions: [
        IconButton(
          tooltip: l10n.addClass,
          icon: const Icon(Icons.add_rounded),
          onPressed: () => showClassEditor(context, ref),
        ),
      ],
      children: [
        if (pending > 0)
          StatusCard(
            icon: Icons.cloud_upload_outlined,
            tone: Tone.warning,
            title: l10n.pendingSync(pending),
            actionLabel: l10n.syncNow,
            onAction: () => ref.read(attendanceRepositoryProvider).syncPendingRecords(),
          ),
        if (classes.isEmpty)
          EmptyState(
            icon: Icons.class_outlined,
            title: l10n.noClassesTitle,
            message: l10n.noClassesBody,
            actionLabel: l10n.addClass,
            onAction: () => showClassEditor(context, ref),
          )
        else
          Section(
            dividerIndent: 66,
            children: [
              for (final classRoom in classes) _ClassTile(classRoom: classRoom),
            ],
          ),
      ],
    );
  }
}

class _ClassTile extends ConsumerWidget {
  const _ClassTile({required this.classRoom});

  final ClassRoom classRoom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AppTile(
      leading: _ClassBadge(classRoom: classRoom),
      title: classRoom.subject,
      subtitle: classRoom.section,
      semanticLabel: '${classRoom.label}. ${l10n.takeAttendance}',
      trailing: IconButton(
        tooltip: l10n.editClass,
        icon: const Icon(Icons.more_horiz_rounded),
        onPressed: () => showClassEditor(context, ref, existing: classRoom),
      ),
      onTap: () => openLiveSession(context, ref, classRoom),
    );
  }
}

class _ClassBadge extends StatelessWidget {
  const _ClassBadge({required this.classRoom});

  final ClassRoom classRoom;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: classColor(classRoom.id),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          classRoom.initials,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }
}

/// Opens the live screen, warning first if this class was just taken.
Future<void> openLiveSession(BuildContext context, WidgetRef ref, ClassRoom classRoom) async {
  final l10n = context.l10n;
  final window = ref.read(settingsProvider).duplicateWindowMinutes;
  final recent = ref.read(attendanceRepositoryProvider).recentRecordFor(classRoom.id, window);
  if (recent != null) {
    final again = await confirm(
      context,
      title: l10n.duplicateTitle,
      message: l10n.duplicateBody(DateFormatters.time(context, recent.createdAt)),
      confirmLabel: l10n.takeAgain,
      cancelLabel: l10n.cancel,
    );
    if (!again || !context.mounted) {
      return;
    }
  }
  final saved = await Navigator.of(context).push<int>(
    MaterialPageRoute<int>(
      fullscreenDialog: true,
      builder: (_) => LiveAttendanceScreen(classRoom: classRoom),
    ),
  );
  if (saved != null && context.mounted) {
    successFeedback();
    showToast(context, l10n.savedSnack(saved));
  }
}

Future<void> showClassEditor(BuildContext context, WidgetRef ref, {ClassRoom? existing}) async {
  final l10n = context.l10n;
  final subject = TextEditingController(text: existing?.subject ?? '');
  final section = TextEditingController(text: existing?.section ?? '');
  final formKey = GlobalKey<FormState>();

  Future<void> save(BuildContext sheetContext) async {
    if (!(formKey.currentState?.validate() ?? false)) {
      return;
    }
    final classRoom = existing == null
        ? ClassRoom.create(subject: subject.text, section: section.text)
        : existing.copyWith(subject: subject.text.trim(), section: section.text.trim());
    await ref.read(classRoomsProvider.notifier).upsert(classRoom);
    if (sheetContext.mounted) {
      Navigator.of(sheetContext).pop();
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
                Semantics(
                  header: true,
                  child: Text(
                    existing == null ? l10n.addClass : l10n.editClass,
                    style: sheetContext.text.headlineSmall,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: subject,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: l10n.subject),
                  validator: (v) => (v ?? '').trim().isEmpty ? l10n.subject : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: section,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(labelText: l10n.sectionOptional),
                  onFieldSubmitted: (_) => save(sheetContext),
                ),
                const SizedBox(height: 20),
                PrimaryButton(label: l10n.save, onPressed: () => save(sheetContext)),
                if (existing != null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: sheetContext.colors.danger),
                    onPressed: () async {
                      final ok = await confirm(
                        sheetContext,
                        title: l10n.delete,
                        message: l10n.deleteClassConfirm(existing.label),
                        confirmLabel: l10n.delete,
                        cancelLabel: l10n.cancel,
                        destructive: true,
                      );
                      if (ok) {
                        await ref.read(classRoomsProvider.notifier).remove(existing.id);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      }
                    },
                    child: Text(l10n.delete),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
  // Controllers are not disposed here: the sheet may still be animating out
  // and they hold no resources beyond memory.
}
