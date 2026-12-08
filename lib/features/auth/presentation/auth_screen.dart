import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_text.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/app_user_role.dart';
import '../../../services/ble_protocol.dart';
import '../../settings/settings_screen.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _roll = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _register = false;
  bool _busy = false;
  bool _obscure = true;
  AppUserRole _role = AppUserRole.student;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _code, _roll, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Form(
              key: _formKey,
              child: AutofillGroup(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: IconButton(
                        tooltip: l10n.language,
                        icon: const Icon(Icons.language_rounded),
                        onPressed: () => showLanguagePicker(context, ref),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const _AppMark(),
                    const SizedBox(height: 16),
                    Text(l10n.appName, style: context.text.headlineLarge, textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Text(
                      l10n.tagline,
                      style: context.text.bodyLarge?.copyWith(color: colors.secondaryLabel),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    SegmentedPicker<bool>(
                      value: _register,
                      options: {false: l10n.signIn, true: l10n.createAccount},
                      onChanged: _busy ? (_) {} : (v) => setState(() {
                            _register = v;
                            _error = null;
                          }),
                    ),
                    const SizedBox(height: 24),
                    if (_register) ..._registerFields(l10n) else ..._signInFields(l10n),
                    if (_error != null) ...[
                      const SizedBox(height: 4),
                      StatusCard(
                        icon: Icons.error_outline_rounded,
                        tone: Tone.danger,
                        title: _error!,
                        liveRegion: true,
                      ),
                    ],
                    const SizedBox(height: 8),
                    PrimaryButton(
                      label: _register ? l10n.createAccount : l10n.signIn,
                      busy: _busy,
                      onPressed: _submit,
                    ),
                    if (_register && _role == AppUserRole.teacher) ...[
                      const SizedBox(height: 12),
                      Text(l10n.teacherApprovalNote, style: context.text.bodySmall, textAlign: TextAlign.center),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _signInFields(AppLocalizations l10n) {
    return [
      _emailField(l10n),
      const SizedBox(height: 12),
      _passwordField(l10n, newPassword: false),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(onPressed: _busy ? null : _resetPassword, child: Text(l10n.forgotPassword)),
      ),
    ];
  }

  List<Widget> _registerFields(AppLocalizations l10n) {
    return [
      Section(
        header: l10n.iAmA,
        children: [
          _roleTile(AppUserRole.student, l10n.roleStudent, l10n.roleStudentHint, Icons.school_outlined),
          _roleTile(AppUserRole.teacher, l10n.roleTeacher, l10n.roleTeacherHint, Icons.co_present_outlined),
          _roleTile(AppUserRole.admin, l10n.roleAdmin, l10n.roleAdminHint, Icons.apartment_rounded),
        ],
      ),
      TextFormField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.name],
        decoration: InputDecoration(labelText: l10n.fullName),
        validator: (v) => (v ?? '').trim().length < 2 ? l10n.errNameShort : null,
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _code,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: l10n.institutionCode,
          helperText: _role == AppUserRole.admin ? l10n.institutionCodeHintCreate : l10n.institutionCodeHintJoin,
          helperMaxLines: 2,
        ),
        validator: (v) =>
            AppConstants.tenantCodePattern.hasMatch((v ?? '').trim().toUpperCase()) ? null : l10n.errCode,
      ),
      if (_role == AppUserRole.student) ...[
        const SizedBox(height: 12),
        TextFormField(
          controller: _roll,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          decoration: InputDecoration(labelText: l10n.rollNumber),
          validator: (v) =>
              BleProtocol.rollPattern.hasMatch(BleProtocol.normalizeRoll(v ?? '')) ? null : l10n.errRoll,
        ),
      ],
      const SizedBox(height: 12),
      _emailField(l10n),
      const SizedBox(height: 12),
      _passwordField(l10n, newPassword: true),
      const SizedBox(height: 16),
    ];
  }

  Widget _roleTile(AppUserRole role, String title, String hint, IconData icon) {
    final selected = _role == role;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: AppTile(
        leading: IconBadge(icon, color: selected ? context.colors.accent : context.colors.tertiaryLabel),
        title: title,
        subtitle: hint,
        trailing: selected ? Icon(Icons.check_rounded, color: context.colors.accent) : null,
        onTap: _busy ? null : () => setState(() => _role = role),
      ),
    );
  }

  Widget _emailField(AppLocalizations l10n) {
    return TextFormField(
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      autofillHints: const [AutofillHints.email],
      decoration: InputDecoration(labelText: l10n.email),
      validator: (v) =>
          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : l10n.errInvalidEmail,
    );
  }

  Widget _passwordField(AppLocalizations l10n, {required bool newPassword}) {
    return TextFormField(
      controller: _password,
      obscureText: _obscure,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.done,
      autofillHints: [newPassword ? AutofillHints.newPassword : AutofillHints.password],
      onFieldSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        labelText: l10n.password,
        suffixIcon: IconButton(
          tooltip: l10n.password,
          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
      validator: (v) => (v ?? '').length < 8 ? l10n.errPasswordShort : null,
    );
  }

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    ref.read(authBusyProvider.notifier).state = true;
    final firebase = ref.read(firebaseServiceProvider);
    try {
      if (_register) {
        await firebase.register(
          email: _email.text,
          password: _password.text,
          displayName: _name.text,
          tenantId: _code.text,
          role: _role,
          rollNumber: _role == AppUserRole.student ? _roll.text : null,
        );
      } else {
        await firebase.signIn(email: _email.text, password: _password.text);
      }
      TextInput.finishAutofillContext();
    } catch (error) {
      if (mounted) {
        setState(() => _error = errorText(context.l10n, error));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        // Releasing the flag lets the router move on to the signed-in home.
        ref.read(authBusyProvider.notifier).state = false;
      }
    }
  }

  Future<void> _resetPassword() async {
    final l10n = context.l10n;
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = l10n.enterEmailFirst);
      return;
    }
    try {
      await ref.read(firebaseServiceProvider).sendPasswordReset(email);
      if (mounted) {
        setState(() => _error = null);
        showToast(context, l10n.resetEmailSent);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = errorText(l10n, error));
      }
    }
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Center(
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2F8CFF), Color(0xFF0058C4)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Icon(Icons.bluetooth_searching_rounded, color: Colors.white, size: 40),
        ),
      ),
    );
  }
}
