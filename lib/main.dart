import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/brand.dart';
import 'features/auth/presentation/auth_screen.dart';
import 'features/auth/presentation/demo_start_screen.dart';
import 'features/common/status_screen.dart';
import 'features/staff/staff_shell.dart';
import 'features/student/presentation/student_home_screen.dart';
import 'l10n/app_localizations.dart';
import 'models/app_user_role.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: BlueMarkApp()));
}

class BlueMarkApp extends ConsumerWidget {
  const BlueMarkApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(appBootstrapProvider);
    final localeCode = bootstrap.hasValue ? ref.watch(settingsProvider).localeCode : '';

    return MaterialApp(
      title: 'BlueMark',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: localeCode.isEmpty ? null : Locale(localeCode),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: _Fade(
        child: bootstrap.when(
          data: (_) => const _RoleRouter(key: ValueKey('router')),
          loading: () => const BrandSplash(key: ValueKey('splash')),
          error: (error, _) => StatusScreen.error(key: const ValueKey('error'), error: error),
        ),
      ),
    );
  }
}

/// Cross-fades between top-level screens (splash → sign-in → home), so the
/// hand-off from the native launch screen is seamless.
class _Fade extends StatelessWidget {
  const _Fade({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: child,
    );
  }
}

/// Picks the home screen from the signed-in account (or the demo role).
class _RoleRouter extends ConsumerWidget {
  const _RoleRouter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Fade(child: _screen(ref));

  Widget _screen(WidgetRef ref) {
    final firebase = ref.watch(firebaseServiceProvider);

    if (!firebase.isEnabled) {
      switch (ref.watch(appRoleProvider)) {
        case AppUserRole.admin:
        case AppUserRole.teacher:
          return const StaffShell(key: ValueKey('staff-teacher'), role: AppUserRole.teacher);
        case AppUserRole.student:
          return const StudentHomeScreen(key: ValueKey('student'));
        case AppUserRole.pendingTeacher:
        case AppUserRole.unknown:
          return const DemoStartScreen(key: ValueKey('demo'));
      }
    }

    // Keep the sign-in screen (and its error message) mounted while it works.
    if (ref.watch(authBusyProvider)) {
      return const AuthScreen(key: ValueKey('auth'));
    }
    final auth = ref.watch(authStateProvider);
    if (auth.isLoading) {
      return const BrandSplash(key: ValueKey('splash'));
    }
    if (auth.valueOrNull == null) {
      return const AuthScreen(key: ValueKey('auth'));
    }

    final appUser = ref.watch(currentAppUserProvider);
    return appUser.when(
      loading: () => const BrandSplash(key: ValueKey('splash')),
      error: (_, _) => const StatusScreen.profileMissing(key: ValueKey('missing')),
      data: (user) {
        if (user == null || !user.isActive) {
          return const StatusScreen.profileMissing(key: ValueKey('missing'));
        }
        switch (user.role) {
          case AppUserRole.admin:
          case AppUserRole.teacher:
            return StaffShell(key: ValueKey('staff-${user.role.name}'), role: user.role);
          case AppUserRole.student:
            if ((user.rollNumber ?? '').isEmpty) {
              return const StatusScreen.profileMissing(key: ValueKey('missing'));
            }
            return const StudentHomeScreen(key: ValueKey('student'));
          case AppUserRole.pendingTeacher:
            return StatusScreen.pendingApproval(key: const ValueKey('pending'), institutionCode: user.tenantId);
          case AppUserRole.unknown:
            return const StatusScreen.profileMissing(key: ValueKey('missing'));
        }
      },
    );
  }
}
