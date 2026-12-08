import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/widgets/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/app_runtime_settings.dart';
import '../../../models/attendance_record.dart';
import '../../../models/class_room.dart';
import '../../../services/attendance_scanner.dart';
import '../../../services/ble_protocol.dart';
import '../../../services/ble_service.dart';
import '../../../services/permission_service.dart';
import '../../attendance/repository/attendance_repository.dart';

enum _ScanState { preparing, scanning, paused, blocked }

enum _PauseReason { timeout, background }

/// Live attendance for one class. Pops with the saved present count.
class LiveAttendanceScreen extends ConsumerStatefulWidget {
  const LiveAttendanceScreen({super.key, required this.classRoom});

  final ClassRoom classRoom;

  @override
  ConsumerState<LiveAttendanceScreen> createState() => _LiveAttendanceScreenState();
}

class _LiveAttendanceScreenState extends ConsumerState<LiveAttendanceScreen> with WidgetsBindingObserver {
  late final BleService _ble;
  late final AttendanceRepository _repository;

  _ScanState _state = _ScanState.preparing;
  _PauseReason? _pauseReason;
  String? _blockCode;

  String? _sessionId;
  TeacherPrep? _prep;

  /// Per-session secret behind the rotating class code (never leaves the
  /// teacher's phone; students only ever see the 4 digits).
  final Uint8List _codeSecret = Uint8List.fromList(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
  late final bool _requireCode = ref.read(settingsProvider).requireClassCode;
  final Set<String> _publishedSeen = <String>{};
  Timer? _seenTimer;
  DateTime _lastRosterRefresh = DateTime.now();
  bool _refreshingRoster = false;
  AttendanceScanner? _scanner;
  final Set<String> _excluded = <String>{};
  final Map<String, AttendanceStudent> _manual = <String, AttendanceStudent>{};
  bool _saving = false;

  StreamSubscription<ScanBatch>? _scanSubscription;
  StreamSubscription<BleStatus>? _bleSubscription;
  Timer? _refreshTimer;
  Timer? _autoPauseTimer;

  @override
  void initState() {
    super.initState();
    _ble = ref.read(bleServiceProvider);
    _repository = ref.read(attendanceRepositoryProvider);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scanSubscription?.cancel();
    _bleSubscription?.cancel();
    _refreshTimer?.cancel();
    _autoPauseTimer?.cancel();
    _seenTimer?.cancel();
    unawaited(_ble.stopScan());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (_state == _ScanState.scanning) {
        _pause(_PauseReason.background);
      }
    } else if (state == AppLifecycleState.resumed && _pauseReason == _PauseReason.background) {
      unawaited(_startScan(userInitiated: false));
    }
  }

  // ── Session lifecycle ──

  Future<void> _begin() async {
    _sessionId = await _repository.beginSession(widget.classRoom, requiresCode: _requireCode);
    final prep = await _repository.prepareTeacher();
    final resolver = prep.buildResolver();
    if (!mounted) {
      return;
    }
    _prep = prep;
    if (resolver == null) {
      setState(() {
        _state = _ScanState.blocked;
        _blockCode = 'no_key';
      });
      return;
    }
    _scanner = AttendanceScanner(
      resolver: resolver,
      minRssi: ref.read(settingsProvider).minRssi,
      validCodes: _requireCode ? (now) => BleProtocol.validSessionCodes(_codeSecret, now) : null,
    );
    _seenTimer = Timer.periodic(AppConstants.seenPublishInterval, (_) => _publishSeen());
    _scanSubscription = _ble.scanBatches.listen(_onBatch);
    _bleSubscription = _ble.statusStream.listen(_onBleStatus);
    await _startScan(userInitiated: true);
  }

  Future<void> _startScan({required bool userInitiated}) async {
    if (_scanner == null) {
      return;
    }
    setState(() {
      _state = _ScanState.preparing;
      _blockCode = null;
      _pauseReason = null;
    });

    var status = await _ble.refreshStatus();
    String? block;
    if (status.availability == BluetoothAvailability.unsupported) {
      block = 'unsupported';
    } else {
      final permission = await ref.read(permissionServiceProvider).ensureTeacher(sdkInt: status.sdkInt);
      switch (permission) {
        case PermissionOutcome.granted:
          break;
        case PermissionOutcome.denied:
          block = 'permission';
        case PermissionOutcome.permanentlyDenied:
          block = 'permission_settings';
        case PermissionOutcome.locationServicesOff:
          block = 'location_off';
      }
    }
    if (block == null && status.availability == BluetoothAvailability.unauthorized) {
      block = 'permission_settings';
    }
    if (block == null && status.availability == BluetoothAvailability.off) {
      if (userInitiated) {
        await _ble.requestEnable();
        status = await _ble.refreshStatus();
      }
      if (status.availability == BluetoothAvailability.off) {
        block = 'bluetooth_off';
      }
    }

    if (block == null) {
      try {
        await _ble.startScan(lowLatency: true);
      } on BleException catch (error) {
        AppLogger.bleError('startScan failed', error);
        block = error.code == 'bluetooth_off' ? 'bluetooth_off' : (error.code == 'permission' ? 'permission' : 'error');
      }
    }

    if (!mounted) {
      return;
    }
    if (block != null) {
      setState(() {
        _state = _ScanState.blocked;
        _blockCode = block;
      });
      return;
    }
    setState(() => _state = _ScanState.scanning);
    _autoPauseTimer?.cancel();
    _autoPauseTimer = Timer(AppConstants.maxScanDuration, () => _pause(_PauseReason.timeout));
    _refreshTimer?.cancel();
    // Only the "nearby" hints and the unrecognised counter need periodic
    // refreshes; new students trigger an immediate rebuild.
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      final unrecognized = _scanner?.unrecognizedCount ?? 0;
      if (mounted && (_scanner?.detected.isNotEmpty == true || unrecognized > 0)) {
        setState(() {});
      }
      if (unrecognized > 0) {
        unawaited(_refreshRosterIfStale());
      }
    });
  }

  /// Unrecognised phones often belong to students who signed up after the
  /// session started; pull the roster again (at most every 30 s).
  Future<void> _refreshRosterIfStale() async {
    if (_refreshingRoster || DateTime.now().difference(_lastRosterRefresh) < const Duration(seconds: 30)) {
      return;
    }
    _refreshingRoster = true;
    _lastRosterRefresh = DateTime.now();
    try {
      final prep = await _repository.prepareTeacher();
      final resolver = prep.buildResolver();
      if (mounted && resolver != null && _scanner != null) {
        _scanner!.resolver = resolver;
        setState(() => _prep = prep);
      }
    } finally {
      _refreshingRoster = false;
    }
  }

  /// Lets newly detected students' phones stop broadcasting right away.
  void _publishSeen() {
    final sessionId = _sessionId;
    final scanner = _scanner;
    if (sessionId == null || scanner == null) {
      return;
    }
    final fresh = scanner.detected
        .map((s) => s.rollNumber)
        .where((roll) => !_publishedSeen.contains(roll))
        .toList(growable: false);
    if (fresh.isEmpty) {
      return;
    }
    _publishedSeen.addAll(fresh);
    unawaited(_repository.publishSeen(sessionId, fresh));
  }

  void _pause(_PauseReason reason) {
    _autoPauseTimer?.cancel();
    _refreshTimer?.cancel();
    unawaited(_ble.stopScan());
    if (mounted) {
      setState(() {
        _state = _ScanState.paused;
        _pauseReason = reason;
      });
    }
  }

  void _onBleStatus(BleStatus status) {
    if (!mounted || _state != _ScanState.scanning) {
      return;
    }
    if (status.availability == BluetoothAvailability.off) {
      _refreshTimer?.cancel();
      setState(() {
        _state = _ScanState.blocked;
        _blockCode = 'bluetooth_off';
      });
    } else if (!status.scanning && status.scanError != null) {
      // The OS stopped the scan (e.g. too many restarts); try once more.
      unawaited(_startScan(userInitiated: false));
    }
  }

  void _onBatch(ScanBatch batch) {
    final scanner = _scanner;
    if (scanner == null || _state != _ScanState.scanning) {
      return;
    }
    if (scanner.ingest(batch) && mounted) {
      HapticFeedback.selectionClick();
      setState(() {});
    }
  }

  // ── Roster helpers ──

  String _nameFor(String roll) => _prep?.roster[roll] ?? context.l10n.unknownStudent;

  int get _presentCount {
    final detected = _scanner?.detected.where((s) => !_excluded.contains(s.rollNumber)).length ?? 0;
    return detected + _manual.length;
  }

  bool get _hasWork => (_scanner?.detected.isNotEmpty ?? false) || _manual.isNotEmpty;

  // ── Actions ──

  void _toggleExcluded(String roll, String name) {
    final l10n = context.l10n;
    final wasExcluded = _excluded.contains(roll);
    setState(() => wasExcluded ? _excluded.remove(roll) : _excluded.add(roll));
    if (!wasExcluded) {
      showToast(
        context,
        l10n.removedStudent(name),
        actionLabel: l10n.undo,
        onAction: () => setState(() => _excluded.remove(roll)),
      );
    }
  }

  void _removeManual(String roll) {
    final l10n = context.l10n;
    final removed = _manual.remove(roll);
    if (removed == null) {
      return;
    }
    setState(() {});
    showToast(
      context,
      l10n.removedStudent(removed.name),
      actionLabel: l10n.undo,
      onAction: () => setState(() => _manual[roll] = removed),
    );
  }

  Future<void> _addStudent() async {
    final l10n = context.l10n;
    final roster = _prep?.roster ?? const <String, String>{};
    final present = <String>{...?_scanner?.detected.map((s) => s.rollNumber), ..._manual.keys};
    final picked = await showModalBottomSheet<MapEntry<String, String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddStudentSheet(roster: roster, exclude: present),
    );
    if (picked == null || !mounted) {
      return;
    }
    final roll = picked.key;
    if (_scanner?.contains(roll) == true) {
      setState(() => _excluded.remove(roll));
      return;
    }
    setState(() {
      _manual[roll] = AttendanceStudent(
        rollNumber: roll,
        name: picked.value,
        rssi: 0,
        detectedAt: DateTime.now(),
        source: 'manual',
        markReason: l10n.addedByTeacher,
      );
    });
  }

  Future<void> _save() async {
    final sessionId = _sessionId;
    final scanner = _scanner;
    if (sessionId == null || _saving) {
      return;
    }
    setState(() => _saving = true);
    final teacherId = ref.read(firebaseServiceProvider).currentUid;
    final now = DateTime.now();

    final students = <AttendanceStudent>[
      for (final s in scanner?.detected ?? const <DetectedStudent>[])
        if (!_excluded.contains(s.rollNumber))
          AttendanceStudent(
            rollNumber: s.rollNumber,
            name: _prep?.roster[s.rollNumber] ?? s.rollNumber,
            rssi: s.bestRssi,
            detectedAt: s.firstSeen,
          ),
      ..._manual.values,
    ];
    final audit = <AttendanceAuditLog>[
      for (final roll in _excluded)
        AttendanceAuditLog(action: 'exclude_auto_detection', changedAt: now, changedBy: teacherId, rollNumber: roll),
      for (final entry in _manual.values)
        AttendanceAuditLog(
          action: 'manual_addition',
          changedAt: now,
          changedBy: teacherId,
          rollNumber: entry.rollNumber,
          reason: entry.markReason,
        ),
    ];

    _pause(_PauseReason.timeout);
    final record = await _repository.saveAttendance(
      classRoom: widget.classRoom,
      sessionId: sessionId,
      students: students,
      auditLogs: audit,
    );
    if (mounted) {
      Navigator.of(context).pop(record.presentCount);
    }
  }

  Future<void> _close() async {
    final l10n = context.l10n;
    if (_hasWork) {
      final discard = await confirm(
        context,
        title: l10n.discardTitle,
        message: l10n.discardBody,
        confirmLabel: l10n.discard,
        cancelLabel: l10n.cancel,
        destructive: true,
      );
      if (!discard) {
        return;
      }
    }
    unawaited(_ble.stopScan());
    final sessionId = _sessionId;
    if (sessionId != null) {
      unawaited(_repository.abandonSession(widget.classRoom, sessionId));
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  // ── UI ──

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final scanner = _scanner;
    final detected = (scanner?.detected ?? const <DetectedStudent>[]).reversed.toList(growable: false);
    final unrecognized = scanner?.unrecognizedCount ?? 0;
    final count = _presentCount;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _close();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: l10n.cancel, icon: const Icon(Icons.close_rounded), onPressed: _close),
          title: Text(widget.classRoom.label, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: l10n.scanDetails,
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: _showDetails,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 24),
          children: [
            // The code comes first: it's what the room needs to read, and it
            // must stay above the fold even at large text sizes.
            if (_requireCode && _state != _ScanState.blocked && _scanner != null) ...[
              _ClassCodeCard(secret: _codeSecret, active: _state == _ScanState.scanning),
              const SizedBox(height: 12),
            ],
            _Hero(
              count: count,
              state: _state,
              pauseReason: _pauseReason,
              onResume: () => _startScan(userInitiated: true),
            ),
            const SizedBox(height: 20),
            ..._blockCards(l10n),
            if (_state != _ScanState.blocked && _prep != null && _prep!.roster.isEmpty)
              StatusCard(icon: Icons.group_off_outlined, tone: Tone.warning, title: l10n.rosterEmptyWarning),
            if (unrecognized > 0)
              StatusCard(
                icon: Icons.help_outline_rounded,
                tone: Tone.neutral,
                title: l10n.unrecognizedPhones(unrecognized),
              ),
            if (detected.isEmpty && _manual.isEmpty)
              EmptyState(
                icon: Icons.sensors_rounded,
                title: l10n.waitingForStudents,
                message: l10n.waitingForStudentsHint,
              )
            else
              Section(
                dividerIndent: 64,
                children: [
                  for (final entry in _manual.values)
                    _StudentRow(
                      name: entry.name,
                      roll: entry.rollNumber,
                      detail: l10n.manual,
                      excluded: false,
                      onTap: () => _removeManual(entry.rollNumber),
                    ),
                  for (final student in detected)
                    _StudentRow(
                      name: _nameFor(student.rollNumber),
                      roll: student.rollNumber,
                      detail: l10n.checkedInAt(DateFormatters.time(context, student.firstSeen)),
                      excluded: _excluded.contains(student.rollNumber),
                      onTap: () => _toggleExcluded(student.rollNumber, _nameFor(student.rollNumber)),
                    ),
                ],
              ),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.groupedBackground,
            border: Border(top: BorderSide(color: colors.separator, width: 0.5)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppTheme.gutter, 10, AppTheme.gutter, 10),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _prep == null ? null : _addStudent,
                    icon: const Icon(Icons.person_add_alt_rounded),
                    label: Text(l10n.add),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving || count == 0 || _sessionId == null ? null : _save,
                      child: _saving
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator.adaptive(strokeWidth: 2.4),
                            )
                          : Text('${l10n.done} · $count'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _blockCards(AppLocalizations l10n) {
    if (_state != _ScanState.blocked) {
      return const <Widget>[];
    }
    Future<void> retry() => _startScan(userInitiated: true);
    switch (_blockCode) {
      case 'bluetooth_off':
        return [
          StatusCard(
            icon: Icons.bluetooth_disabled_rounded,
            tone: Tone.warning,
            title: l10n.bluetoothOff,
            actionLabel: l10n.turnOn,
            onAction: retry,
            liveRegion: true,
          ),
        ];
      case 'location_off':
        return [
          StatusCard(
            icon: Icons.location_off_outlined,
            tone: Tone.warning,
            title: l10n.locationServicesOff,
            actionLabel: l10n.retry,
            onAction: retry,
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
            onAction: retry,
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
      case 'no_key':
        return [StatusCard(icon: Icons.key_off_outlined, tone: Tone.danger, title: l10n.keyUnavailable)];
      case 'unsupported':
        return [StatusCard(icon: Icons.phonelink_erase_rounded, tone: Tone.danger, title: l10n.unsupportedDevice)];
      default:
        return [
          StatusCard(
            icon: Icons.error_outline_rounded,
            tone: Tone.danger,
            title: l10n.errGeneric,
            actionLabel: l10n.retry,
            onAction: retry,
            liveRegion: true,
          ),
        ];
    }
  }

  void _showDetails() {
    final l10n = context.l10n;
    final settings = ref.read(settingsProvider);
    final lastSignal = _scanner?.lastSignalAt;
    final rangeLabel = switch (settings.range) {
      DetectionRange.near => l10n.rangeNear,
      DetectionRange.room => l10n.rangeRoom,
      DetectionRange.hall => l10n.rangeHall,
    };
    showScrollableSheet<void>(
      context,
      builder: (sheetContext) => Section(
        header: l10n.scanDetails,
        footer: l10n.privacyNote,
        children: [
          AppTile(title: l10n.rosterSize, trailing: Text('${_scanner?.rosterSize ?? 0}')),
          AppTile(title: l10n.detectionRange, trailing: Text(rangeLabel)),
          AppTile(
            title: l10n.lastSignal,
            trailing: Text(lastSignal == null ? '—' : DateFormatters.time(context, lastSignal)),
          ),
          if (_prep?.isDemo == true) AppTile(title: l10n.demoBadge),
        ],
      ),
    );
  }
}

class _Hero extends StatefulWidget {
  const _Hero({required this.count, required this.state, required this.pauseReason, required this.onResume});

  final int count;
  final _ScanState state;
  final _PauseReason? pauseReason;
  final VoidCallback onResume;

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(_Hero oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    final animate = widget.state == _ScanState.scanning && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!animate && _pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final scanning = widget.state == _ScanState.scanning;
    final paused = widget.state == _ScanState.paused;
    final statusLabel = switch (widget.state) {
      _ScanState.scanning => l10n.scanning,
      _ScanState.paused => l10n.paused,
      _ScanState.preparing => '…',
      _ScanState.blocked => l10n.paused,
    };

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(color: colors.cell, borderRadius: BorderRadius.circular(AppTheme.radius)),
      child: Column(
        children: [
          Semantics(
            liveRegion: true,
            label: l10n.presentCount(widget.count),
            child: ExcludeSemantics(
              child: Column(
                children: [
                  Text(
                    '${widget.count}',
                    style: context.text.headlineLarge?.copyWith(
                      fontSize: 64,
                      height: 1.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(l10n.presentLabel, style: context.text.bodyLarge?.copyWith(color: colors.secondaryLabel)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FadeTransition(
                opacity: Tween<double>(begin: 1, end: 0.25).animate(_pulse),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scanning ? colors.success : colors.tertiaryLabel,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(statusLabel, style: context.text.labelMedium),
            ],
          ),
          if (paused) ...[
            const SizedBox(height: 8),
            Text(
              widget.pauseReason == _PauseReason.background ? l10n.pausedInBackground : l10n.pausedAfterTimeout,
              style: context.text.bodySmall,
              textAlign: TextAlign.center,
            ),
            TextButton(onPressed: widget.onResume, child: Text(l10n.resume)),
          ],
        ],
      ),
    );
  }
}

/// The rotating 4-digit class code, big enough to read from the back of the
/// room (or to put on a projector). Rebuilds itself once a second.
class _ClassCodeCard extends StatefulWidget {
  const _ClassCodeCard({required this.secret, required this.active});

  final Uint8List secret;
  final bool active;

  @override
  State<_ClassCodeCard> createState() => _ClassCodeCardState();
}

class _ClassCodeCardState extends State<_ClassCodeCard> {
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
    final l10n = context.l10n;
    final colors = context.colors;
    final now = DateTime.now();
    final code = BleProtocol.sessionCode(widget.secret, BleProtocol.slotAt(now));
    const slotMs = BleProtocol.slotSeconds * 1000;
    final leftMs = slotMs - now.millisecondsSinceEpoch % slotMs;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(color: colors.cell, borderRadius: BorderRadius.circular(AppTheme.radius)),
      child: Column(
        children: [
          Text(l10n.classCode, style: context.text.labelMedium),
          const SizedBox(height: 6),
          Semantics(
            label: '${l10n.classCode}: ${code.split('').join(' ')}',
            liveRegion: false,
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  code,
                  style: context.text.headlineLarge?.copyWith(
                    fontSize: 56,
                    letterSpacing: 10,
                    color: widget.active ? colors.label : colors.tertiaryLabel,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: leftMs / slotMs, minHeight: 4),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${l10n.codeChangesIn((leftMs / 1000).ceil())} · ${l10n.classCodeHint}',
            style: context.text.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({
    required this.name,
    required this.roll,
    required this.detail,
    required this.excluded,
    required this.onTap,
  });

  final String name;
  final String roll;
  final String detail;
  final bool excluded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    return AppTile(
      leading: InitialsAvatar(name: name, size: 36),
      title: name,
      subtitle: '$roll · ${excluded ? l10n.excluded : detail}',
      semanticLabel: excluded ? '$name, ${l10n.excluded}' : name,
      trailing: excluded
          ? Icon(Icons.remove_circle_outline_rounded, color: colors.tertiaryLabel)
          : Icon(Icons.check_circle_rounded, color: colors.success),
      onTap: onTap,
    );
  }
}

/// Search the roster (by name or roll); unknown rolls can still be added.
class _AddStudentSheet extends StatefulWidget {
  const _AddStudentSheet({required this.roster, required this.exclude});

  final Map<String, String> roster;
  final Set<String> exclude;

  @override
  State<_AddStudentSheet> createState() => _AddStudentSheetState();
}

class _AddStudentSheetState extends State<_AddStudentSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = _query.trim().toLowerCase();
    final normalized = BleProtocol.normalizeRoll(_query);
    final matches = widget.roster.entries
        .where((e) => !widget.exclude.contains(e.key))
        .where((e) => query.isEmpty || e.key.toLowerCase().contains(query) || e.value.toLowerCase().contains(query))
        .take(50)
        .toList(growable: false);
    final canAddRaw =
        BleProtocol.rollPattern.hasMatch(normalized) &&
        !widget.roster.containsKey(normalized) &&
        !widget.exclude.contains(normalized);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: TextField(
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.searchStudents,
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Section(
                      dividerIndent: 64,
                      children: [
                        if (canAddRaw)
                          AppTile(
                            leading: const IconBadge(Icons.add_rounded),
                            title: l10n.addRoll(normalized),
                            onTap: () => Navigator.of(context).pop(MapEntry(normalized, normalized)),
                          ),
                        for (final entry in matches)
                          AppTile(
                            leading: InitialsAvatar(name: entry.value, size: 36),
                            title: entry.value,
                            subtitle: entry.key,
                            onTap: () => Navigator.of(context).pop(entry),
                          ),
                      ],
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
