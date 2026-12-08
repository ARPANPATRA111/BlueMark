import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator.adaptive()));
  }
}

enum _StatusKind { pending, profileMissing, error }

/// Full-screen state for "waiting for approval", "account inactive" and
/// startup failures. Always offers a way out.
class StatusScreen extends ConsumerWidget {
  const StatusScreen.pendingApproval({super.key, required String this.institutionCode})
      : _kind = _StatusKind.pending,
        error = null;

  const StatusScreen.profileMissing({super.key})
      : _kind = _StatusKind.profileMissing,
        institutionCode = null,
        error = null;

  const StatusScreen.error({super.key, required Object this.error})
      : _kind = _StatusKind.error,
        institutionCode = null;

  final _StatusKind _kind;
  final String? institutionCode;
  final Object? error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.colors;

    final (IconData icon, Color color, String title, String body) = switch (_kind) {
      _StatusKind.pending => (
          Icons.hourglass_top_rounded,
          colors.warning,
          l10n.pendingTitle,
          l10n.pendingBody(institutionCode ?? ''),
        ),
      _StatusKind.profileMissing => (
          Icons.person_off_outlined,
          colors.secondaryLabel,
          l10n.profileMissingTitle,
          l10n.profileMissingBody,
        ),
      _StatusKind.error => (
          Icons.error_outline_rounded,
          colors.danger,
          l10n.startupErrorTitle,
          l10n.errGeneric,
        ),
    };

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                children: [
                  ExcludeSemantics(child: Icon(icon, size: 56, color: color)),
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text(title, style: context.text.headlineSmall, textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    body,
                    style: context.text.bodyLarge?.copyWith(color: colors.secondaryLabel),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  if (_kind == _StatusKind.error)
                    FilledButton(
                      onPressed: () => ref.invalidate(appBootstrapProvider),
                      child: Text(l10n.retry),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => ref.read(firebaseServiceProvider).signOut(),
                      child: Text(l10n.signOut),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
