import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/app_user_role.dart';
import '../../../models/student_profile.dart';
import '../../../services/ble_protocol.dart';
import '../../settings/settings_screen.dart';

/// Shown when the build has no Firebase config: pick a role and go.
class DemoStartScreen extends ConsumerStatefulWidget {
  const DemoStartScreen({super.key});

  @override
  ConsumerState<DemoStartScreen> createState() => _DemoStartScreenState();
}

class _DemoStartScreenState extends ConsumerState<DemoStartScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _roll = TextEditingController();
  bool _studentSetup = false;

  @override
  void dispose() {
    _name.dispose();
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LargeTitlePage(
      title: _studentSetup ? l10n.studentSetupTitle : l10n.demoTitle,
      leading: _studentSetup
          ? IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const BackButtonIcon(),
              onPressed: () => setState(() => _studentSetup = false),
            )
          : null,
      actions: [
        IconButton(
          tooltip: l10n.language,
          icon: const Icon(Icons.language_rounded),
          onPressed: () => showLanguagePicker(context, ref),
        ),
      ],
      children: _studentSetup ? _setupForm(l10n) : _rolePicker(l10n),
    );
  }

  List<Widget> _rolePicker(AppLocalizations l10n) {
    return [
      StatusCard(icon: Icons.info_outline_rounded, title: l10n.demoBadge, message: l10n.demoBody),
      Section(
        dividerIndent: 58,
        children: [
          AppTile(
            leading: const IconBadge(Icons.co_present_outlined),
            title: l10n.roleTeacher,
            subtitle: l10n.roleTeacherHint,
            showChevron: true,
            onTap: () => ref.read(appRoleProvider.notifier).setRole(AppUserRole.teacher),
          ),
          AppTile(
            leading: IconBadge(Icons.school_outlined, color: context.colors.success),
            title: l10n.roleStudent,
            subtitle: l10n.roleStudentHint,
            showChevron: true,
            onTap: () {
              if (ref.read(studentProfileProvider) != null) {
                ref.read(appRoleProvider.notifier).setRole(AppUserRole.student);
              } else {
                setState(() => _studentSetup = true);
              }
            },
          ),
        ],
      ),
    ];
  }

  List<Widget> _setupForm(AppLocalizations l10n) {
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(l10n.studentSetupBody, style: context.text.bodyMedium),
      ),
      Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: l10n.fullName),
              validator: (v) => (v ?? '').trim().length < 2 ? l10n.errNameShort : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _roll,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(labelText: l10n.rollNumber),
              validator: (v) =>
                  BleProtocol.rollPattern.hasMatch(BleProtocol.normalizeRoll(v ?? '')) ? null : l10n.errRoll,
              onFieldSubmitted: (_) => _saveStudent(),
            ),
            const SizedBox(height: 24),
            PrimaryButton(label: l10n.continueLabel, onPressed: _saveStudent),
          ],
        ),
      ),
    ];
  }

  Future<void> _saveStudent() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final profile = StudentProfile(
      rollNumber: BleProtocol.normalizeRoll(_roll.text),
      name: _name.text.trim(),
      createdAt: DateTime.now(),
    );
    await ref.read(hiveServiceProvider).saveStudentProfile(profile);
    ref.read(studentProfileProvider.notifier).state = profile;
    await ref.read(appRoleProvider.notifier).setRole(AppUserRole.student);
  }
}
