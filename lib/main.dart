import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/app_providers.dart';
import 'core/theme/app_theme.dart';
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
      home: bootstrap.when(
        data: (_) => const _RoleRouter(),
        loading: () => const LoadingScreen(),
        error: (error, _) => StatusScreen.error(error: error),
      ),
    );
  }
}

/// Picks the home screen from the signed-in account (or the demo role).
class _RoleRouter extends ConsumerWidget {
  const _RoleRouter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final firebase = ref.watch(firebaseServiceProvider);

    if (!firebase.isEnabled) {
      switch (ref.watch(appRoleProvider)) {
        case AppUserRole.admin:
        case AppUserRole.teacher:
          return const StaffShell(role: AppUserRole.teacher);
        case AppUserRole.student:
          return const StudentHomeScreen();
        case AppUserRole.pendingTeacher:
        case AppUserRole.unknown:
          return const DemoStartScreen();
      }
    }

    if (ref.watch(authBusyProvider)) {
      return const AuthScreen();
    }
    final auth = ref.watch(authStateProvider);
    if (auth.isLoading) {
      return const LoadingScreen();
    }
    if (auth.valueOrNull == null) {
      return const AuthScreen();
    }

    final appUser = ref.watch(currentAppUserProvider);
    return appUser.when(
      loading: () => const LoadingScreen(),
      error: (_, _) => const StatusScreen.profileMissing(),
      data: (user) {
        if (user == null || !user.isActive) {
          return const StatusScreen.profileMissing();
        }
        switch (user.role) {
          case AppUserRole.admin:
          case AppUserRole.teacher:
            return StaffShell(role: user.role);
          case AppUserRole.student:
            return const StudentHomeScreen();
          case AppUserRole.pendingTeacher:
            return StatusScreen.pendingApproval(institutionCode: user.tenantId);
          case AppUserRole.unknown:
            return const StatusScreen.profileMissing();
        }
      },
    );
  }
}
