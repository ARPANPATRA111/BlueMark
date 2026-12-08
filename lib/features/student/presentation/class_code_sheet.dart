import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/ble_protocol.dart';

/// Asks for the 4-digit code on the teacher's screen.
///
/// Returns the code, `''` when the student says no code is shown (only
/// offered when we can't tell whether the class needs one), or `null` if
/// dismissed.
Future<String?> showClassCodeSheet(BuildContext context, {required bool allowSkip}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ClassCodeSheet(allowSkip: allowSkip),
  );
}

class _ClassCodeSheet extends StatefulWidget {
  const _ClassCodeSheet({required this.allowSkip});

  final bool allowSkip;

  @override
  State<_ClassCodeSheet> createState() => _ClassCodeSheetState();
}

class _ClassCodeSheetState extends State<_ClassCodeSheet> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _controller.text.trim();
    if (!BleProtocol.codePattern.hasMatch(code)) {
      setState(() => _error = context.l10n.errCodeFormat);
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(l10n.enterCodeTitle, style: context.text.headlineSmall, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 6),
              Text(l10n.enterCodeBody, style: context.text.bodyMedium, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              TextField(
                controller: _controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                textAlign: TextAlign.center,
                maxLength: BleProtocol.codeLength,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: context.text.headlineLarge?.copyWith(
                  letterSpacing: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '••••',
                  errorText: _error,
                  labelText: l10n.classCode,
                  floatingLabelAlignment: FloatingLabelAlignment.center,
                ),
                onChanged: (value) {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                  if (value.length == BleProtocol.codeLength) {
                    _submit();
                  }
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              PrimaryButton(label: l10n.checkIn, onPressed: _submit),
              if (widget.allowSkip) ...[
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: context.colors.secondaryLabel),
                  onPressed: () => Navigator.of(context).pop(''),
                  child: Text(l10n.noCodeShown),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
