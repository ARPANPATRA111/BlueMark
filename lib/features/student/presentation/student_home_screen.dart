import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/active_attendance_session.dart';
import '../../../models/app_user_role.dart';
import '../../../models/student_attendance_status.dart';
import '../../../services/ble_protocol.dart';
import '../../../services/ble_service.dart';
import '../../../services/firebase_service.dart';
import '../../../services/hive_service.dart';
import '../../../services/permission_service.dart';
import '../../settings/settings_screen.dart';
import 'class_code_sheet.dart';
import 'student_timeline_screen.dart';

/// `seen`: the teacher's phone has verified us; the radio is already off and
/// we're waiting for the teacher to save.
enum _Phase { idle, starting, broadcasting, seen }

/// The student's whole app: one button, one status line.
///
/// Battery: the radio is only used during a check-in (≤ 3 min) and stops the
/// moment the teacher's phone reports it has verified us. Nothing polls while
/// idle.
class StudentHomeScreen extends ConsumerStatefulWidget {
  const StudentHomeScreen({super.key});

  @override
  ConsumerState<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends ConsumerState<StudentHomeScreen> with WidgetsBindingObserver {
  _Phase _phase = _Phase.idle;
  String? _errorCode;
  bool _ended = false;
  DateTime? _until;
  String? _baselineRecordId;
  String? _rosterError;

  CachedKey? _key;
  String? _roll;
  bool _resumed = true;
  final Set<String> _autoHandledSessions = <String>{};

  StreamSubscription<BleStatus>? _bleSubscription;
  StreamSubscription<CachedKey?>? _keySubscription;
  StreamSubscription<bool>? _seenSubscription;
  Timer? _notSeenTimer;
  bool _showNotSeenHint = false;
  ActiveAttendanceSession? _session;

  /// Guards [_start] while the code sheet or permission prompts are open, so
  /// a second tap or an auto check-in can't stack another prompt.
  bool _starting = false;
  late final BleService _ble;

  @override
  void initState() {
    super.initState();
    _ble = ref.read(bleServiceProvider);
    WidgetsBinding.instance.addObserver(this);
    _bleSubscription = _ble.statusStream.listen(_onBleStatus);
    // ref.listen only fires on changes; cover a session that is already open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _maybeAutoCheckIn(ref.read(openSessionsProvider).valueOrNull);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bleSubscription?.cancel();
    _keySubscription?.cancel();
    _seenSubscription?.cancel();
    _notSeenTimer?.cancel();
    if (_phase == _Phase.starting || _phase == _Phase.broadcasting) {
      unawaited(_ble.stopCheckIn());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed == _resumed) {
      return;
    }
    _resumed = resumed;
    if (resumed) {
      unawaited(_ble.refreshStatus());
      _maybeAutoCheckIn(ref.read(openSessionsProvider).valueOrNull);
    } else if (Platform.isIOS && _phase == _Phase.broadcasting && state == AppLifecycleState.paused) {
      // iOS hides service UUIDs from scanners while in the background, so
      // broadcasting there only costs battery. Resume re-triggers auto check-in.
      _autoHandledSessions.clear();
      unawaited(_stop());
    }
  }

  // ── Identity & key ──

  ({String roll, String name})? _identity() {
    final firebase = ref.read(firebaseServiceProvider);
    if (firebase.isEnabled) {
      final user = ref.watch(currentAppUserProvider).valueOrNull;
      final roll = user?.rollNumber;
      if (user == null || roll == null || roll.isEmpty) {
        return null;
      }
      return (roll: BleProtocol.normalizeRoll(roll), name: user.displayName);
    }
    final profile = ref.watch(studentProfileProvider);
    return profile == null ? null : (roll: profile.rollNumber, name: profile.name);
  }

  /// Called once the roll number is known (and again if it ever changes).
  void _bindKey(String roll, String name) {
    if (_roll == roll) {
      return;
    }
    _roll = roll;
    _keySubscription?.cancel();
    final hive = ref.read(hiveServiceProvider);
    final firebase = ref.read(firebaseServiceProvider);

    if (!firebase.isEnabled) {
      _key = CachedKey(key: BleProtocol.deriveStudentKey(BleProtocol.demoTenantKey, roll), version: 0, roll: roll);
      return;
    }

    final cached = hive.getStudentKey();
    _key = cached != null && cached.roll == roll ? cached : null;

    unawaited(firebase.ensureOwnRosterEntry(rollNumber: roll, name: name).then((_) {
      if (mounted && _rosterError != null) {
        setState(() => _rosterError = null);
      }
    }).catchError((Object error) {
      AppLogger.firebaseError('Roster link failed', error);
      if (mounted && error is AppFailure && error.code == 'roll-taken') {
        setState(() => _rosterError = error.code);
      }
    }));

    _keySubscription = firebase.watchOwnStudentKey(roll).listen((key) {
      if (key == null || !mounted) {
        return;
      }
      unawaited(hive.saveStudentKey(roll, key.key, key.version));
      final firstKey = _key == null;
      setState(() => _key = CachedKey(key: key.key, version: key.version, roll: roll));
      if (firstKey) {
        _maybeAutoCheckIn(ref.read(openSessionsProvider).valueOrNull);
      }
    }, onError: (Object error) => AppLogger.firebaseError('Key stream error', error));
  }

  // ── Check-in state machine ──

  void _onBleStatus(BleStatus status) {
    if (!mounted || _phase != _Phase.broadcasting || status.advertising) {
      return;
    }
    _clearWatchers();
    setState(() {
      _phase = _Phase.idle;
      _errorCode = status.advertiseError;
      _ended = status.advertiseError == null;
      _until = null;
    });
  }

  void _clearWatchers() {
    _seenSubscription?.cancel();
    _seenSubscription = null;
    _notSeenTimer?.cancel();
    _notSeenTimer = null;
    _showNotSeenHint = false;
  }

  /// Stops the radio as soon as the teacher's phone has verified us.
  void _watchSeen(ActiveAttendanceSession session, String roll) {
    final firebase = ref.read(firebaseServiceProvider);
    if (!firebase.isEnabled) {
      return;
    }
    _seenSubscription = firebase.watchSeen(session.id, roll).listen((seen) {
      if (!seen || !mounted || _phase != _Phase.broadcasting) {
        return;
      }
      unawaited(_ble.stopCheckIn());
      _notSeenTimer?.cancel();
      setState(() {
        _phase = _Phase.seen;
        _until = null;
        _showNotSeenHint = false;
      });
      successFeedback();
      showToast(context, context.l10n.teacherSeesYou);
    }, onError: (Object error) => AppLogger.firebaseError('Seen stream error', error));
    _notSeenTimer = Timer(AppConstants.notSeenHintAfter, () {
      if (mounted && _phase == _Phase.broadcasting) {
        setState(() => _showNotSeenHint = true);
      }
    });
  }

  void _onStatus(StudentAttendanceStatus? status) {
    if (status == null || _phase == _Phase.idle || status.recordId == _baselineRecordId) {
      return;
    }
    final l10n = context.l10n;
    unawaited(_stop(
      doneTitle: l10n.notificationDoneTitle,
      doneBody: '${status.classLabel} · ${DateFormatters.time(context, status.markedAt)}',
    ));
    successFeedback();
    showToast(context, l10n.youArePresent);
  }

  /// Leaves the "teacher sees you" state if that session ends without a save
  /// (e.g. the teacher discarded it), so the student is never stuck.
  void _onSessionsChanged(List<ActiveAttendanceSession>? sessions) {
    final current = _session;
    if (_phase == _Phase.seen && current != null && sessions != null) {
      final now = DateTime.now();
      if (!sessions.any((s) => s.id == current.id && s.isOpenAt(now))) {
        setState(() {
          _phase = _Phase.idle;
          _session = null;
        });
      }
    }
    _maybeAutoCheckIn(sessions);
  }

  void _maybeAutoCheckIn(List<ActiveAttendanceSession>? sessions) {
    if (!_resumed || _phase != _Phase.idle || _key == null || _roll == null) {
      return;
    }
    if (!ref.read(settingsProvider).autoCheckIn) {
      return;
    }
    final now = DateTime.now();
    final status = ref.read(studentStatusProvider(_roll!)).valueOrNull;
    for (final session in sessions ?? const <ActiveAttendanceSession>[]) {
      if (!session.isOpenAt(now) || _autoHandledSessions.contains(session.id) || status?.sessionId == session.id) {
        continue;
      }
      _autoHandledSessions.add(session.id);
      unawaited(_start(auto: true, session: session));
      return;
    }
  }

  Future<void> _start({bool auto = false, ActiveAttendanceSession? session}) async {
    if (_phase != _Phase.idle || _starting) {
      return;
    }
    _starting = true;
    try {
      await _startUnguarded(auto: auto, session: session);
    } finally {
      _starting = false;
    }
  }

  Future<void> _startUnguarded({required bool auto, ActiveAttendanceSession? session}) async {
    final key = _key;
    if (key == null) {
      setState(() => _errorCode = 'no_key');
      return;
    }
    final l10n = context.l10n;
    if (!auto) {
      tapFeedback();
    }

    // Which class is this for? Needed to know whether a class code is
    // required and to listen for "your teacher can see you".
    final marked = ref.read(studentStatusProvider(_roll!)).valueOrNull;
    final now = DateTime.now();
    session ??= (ref.read(openSessionsProvider).valueOrNull ?? const <ActiveAttendanceSession>[])
        .where((s) => s.isOpenAt(now) && s.id != marked?.sessionId)
        .firstOrNull;

    String? code;
    if (session == null || session.requiresCode) {
      // Unknown session (offline / demo): ask, but let the student skip.
      final entered = await showClassCodeSheet(context, allowSkip: session == null);
      if (entered == null || !mounted) {
        return;
      }
      code = entered.isEmpty ? null : entered;
    }
    setState(() {
      _phase = _Phase.starting;
      _errorCode = null;
      _ended = false;
    });

    var status = await _ble.refreshStatus();
    String? failure;
    if (status.availability == BluetoothAvailability.unsupported || !status.canAdvertise) {
      failure = 'unsupported';
    } else {
      final permission = await ref.read(permissionServiceProvider).ensureStudent(sdkInt: status.sdkInt);
      if (permission == PermissionOutcome.permanentlyDenied) {
        failure = 'permission_settings';
      } else if (permission != PermissionOutcome.granted) {
        failure = 'permission';
      } else if (status.availability == BluetoothAvailability.unauthorized) {
        failure = 'permission_settings';
      } else if (status.availability == BluetoothAvailability.off) {
        if (!auto) {
          await _ble.requestEnable();
          status = await _ble.refreshStatus();
        }
        if (status.availability == BluetoothAvailability.off) {
          failure = 'bluetooth_off';
        }
      }
    }

    if (failure == null) {
      _baselineRecordId = ref.read(studentStatusProvider(_roll!)).valueOrNull?.recordId;
      try {
        await _ble.startCheckIn(
          studentKey: key.key,
          duration: AppConstants.checkInDuration,
          notificationTitle: l10n.notificationCheckingTitle,
          notificationBody: l10n.notificationCheckingBody,
          classCode: code,
        );
      } on BleException catch (error) {
        AppLogger.bleError('Check-in failed', error);
        failure = error.code == 'bluetooth_off' || error.code == 'unsupported' ? error.code : 'permission_or_radio';
      }
    }

    if (!mounted) {
      return;
    }
    setState(() {
      if (failure == null) {
        _phase = _Phase.broadcasting;
        _until = DateTime.now().add(AppConstants.checkInDuration);
        _session = session;
        if (session != null) {
          _watchSeen(session, _roll!);
        }
      } else {
        _phase = _Phase.idle;
        _errorCode = failure;
      }
    });
  }

  Future<void> _stop({String? doneTitle, String? doneBody}) async {
    _clearWatchers();
    await _ble.stopCheckIn(doneTitle: doneTitle, doneBody: doneBody);
    if (mounted) {
      setState(() {
        _phase = _Phase.idle;
        _until = null;
        _ended = false;
      });
    }
  }

  // ── UI ──

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final identity = _identity();
    if (identity == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator.adaptive()));
    }
    _bindKey(identity.roll, identity.name);

    final roll = identity.roll;
    final firebase = ref.watch(firebaseServiceProvider);
    final status = ref.watch(studentStatusProvider(roll)).valueOrNull;
    final now = DateTime.now();
    final sessions = (ref.watch(openSessionsProvider).valueOrNull ?? const <ActiveAttendanceSession>[])
        .where((s) => s.isOpenAt(now))
        .toList(growable: false);

    ref.listen(studentStatusProvider(roll), (_, next) => _onStatus(next.valueOrNull));
    ref.listen(openSessionsProvider, (_, next) => _onSessionsChanged(next.valueOrNull));

    // A class the student hasn't been marked for yet takes priority over an
    // earlier "present", so the screen never says both at once.
    final openSession = sessions.where((s) => s.id != status?.sessionId).firstOrNull;
    final presentNow = status != null &&
        status.isPresent &&
        _phase == _Phase.idle &&
        openSession == null &&
        (sessions.any((s) => s.id == status.sessionId) || now.difference(status.markedAt).inMinutes < 60);
    final firstName = identity.name.trim().split(RegExp(r'\s+')).first;

    return LargeTitlePage(
      title: firstName.isEmpty ? l10n.checkIn : firstName,
      actions: [
        IconButton(
          tooltip: l10n.myAttendance,
          icon: const Icon(Icons.history_rounded),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => StudentTimelineScreen(rollNumber: roll)),
          ),
        ),
        IconButton(
          tooltip: l10n.settings,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen(role: AppUserRole.student)),
          ),
        ),
      ],
      children: [
        if (!firebase.isEnabled)
          StatusCard(icon: Icons.info_outline_rounded, title: l10n.demoBadge, tone: Tone.neutral),
        if (_rosterError != null)
          StatusCard(icon: Icons.error_outline_rounded, tone: Tone.danger, title: l10n.errRollTaken),
        if (openSession != null && !presentNow)
          StatusCard(
            icon: Icons.sensors_rounded,
            title: l10n.attendanceOpen,
            message: '${openSession.classLabel} · ${l10n.byTeacher(openSession.teacherName)}',
            liveRegion: true,
          ),
        const SizedBox(height: 12),
        Center(
          child: _CheckInButton(
            phase: _phase,
            present: presentNow,
            until: _until,
            enabled: _key != null && _phase != _Phase.starting,
            onTap: () => _phase == _Phase.broadcasting ? null : _start(),
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            _statusLine(l10n, presentNow ? status : null),
            textAlign: TextAlign.center,
            style: context.text.bodyLarge?.copyWith(color: context.colors.secondaryLabel),
          ),
        ),
        if (_phase == _Phase.broadcasting)
          Center(child: TextButton(onPressed: _stop, child: Text(l10n.stop))),
        const SizedBox(height: 24),
        ..._problemCards(l10n),
        _RecentSection(roll: roll),
      ],
    );
  }

  String _statusLine(AppLocalizations l10n, StudentAttendanceStatus? present) {
    switch (_phase) {
      case _Phase.starting:
        return l10n.checkingIn;
      case _Phase.broadcasting:
        return Platform.isIOS ? l10n.keepOpenIos : l10n.canLockAndroid;
      case _Phase.seen:
        return l10n.teacherSeesYouBody;
      case _Phase.idle:
        if (present != null) {
          return '${present.classLabel} · ${DateFormatters.time(context, present.markedAt)}';
        }
        return _ended ? l10n.checkInEnded : l10n.checkInIdleHint;
    }
  }

  List<Widget> _problemCards(AppLocalizations l10n) {
    if (_showNotSeenHint && _phase == _Phase.broadcasting) {
      return [
        StatusCard(
          icon: Icons.pin_outlined,
          tone: Tone.warning,
          title: l10n.notSeenYet,
          actionLabel: l10n.enterCode,
          liveRegion: true,
          onAction: () async {
            final session = _session;
            await _stop();
            if (mounted) {
              await _start(session: session);
            }
          },
        ),
      ];
    }
    if (_key == null) {
      return [
        StatusCard(
          icon: Icons.hourglass_top_rounded,
          tone: Tone.warning,
          title: l10n.notActivatedTitle,
          message: l10n.notActivatedBody,
        ),
      ];
    }
    switch (_errorCode) {
      case null:
        return const <Widget>[];
      case 'bluetooth_off':
        return [
          StatusCard(
            icon: Icons.bluetooth_disabled_rounded,
            tone: Tone.warning,
            title: l10n.needsBluetooth,
            actionLabel: l10n.turnOn,
            onAction: () => _start(),
            liveRegion: true,
          ),
        ];
      case 'permission':
        return [
          StatusCard(
            icon: Icons.lock_outline_rounded,
            tone: Tone.warning,
            title: l10n.needsPermission,
            actionLabel: l10n.retry,
            onAction: () => _start(),
            liveRegion: true,
          ),
        ];
      case 'permission_settings':
        return [
          StatusCard(
            icon: Icons.lock_outline_rounded,
            tone: Tone.warning,
            title: l10n.needsPermission,
            actionLabel: l10n.openSettings,
            onAction: () => ref.read(permissionServiceProvider).openSettings(),
            liveRegion: true,
          ),
        ];
      case 'unsupported':
        return [
          StatusCard(icon: Icons.phonelink_erase_rounded, tone: Tone.danger, title: l10n.unsupportedDevice),
        ];
      case 'no_key':
        return const <Widget>[];
      default:
        return [
          StatusCard(
            icon: Icons.error_outline_rounded,
            tone: Tone.danger,
            title: l10n.errGeneric,
            actionLabel: l10n.retry,
            onAction: () => _start(),
            liveRegion: true,
          ),
        ];
    }
  }
}

/// The large round check-in control.
class _CheckInButton extends StatelessWidget {
  const _CheckInButton({
    required this.phase,
    required this.present,
    required this.until,
    required this.enabled,
    required this.onTap,
  });

  final _Phase phase;
  final bool present;
  final DateTime? until;
  final bool enabled;
  final VoidCallback onTap;

  static const double size = 208;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final broadcasting = phase == _Phase.broadcasting;

    final Color fill;
    final Color foreground;
    final IconData icon;
    final String label;
    if (phase == _Phase.seen) {
      fill = colors.accent;
      foreground = Colors.white;
      icon = Icons.how_to_reg_rounded;
      label = l10n.teacherSeesYou;
    } else if (broadcasting || phase == _Phase.starting) {
      fill = colors.cell;
      foreground = colors.accent;
      icon = Icons.bluetooth_searching_rounded;
      label = l10n.checkingIn;
    } else if (present) {
      fill = colors.success;
      foreground = Colors.white;
      icon = Icons.check_rounded;
      label = l10n.youArePresent;
    } else {
      fill = enabled ? colors.accent : colors.fill;
      foreground = enabled ? Colors.white : colors.tertiaryLabel;
      icon = Icons.bluetooth_rounded;
      label = l10n.checkIn;
    }

    return Semantics(
      button: true,
      enabled: enabled && phase == _Phase.idle,
      label: label,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (broadcasting && until != null) _CountdownRing(until: until!, size: size),
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: size - 24,
              height: size - 24,
              decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
              child: Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled && phase == _Phase.idle ? onTap : null,
                  child: ExcludeSemantics(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (phase == _Phase.starting)
                          SizedBox.square(
                            dimension: 44,
                            child: CircularProgressIndicator(strokeWidth: 3, color: foreground),
                          )
                        else
                          Icon(icon, size: 56, color: foreground),
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: context.text.titleMedium?.copyWith(color: foreground),
                            textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
                          ),
                        ),
                        if (broadcasting && until != null) _CountdownText(until: until!, color: foreground),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Progress ring that repaints itself once a second (not the whole page).
class _CountdownRing extends StatefulWidget {
  const _CountdownRing({required this.until, required this.size});

  final DateTime until;
  final double size;

  @override
  State<_CountdownRing> createState() => _CountdownRingState();
}

class _CountdownRingState extends State<_CountdownRing> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = AppConstants.checkInDuration.inMilliseconds;
    final left = widget.until.difference(DateTime.now()).inMilliseconds.clamp(0, total);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _RingPainter(
          progress: left / total,
          track: context.colors.fill,
          color: context.colors.accent,
        ),
      ),
    );
  }
}

class _CountdownText extends StatefulWidget {
  const _CountdownText({required this.until, required this.color});

  final DateTime until;
  final Color color;

  @override
  State<_CountdownText> createState() => _CountdownTextState();
}

class _CountdownTextState extends State<_CountdownText> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.until.difference(DateTime.now());
    return Text(
      context.l10n.secondsLeft(DateFormatters.countdown(left)),
      style: context.text.bodySmall?.copyWith(color: widget.color, fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.track, required this.color});

  final double progress;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, 0, math.pi * 2, false, base);
    canvas.drawArc(arcRect, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color || old.track != track;
}

class _RecentSection extends ConsumerWidget {
  const _RecentSection({required this.roll});

  final String roll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = ref.watch(studentTimelineProvider(roll)).valueOrNull ?? const <StudentAttendanceStatus>[];
    final recent = items.take(3).toList(growable: false);
    return Section(
      header: l10n.recent,
      dividerIndent: 58,
      children: [
        if (recent.isEmpty) AppTile(title: l10n.noHistory),
        for (final item in recent)
          AppTile(
            leading: IconBadge(Icons.check_rounded, color: context.colors.success),
            title: item.classLabel,
            subtitle: '${DateFormatters.dayLabel(context, item.markedAt)} · ${DateFormatters.time(context, item.markedAt)}',
          ),
        if (items.length > 3)
          AppTile(
            title: l10n.seeAll,
            showChevron: true,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => StudentTimelineScreen(rollNumber: roll)),
            ),
          ),
      ],
    );
  }
}
