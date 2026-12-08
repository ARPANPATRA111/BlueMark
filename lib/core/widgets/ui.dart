import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Page with an iOS-style large, collapsing title.
class LargeTitlePage extends StatelessWidget {
  const LargeTitlePage({
    super.key,
    required this.title,
    required this.children,
    this.actions = const <Widget>[],
    this.leading,
    this.onRefresh,
    this.bottomBar,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? leading;
  final Future<void> Function()? onRefresh;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    Widget scroll = CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        SliverAppBar.large(
          title: Text(title),
          leading: leading,
          actions: [...actions, const SizedBox(width: 4)],
          centerTitle: false,
        ),
        SliverSafeArea(
          top: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(AppTheme.gutter, 4, AppTheme.gutter, 32),
            sliver: SliverList.list(children: children),
          ),
        ),
      ],
    );
    if (onRefresh != null) {
      scroll = RefreshIndicator.adaptive(onRefresh: onRefresh!, child: scroll);
    }
    return Scaffold(
      body: scroll,
      bottomNavigationBar: bottomBar,
    );
  }
}

/// Inset grouped list section with optional header and footer.
class Section extends StatelessWidget {
  const Section({
    super.key,
    this.header,
    this.footer,
    required this.children,
    this.dividerIndent = 16,
  });

  final String? header;
  final String? footer;
  final List<Widget> children;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) {
        items.add(Divider(height: 0.5, thickness: 0.5, indent: dividerIndent, color: colors.separator));
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 6),
              child: Semantics(
                header: true,
                child: Text(header!, style: context.text.bodySmall),
              ),
            ),
          if (items.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radius),
              child: Material(color: colors.cell, child: Column(children: items)),
            ),
          if (footer != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 0),
              child: Text(footer!, style: context.text.bodySmall),
            ),
        ],
      ),
    );
  }
}

/// A list row: leading badge, title/subtitle, trailing value or control.
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showChevron = false,
    this.destructive = false,
    this.semanticLabel,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final bool destructive;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final titleStyle = context.text.bodyLarge?.copyWith(
      color: destructive ? colors.danger : (onTap == null && trailing == null ? colors.label : null),
    );

    final trailingStyle = context.text.bodyLarge?.copyWith(color: colors.secondaryLabel);
    // At very large text sizes a text value moves under the title (as iOS
    // does) instead of fighting it for width.
    final stackValue = trailing is Text && MediaQuery.textScalerOf(context).scale(17) >= 17 * 1.6;

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 10),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              // The title takes every pixel the trailing widget doesn't need.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: titleStyle),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: context.text.bodySmall),
                    ],
                    if (stackValue) ...[
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(style: trailingStyle, child: trailing!),
                    ],
                  ],
                ),
              ),
              if (trailing != null && !stackValue) ...[
                const SizedBox(width: 8),
                // Capped, so long values (or translations) wrap instead of
                // pushing the title off the row.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.45),
                  child: DefaultTextStyle.merge(
                    style: trailingStyle,
                    textAlign: TextAlign.end,
                    child: trailing!,
                  ),
                ),
              ],
              if (showChevron) ...[
                const SizedBox(width: 4),
                ExcludeSemantics(child: Icon(Icons.chevron_right, color: colors.tertiaryLabel)),
              ],
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

/// iOS Settings-style coloured icon square.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.color, this.size = 30});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color ?? context.colors.accent,
          borderRadius: BorderRadius.circular(size * 0.24),
        ),
        child: Icon(icon, size: size * 0.62, color: Colors.white),
      ),
    );
  }
}

/// Circle with up to two initials; works with any script.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.size = 36, this.color});

  final String name;
  final double size;
  final Color? color;

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) {
      return '?';
    }
    final first = String.fromCharCode(parts.first.runes.first);
    final second = parts.length > 1 ? String.fromCharCode(parts.last.runes.first) : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color ?? colors.fill, shape: BoxShape.circle),
        child: Text(
          initialsOf(name),
          style: TextStyle(
            fontSize: size * 0.38,
            fontWeight: FontWeight.w600,
            color: color == null ? colors.secondaryLabel : Colors.white,
          ),
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }
}

enum Tone { info, success, warning, danger, neutral }

extension ToneColor on Tone {
  Color color(AppColors c) {
    switch (this) {
      case Tone.info:
        return c.accent;
      case Tone.success:
        return c.success;
      case Tone.warning:
        return c.warning;
      case Tone.danger:
        return c.danger;
      case Tone.neutral:
        return c.secondaryLabel;
    }
  }
}

/// Inline message card. Tone is always paired with an icon and words.
class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.tone = Tone.info,
    this.actionLabel,
    this.onAction,
    this.liveRegion = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Tone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = tone.color(colors);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        liveRegion: liveRegion,
        container: true,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
          decoration: BoxDecoration(
            color: colors.cell,
            borderRadius: BorderRadius.circular(AppTheme.radius),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: ExcludeSemantics(child: Icon(icon, color: accent, size: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleSmall),
                    if (message != null) ...[
                      const SizedBox(height: 2),
                      Text(message!, style: context.text.bodySmall),
                    ],
                    // Below the text (not beside it) so it never squeezes or
                    // overflows with long translations or large text.
                    if (actionLabel != null && onAction != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 0),
                            minimumSize: const Size(44, 40),
                          ),
                          onPressed: onAction,
                          child: Text(actionLabel!, style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          ExcludeSemantics(child: Icon(icon, size: 48, color: colors.tertiaryLabel)),
          const SizedBox(height: 12),
          Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              style: context.text.bodyMedium?.copyWith(color: colors.secondaryLabel),
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Full-width primary button with a built-in busy state.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator.adaptive(strokeWidth: 2.4),
              )
            : Text(label),
      ),
    );
  }
}

/// Segmented control that follows the app theme on both platforms.
class SegmentedPicker<T extends Object> extends StatelessWidget {
  const SegmentedPicker({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<T>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        backgroundColor: context.colors.fill,
        selectedBackgroundColor: context.colors.cell,
        selectedForegroundColor: context.colors.label,
        foregroundColor: context.colors.secondaryLabel,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: context.text.titleSmall,
      ),
      segments: [
        for (final entry in options.entries)
          ButtonSegment<T>(value: entry.key, label: Text(entry.value, textAlign: TextAlign.center)),
      ],
      selected: <T>{value},
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}

/// A bottom sheet whose content scrolls once it is taller than 85 % of the
/// screen, so every option stays reachable at large text sizes.
Future<T?> showScrollableSheet<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: builder(sheetContext),
      ),
    ),
  );
}

void showToast(BuildContext context, String message, {String? actionLabel, VoidCallback? onAction}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) {
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: actionLabel == null || onAction == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction),
      ),
    );
  SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context));
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
}) async {
  final result = await showAdaptiveDialog<bool>(
    context: context,
    builder: (context) {
      final colors = context.colors;
      return AlertDialog.adaptive(
        title: Text(title),
        content: message.isEmpty ? null : Text(message),
        actions: [
          adaptiveAction(context, label: cancelLabel, onPressed: () => Navigator.of(context).pop(false)),
          adaptiveAction(
            context,
            label: confirmLabel,
            color: destructive ? colors.danger : null,
            isDefault: !destructive,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      );
    },
  );
  return result == true;
}

Widget adaptiveAction(
  BuildContext context, {
  required String label,
  required VoidCallback onPressed,
  Color? color,
  bool isDefault = false,
}) {
  final style = TextStyle(color: color, fontWeight: isDefault ? FontWeight.w600 : FontWeight.w400);
  return TextButton(onPressed: onPressed, child: Text(label, style: style));
}

/// Light haptic feedback for confirmations.
void tapFeedback() => HapticFeedback.lightImpact();
void successFeedback() => HapticFeedback.mediumImpact();
