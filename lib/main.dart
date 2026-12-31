import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const HungDongApp());
}

enum MotivationMode { morning, action }

class MotivationLibrary {
  static const List<String> morningQuotes = [
    'Cách bạn bước ra khỏi giường sáng nay chính là cách bạn làm chủ cả ngày hôm nay.',
    'Bình minh không chờ ai, và ước mơ của bạn cũng vậy. Dậy đón ánh sáng và bứt phá nào!',
    'Mỗi buổi sáng là một trang giấy trắng tinh khôi. Hãy viết lên đó sự tự hào của chính bạn.',
    'Chỉ cần chiến thắng cơn buồn ngủ 60 giây đầu tiên, cả ngày rực rỡ phía trước đã thuộc về bạn.',
    'Năng lượng không tự nhiên sinh ra — nó đến từ khoảnh khắc bạn mỉm cười đứng dậy ngay lúc này.',
    'Hôm nay là cơ hội tuyệt vời nhất để tiến gần hơn một bước tới phiên bản mà bạn hằng ngưỡng mộ.',
    'Hít một hơi thật sâu, uống một ngụm nước ấm: cơ thể và trí tuệ bạn đã sẵn sàng tỏa sáng.',
  ];

  static const List<String> actionQuotes = [
    'Quy tắc 5 giây: Đếm 5-4-3-2-1 và bắt tay làm ngay trước khi tâm trí kịp tìm ra lý do trì hoãn!',
    'Bạn không cần làm hoàn hảo ngay lập tức — chỉ cần BẮT ĐẦU 2 phút đầu tiên ngay bây giờ.',
    'Nỗi ngại việc luôn nặng gấp mười lần công việc thật. Chạm tay vào làm một cái là nhẹ tênh!',
    'Một hành động dứt khoát ngay lúc này giải phóng bạn khỏi cả ngày dài bận tâm lo nghĩ.',
    'Người thành công không đợi có hứng mới làm — chính hành động ngay lập tức sẽ tạo ra cảm hứng.',
    'Đừng để việc của giờ này thành món nợ của ngày mai. Xử lý gọn ngay trong một nốt nhạc!',
    'Thời điểm tốt nhất là lúc nãy. Thời điểm tốt thứ nhì chính là NGAY BÂY GIỜ!',
  ];

  static List<String> poolFor(MotivationMode mode) =>
      mode == MotivationMode.morning ? morningQuotes : actionQuotes;

  static String randomFor(MotivationMode mode, {String? exclude}) {
    final pool = poolFor(mode);
    final candidates =
        exclude == null ? pool : pool.where((q) => q != exclude).toList();
    if (candidates.isEmpty) return pool.first;
    return candidates[math.Random().nextInt(candidates.length)];
  }
}

class AlarmItem {
  final String id;
  final int hour;
  final int minute;
  final String label;
  final MotivationMode mode;
  final String quote;
  final List<int> days; // 0 = Mon (T2) .. 6 = Sun (CN)
  final bool enabled;

  const AlarmItem({
    required this.id,
    required this.hour,
    required this.minute,
    required this.label,
    required this.mode,
    required this.quote,
    required this.days,
    required this.enabled,
  });

  AlarmItem copyWith({
    String? id,
    int? hour,
    int? minute,
    String? label,
    MotivationMode? mode,
    String? quote,
    List<int>? days,
    bool? enabled,
  }) {
    return AlarmItem(
      id: id ?? this.id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      label: label ?? this.label,
      mode: mode ?? this.mode,
      quote: quote ?? this.quote,
      days: days ?? List<int>.from(this.days),
      enabled: enabled ?? this.enabled,
    );
  }

  String get formattedTime =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  DateTime nextTriggerFrom(DateTime now) {
    DateTime candidate = DateTime(now.year, now.month, now.day, hour, minute);
    if (!candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    if (days.isEmpty) {
      return candidate;
    }
    for (int i = 0; i < 8; i++) {
      final check = candidate.add(Duration(days: i));
      final dayIndex = check.weekday - 1; // DateTime.monday == 1 -> 0
      if (days.contains(dayIndex)) {
        return check;
      }
    }
    return candidate;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'hour': hour,
        'minute': minute,
        'label': label,
        'mode': mode == MotivationMode.morning ? 'morning' : 'action',
        'quote': quote,
        'days': days,
        'enabled': enabled,
      };

  factory AlarmItem.fromJson(Map<String, dynamic> json) {
    final rawDays = (json['days'] as List<dynamic>? ?? const [])
        .map((e) => (e as num).toInt())
        .toList();
    return AlarmItem(
      id: json['id'] as String? ?? 'a_${DateTime.now().millisecondsSinceEpoch}',
      hour: (json['hour'] as num?)?.toInt() ?? 6,
      minute: (json['minute'] as num?)?.toInt() ?? 0,
      label: json['label'] as String? ?? 'Đón ngày mới đầy năng lượng!',
      mode: (json['mode'] as String?) == 'action'
          ? MotivationMode.action
          : MotivationMode.morning,
      quote: json['quote'] as String? ?? MotivationLibrary.morningQuotes.first,
      days: rawDays,
      enabled: json['enabled'] as bool? ?? true,
    );
  }
}

class NativeAlarmBridge {
  static const MethodChannel _channel =
      MethodChannel('com.thinhlertc.hungdong/alarm');

  static void setAlarmFiredHandler(
      void Function(Map<String, dynamic> payload) onFired) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAlarmFired' && call.arguments is Map) {
        final raw = Map<String, dynamic>.from(call.arguments as Map);
        onFired(raw);
      }
    });
  }

  static Future<String?> loadState() async {
    try {
      return await _channel.invokeMethod<String>('loadState');
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveState(String json) async {
    try {
      await _channel.invokeMethod('saveState', {'json': json});
    } catch (_) {}
  }

  static Future<void> requestPermissions() async {
    try {
      await _channel.invokeMethod('requestPermissions');
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> consumeLaunchAlarm() async {
    try {
      final res = await _channel.invokeMethod<dynamic>('consumeLaunchAlarm');
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> playTone() async {
    try {
      await _channel.invokeMethod('playAlarmTone');
    } catch (_) {}
  }

  static Future<void> stopTone() async {
    try {
      await _channel.invokeMethod('stopAlarmTone');
    } catch (_) {}
  }

  static Future<void> scheduleAlarm(AlarmItem item, DateTime triggerAt) async {
    try {
      await _channel.invokeMethod('scheduleAlarm', {
        'id': item.id,
        'epochMillis': triggerAt.millisecondsSinceEpoch,
        'label': item.label,
        'quote': item.quote,
        'mode': item.mode == MotivationMode.morning ? 'morning' : 'action',
        'timeStr': item.formattedTime,
      });
    } catch (_) {}
  }

  static Future<void> cancelAlarm(String id) async {
    try {
      await _channel.invokeMethod('cancelAlarm', {'id': id});
    } catch (_) {}
  }
}

class DawnPalette {
  final bool isDark;
  const DawnPalette({required this.isDark});

  Color get bg => isDark ? const Color(0xFF0E0C0A) : const Color(0xFFFAF7F2);
  Color get card => isDark ? const Color(0xFF181512) : const Color(0xFFFFFFFF);
  Color get cardAlt =>
      isDark ? const Color(0xFF221D18) : const Color(0xFFF3EDE3);
  Color get border =>
      isDark ? const Color(0xFF2E2720) : const Color(0xFFE6DDD0);
  Color get fg => isDark ? const Color(0xFFFAF7F2) : const Color(0xFF1C1917);
  Color get muted => isDark ? const Color(0xFFA69B8D) : const Color(0xFF78716C);
  Color get gold => isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
  Color get goldDeep => const Color(0xFFB45309);
  Color get goldSoft => isDark
      ? const Color(0xFFF59E0B).withValues(alpha: 0.16)
      : const Color(0xFFD97706).withValues(alpha: 0.12);
}

class HungDongApp extends StatefulWidget {
  const HungDongApp({super.key});

  @override
  State<HungDongApp> createState() => _HungDongAppState();
}

class _HungDongAppState extends State<HungDongApp> {
  bool _isDark = true;

  void _toggleTheme() {
    setState(() {
      _isDark = !_isDark;
    });
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: _isDark ? Brightness.light : Brightness.dark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = DawnPalette(isDark: _isDark);
    return MaterialApp(
      title: 'Hừng Đông',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: _isDark ? Brightness.dark : Brightness.light,
        scaffoldBackgroundColor: palette.bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD97706),
          brightness: _isDark ? Brightness.dark : Brightness.light,
        ),
      ),
      home: HungDongHomePage(
        palette: palette,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class HungDongHomePage extends StatefulWidget {
  final DawnPalette palette;
  final VoidCallback onToggleTheme;

  const HungDongHomePage({
    super.key,
    required this.palette,
    required this.onToggleTheme,
  });

  @override
  State<HungDongHomePage> createState() => _HungDongHomePageState();
}

class _HungDongHomePageState extends State<HungDongHomePage>
    with TickerProviderStateMixin {
  static const List<String> _dayLabels = [
    'T2',
    'T3',
    'T4',
    'T5',
    'T6',
    'T7',
    'CN'
  ];

  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  int _selectedTab = 0; // 0 = Báo thức, 1 = Hẹn giờ
  int _streak = 3;
  bool _soundEnabled = true;
  String _lastMinuteTriggeredKey = '';

  List<AlarmItem> _alarms = [
    AlarmItem(
      id: 'default_1',
      hour: 6,
      minute: 0,
      label: 'Thức dậy uống 1 ly nước ấm & vươn vai đón nắng',
      mode: MotivationMode.morning,
      quote: MotivationLibrary.morningQuotes[0],
      days: const [0, 1, 2, 3, 4, 5],
      enabled: true,
    ),
    AlarmItem(
      id: 'default_2',
      hour: 9,
      minute: 0,
      label: 'Giải quyết dứt điểm 1 việc quan trọng nhất hôm nay',
      mode: MotivationMode.action,
      quote: MotivationLibrary.actionQuotes[0],
      days: const [0, 1, 2, 3, 4],
      enabled: true,
    ),
    AlarmItem(
      id: 'default_3',
      hour: 21,
      minute: 30,
      label: 'Đặt điện thoại xuống & đọc 10 trang sách hay',
      mode: MotivationMode.action,
      quote: MotivationLibrary.actionQuotes[3],
      days: const [0, 1, 2, 3, 4, 5, 6],
      enabled: false,
    ),
  ];

  // Focus Timer State
  int _timerTotalSec = 300;
  int _timerRemainSec = 300;
  bool _timerRunning = false;
  Timer? _countdownTimer;
  final TextEditingController _timerGoalController = TextEditingController(
    text: 'Đứng dậy bắt tay ngay vào việc quan trọng nhất!',
  );

  // Active Wake-Up Ringing Overlay State
  AlarmItem? _ringingItem;

  late final AnimationController _haloController;
  late final AnimationController _rippleController;

  @override
  void initState() {
    super.initState();
    _haloController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat(reverse: true);

    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final current = DateTime.now();
      setState(() {
        _now = current;
      });
      _checkForegroundAlarms(current);
    });

    NativeAlarmBridge.setAlarmFiredHandler(_handleNativeAlarmPayload);
    _initializeNativeState();
  }

  Future<void> _initializeNativeState() async {
    await NativeAlarmBridge.requestPermissions();
    final savedJson = await NativeAlarmBridge.loadState();
    if (savedJson != null && savedJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedJson) as Map<String, dynamic>;
        final loadedAlarms = (decoded['alarms'] as List<dynamic>? ?? const [])
            .map((e) => AlarmItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (mounted) {
          setState(() {
            if (loadedAlarms.isNotEmpty) _alarms = loadedAlarms;
            _streak = (decoded['streak'] as num?)?.toInt() ?? _streak;
            _soundEnabled = decoded['soundEnabled'] as bool? ?? true;
          });
        }
      } catch (_) {}
    }
    await _rescheduleAllNativeAlarms();

    final launchAlarm = await NativeAlarmBridge.consumeLaunchAlarm();
    if (launchAlarm != null && mounted) {
      _handleNativeAlarmPayload(launchAlarm);
    }
  }

  void _handleNativeAlarmPayload(Map<String, dynamic> payload) {
    if (!mounted) return;
    final now = DateTime.now();
    final modeStr = payload['mode']?.toString() ?? 'morning';
    final label = payload['label']?.toString() ?? 'Đến giờ hành động ngay!';
    final quote = payload['quote']?.toString() ??
        MotivationLibrary.morningQuotes.first;
    setState(() {
      _ringingItem = AlarmItem(
        id: payload['id']?.toString() ?? 'ring_now',
        hour: now.hour,
        minute: now.minute,
        label: label.isEmpty ? 'Đến giờ thực hiện mục tiêu!' : label,
        mode: modeStr == 'action'
            ? MotivationMode.action
            : MotivationMode.morning,
        quote: quote,
        days: const [],
        enabled: true,
      );
    });
  }

  Future<void> _persistAndSync() async {
    final payload = jsonEncode({
      'streak': _streak,
      'soundEnabled': _soundEnabled,
      'alarms': _alarms.map((a) => a.toJson()).toList(),
    });
    await NativeAlarmBridge.saveState(payload);
    await _rescheduleAllNativeAlarms();
  }

  Future<void> _rescheduleAllNativeAlarms() async {
    final now = DateTime.now();
    for (final alarm in _alarms) {
      if (alarm.enabled) {
        await NativeAlarmBridge.scheduleAlarm(alarm, alarm.nextTriggerFrom(now));
      } else {
        await NativeAlarmBridge.cancelAlarm(alarm.id);
      }
    }
  }

  void _checkForegroundAlarms(DateTime current) {
    if (_ringingItem != null || current.second != 0) return;
    final key =
        '${current.year}-${current.month}-${current.day}-${current.hour}-${current.minute}';
    if (_lastMinuteTriggeredKey == key) return;

    final dayIdx = current.weekday - 1;
    for (final a in _alarms) {
      if (a.enabled && a.hour == current.hour && a.minute == current.minute) {
        if (a.days.isEmpty || a.days.contains(dayIdx)) {
          _lastMinuteTriggeredKey = key;
          _triggerWakeUp(a);
          break;
        }
      }
    }
  }

  void _triggerWakeUp(AlarmItem item) {
    HapticFeedback.heavyImpact();
    if (_soundEnabled) {
      NativeAlarmBridge.playTone();
    }
    setState(() {
      _ringingItem = item;
    });
  }

  Future<void> _dismissWakeUp({required bool committed}) async {
    final currentRing = _ringingItem;
    HapticFeedback.mediumImpact();

    if (committed) {
      setState(() {
        _streak += 1;
        _ringingItem = null;
      });
      _showFeedback('Tuyệt vời! Đã +1 điểm vào Chuỗi Hành Động hôm nay!');
      unawaited(NativeAlarmBridge.stopTone());
      await _persistAndSync();
    } else {
      final snoozeAt = DateTime.now().add(const Duration(minutes: 5));
      final snoozeAlarm = AlarmItem(
        id: 'snooze_${DateTime.now().millisecondsSinceEpoch}',
        hour: snoozeAt.hour,
        minute: snoozeAt.minute,
        label: '${currentRing?.label ?? 'Mục tiêu'} (Nhắc lại sau 5p)',
        mode: currentRing?.mode ?? MotivationMode.action,
        quote: currentRing?.quote ?? MotivationLibrary.actionQuotes.first,
        days: const [],
        enabled: true,
      );
      setState(() {
        _alarms.insert(0, snoozeAlarm);
        _ringingItem = null;
      });
      _showFeedback('Đã hẹn nhắc lại lúc ${snoozeAlarm.formattedTime}');
      unawaited(NativeAlarmBridge.stopTone());
      await _persistAndSync();
    }
  }

  void _showFeedback(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(18, 0, 18, 92),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          duration: const Duration(milliseconds: 1800),
        ),
      );
  }

  // Focus Countdown Timer Controls
  void _selectPresetSeconds(int sec) {
    _countdownTimer?.cancel();
    NativeAlarmBridge.cancelAlarm('focus_timer_live');
    setState(() {
      _timerRunning = false;
      _timerTotalSec = sec;
      _timerRemainSec = sec;
    });
  }

  void _adjustTimerMinutes(int deltaMinutes) {
    if (_timerRunning) return;
    final updated = (_timerTotalSec + deltaMinutes * 60).clamp(10, 7200);
    setState(() {
      _timerTotalSec = updated;
      _timerRemainSec = updated;
    });
  }

  void _toggleCountdown() {
    HapticFeedback.selectionClick();
    if (_timerRunning) {
      _countdownTimer?.cancel();
      NativeAlarmBridge.cancelAlarm('focus_timer_live');
      setState(() {
        _timerRunning = false;
      });
      return;
    }

    if (_timerRemainSec <= 0) {
      _timerRemainSec = _timerTotalSec;
    }

    final targetTime = DateTime.now().add(Duration(seconds: _timerRemainSec));
    final goalText = _timerGoalController.text.trim().isEmpty
        ? 'Thực hiện ngay lời nhắc của bạn!'
        : _timerGoalController.text.trim();
    final timerAlarmItem = AlarmItem(
      id: 'focus_timer_live',
      hour: targetTime.hour,
      minute: targetTime.minute,
      label: goalText,
      mode: MotivationMode.action,
      quote: MotivationLibrary.randomFor(MotivationMode.action),
      days: const [],
      enabled: true,
    );
    NativeAlarmBridge.scheduleAlarm(timerAlarmItem, targetTime);

    setState(() {
      _timerRunning = true;
    });

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_timerRemainSec <= 1) {
        timer.cancel();
        NativeAlarmBridge.cancelAlarm('focus_timer_live');
        setState(() {
          _timerRemainSec = 0;
          _timerRunning = false;
        });
        _triggerWakeUp(timerAlarmItem);
      } else {
        setState(() {
          _timerRemainSec -= 1;
        });
      }
    });
  }

  void _resetCountdown() {
    _countdownTimer?.cancel();
    NativeAlarmBridge.cancelAlarm('focus_timer_live');
    setState(() {
      _timerRunning = false;
      _timerRemainSec = _timerTotalSec;
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _countdownTimer?.cancel();
    _haloController.dispose();
    _rippleController.dispose();
    _timerGoalController.dispose();
    super.dispose();
  }

  String _vietnameseGreeting(int hour) {
    if (hour >= 5 && hour < 11) return 'HỪNG ĐÔNG • CHÀO NGÀY MỚI';
    if (hour >= 11 && hour < 14) return 'HỪNG ĐÔNG • GIỮA NGÀY NĂNG LƯỢNG';
    if (hour >= 14 && hour < 18) return 'HỪNG ĐÔNG • BỨT PHÁ BUỔI CHIỀU';
    if (hour >= 18 && hour < 22) return 'HỪNG ĐÔNG • BUỔI TỐI THƯ THÁI';
    return 'HỪNG ĐÔNG • ĐÊM TĨNH LẶNG';
  }

  String _vietnameseDate(DateTime dt) {
    const weekdays = [
      'Thứ Hai',
      'Thứ Ba',
      'Thứ Tư',
      'Thứ Năm',
      'Thứ Sáu',
      'Thứ Bảy',
      'Chủ Nhật',
    ];
    return '${weekdays[dt.weekday - 1]}, ${dt.day} Tháng ${dt.month}';
  }

  String _nextAlarmSummary() {
    final active = _alarms.where((a) => a.enabled).toList();
    if (active.isEmpty) {
      return 'Chưa bật báo thức • Chạm bên dưới để tạo mới';
    }
    AlarmItem? nearest;
    Duration? bestDiff;
    for (final a in active) {
      final diff = a.nextTriggerFrom(_now).difference(_now);
      if (bestDiff == null || diff < bestDiff) {
        bestDiff = diff;
        nearest = a;
      }
    }
    if (nearest == null || bestDiff == null) return '';
    final totalMinutes = math.max(1, bestDiff.inMinutes);
    final hrs = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    final remainStr =
        hrs > 0 ? '$hrs giờ $mins phút nữa' : '$mins phút nữa';
    return 'Chuông gần nhất ${nearest.formattedTime} ($remainStr)';
  }

  Future<void> _openAlarmEditor({AlarmItem? existing}) async {
    final saved = await showModalBottomSheet<AlarmItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AlarmEditorSheet(
        palette: widget.palette,
        existing: existing,
      ),
    );

    if (saved != null) {
      setState(() {
        final idx = _alarms.indexWhere((a) => a.id == saved.id);
        if (idx >= 0) {
          _alarms[idx] = saved;
        } else {
          _alarms.add(saved);
        }
        _alarms.sort(
            (a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
      });
      await _persistAndSync();
      if (mounted) {
        _showFeedback('Đã lưu báo thức ${saved.formattedTime}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final activeCount = _alarms.where((a) => a.enabled).length;

    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          // Ambient Breathing Sunrise Glow
          Positioned(
            top: -90,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _haloController,
                builder: (context, _) {
                  final scale = 0.95 + (_haloController.value * 0.14);
                  final opacity = 0.16 + (_haloController.value * 0.12);
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      height: 290,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFFF59E0B).withValues(alpha: opacity),
                            const Color(0xFFD97706).withValues(alpha: 0.04),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Main Content
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    key: const Key('main_scroll_list'),
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                    children: [
                      _buildTopHeader(p),
                      const SizedBox(height: 18),
                      _buildHeroClockCard(p, activeCount),
                      const SizedBox(height: 16),
                      _buildSegmentedTabs(p),
                      const SizedBox(height: 16),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        child: _selectedTab == 0
                            ? _buildAlarmsTab(p)
                            : _buildTimerTab(p),
                      ),
                    ],
                  ),
                ),
                if (_selectedTab == 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                    child: _goldPrimaryButton(
                      key: const Key('add_alarm_btn'),
                      label: 'Tạo báo thức & lời nhắc mới',
                      icon: Icons.add_rounded,
                      onTap: () => _openAlarmEditor(),
                    ),
                  ),
              ],
            ),
          ),

          // Full-Screen Motivational Wake-Up Overlay
          if (_ringingItem != null)
            _buildWakeUpOverlay(_ringingItem!),
        ],
      ),
    );
  }

  Widget _buildTopHeader(DawnPalette p) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _vietnameseGreeting(_now.hour),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                  color: p.muted,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Nhịp Điệu & Động Lực',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: p.fg,
                ),
              ),
            ],
          ),
        ),
        // Streak Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: p.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_fire_department_rounded,
                  size: 16, color: p.gold),
              const SizedBox(width: 4),
              Text(
                '$_streak',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.gold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Sound Button
        _iconCircleButton(
          palette: p,
          icon: _soundEnabled
              ? Icons.volume_up_rounded
              : Icons.volume_off_rounded,
          iconColor: _soundEnabled ? p.gold : p.muted,
          tooltip: 'Âm thanh chuông',
          onTap: () {
            setState(() => _soundEnabled = !_soundEnabled);
            _persistAndSync();
            _showFeedback(_soundEnabled
                ? 'Đã bật chuông báo thức'
                : 'Đã tắt âm thanh chuông');
          },
        ),
        const SizedBox(width: 8),
        // Light/Dark Theme Button
        _iconCircleButton(
          palette: p,
          icon: p.isDark
              ? Icons.wb_sunny_outlined
              : Icons.nightlight_round_outlined,
          iconColor: p.fg,
          tooltip: 'Đổi giao diện Sáng / Tối',
          onTap: widget.onToggleTheme,
        ),
      ],
    );
  }

  Widget _iconCircleButton({
    required DawnPalette palette,
    required IconData icon,
    required Color iconColor,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: palette.card,
            shape: BoxShape.circle,
            border: Border.all(color: palette.border),
          ),
          child: Icon(icon, size: 18, color: iconColor),
        ),
      ),
    );
  }

  Widget _buildHeroClockCard(DawnPalette p, int activeCount) {
    final hm =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    final sec = _now.second.toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.28 : 0.05),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            hm,
                            style: TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.w300,
                              height: 1.0,
                              letterSpacing: -2.0,
                              color: p.fg,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            sec,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: p.muted,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _vietnameseDate(_now),
                      style: TextStyle(
                        fontSize: 13,
                        color: p.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                key: const Key('instant_demo_btn'),
                onTap: () {
                  final sample = _alarms.firstWhere(
                    (a) => a.enabled,
                    orElse: () => _alarms.isNotEmpty
                        ? _alarms.first
                        : AlarmItem(
                            id: 'demo',
                            hour: _now.hour,
                            minute: _now.minute,
                            label: 'Khởi động ngày mới đầy năng lượng!',
                            mode: MotivationMode.morning,
                            quote: MotivationLibrary.morningQuotes.first,
                            days: const [],
                            enabled: true,
                          ),
                  );
                  _triggerWakeUp(sample);
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                  decoration: BoxDecoration(
                    color: p.goldSoft,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: p.gold.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_active_rounded,
                          size: 15, color: p.gold),
                      const SizedBox(width: 6),
                      Text(
                        'Thử chuông',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.gold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: p.border),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: Text(
                  _nextAlarmSummary(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$activeCount đang bật',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: p.gold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabs(DawnPalette p) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _segmentButton(
              key: const Key('tab_alarms'),
              palette: p,
              title: 'Báo Thức Động Lực',
              selected: _selectedTab == 0,
              onTap: () => setState(() => _selectedTab = 0),
            ),
          ),
          Expanded(
            child: _segmentButton(
              key: const Key('tab_timer'),
              palette: p,
              title: 'Hẹn Giờ Hành Động',
              selected: _selectedTab == 1,
              onTap: () => setState(() => _selectedTab = 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmentButton({
    required Key key,
    required DawnPalette palette,
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: selected
              ? const LinearGradient(
                  colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                )
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : palette.muted,
          ),
        ),
      ),
    );
  }

  Widget _buildAlarmsTab(DawnPalette p) {
    return Column(
      key: const ValueKey('alarms_tab_view'),
      children: [
        if (_alarms.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 20),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                Icon(Icons.wb_twilight_rounded, size: 36, color: p.gold),
                const SizedBox(height: 10),
                Text(
                  'Chưa có báo thức nào',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600, color: p.fg),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tạo báo thức kèm lời nhắc truyền cảm hứng cho ngày mới của bạn.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
              ],
            ),
          )
        else
          ..._alarms.map((alarm) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildAlarmCard(p, alarm),
              )),
      ],
    );
  }

  Widget _buildAlarmCard(DawnPalette p, AlarmItem alarm) {
    final isMorning = alarm.mode == MotivationMode.morning;
    final daysStr = alarm.days.length == 7
        ? 'Mỗi ngày'
        : alarm.days.isEmpty
            ? 'Một lần'
            : alarm.days.map((d) => _dayLabels[d]).join(', ');

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: alarm.enabled ? 1.0 : 0.56,
      child: Container(
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: p.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => _openAlarmEditor(existing: alarm),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          Text(
                            alarm.formattedTime,
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w300,
                              letterSpacing: -1.2,
                              color: p.fg,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isMorning ? p.goldSoft : p.cardAlt,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isMorning
                                    ? p.gold.withValues(alpha: 0.42)
                                    : p.border,
                              ),
                            ),
                            child: Text(
                              isMorning
                                  ? '🌅 Động lực ngày mới'
                                  : '⚡ Làm ngay lập tức',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isMorning ? p.gold : p.fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: alarm.enabled,
                      activeTrackColor: const Color(0xFFF59E0B),
                      activeThumbColor: Colors.white,
                      onChanged: (val) {
                        HapticFeedback.lightImpact();
                        setState(() {
                          final idx =
                              _alarms.indexWhere((x) => x.id == alarm.id);
                          if (idx >= 0) {
                            _alarms[idx] = alarm.copyWith(enabled: val);
                          }
                        });
                        _persistAndSync();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  alarm.label,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: p.fg,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '"${alarm.quote}"',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: p.border),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        daysStr,
                        style: TextStyle(
                          fontSize: 12,
                          color: p.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => _triggerWakeUp(alarm),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        child: Text(
                          'Xem khi đổ chuông ▶',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.gold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: () {
                        NativeAlarmBridge.cancelAlarm(alarm.id);
                        setState(() {
                          _alarms.removeWhere((x) => x.id == alarm.id);
                        });
                        _persistAndSync();
                        _showFeedback('Đã xoá báo thức');
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        child: Text(
                          'Xoá',
                          style: TextStyle(
                            fontSize: 12,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimerTab(DawnPalette p) {
    final mins = (_timerRemainSec ~/ 60).toString().padLeft(2, '0');
    final secs = (_timerRemainSec % 60).toString().padLeft(2, '0');
    final progress =
        _timerTotalSec > 0 ? _timerRemainSec / _timerTotalSec : 0.0;

    const presets = [
      (label: '10 giây (Test)', sec: 10),
      (label: '1 phút', sec: 60),
      (label: '5 phút', sec: 300),
      (label: '15 phút', sec: 900),
      (label: '25 phút', sec: 1500),
      (label: '45 phút', sec: 2700),
    ];

    return Container(
      key: const ValueKey('timer_tab_view'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: [
          // Circular Countdown Dial
          SizedBox(
            width: 220,
            height: 220,
            child: CustomPaint(
              painter: _TimerRingPainter(
                progress: progress,
                trackColor: p.border,
                arcColor: const Color(0xFFF59E0B),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$mins:$secs',
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w300,
                        letterSpacing: -1.5,
                        color: p.fg,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _timerRunning
                          ? 'Đang giữ nhịp tập trung...'
                          : 'Sẵn sàng hành động',
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                    if (!_timerRunning) ...[
                      const SizedBox(height: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _miniAdjustChip(
                              p, '-1p', () => _adjustTimerMinutes(-1)),
                          const SizedBox(width: 8),
                          _miniAdjustChip(
                              p, '+1p', () => _adjustTimerMinutes(1)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Preset Chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: presets.map((preset) {
              final active = _timerTotalSec == preset.sec;
              return InkWell(
                onTap: () => _selectPresetSeconds(preset.sec),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: active ? p.goldSoft : p.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: active
                          ? p.gold.withValues(alpha: 0.45)
                          : p.border,
                    ),
                  ),
                  child: Text(
                    preset.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? p.gold : p.fg,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),

          // Reminder Goal Input
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Lời nhắc hiển thị khi hết giờ (thúc đẩy làm ngay)',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w500, color: p.muted),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _timerGoalController,
            style: TextStyle(fontSize: 14, color: p.fg),
            decoration: InputDecoration(
              filled: true,
              fillColor: p.bg,
              hintText: 'Nhập việc bạn muốn bắt tay thực hiện ngay...',
              hintStyle: TextStyle(color: p.muted, fontSize: 13.5),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: p.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: p.gold, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                flex: 3,
                child: _goldPrimaryButton(
                  key: const Key('timer_start_btn'),
                  label: _timerRunning ? 'Tạm dừng' : 'Bắt đầu đếm ngược',
                  icon: _timerRunning
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  onTap: _toggleCountdown,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: InkWell(
                  onTap: _resetCountdown,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: p.border),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Đặt lại',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: p.fg,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniAdjustChip(DawnPalette p, String text, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: p.cardAlt,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.border),
        ),
        child: Text(
          text,
          style: TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.w600, color: p.fg),
        ),
      ),
    );
  }

  Widget _goldPrimaryButton({
    Key? key,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFD97706).withValues(alpha: 0.36),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: Colors.white),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWakeUpOverlay(AlarmItem ring) {
    final isMorning = ring.mode == MotivationMode.morning;
    return Positioned.fill(
      key: const Key('wakeup_overlay'),
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0.0, -0.55),
              radius: 1.25,
              colors: [
                Color(0xFF4A1D05),
                Color(0xFF1C1613),
                Color(0xFF0B0908),
              ],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                // Expanding Sunrise Ripples
                Positioned(
                  top: 30,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: SizedBox(
                      height: 260,
                      child: AnimatedBuilder(
                        animation: _rippleController,
                        builder: (context, _) => CustomPaint(
                          painter: _SunriseRipplePainter(
                            progress: _rippleController.value,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
                  child: Column(
                    children: [
                      // Category Tag
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFFF59E0B).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color:
                                const Color(0xFFFBBF24).withValues(alpha: 0.42),
                          ),
                        ),
                        child: Text(
                          isMorning
                              ? '🌅 ĐỘNG LỰC NGÀY MỚI'
                              : '⚡ HÀNH ĐỘNG NGAY • KHÔNG TRÌ HOÃN',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                            color: Color(0xFFFDE68A),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        ring.formattedTime,
                        style: const TextStyle(
                          fontSize: 64,
                          fontWeight: FontWeight.w200,
                          letterSpacing: -2.5,
                          height: 1.0,
                          color: Color(0xFFFEF3C7),
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Thời khắc của bạn đã điểm',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFFD6D3D1),
                        ),
                      ),

                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: const Color(0xFFFBBF24)
                                      .withValues(alpha: 0.28),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'MỤC TIÊU CẦN THỰC HIỆN NGAY',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.2,
                                      color: Color(0xFFFBBF24),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    ring.label,
                                    style: const TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w700,
                                      height: 1.3,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Divider(
                                    height: 1,
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    '"${ring.quote}"',
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      height: 1.5,
                                      fontStyle: FontStyle.italic,
                                      color: Color(0xFFF5F5F4),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  InkWell(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _ringingItem = ring.copyWith(
                                          quote: MotivationLibrary.randomFor(
                                            ring.mode,
                                            exclude: ring.quote,
                                          ),
                                        );
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(8),
                                    child: const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 4),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              'Đổi câu động lực khác',
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFFFCD34D),
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: 5),
                                          Icon(Icons.refresh_rounded,
                                              size: 15,
                                              color: Color(0xFFFCD34D)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Commit Button
                      InkWell(
                        key: const Key('commit_wakeup_btn'),
                        onTap: () => _dismissWakeUp(committed: true),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 17),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.42),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            isMorning
                                ? 'ĐÓN NGÀY MỚI RỰC RỠ!'
                                : 'TÔI LÀM NGAY BÂY GIỜ!',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        key: const Key('snooze_wakeup_btn'),
                        onTap: () => _dismissWakeUp(committed: false),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            'Hoãn 5 phút (Chỉ dùng khi thật cần thiết)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFD6D3D1),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AlarmEditorSheet extends StatefulWidget {
  final DawnPalette palette;
  final AlarmItem? existing;

  const _AlarmEditorSheet({
    required this.palette,
    this.existing,
  });

  @override
  State<_AlarmEditorSheet> createState() => _AlarmEditorSheetState();
}

class _AlarmEditorSheetState extends State<_AlarmEditorSheet> {
  static const List<String> _dayLabels = [
    'T2',
    'T3',
    'T4',
    'T5',
    'T6',
    'T7',
    'CN'
  ];

  static const List<String> _quickSuggestions = [
    'Uống nước ấm & tập thể dục 15p',
    'Giải quyết ngay 1 việc quan trọng nhất',
    'Đọc 10 trang sách & ghi chú ý hay',
  ];

  late int _hour;
  late int _minute;
  late MotivationMode _mode;
  late List<int> _days;
  late TextEditingController _labelCtrl;
  late TextEditingController _quoteCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _hour = e?.hour ?? 6;
    _minute = e?.minute ?? 30;
    _mode = e?.mode ?? MotivationMode.morning;
    _days = e != null ? List<int>.from(e.days) : [0, 1, 2, 3, 4];
    _labelCtrl = TextEditingController(text: e?.label ?? '');
    _quoteCtrl = TextEditingController(
      text: e?.quote ?? MotivationLibrary.randomFor(_mode),
    );
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _quoteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 22 + bottomInset),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: p.border),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.existing == null
                        ? 'Thiết lập báo thức động lực'
                        : 'Chỉnh sửa báo thức',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.fg,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: p.muted),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Hour & Minute Steppers
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _timeStepperColumn(
                  palette: p,
                  value: _hour.toString().padLeft(2, '0'),
                  onUp: () => setState(() => _hour = (_hour + 1) % 24),
                  onDown: () => setState(() => _hour = (_hour + 23) % 24),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    ':',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w300,
                      color: p.muted,
                    ),
                  ),
                ),
                _timeStepperColumn(
                  palette: p,
                  value: _minute.toString().padLeft(2, '0'),
                  onUp: () => setState(() => _minute = (_minute + 5) % 60),
                  onDown: () => setState(() => _minute = (_minute + 55) % 60),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Mode Picker
            Text(
              'Kiểu đánh thức truyền lửa',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: p.muted),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _modeOptionCard(
                    palette: p,
                    title: '🌅 Động lực ngày mới',
                    subtitle: 'Khởi đầu sáng hứng khởi',
                    selected: _mode == MotivationMode.morning,
                    onTap: () {
                      setState(() {
                        _mode = MotivationMode.morning;
                        _quoteCtrl.text =
                            MotivationLibrary.randomFor(MotivationMode.morning);
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _modeOptionCard(
                    palette: p,
                    title: '⚡ Làm ngay lập tức',
                    subtitle: 'Dứt khoát, xoá trì hoãn',
                    selected: _mode == MotivationMode.action,
                    onTap: () {
                      setState(() {
                        _mode = MotivationMode.action;
                        _quoteCtrl.text =
                            MotivationLibrary.randomFor(MotivationMode.action);
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Reminder Label
            Text(
              'Lời nhắc hiển thị khi đổ chuông',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: p.muted),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('editor_label_input'),
              controller: _labelCtrl,
              style: TextStyle(fontSize: 14, color: p.fg),
              decoration: InputDecoration(
                filled: true,
                fillColor: p.bg,
                hintText: 'Ví dụ: Dậy chạy bộ 15 phút đón nắng sớm',
                hintStyle: TextStyle(fontSize: 13, color: p.muted),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: p.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: p.gold, width: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _quickSuggestions.map((s) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => setState(() => _labelCtrl.text = s),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: p.cardAlt,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          s,
                          style: TextStyle(fontSize: 11.5, color: p.muted),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // Quote Input
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Câu truyền động lực',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.muted),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () {
                    setState(() {
                      _quoteCtrl.text = MotivationLibrary.randomFor(
                        _mode,
                        exclude: _quoteCtrl.text,
                      );
                    });
                  },
                  child: Text(
                    'Đổi câu hay ↻',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.gold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _quoteCtrl,
              maxLines: 2,
              style: TextStyle(fontSize: 13, color: p.fg),
              decoration: InputDecoration(
                filled: true,
                fillColor: p.bg,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: p.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: p.gold, width: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Days Picker
            Text(
              'Lặp lại các ngày',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: p.muted),
            ),
            const SizedBox(height: 8),
            Row(
              children: List.generate(7, (idx) {
                final selected = _days.contains(idx);
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: idx == 6 ? 0 : 5),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _days.remove(idx);
                          } else {
                            _days.add(idx);
                            _days.sort();
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(11),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: selected ? p.goldSoft : p.bg,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: selected
                                ? p.gold.withValues(alpha: 0.48)
                                : p.border,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _dayLabels[idx],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? p.gold : p.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 20),

            // Save CTA
            InkWell(
              key: const Key('save_alarm_btn'),
              onTap: () {
                final label = _labelCtrl.text.trim().isEmpty
                    ? (_mode == MotivationMode.morning
                        ? 'Đón ngày mới tràn đầy năng lượng!'
                        : 'Bắt tay thực hiện mục tiêu ngay!')
                    : _labelCtrl.text.trim();
                final quote = _quoteCtrl.text.trim().isEmpty
                    ? MotivationLibrary.randomFor(_mode)
                    : _quoteCtrl.text.trim();

                final item = AlarmItem(
                  id: widget.existing?.id ??
                      'a_${DateTime.now().millisecondsSinceEpoch}',
                  hour: _hour,
                  minute: _minute,
                  label: label,
                  mode: _mode,
                  quote: quote,
                  days: _days,
                  enabled: true,
                );
                Navigator.of(context).pop(item);
              },
              borderRadius: BorderRadius.circular(18),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 15),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                  ),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Lưu báo thức',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _timeStepperColumn({
    required DawnPalette palette,
    required String value,
    required VoidCallback onUp,
    required VoidCallback onDown,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: onUp,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 58,
            height: 32,
            decoration: BoxDecoration(
              color: palette.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Icon(Icons.keyboard_arrow_up_rounded,
                size: 20, color: palette.fg),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            value,
            style: TextStyle(
              fontSize: 42,
              fontWeight: FontWeight.w300,
              color: palette.fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        InkWell(
          onTap: onDown,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 58,
            height: 32,
            decoration: BoxDecoration(
              color: palette.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Icon(Icons.keyboard_arrow_down_rounded,
                size: 20, color: palette.fg),
          ),
        ),
      ],
    );
  }

  Widget _modeOptionCard({
    required DawnPalette palette,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? palette.goldSoft : palette.bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? palette.gold.withValues(alpha: 0.5)
                : palette.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? palette.gold : palette.fg,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color arcColor;

  _TimerRingPainter({
    required this.progress,
    required this.trackColor,
    required this.arcColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 8;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;

    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = arcColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;

    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.trackColor != trackColor;
}

class _SunriseRipplePainter extends CustomPainter {
  final double progress;
  _SunriseRipplePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (int i = 0; i < 2; i++) {
      final t = (progress + i * 0.5) % 1.0;
      final radius = 48.0 + (t * 95.0);
      final alpha = (1.0 - t) * 0.36;
      final paint = Paint()
        ..color = const Color(0xFFFBBF24).withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SunriseRipplePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
