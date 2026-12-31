import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hung_dong_alarm/main.dart';

void main() {
  testWidgets(
      'Full mobile flow: alarms, motivational wake-up, streak, add alarm, and countdown timer',
      (WidgetTester tester) async {
    // Simulate a compact mobile phone viewport (390x844 logical pixels)
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const HungDongApp());
    await tester.pump();

    // 1. Verify main screen & starter alarms render with zero overflow
    expect(find.text('Nhịp Điệu & Động Lực'), findsOneWidget);
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('3'), findsOneWidget); // Initial streak

    // 2. Tap "Thử chuông" to trigger full-screen motivational wake-up overlay
    await tester.tap(find.byKey(const Key('instant_demo_btn')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('wakeup_overlay')), findsOneWidget);
    expect(find.text('MỤC TIÊU CẦN THỰC HIỆN NGAY'), findsOneWidget);

    // 3. Commit action -> dismisses overlay immediately & increments streak to 4
    await tester.tap(find.byKey(const Key('commit_wakeup_btn')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('wakeup_overlay')), findsNothing);
    expect(find.text('4'), findsOneWidget);

    // 4. Create a new motivational alarm via pinned bottom CTA
    await tester.tap(find.byKey(const Key('add_alarm_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    final labelField = find.byKey(const Key('editor_label_input'));
    expect(labelField, findsOneWidget);
    await tester.enterText(labelField, 'Tập thể dục buổi sáng 20 phút');
    await tester.pump();

    final saveBtn = find.byKey(const Key('save_alarm_btn'));
    await tester.ensureVisible(saveBtn);
    await tester.pump();
    await tester.tap(saveBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.text('Tập thể dục buổi sáng 20 phút'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));

    // 5. Switch to Focus Countdown Timer tab & test countdown completion wake-up
    final timerTab = find.byKey(const Key('tab_timer'));
    await tester.tap(timerTab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('05:00'), findsOneWidget);

    // Scroll list down inside main_scroll_list so timer presets & start button are visible on 390x844
    final mainList = find.byKey(const Key('main_scroll_list'));
    await tester.drag(mainList, const Offset(0, -420));
    await tester.pump();

    // Pick 10-second test preset
    await tester.ensureVisible(find.text('10 giây (Test)'));
    await tester.pump();
    await tester.tap(find.text('10 giây (Test)'));
    await tester.pump();
    expect(find.text('00:10'), findsOneWidget);

    // Start countdown & advance 10 seconds
    final startBtn = find.byKey(const Key('timer_start_btn'));
    await tester.ensureVisible(startBtn);
    await tester.pump();
    await tester.tap(startBtn);
    await tester.pump();

    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // Wake-up motivation overlay must automatically appear in Action mode!
    expect(find.byKey(const Key('wakeup_overlay')), findsOneWidget);
    expect(find.text('TÔI LÀM NGAY BÂY GIỜ!'), findsOneWidget);
  });
}
