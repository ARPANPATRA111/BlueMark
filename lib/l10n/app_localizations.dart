import 'package:flutter/widgets.dart';

import '../models/app_user_role.dart';

/// Lightweight, code-generation-free localization.
///
/// To add a language: add a map below with the same keys as [_en], register
/// it in [_tables] and [languageNames]. `test/l10n_test.dart` fails if a key is
/// missing, so partial translations can't ship by accident.
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('hi'),
    Locale('ar'),
  ];

  /// Native names, so people can always find their own language.
  static const Map<String, String> languageNames = <String, String>{
    'en': 'English',
    'es': 'Español',
    'hi': 'हिन्दी',
    'ar': 'العربية',
  };

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('en'));
  }

  static Map<String, Map<String, String>> get tables => _tables;

  Map<String, String> get _table => _tables[locale.languageCode] ?? _en;

  String _t(String key) => _table[key] ?? _en[key] ?? key;

  String _f(String key, Map<String, Object> args) {
    var value = _t(key);
    args.forEach((name, arg) => value = value.replaceAll('{$name}', '$arg'));
    return value;
  }

  // ── General ──
  String get appName => 'BlueMark';
  String get tagline => _t('tagline');
  String get cancel => _t('cancel');
  String get done => _t('done');
  String get save => _t('save');
  String get add => _t('add');
  String get delete => _t('delete');
  String get edit => _t('edit');
  String get retry => _t('retry');
  String get close => _t('close');
  String get continueLabel => _t('continueLabel');
  String get signOut => _t('signOut');
  String get settings => _t('settings');
  String get seeAll => _t('seeAll');
  String get undo => _t('undo');
  String get copy => _t('copy');
  String get copied => _t('copied');
  String get demoBadge => _t('demoBadge');
  String get language => _t('language');
  String get systemDefault => _t('systemDefault');
  String get errGeneric => _t('errGeneric');
  String get errNetwork => _t('errNetwork');
  String get offlineSavedLocally => _t('offlineSavedLocally');

  // ── Auth ──
  String get signIn => _t('signIn');
  String get createAccount => _t('createAccount');
  String get email => _t('email');
  String get password => _t('password');
  String get fullName => _t('fullName');
  String get institutionCode => _t('institutionCode');
  String get institutionCodeHintJoin => _t('institutionCodeHintJoin');
  String get institutionCodeHintCreate => _t('institutionCodeHintCreate');
  String get rollNumber => _t('rollNumber');
  String get iAmA => _t('iAmA');
  String get roleStudent => _t('roleStudent');
  String get roleTeacher => _t('roleTeacher');
  String get roleAdmin => _t('roleAdmin');
  String get rolePendingTeacher => _t('rolePendingTeacher');
  String get roleStudentHint => _t('roleStudentHint');
  String get roleTeacherHint => _t('roleTeacherHint');
  String get roleAdminHint => _t('roleAdminHint');
  String get teacherApprovalNote => _t('teacherApprovalNote');
  String get forgotPassword => _t('forgotPassword');
  String get resetEmailSent => _t('resetEmailSent');
  String get enterEmailFirst => _t('enterEmailFirst');
  String get errInvalidEmail => _t('errInvalidEmail');
  String get errPasswordShort => _t('errPasswordShort');
  String get errNameShort => _t('errNameShort');
  String get errCode => _t('errCode');
  String get errRoll => _t('errRoll');
  String get errWrongCredentials => _t('errWrongCredentials');
  String get errEmailInUse => _t('errEmailInUse');
  String get errTooMany => _t('errTooMany');
  String get errInstitutionNotFound => _t('errInstitutionNotFound');
  String get errInstitutionTaken => _t('errInstitutionTaken');
  String get errRollTaken => _t('errRollTaken');
  String get errAuthDisabled => _t('errAuthDisabled');

  String roleLabel(AppUserRole role) {
    switch (role) {
      case AppUserRole.admin:
        return roleAdmin;
      case AppUserRole.teacher:
        return roleTeacher;
      case AppUserRole.pendingTeacher:
        return rolePendingTeacher;
      case AppUserRole.student:
        return roleStudent;
      case AppUserRole.unknown:
        return '—';
    }
  }

  // ── Demo mode ──
  String get demoTitle => _t('demoTitle');
  String get demoBody => _t('demoBody');
  String get studentSetupTitle => _t('studentSetupTitle');
  String get studentSetupBody => _t('studentSetupBody');
  String get switchRole => _t('switchRole');

  // ── Status screens ──
  String get pendingTitle => _t('pendingTitle');
  String pendingBody(String code) => _f('pendingBody', {'code': code});
  String get profileMissingTitle => _t('profileMissingTitle');
  String get profileMissingBody => _t('profileMissingBody');
  String get startupErrorTitle => _t('startupErrorTitle');

  // ── Student ──
  String get checkIn => _t('checkIn');
  String get attendanceOpen => _t('attendanceOpen');
  String get checkInIdleHint => _t('checkInIdleHint');
  String get checkingIn => _t('checkingIn');
  String get keepOpenIos => _t('keepOpenIos');
  String get canLockAndroid => _t('canLockAndroid');
  String get youArePresent => _t('youArePresent');
  String get checkInEnded => _t('checkInEnded');
  String get stop => _t('stop');
  String get needsBluetooth => _t('needsBluetooth');
  String get turnOn => _t('turnOn');
  String get needsPermission => _t('needsPermission');
  String get openSettings => _t('openSettings');
  String get notActivatedTitle => _t('notActivatedTitle');
  String get notActivatedBody => _t('notActivatedBody');
  String get unsupportedDevice => _t('unsupportedDevice');
  String get recent => _t('recent');
  String get noHistory => _t('noHistory');
  String get myAttendance => _t('myAttendance');
  String get autoCheckIn => _t('autoCheckIn');
  String get autoCheckInHint => _t('autoCheckInHint');
  String get you => _t('you');
  String get notificationCheckingTitle => _t('notificationCheckingTitle');
  String get notificationCheckingBody => _t('notificationCheckingBody');
  String get notificationDoneTitle => _t('notificationDoneTitle');
  String secondsLeft(String time) => _f('secondsLeft', {'time': time});
  String byTeacher(String teacher) => _f('byTeacher', {'teacher': teacher});

  // ── Teacher ──
  String get classes => _t('classes');
  String get addClass => _t('addClass');
  String get editClass => _t('editClass');
  String get subject => _t('subject');
  String get sectionOptional => _t('sectionOptional');
  String get noClassesTitle => _t('noClassesTitle');
  String get noClassesBody => _t('noClassesBody');
  String deleteClassConfirm(String name) => _f('deleteClassConfirm', {'name': name});
  String get history => _t('history');
  String get students => _t('students');
  String get people => _t('people');
  String get overview => _t('overview');
  String pendingSync(int n) => _f('pendingSync', {'n': n});
  String get syncNow => _t('syncNow');
  String get synced => _t('synced');
  String get notSynced => _t('notSynced');
  String presentCount(int n) => _f('presentCount', {'n': n});
  String get presentLabel => _t('presentLabel');
  String get scanning => _t('scanning');
  String get paused => _t('paused');
  String get resume => _t('resume');
  String get pausedAfterTimeout => _t('pausedAfterTimeout');
  String get pausedInBackground => _t('pausedInBackground');
  String get waitingForStudents => _t('waitingForStudents');
  String get waitingForStudentsHint => _t('waitingForStudentsHint');
  String unrecognizedPhones(int n) => _f('unrecognizedPhones', {'n': n});
  String get excluded => _t('excluded');
  String get manual => _t('manual');
  String get nearby => _t('nearby');
  String get outOfRange => _t('outOfRange');
  String removedStudent(String name) => _f('removedStudent', {'name': name});
  String get addStudent => _t('addStudent');
  String get searchStudents => _t('searchStudents');
  String addRoll(String roll) => _f('addRoll', {'roll': roll});
  String get discardTitle => _t('discardTitle');
  String get discardBody => _t('discardBody');
  String get discard => _t('discard');
  String get duplicateTitle => _t('duplicateTitle');
  String duplicateBody(String time) => _f('duplicateBody', {'time': time});
  String get takeAgain => _t('takeAgain');
  String savedSnack(int n) => _f('savedSnack', {'n': n});
  String get bluetoothOff => _t('bluetoothOff');
  String get locationServicesOff => _t('locationServicesOff');
  String get scanDetails => _t('scanDetails');
  String get rosterSize => _t('rosterSize');
  String get lastSignal => _t('lastSignal');
  String get unknownStudent => _t('unknownStudent');
  String get rosterEmptyWarning => _t('rosterEmptyWarning');
  String get keyUnavailable => _t('keyUnavailable');
  String get takeAttendance => _t('takeAttendance');
  String get addedByTeacher => _t('addedByTeacher');

  // ── Settings ──
  String get account => _t('account');
  String get institution => _t('institution');
  String get role => _t('role');
  String get attendance => _t('attendance');
  String get detectionRange => _t('detectionRange');
  String get rangeNear => _t('rangeNear');
  String get rangeRoom => _t('rangeRoom');
  String get rangeHall => _t('rangeHall');
  String get rangeHint => _t('rangeHint');
  String get duplicateWarning => _t('duplicateWarning');
  String minutes(int n) => _f('minutes', {'n': n});
  String get off => _t('off');
  String get security => _t('security');
  String get rotateKey => _t('rotateKey');
  String get rotateKeyBody => _t('rotateKeyBody');
  String get rotateKeyDone => _t('rotateKeyDone');
  String get privacyNote => _t('privacyNote');
  String get about => _t('about');

  // ── Admin ──
  String get statStudents => _t('statStudents');
  String get statStaff => _t('statStaff');
  String get statSessions => _t('statSessions');
  String get pendingApprovals => _t('pendingApprovals');
  String get approve => _t('approve');
  String get decline => _t('decline');
  String get staff => _t('staff');
  String get inactive => _t('inactive');
  String get makeAdmin => _t('makeAdmin');
  String get makeTeacher => _t('makeTeacher');
  String get deactivate => _t('deactivate');
  String get activate => _t('activate');
  String get shareCodeHint => _t('shareCodeHint');
  String get name => _t('name');
  String get noStudents => _t('noStudents');
  String get noStaff => _t('noStaff');
  String get linked => _t('linked');
  String get notLinked => _t('notLinked');

  // ── Class code ──
  String get classCode => _t('classCode');
  String get classCodeHint => _t('classCodeHint');
  String get enterCodeTitle => _t('enterCodeTitle');
  String get enterCodeBody => _t('enterCodeBody');
  String get noCodeShown => _t('noCodeShown');
  String get requireClassCode => _t('requireClassCode');
  String get requireClassCodeHint => _t('requireClassCodeHint');
  String get teacherSeesYou => _t('teacherSeesYou');
  String get teacherSeesYouBody => _t('teacherSeesYouBody');
  String get notSeenYet => _t('notSeenYet');
  String get enterCode => _t('enterCode');
  String checkedInAt(String time) => _f('checkedInAt', {'time': time});
  String get errCodeFormat => _t('errCodeFormat');
  String codeChangesIn(int seconds) => _f('codeChangesIn', {'seconds': seconds});
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => _tables.containsKey(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async => AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

const Map<String, Map<String, String>> _tables = <String, Map<String, String>>{
  'en': _en,
  'es': _es,
  'hi': _hi,
  'ar': _ar,
};

const Map<String, String> _en = <String, String>{
  'tagline': 'Attendance in seconds.',
  'cancel': 'Cancel',
  'done': 'Done',
  'save': 'Save',
  'add': 'Add',
  'delete': 'Delete',
  'edit': 'Edit',
  'retry': 'Try again',
  'close': 'Close',
  'continueLabel': 'Continue',
  'signOut': 'Sign out',
  'settings': 'Settings',
  'seeAll': 'See all',
  'undo': 'Undo',
  'copy': 'Copy',
  'copied': 'Copied',
  'demoBadge': 'Demo mode · data stays on this device',
  'language': 'Language',
  'systemDefault': 'System default',
  'errGeneric': 'Something went wrong. Please try again.',
  'errNetwork': "Can't reach the server. Check your connection.",
  'offlineSavedLocally': "You're offline. Saved on this phone and will sync later.",
  'signIn': 'Sign in',
  'createAccount': 'Create account',
  'email': 'Email',
  'password': 'Password',
  'fullName': 'Full name',
  'institutionCode': 'Institution code',
  'institutionCodeHintJoin': 'Ask your institution for this code',
  'institutionCodeHintCreate': 'Choose a short code, e.g. GREENFIELD',
  'rollNumber': 'Roll number',
  'iAmA': 'I am a',
  'roleStudent': 'Student',
  'roleTeacher': 'Teacher',
  'roleAdmin': 'Admin',
  'rolePendingTeacher': 'Teacher (awaiting approval)',
  'roleStudentHint': 'Check in to class',
  'roleTeacherHint': 'Take attendance',
  'roleAdminHint': 'Set up a new institution',
  'teacherApprovalNote': 'An admin of your institution approves teacher accounts.',
  'forgotPassword': 'Forgot password?',
  'resetEmailSent': 'Check your inbox for a reset link.',
  'enterEmailFirst': 'Enter your email first.',
  'errInvalidEmail': 'Enter a valid email address',
  'errPasswordShort': 'Use at least 8 characters',
  'errNameShort': 'Enter your full name',
  'errCode': 'Use 3–30 letters, numbers, _ or -',
  'errRoll': 'Use 2–24 letters, numbers, _ or -',
  'errWrongCredentials': 'Email or password is incorrect.',
  'errEmailInUse': 'An account with this email already exists.',
  'errTooMany': 'Too many attempts. Try again in a minute.',
  'errInstitutionNotFound': "We couldn't find that institution code.",
  'errInstitutionTaken': 'That institution code is already in use.',
  'errRollTaken': 'This roll number is linked to another account. Contact your admin.',
  'errAuthDisabled': 'Email sign-in is turned off for this project.',
  'demoTitle': 'Try BlueMark',
  'demoBody': "This build isn't connected to a server, so everything stays on this device.",
  'studentSetupTitle': 'Set up check-in',
  'studentSetupBody': 'Enter your details once. You can change them later.',
  'switchRole': 'Switch role',
  'pendingTitle': 'Waiting for approval',
  'pendingBody': 'Your teacher account is ready. An admin of {code} needs to approve it.',
  'profileMissingTitle': 'Account not active',
  'profileMissingBody': 'Your account was not found or was turned off. Contact your institution admin.',
  'startupErrorTitle': "BlueMark couldn't start",
  'checkIn': 'Check in',
  'attendanceOpen': 'Attendance is open',
  'checkInIdleHint': 'Tap when your teacher starts attendance.',
  'checkingIn': 'Checking in…',
  'keepOpenIos': 'Keep BlueMark open near your teacher.',
  'canLockAndroid': 'Stay in the room. You can lock your phone.',
  'youArePresent': "You're present",
  'checkInEnded': 'Check-in ended. Tap to try again.',
  'stop': 'Stop',
  'needsBluetooth': 'Turn on Bluetooth to check in.',
  'turnOn': 'Turn on',
  'needsPermission': 'BlueMark needs Bluetooth permission.',
  'openSettings': 'Open settings',
  'notActivatedTitle': 'Activating this phone',
  'notActivatedBody': 'This happens automatically the next time a teacher opens BlueMark. Stay online.',
  'unsupportedDevice': "This phone can't broadcast over Bluetooth LE.",
  'recent': 'Recent',
  'noHistory': 'No attendance yet.',
  'myAttendance': 'My attendance',
  'autoCheckIn': 'Check in automatically',
  'autoCheckInHint': 'When attendance opens while BlueMark is on screen.',
  'you': 'You',
  'notificationCheckingTitle': 'Checking in to class',
  'notificationCheckingBody': 'Stay in the room for a moment.',
  'notificationDoneTitle': "You're marked present",
  'secondsLeft': '{time} left',
  'byTeacher': 'by {teacher}',
  'classes': 'Classes',
  'addClass': 'Add class',
  'editClass': 'Edit class',
  'subject': 'Subject',
  'sectionOptional': 'Section (optional)',
  'noClassesTitle': 'No classes yet',
  'noClassesBody': 'Add a class to start taking attendance.',
  'deleteClassConfirm': 'Delete {name}? Saved attendance is kept.',
  'history': 'History',
  'students': 'Students',
  'people': 'People',
  'overview': 'Overview',
  'pendingSync': '{n} waiting to sync',
  'syncNow': 'Sync now',
  'synced': 'Synced',
  'notSynced': 'Waiting to sync',
  'presentCount': '{n} present',
  'presentLabel': 'present',
  'scanning': 'Scanning',
  'paused': 'Paused',
  'resume': 'Resume',
  'pausedAfterTimeout': 'Paused after 10 minutes to save battery.',
  'pausedInBackground': 'Paused while BlueMark is in the background.',
  'waitingForStudents': 'Waiting for students',
  'waitingForStudentsHint': 'Ask students to open BlueMark and tap Check in.',
  'unrecognizedPhones': 'Not recognized nearby: {n}. Ask them to open BlueMark while online.',
  'excluded': 'Excluded',
  'manual': 'Added manually',
  'nearby': 'Nearby',
  'outOfRange': 'Out of range',
  'removedStudent': 'Removed {name}',
  'addStudent': 'Add student',
  'searchStudents': 'Search name or roll number',
  'addRoll': 'Add “{roll}”',
  'discardTitle': 'Discard attendance?',
  'discardBody': "Students detected so far won't be saved.",
  'discard': 'Discard',
  'duplicateTitle': 'Already taken',
  'duplicateBody': 'Attendance for this class was saved at {time}. Take it again?',
  'takeAgain': 'Take again',
  'savedSnack': 'Saved · {n} present',
  'bluetoothOff': 'Bluetooth is off.',
  'locationServicesOff': 'Turn on Location to scan on this Android version.',
  'scanDetails': 'Scan details',
  'rosterSize': 'Students on roster',
  'lastSignal': 'Last signal',
  'unknownStudent': 'Unknown student',
  'rosterEmptyWarning': 'No students on the roster yet. Students appear after they sign up.',
  'keyUnavailable': 'Attendance codes are not set up yet. Connect to the internet once and try again.',
  'takeAttendance': 'Take attendance',
  'addedByTeacher': 'Added by teacher',
  'account': 'Account',
  'institution': 'Institution',
  'role': 'Role',
  'attendance': 'Attendance',
  'detectionRange': 'Detection range',
  'rangeNear': 'Near',
  'rangeRoom': 'Classroom',
  'rangeHall': 'Large hall',
  'rangeHint': 'Larger ranges may also pick up students in nearby rooms.',
  'duplicateWarning': 'Warn if taken again within',
  'minutes': '{n} min',
  'off': 'Off',
  'security': 'Security',
  'rotateKey': 'Reset attendance codes',
  'rotateKeyBody': 'Every phone gets new codes the next time it goes online. Use this if you suspect misuse.',
  'rotateKeyDone': 'Attendance codes reset.',
  'privacyNote': 'BlueMark broadcasts an anonymous code that changes every 30 seconds. It never uses your location.',
  'about': 'About',
  'statStudents': 'Students',
  'statStaff': 'Staff',
  'statSessions': 'Sessions',
  'pendingApprovals': 'Waiting for approval',
  'approve': 'Approve',
  'decline': 'Decline',
  'staff': 'Staff',
  'inactive': 'Inactive',
  'makeAdmin': 'Make admin',
  'makeTeacher': 'Make teacher',
  'deactivate': 'Deactivate',
  'activate': 'Activate',
  'shareCodeHint': 'Share this code with your students and teachers so they can join.',
  'name': 'Name',
  'noStudents': 'No students yet.',
  'noStaff': 'No staff yet.',
  'linked': 'Signed up',
  'classCode': 'Class code',
  'classCodeHint': 'Students type this code to check in. It changes every 30 seconds.',
  'enterCodeTitle': 'Enter class code',
  'enterCodeBody': 'Type the 4-digit code shown on your teacher\'s screen.',
  'noCodeShown': 'No code shown',
  'requireClassCode': 'Require class code',
  'requireClassCodeHint': 'Students must type the code shown on your screen, so phones that are only nearby (for example, carried in for a friend) don’t count.',
  'teacherSeesYou': 'Your teacher can see you',
  'teacherSeesYouBody': 'You\'ll be marked present when they finish.',
  'notSeenYet': 'Not detected yet. Check the code and try again.',
  'enterCode': 'Enter code',
  'checkedInAt': 'Checked in {time}',
  'errCodeFormat': 'Enter the 4 digits',
  'codeChangesIn': 'Changes in {seconds} s',
  'notLinked': 'Not signed up yet',
};

const Map<String, String> _es = <String, String>{
  'tagline': 'Asistencia en segundos.',
  'cancel': 'Cancelar',
  'done': 'Listo',
  'save': 'Guardar',
  'add': 'Añadir',
  'delete': 'Eliminar',
  'edit': 'Editar',
  'retry': 'Reintentar',
  'close': 'Cerrar',
  'continueLabel': 'Continuar',
  'signOut': 'Cerrar sesión',
  'settings': 'Ajustes',
  'seeAll': 'Ver todo',
  'undo': 'Deshacer',
  'copy': 'Copiar',
  'copied': 'Copiado',
  'demoBadge': 'Modo demo · los datos quedan en este dispositivo',
  'language': 'Idioma',
  'systemDefault': 'Predeterminado del sistema',
  'errGeneric': 'Algo salió mal. Inténtalo de nuevo.',
  'errNetwork': 'No se puede conectar con el servidor. Revisa tu conexión.',
  'offlineSavedLocally': 'Sin conexión. Guardado en este teléfono; se sincronizará después.',
  'signIn': 'Iniciar sesión',
  'createAccount': 'Crear cuenta',
  'email': 'Correo electrónico',
  'password': 'Contraseña',
  'fullName': 'Nombre completo',
  'institutionCode': 'Código de la institución',
  'institutionCodeHintJoin': 'Pídele este código a tu institución',
  'institutionCodeHintCreate': 'Elige un código corto, p. ej. GREENFIELD',
  'rollNumber': 'Número de matrícula',
  'iAmA': 'Soy',
  'roleStudent': 'Estudiante',
  'roleTeacher': 'Docente',
  'roleAdmin': 'Administrador',
  'rolePendingTeacher': 'Docente (pendiente de aprobación)',
  'roleStudentHint': 'Registrar mi asistencia',
  'roleTeacherHint': 'Tomar asistencia',
  'roleAdminHint': 'Crear una nueva institución',
  'teacherApprovalNote': 'Un administrador de tu institución aprueba las cuentas de docentes.',
  'forgotPassword': '¿Olvidaste tu contraseña?',
  'resetEmailSent': 'Revisa tu correo para restablecerla.',
  'enterEmailFirst': 'Primero escribe tu correo.',
  'errInvalidEmail': 'Escribe un correo válido',
  'errPasswordShort': 'Usa al menos 8 caracteres',
  'errNameShort': 'Escribe tu nombre completo',
  'errCode': 'Usa de 3 a 30 letras, números, _ o -',
  'errRoll': 'Usa de 2 a 24 letras, números, _ o -',
  'errWrongCredentials': 'El correo o la contraseña no son correctos.',
  'errEmailInUse': 'Ya existe una cuenta con este correo.',
  'errTooMany': 'Demasiados intentos. Prueba de nuevo en un minuto.',
  'errInstitutionNotFound': 'No encontramos ese código de institución.',
  'errInstitutionTaken': 'Ese código de institución ya está en uso.',
  'errRollTaken': 'Esta matrícula está vinculada a otra cuenta. Contacta con tu administrador.',
  'errAuthDisabled': 'El inicio de sesión con correo está desactivado en este proyecto.',
  'demoTitle': 'Prueba BlueMark',
  'demoBody': 'Esta versión no está conectada a un servidor; todo se queda en este dispositivo.',
  'studentSetupTitle': 'Configura tu registro',
  'studentSetupBody': 'Introduce tus datos una sola vez. Puedes cambiarlos después.',
  'switchRole': 'Cambiar de rol',
  'pendingTitle': 'Pendiente de aprobación',
  'pendingBody': 'Tu cuenta de docente está lista. Un administrador de {code} debe aprobarla.',
  'profileMissingTitle': 'Cuenta no activa',
  'profileMissingBody': 'No encontramos tu cuenta o fue desactivada. Contacta con el administrador.',
  'startupErrorTitle': 'BlueMark no pudo iniciarse',
  'checkIn': 'Registrar',
  'attendanceOpen': 'La asistencia está abierta',
  'checkInIdleHint': 'Toca cuando tu docente empiece a tomar asistencia.',
  'checkingIn': 'Registrando…',
  'keepOpenIos': 'Mantén BlueMark abierto cerca de tu docente.',
  'canLockAndroid': 'Quédate en el aula. Puedes bloquear el teléfono.',
  'youArePresent': 'Estás presente',
  'checkInEnded': 'El registro terminó. Toca para intentarlo de nuevo.',
  'stop': 'Detener',
  'needsBluetooth': 'Activa el Bluetooth para registrarte.',
  'turnOn': 'Activar',
  'needsPermission': 'BlueMark necesita permiso de Bluetooth.',
  'openSettings': 'Abrir ajustes',
  'notActivatedTitle': 'Activando este teléfono',
  'notActivatedBody': 'Ocurre automáticamente la próxima vez que un docente abra BlueMark. Mantente conectado.',
  'unsupportedDevice': 'Este teléfono no puede transmitir por Bluetooth LE.',
  'recent': 'Reciente',
  'noHistory': 'Todavía no hay asistencias.',
  'myAttendance': 'Mi asistencia',
  'autoCheckIn': 'Registrarme automáticamente',
  'autoCheckInHint': 'Cuando se abra la asistencia con BlueMark en pantalla.',
  'you': 'Tú',
  'notificationCheckingTitle': 'Registrando asistencia',
  'notificationCheckingBody': 'Quédate en el aula un momento.',
  'notificationDoneTitle': 'Quedaste marcado como presente',
  'secondsLeft': 'Quedan {time}',
  'byTeacher': 'con {teacher}',
  'classes': 'Clases',
  'addClass': 'Añadir clase',
  'editClass': 'Editar clase',
  'subject': 'Asignatura',
  'sectionOptional': 'Grupo (opcional)',
  'noClassesTitle': 'Aún no hay clases',
  'noClassesBody': 'Añade una clase para empezar a tomar asistencia.',
  'deleteClassConfirm': '¿Eliminar {name}? La asistencia guardada se conserva.',
  'history': 'Historial',
  'students': 'Estudiantes',
  'people': 'Personas',
  'overview': 'Resumen',
  'pendingSync': '{n} pendientes de sincronizar',
  'syncNow': 'Sincronizar',
  'synced': 'Sincronizado',
  'notSynced': 'Pendiente de sincronizar',
  'presentCount': '{n} presentes',
  'presentLabel': 'presentes',
  'scanning': 'Buscando',
  'paused': 'En pausa',
  'resume': 'Reanudar',
  'pausedAfterTimeout': 'En pausa tras 10 minutos para ahorrar batería.',
  'pausedInBackground': 'En pausa mientras BlueMark está en segundo plano.',
  'waitingForStudents': 'Esperando estudiantes',
  'waitingForStudentsHint': 'Pide a los estudiantes que abran BlueMark y toquen Registrar.',
  'unrecognizedPhones': 'No reconocidos cerca: {n}. Pídeles que abran BlueMark con conexión.',
  'excluded': 'Excluido',
  'manual': 'Añadido manualmente',
  'nearby': 'Cerca',
  'outOfRange': 'Fuera de alcance',
  'removedStudent': 'Se quitó a {name}',
  'addStudent': 'Añadir estudiante',
  'searchStudents': 'Buscar nombre o matrícula',
  'addRoll': 'Añadir «{roll}»',
  'discardTitle': '¿Descartar la asistencia?',
  'discardBody': 'No se guardarán los estudiantes detectados hasta ahora.',
  'discard': 'Descartar',
  'duplicateTitle': 'Ya se tomó',
  'duplicateBody': 'La asistencia de esta clase se guardó a las {time}. ¿Tomarla de nuevo?',
  'takeAgain': 'Tomar de nuevo',
  'savedSnack': 'Guardado · {n} presentes',
  'bluetoothOff': 'El Bluetooth está desactivado.',
  'locationServicesOff': 'Activa la ubicación para buscar en esta versión de Android.',
  'scanDetails': 'Detalles de búsqueda',
  'rosterSize': 'Estudiantes en la lista',
  'lastSignal': 'Última señal',
  'unknownStudent': 'Estudiante desconocido',
  'rosterEmptyWarning': 'Aún no hay estudiantes en la lista. Aparecen al registrarse.',
  'keyUnavailable': 'Los códigos de asistencia aún no están listos. Conéctate a internet una vez y vuelve a intentarlo.',
  'takeAttendance': 'Tomar asistencia',
  'addedByTeacher': 'Añadido por el docente',
  'account': 'Cuenta',
  'institution': 'Institución',
  'role': 'Rol',
  'attendance': 'Asistencia',
  'detectionRange': 'Alcance de detección',
  'rangeNear': 'Cerca',
  'rangeRoom': 'Aula',
  'rangeHall': 'Salón grande',
  'rangeHint': 'Un alcance mayor puede detectar estudiantes de aulas cercanas.',
  'duplicateWarning': 'Avisar si se repite en menos de',
  'minutes': '{n} min',
  'off': 'No',
  'security': 'Seguridad',
  'rotateKey': 'Restablecer códigos de asistencia',
  'rotateKeyBody': 'Cada teléfono recibe códigos nuevos la próxima vez que se conecte. Úsalo si sospechas un mal uso.',
  'rotateKeyDone': 'Códigos de asistencia restablecidos.',
  'privacyNote': 'BlueMark emite un código anónimo que cambia cada 30 segundos. Nunca usa tu ubicación.',
  'about': 'Acerca de',
  'statStudents': 'Estudiantes',
  'statStaff': 'Personal',
  'statSessions': 'Sesiones',
  'pendingApprovals': 'Pendientes de aprobación',
  'approve': 'Aprobar',
  'decline': 'Rechazar',
  'staff': 'Personal',
  'inactive': 'Inactivo',
  'makeAdmin': 'Hacer administrador',
  'makeTeacher': 'Hacer docente',
  'deactivate': 'Desactivar',
  'activate': 'Activar',
  'shareCodeHint': 'Comparte este código con estudiantes y docentes para que se unan.',
  'name': 'Nombre',
  'noStudents': 'Aún no hay estudiantes.',
  'noStaff': 'Aún no hay personal.',
  'linked': 'Registrado',
  'classCode': 'Código de clase',
  'classCodeHint': 'Los estudiantes escriben este código para registrarse. Cambia cada 30 segundos.',
  'enterCodeTitle': 'Introduce el código de clase',
  'enterCodeBody': 'Escribe el código de 4 dígitos que aparece en la pantalla de tu docente.',
  'noCodeShown': 'No se muestra ningún código',
  'requireClassCode': 'Exigir código de clase',
  'requireClassCodeHint': 'Los estudiantes deben escribir el código de tu pantalla, así no cuentan los teléfonos que solo están cerca (por ejemplo, traídos por un amigo).',
  'teacherSeesYou': 'Tu docente ya te ve',
  'teacherSeesYouBody': 'Quedarás presente cuando termine.',
  'notSeenYet': 'Aún no se te detecta. Revisa el código e inténtalo de nuevo.',
  'enterCode': 'Introducir código',
  'checkedInAt': 'Registrado a las {time}',
  'errCodeFormat': 'Introduce los 4 dígitos',
  'codeChangesIn': 'Cambia en {seconds} s',
  'notLinked': 'Sin registrar',
};

const Map<String, String> _hi = <String, String>{
  'tagline': 'सेकंडों में हाज़िरी।',
  'cancel': 'रद्द करें',
  'done': 'हो गया',
  'save': 'सहेजें',
  'add': 'जोड़ें',
  'delete': 'हटाएँ',
  'edit': 'बदलें',
  'retry': 'फिर कोशिश करें',
  'close': 'बंद करें',
  'continueLabel': 'आगे बढ़ें',
  'signOut': 'साइन आउट',
  'settings': 'सेटिंग्स',
  'seeAll': 'सभी देखें',
  'undo': 'वापस लें',
  'copy': 'कॉपी करें',
  'copied': 'कॉपी हो गया',
  'demoBadge': 'डेमो मोड · डेटा इसी फ़ोन पर रहता है',
  'language': 'भाषा',
  'systemDefault': 'सिस्टम की भाषा',
  'errGeneric': 'कुछ गलत हो गया। कृपया फिर कोशिश करें।',
  'errNetwork': 'सर्वर से जुड़ नहीं पा रहे। अपना कनेक्शन जाँचें।',
  'offlineSavedLocally': 'आप ऑफ़लाइन हैं। इस फ़ोन पर सहेजा गया, बाद में सिंक होगा।',
  'signIn': 'साइन इन',
  'createAccount': 'खाता बनाएँ',
  'email': 'ईमेल',
  'password': 'पासवर्ड',
  'fullName': 'पूरा नाम',
  'institutionCode': 'संस्थान कोड',
  'institutionCodeHintJoin': 'यह कोड अपने संस्थान से लें',
  'institutionCodeHintCreate': 'एक छोटा कोड चुनें, जैसे GREENFIELD',
  'rollNumber': 'रोल नंबर',
  'iAmA': 'मैं हूँ',
  'roleStudent': 'छात्र',
  'roleTeacher': 'शिक्षक',
  'roleAdmin': 'एडमिन',
  'rolePendingTeacher': 'शिक्षक (स्वीकृति बाकी)',
  'roleStudentHint': 'कक्षा में हाज़िरी लगाएँ',
  'roleTeacherHint': 'हाज़िरी लें',
  'roleAdminHint': 'नया संस्थान बनाएँ',
  'teacherApprovalNote': 'शिक्षक खातों को आपके संस्थान के एडमिन स्वीकृत करते हैं।',
  'forgotPassword': 'पासवर्ड भूल गए?',
  'resetEmailSent': 'रीसेट लिंक के लिए अपना ईमेल देखें।',
  'enterEmailFirst': 'पहले अपना ईमेल लिखें।',
  'errInvalidEmail': 'सही ईमेल पता लिखें',
  'errPasswordShort': 'कम से कम 8 अक्षर रखें',
  'errNameShort': 'अपना पूरा नाम लिखें',
  'errCode': '3–30 अक्षर, अंक, _ या - इस्तेमाल करें',
  'errRoll': '2–24 अक्षर, अंक, _ या - इस्तेमाल करें',
  'errWrongCredentials': 'ईमेल या पासवर्ड गलत है।',
  'errEmailInUse': 'इस ईमेल से पहले से एक खाता है।',
  'errTooMany': 'बहुत ज़्यादा कोशिशें। एक मिनट बाद फिर कोशिश करें।',
  'errInstitutionNotFound': 'यह संस्थान कोड नहीं मिला।',
  'errInstitutionTaken': 'यह संस्थान कोड पहले से इस्तेमाल में है।',
  'errRollTaken': 'यह रोल नंबर किसी दूसरे खाते से जुड़ा है। अपने एडमिन से संपर्क करें।',
  'errAuthDisabled': 'इस प्रोजेक्ट में ईमेल साइन-इन बंद है।',
  'demoTitle': 'BlueMark आज़माएँ',
  'demoBody': 'यह संस्करण किसी सर्वर से नहीं जुड़ा है, इसलिए सब कुछ इसी फ़ोन पर रहता है।',
  'studentSetupTitle': 'हाज़िरी सेट करें',
  'studentSetupBody': 'अपनी जानकारी एक बार भरें। बाद में बदल सकते हैं।',
  'switchRole': 'भूमिका बदलें',
  'pendingTitle': 'स्वीकृति का इंतज़ार',
  'pendingBody': 'आपका शिक्षक खाता तैयार है। {code} के एडमिन को इसे स्वीकृत करना होगा।',
  'profileMissingTitle': 'खाता सक्रिय नहीं है',
  'profileMissingBody': 'आपका खाता नहीं मिला या बंद कर दिया गया। अपने संस्थान के एडमिन से संपर्क करें।',
  'startupErrorTitle': 'BlueMark शुरू नहीं हो सका',
  'checkIn': 'हाज़िरी लगाएँ',
  'attendanceOpen': 'हाज़िरी चालू है',
  'checkInIdleHint': 'जब शिक्षक हाज़िरी शुरू करें, तब टैप करें।',
  'checkingIn': 'हाज़िरी लग रही है…',
  'keepOpenIos': 'BlueMark खुला रखें और शिक्षक के पास रहें।',
  'canLockAndroid': 'कक्षा में रहें। आप फ़ोन लॉक कर सकते हैं।',
  'youArePresent': 'आप उपस्थित हैं',
  'checkInEnded': 'हाज़िरी का समय खत्म। फिर से टैप करें।',
  'stop': 'रोकें',
  'needsBluetooth': 'हाज़िरी के लिए ब्लूटूथ चालू करें।',
  'turnOn': 'चालू करें',
  'needsPermission': 'BlueMark को ब्लूटूथ की अनुमति चाहिए।',
  'openSettings': 'सेटिंग्स खोलें',
  'notActivatedTitle': 'यह फ़ोन सक्रिय हो रहा है',
  'notActivatedBody': 'जब अगली बार कोई शिक्षक BlueMark खोलेंगे, यह अपने आप हो जाएगा। इंटरनेट से जुड़े रहें।',
  'unsupportedDevice': 'यह फ़ोन ब्लूटूथ LE पर प्रसारण नहीं कर सकता।',
  'recent': 'हाल की',
  'noHistory': 'अभी कोई हाज़िरी नहीं।',
  'myAttendance': 'मेरी हाज़िरी',
  'autoCheckIn': 'अपने आप हाज़िरी लगाएँ',
  'autoCheckInHint': 'जब हाज़िरी चालू हो और BlueMark स्क्रीन पर खुला हो।',
  'you': 'आप',
  'notificationCheckingTitle': 'कक्षा में हाज़िरी लग रही है',
  'notificationCheckingBody': 'थोड़ी देर कक्षा में रहें।',
  'notificationDoneTitle': 'आपकी हाज़िरी लग गई',
  'secondsLeft': '{time} बाकी',
  'byTeacher': '{teacher} द्वारा',
  'classes': 'कक्षाएँ',
  'addClass': 'कक्षा जोड़ें',
  'editClass': 'कक्षा बदलें',
  'subject': 'विषय',
  'sectionOptional': 'सेक्शन (वैकल्पिक)',
  'noClassesTitle': 'अभी कोई कक्षा नहीं',
  'noClassesBody': 'हाज़िरी लेना शुरू करने के लिए एक कक्षा जोड़ें।',
  'deleteClassConfirm': '{name} हटाएँ? सहेजी गई हाज़िरी बनी रहेगी।',
  'history': 'इतिहास',
  'students': 'छात्र',
  'people': 'लोग',
  'overview': 'सारांश',
  'pendingSync': '{n} सिंक होना बाकी',
  'syncNow': 'अभी सिंक करें',
  'synced': 'सिंक हो गया',
  'notSynced': 'सिंक होना बाकी',
  'presentCount': '{n} उपस्थित',
  'presentLabel': 'उपस्थित',
  'scanning': 'खोज जारी',
  'paused': 'रुका हुआ',
  'resume': 'फिर शुरू करें',
  'pausedAfterTimeout': 'बैटरी बचाने के लिए 10 मिनट बाद रोका गया।',
  'pausedInBackground': 'BlueMark बैकग्राउंड में होने तक रुका है।',
  'waitingForStudents': 'छात्रों का इंतज़ार',
  'waitingForStudentsHint': 'छात्रों से BlueMark खोलकर "हाज़िरी लगाएँ" टैप करने को कहें।',
  'unrecognizedPhones': 'पास में अनजान फ़ोन: {n}। उनसे इंटरनेट चालू रखकर BlueMark खोलने को कहें।',
  'excluded': 'हटाया गया',
  'manual': 'हाथ से जोड़ा',
  'nearby': 'पास में',
  'outOfRange': 'दायरे से बाहर',
  'removedStudent': '{name} को हटाया',
  'addStudent': 'छात्र जोड़ें',
  'searchStudents': 'नाम या रोल नंबर खोजें',
  'addRoll': '“{roll}” जोड़ें',
  'discardTitle': 'हाज़िरी छोड़ दें?',
  'discardBody': 'अब तक मिले छात्र सहेजे नहीं जाएँगे।',
  'discard': 'छोड़ दें',
  'duplicateTitle': 'पहले ही ली जा चुकी',
  'duplicateBody': 'इस कक्षा की हाज़िरी {time} पर सहेजी गई थी। फिर से लें?',
  'takeAgain': 'फिर से लें',
  'savedSnack': 'सहेजा गया · {n} उपस्थित',
  'bluetoothOff': 'ब्लूटूथ बंद है।',
  'locationServicesOff': 'इस Android संस्करण पर खोजने के लिए लोकेशन चालू करें।',
  'scanDetails': 'खोज का विवरण',
  'rosterSize': 'सूची में छात्र',
  'lastSignal': 'आखिरी सिग्नल',
  'unknownStudent': 'अनजान छात्र',
  'rosterEmptyWarning': 'सूची में अभी कोई छात्र नहीं। साइन अप करने के बाद छात्र दिखेंगे।',
  'keyUnavailable': 'हाज़िरी कोड अभी तैयार नहीं हैं। एक बार इंटरनेट से जुड़कर फिर कोशिश करें।',
  'takeAttendance': 'हाज़िरी लें',
  'addedByTeacher': 'शिक्षक ने जोड़ा',
  'account': 'खाता',
  'institution': 'संस्थान',
  'role': 'भूमिका',
  'attendance': 'हाज़िरी',
  'detectionRange': 'पहचान का दायरा',
  'rangeNear': 'नज़दीक',
  'rangeRoom': 'कक्षा',
  'rangeHall': 'बड़ा हॉल',
  'rangeHint': 'बड़े दायरे में पास की कक्षाओं के छात्र भी आ सकते हैं।',
  'duplicateWarning': 'इतने समय में दोबारा लेने पर चेतावनी दें',
  'minutes': '{n} मिनट',
  'off': 'बंद',
  'security': 'सुरक्षा',
  'rotateKey': 'हाज़िरी कोड रीसेट करें',
  'rotateKeyBody': 'हर फ़ोन को अगली बार ऑनलाइन होने पर नए कोड मिलेंगे। गलत इस्तेमाल का शक हो तो इसका उपयोग करें।',
  'rotateKeyDone': 'हाज़िरी कोड रीसेट हो गए।',
  'privacyNote': 'BlueMark एक गुमनाम कोड भेजता है जो हर 30 सेकंड में बदलता है। यह आपकी लोकेशन कभी इस्तेमाल नहीं करता।',
  'about': 'जानकारी',
  'statStudents': 'छात्र',
  'statStaff': 'स्टाफ़',
  'statSessions': 'सत्र',
  'pendingApprovals': 'स्वीकृति बाकी',
  'approve': 'स्वीकृत करें',
  'decline': 'अस्वीकार करें',
  'staff': 'स्टाफ़',
  'inactive': 'निष्क्रिय',
  'makeAdmin': 'एडमिन बनाएँ',
  'makeTeacher': 'शिक्षक बनाएँ',
  'deactivate': 'निष्क्रिय करें',
  'activate': 'सक्रिय करें',
  'shareCodeHint': 'यह कोड अपने छात्रों और शिक्षकों से साझा करें ताकि वे जुड़ सकें।',
  'name': 'नाम',
  'noStudents': 'अभी कोई छात्र नहीं।',
  'noStaff': 'अभी कोई स्टाफ़ नहीं।',
  'linked': 'साइन अप किया',
  'classCode': 'कक्षा कोड',
  'classCodeHint': 'हाज़िरी के लिए छात्र यह कोड डालते हैं। यह हर 30 सेकंड में बदलता है।',
  'enterCodeTitle': 'कक्षा कोड डालें',
  'enterCodeBody': 'शिक्षक की स्क्रीन पर दिख रहा 4 अंकों का कोड लिखें।',
  'noCodeShown': 'कोई कोड नहीं दिख रहा',
  'requireClassCode': 'कक्षा कोड ज़रूरी करें',
  'requireClassCodeHint': 'छात्रों को आपकी स्क्रीन पर दिख रहा कोड लिखना होगा, ताकि सिर्फ़ पास रखे फ़ोन (जैसे किसी दोस्त के लिए लाए गए) न गिने जाएँ।',
  'teacherSeesYou': 'शिक्षक आपको देख पा रहे हैं',
  'teacherSeesYouBody': 'उनके पूरा करते ही आपकी हाज़िरी लग जाएगी।',
  'notSeenYet': 'अभी पहचान नहीं हुई। कोड जाँचकर फिर कोशिश करें।',
  'enterCode': 'कोड डालें',
  'checkedInAt': '{time} पर हाज़िरी',
  'errCodeFormat': '4 अंक डालें',
  'codeChangesIn': '{seconds} सेकंड में बदलेगा',
  'notLinked': 'अभी साइन अप नहीं किया',
};

const Map<String, String> _ar = <String, String>{
  'tagline': 'الحضور في ثوانٍ.',
  'cancel': 'إلغاء',
  'done': 'تم',
  'save': 'حفظ',
  'add': 'إضافة',
  'delete': 'حذف',
  'edit': 'تعديل',
  'retry': 'أعد المحاولة',
  'close': 'إغلاق',
  'continueLabel': 'متابعة',
  'signOut': 'تسجيل الخروج',
  'settings': 'الإعدادات',
  'seeAll': 'عرض الكل',
  'undo': 'تراجع',
  'copy': 'نسخ',
  'copied': 'تم النسخ',
  'demoBadge': 'وضع تجريبي · تبقى البيانات على هذا الجهاز',
  'language': 'اللغة',
  'systemDefault': 'لغة النظام',
  'errGeneric': 'حدث خطأ ما. حاول مرة أخرى.',
  'errNetwork': 'تعذّر الوصول إلى الخادم. تحقّق من اتصالك.',
  'offlineSavedLocally': 'أنت غير متصل. تم الحفظ على هذا الهاتف وستتم المزامنة لاحقًا.',
  'signIn': 'تسجيل الدخول',
  'createAccount': 'إنشاء حساب',
  'email': 'البريد الإلكتروني',
  'password': 'كلمة المرور',
  'fullName': 'الاسم الكامل',
  'institutionCode': 'رمز المؤسسة',
  'institutionCodeHintJoin': 'اطلب هذا الرمز من مؤسستك',
  'institutionCodeHintCreate': 'اختر رمزًا قصيرًا، مثل GREENFIELD',
  'rollNumber': 'الرقم الجامعي',
  'iAmA': 'أنا',
  'roleStudent': 'طالب',
  'roleTeacher': 'معلّم',
  'roleAdmin': 'مسؤول',
  'rolePendingTeacher': 'معلّم (بانتظار الموافقة)',
  'roleStudentHint': 'تسجيل حضوري',
  'roleTeacherHint': 'أخذ الحضور',
  'roleAdminHint': 'إنشاء مؤسسة جديدة',
  'teacherApprovalNote': 'يوافق مسؤول مؤسستك على حسابات المعلّمين.',
  'forgotPassword': 'نسيت كلمة المرور؟',
  'resetEmailSent': 'تحقّق من بريدك للحصول على رابط إعادة التعيين.',
  'enterEmailFirst': 'أدخل بريدك الإلكتروني أولًا.',
  'errInvalidEmail': 'أدخل بريدًا إلكترونيًا صالحًا',
  'errPasswordShort': 'استخدم 8 أحرف على الأقل',
  'errNameShort': 'أدخل اسمك الكامل',
  'errCode': 'استخدم من 3 إلى 30 حرفًا أو رقمًا أو _ أو -',
  'errRoll': 'استخدم من 2 إلى 24 حرفًا أو رقمًا أو _ أو -',
  'errWrongCredentials': 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
  'errEmailInUse': 'يوجد حساب بهذا البريد بالفعل.',
  'errTooMany': 'محاولات كثيرة. حاول بعد دقيقة.',
  'errInstitutionNotFound': 'لم نعثر على رمز المؤسسة هذا.',
  'errInstitutionTaken': 'رمز المؤسسة هذا مستخدم بالفعل.',
  'errRollTaken': 'هذا الرقم مرتبط بحساب آخر. تواصل مع المسؤول.',
  'errAuthDisabled': 'تسجيل الدخول بالبريد معطّل في هذا المشروع.',
  'demoTitle': 'جرّب BlueMark',
  'demoBody': 'هذا الإصدار غير متصل بخادم، لذا تبقى كل البيانات على هذا الجهاز.',
  'studentSetupTitle': 'إعداد تسجيل الحضور',
  'studentSetupBody': 'أدخل بياناتك مرة واحدة. يمكنك تغييرها لاحقًا.',
  'switchRole': 'تغيير الدور',
  'pendingTitle': 'بانتظار الموافقة',
  'pendingBody': 'حساب المعلّم جاهز. يجب أن يوافق عليه مسؤول {code}.',
  'profileMissingTitle': 'الحساب غير نشط',
  'profileMissingBody': 'لم يُعثر على حسابك أو تم إيقافه. تواصل مع مسؤول المؤسسة.',
  'startupErrorTitle': 'تعذّر تشغيل BlueMark',
  'checkIn': 'تسجيل الحضور',
  'attendanceOpen': 'الحضور مفتوح',
  'checkInIdleHint': 'اضغط عندما يبدأ المعلّم أخذ الحضور.',
  'checkingIn': 'جارٍ تسجيل الحضور…',
  'keepOpenIos': 'أبقِ BlueMark مفتوحًا بالقرب من المعلّم.',
  'canLockAndroid': 'ابقَ في القاعة. يمكنك قفل هاتفك.',
  'youArePresent': 'أنت حاضر',
  'checkInEnded': 'انتهى تسجيل الحضور. اضغط للمحاولة مجددًا.',
  'stop': 'إيقاف',
  'needsBluetooth': 'شغّل البلوتوث لتسجيل الحضور.',
  'turnOn': 'تشغيل',
  'needsPermission': 'يحتاج BlueMark إلى إذن البلوتوث.',
  'openSettings': 'فتح الإعدادات',
  'notActivatedTitle': 'جارٍ تفعيل هذا الهاتف',
  'notActivatedBody': 'يحدث ذلك تلقائيًا في المرة القادمة التي يفتح فيها معلّم BlueMark. ابقَ متصلًا بالإنترنت.',
  'unsupportedDevice': 'لا يستطيع هذا الهاتف البث عبر البلوتوث منخفض الطاقة.',
  'recent': 'الأحدث',
  'noHistory': 'لا يوجد حضور بعد.',
  'myAttendance': 'حضوري',
  'autoCheckIn': 'تسجيل الحضور تلقائيًا',
  'autoCheckInHint': 'عند فتح الحضور وأثناء ظهور BlueMark على الشاشة.',
  'you': 'أنت',
  'notificationCheckingTitle': 'جارٍ تسجيل حضورك',
  'notificationCheckingBody': 'ابقَ في القاعة لحظة.',
  'notificationDoneTitle': 'تم تسجيلك حاضرًا',
  'secondsLeft': 'متبقٍ {time}',
  'byTeacher': 'مع {teacher}',
  'classes': 'الحصص',
  'addClass': 'إضافة حصة',
  'editClass': 'تعديل الحصة',
  'subject': 'المادة',
  'sectionOptional': 'الشعبة (اختياري)',
  'noClassesTitle': 'لا توجد حصص بعد',
  'noClassesBody': 'أضف حصة لبدء أخذ الحضور.',
  'deleteClassConfirm': 'حذف {name}؟ يبقى الحضور المحفوظ.',
  'history': 'السجل',
  'students': 'الطلاب',
  'people': 'الأشخاص',
  'overview': 'نظرة عامة',
  'pendingSync': '{n} بانتظار المزامنة',
  'syncNow': 'زامن الآن',
  'synced': 'تمت المزامنة',
  'notSynced': 'بانتظار المزامنة',
  'presentCount': 'الحاضرون: {n}',
  'presentLabel': 'حاضر',
  'scanning': 'جارٍ البحث',
  'paused': 'متوقف مؤقتًا',
  'resume': 'استئناف',
  'pausedAfterTimeout': 'توقف بعد 10 دقائق لتوفير البطارية.',
  'pausedInBackground': 'متوقف أثناء وجود BlueMark في الخلفية.',
  'waitingForStudents': 'بانتظار الطلاب',
  'waitingForStudentsHint': 'اطلب من الطلاب فتح BlueMark والضغط على تسجيل الحضور.',
  'unrecognizedPhones': 'هواتف قريبة غير معروفة: {n}. اطلب منهم فتح BlueMark مع اتصال بالإنترنت.',
  'excluded': 'مستبعد',
  'manual': 'أضيف يدويًا',
  'nearby': 'قريب',
  'outOfRange': 'خارج النطاق',
  'removedStudent': 'تمت إزالة {name}',
  'addStudent': 'إضافة طالب',
  'searchStudents': 'ابحث بالاسم أو الرقم',
  'addRoll': 'إضافة «{roll}»',
  'discardTitle': 'تجاهل الحضور؟',
  'discardBody': 'لن يُحفظ الطلاب الذين تم رصدهم حتى الآن.',
  'discard': 'تجاهل',
  'duplicateTitle': 'تم أخذه مسبقًا',
  'duplicateBody': 'حُفظ حضور هذه الحصة الساعة {time}. هل تريد أخذه مجددًا؟',
  'takeAgain': 'أخذه مجددًا',
  'savedSnack': 'تم الحفظ · الحاضرون: {n}',
  'bluetoothOff': 'البلوتوث متوقف.',
  'locationServicesOff': 'شغّل الموقع للبحث على إصدار Android هذا.',
  'scanDetails': 'تفاصيل البحث',
  'rosterSize': 'الطلاب في القائمة',
  'lastSignal': 'آخر إشارة',
  'unknownStudent': 'طالب غير معروف',
  'rosterEmptyWarning': 'لا يوجد طلاب في القائمة بعد. يظهر الطلاب بعد التسجيل.',
  'keyUnavailable': 'رموز الحضور غير جاهزة بعد. اتصل بالإنترنت مرة واحدة ثم حاول مجددًا.',
  'takeAttendance': 'أخذ الحضور',
  'addedByTeacher': 'أضافه المعلّم',
  'account': 'الحساب',
  'institution': 'المؤسسة',
  'role': 'الدور',
  'attendance': 'الحضور',
  'detectionRange': 'نطاق الرصد',
  'rangeNear': 'قريب',
  'rangeRoom': 'قاعة دراسية',
  'rangeHall': 'قاعة كبيرة',
  'rangeHint': 'قد يلتقط النطاق الأكبر طلابًا في القاعات المجاورة.',
  'duplicateWarning': 'التنبيه عند التكرار خلال',
  'minutes': '{n} دقيقة',
  'off': 'إيقاف',
  'security': 'الأمان',
  'rotateKey': 'إعادة تعيين رموز الحضور',
  'rotateKeyBody': 'يحصل كل هاتف على رموز جديدة عند اتصاله التالي بالإنترنت. استخدم هذا إن شككت في سوء استخدام.',
  'rotateKeyDone': 'تمت إعادة تعيين رموز الحضور.',
  'privacyNote': 'يبث BlueMark رمزًا مجهول الهوية يتغيّر كل 30 ثانية، ولا يستخدم موقعك أبدًا.',
  'about': 'حول',
  'statStudents': 'الطلاب',
  'statStaff': 'الموظفون',
  'statSessions': 'الجلسات',
  'pendingApprovals': 'بانتظار الموافقة',
  'approve': 'موافقة',
  'decline': 'رفض',
  'staff': 'الموظفون',
  'inactive': 'غير نشط',
  'makeAdmin': 'تعيين كمسؤول',
  'makeTeacher': 'تعيين كمعلّم',
  'deactivate': 'إيقاف',
  'activate': 'تفعيل',
  'shareCodeHint': 'شارك هذا الرمز مع الطلاب والمعلّمين لينضموا.',
  'name': 'الاسم',
  'noStudents': 'لا يوجد طلاب بعد.',
  'noStaff': 'لا يوجد موظفون بعد.',
  'linked': 'مسجّل',
  'classCode': 'رمز الحصة',
  'classCodeHint': 'يكتب الطلاب هذا الرمز لتسجيل الحضور. يتغيّر كل 30 ثانية.',
  'enterCodeTitle': 'أدخل رمز الحصة',
  'enterCodeBody': 'اكتب الرمز المكوّن من 4 أرقام الظاهر على شاشة المعلّم.',
  'noCodeShown': 'لا يظهر أي رمز',
  'requireClassCode': 'طلب رمز الحصة',
  'requireClassCodeHint': 'يجب على الطلاب كتابة الرمز الظاهر على شاشتك، فلا تُحتسب الهواتف القريبة فقط (مثل هاتف أحضره صديق).',
  'teacherSeesYou': 'المعلّم يراك الآن',
  'teacherSeesYouBody': 'سيتم تسجيلك حاضرًا عند انتهائه.',
  'notSeenYet': 'لم يتم رصدك بعد. تحقّق من الرمز وحاول مجددًا.',
  'enterCode': 'إدخال الرمز',
  'checkedInAt': 'سُجّل الساعة {time}',
  'errCodeFormat': 'أدخل الأرقام الأربعة',
  'codeChangesIn': 'يتغيّر خلال {seconds} ث',
  'notLinked': 'غير مسجّل بعد',
};
