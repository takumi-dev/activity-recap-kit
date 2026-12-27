import 'package:activity_recap_kit/activity_recap_kit.dart';
// Keep compatibility with Flutter 3.24, before material_ui was split out.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final slides = buildRecap(period: '2026', metrics: const [
    RecapMetric('Books', 42,
        unit: 'titles', previous: 30, history: [1, 4, 2, 8]),
    RecapMetric('Hours', 0, unit: 'hours', previous: 10, history: [0, 0]),
    RecapMetric('Trips', null),
    RecapMetric('Days', 5, previous: 0)
  ]);
  test('preserves zeros and order, skips missing values and zero baselines',
      () {
    expect(slides.map((s) => s.label), ['Books', 'Hours', 'Days']);
    expect(slides.map((s) => s.growthPercent), [40, -100, null]);
    expect(buildRecap(period: 'Year', metrics: const []), isEmpty);
  });
  testWidgets('a text highlight needs no invented count', (tester) async {
    final picks = buildRecap(period: 'May', metrics: const [
      RecapMetric.highlight('Top genre', 'Mystery'),
      RecapMetric.highlight('Empty', ' '),
    ]);
    expect(picks.single.value, isNull);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: RecapCard(
                    slide: picks.single,
                    colorScheme: const ColorScheme.light())))));
    expect(find.text('Mystery'), findsOneWidget);
  });
  test('input snapshots cannot be mutated', () {
    final buckets = <num>[3];
    final snapshot = buildRecap(
        period: 'May', metrics: [RecapMetric('Walks', 3, history: buckets)]);
    buckets.clear();
    expect(snapshot.first.history, [3]);
    expect(() => snapshot.first.history.clear(), throwsUnsupportedError);
    expect(snapshot.clear, throwsUnsupportedError);
  });
  test('validates non-negative values and labels', () {
    for (final metric in const [
      RecapMetric('A', -2),
      RecapMetric(' ', 4),
      RecapMetric('A', 2, previous: -1),
      RecapMetric('A', double.nan),
      RecapMetric('A', 3, history: [double.infinity])
    ]) {
      expect(() => buildRecap(period: 'Week', metrics: [metric]),
          throwsArgumentError);
    }
    expect(
        () => buildRecap(period: '', metrics: const []), throwsArgumentError);
  });
  Widget host(
          {bool reduce = false,
          bool play = false,
          List<RecapSlide>? data,
          ValueChanged<int>? onPageChanged,
          Future<void> Function(RecapSlide, Uint8List)? onExport}) =>
      MaterialApp(
          theme: ThemeData(splashFactory: InkRipple.splashFactory),
          home: Scaffold(
              body: MediaQuery(
                  data: MediaQueryData(disableAnimations: reduce),
                  child: Center(
                      child: SizedBox(
                          width: 262,
                          height: 494,
                          child: RecapStories(
                              slides: data ?? slides,
                              autoplay: play,
                              duration: const Duration(seconds: 1),
                              empty: const Text('Empty'),
                              onPageChanged: onPageChanged,
                              onExport: onExport))))));
  testWidgets('manual navigation, keyboard, and shrinking data',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Hours'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Days'), findsOneWidget);
    await tester.pumpWidget(host(data: slides.take(1).toList()));
    await tester.pumpAndSettle();
    expect(find.text('Books'), findsOneWidget);
    await tester.pumpWidget(host(data: []));
    expect(find.text('Empty'), findsOneWidget);
  });
  testWidgets('swipes move between cards and stop at both ends',
      (tester) async {
    final pages = <int>[];
    await tester.pumpWidget(host(onPageChanged: pages.add));
    final card = find.byType(RecapCard);
    Future<void> swipe(double dx) async {
      await tester.fling(card, Offset(dx, 0), 1000);
      await tester.pumpAndSettle();
    }

    await swipe(200);
    expect(find.text('Books'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(pages, isEmpty);
    await swipe(-200);
    expect(find.text('Hours'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    await swipe(-200);
    expect(find.text('Days'), findsOneWidget);
    expect(find.text('3 / 3'), findsOneWidget);
    await swipe(-200);
    expect(find.text('Days'), findsOneWidget);
    expect(find.text('3 / 3'), findsOneWidget);
    expect(pages, [1, 2]);
    await swipe(200);
    expect(find.text('Hours'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(pages, [1, 2, 1]);
  });
  testWidgets('respects reduced motion until play is requested',
      (tester) async {
    await tester.pumpWidget(host(reduce: true, play: true));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Books'), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    expect(find.text('Hours'), findsOneWidget);
  });
  testWidgets('autoplay pauses, advances, stops and replays', (tester) async {
    await tester.pumpWidget(host(play: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Books'), findsOneWidget);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    for (int i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump();
    }
    expect(find.text('Days'), findsOneWidget);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(find.text('Books'), findsOneWidget);
  });
  testWidgets('long labels render and PNG export is optional', (tester) async {
    await tester.pumpWidget(host(
        data: buildRecap(
            period: '2026',
            metrics: [RecapMetric('Book' * 50, 12, unit: 'pages' * 34)])));
    expect(find.byTooltip('Export PNG'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(host(onExport: (s, p) async {}));
    expect(find.byTooltip('Export PNG'), findsOneWidget);
  });
  testWidgets('custom cards retain navigation and target ratio',
      (tester) async {
    int page = -1;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: Scaffold(
            body: RecapStories(
                slides: slides,
                autoplay: false,
                exportSize: const Size(1080, 1920),
                transition: RecapTransition.zoom,
                onPageChanged: (i) => page = i,
                cardBuilder: (context, slide, index) => ColoredBox(
                    key: const ValueKey('custom'),
                    color: Colors.blue,
                    child: Text('My ${slide.label}'))))));
    expect(find.text('My Books'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('custom'))).aspectRatio,
        closeTo(9 / 16, .001));
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(page, 1);
    expect(find.text('My Hours'), findsOneWidget);
  });
  testWidgets('every preset fits the same story', (tester) async {
    for (final style in RecapTemplate.values) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Center(
                  child: RecapCard(slide: slides.first, template: style)))));
      expect(find.text('Books'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('line charts keep a single zero and follow the accent color',
      (tester) async {
    const accent = Color(0xff009688);
    final single = buildRecap(period: 'May', metrics: const [
      RecapMetric('Books', 0, history: [0])
    ]).single;
    for (final style in [RecapTemplate.ocean, RecapTemplate.midnight]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Center(
                  child: SizedBox.square(
                      dimension: 250,
                      child: RecapCard(
                          slide: single,
                          template: style,
                          colorScheme: const ColorScheme.light(
                              secondaryContainer: accent)))))));
      // 履歴が1件で値が0でも、グラフの基準線上に点が残る。
      final art = find.descendant(
          of: find.byType(RecapCard), matching: find.byType(CustomPaint));
      expect(art, paints..circle(x: 125, y: 206, color: accent));
    }
  });

  testWidgets('chart overrides survive playback and preserve history',
      (tester) async {
    final art = find.descendant(
        of: find.byType(RecapCard), matching: find.byType(CustomPaint));
    for (final chart in RecapChart.values) {
      // テンプレートの既定と逆の種類を指定し、同じデータで切り替える。
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: RecapStories(
                  slides: slides,
                  autoplay: false,
                  template: chart == RecapChart.line
                      ? RecapTemplate.minimal
                      : RecapTemplate.ocean,
                  chart: chart))));
      expect(art, paintsExactlyCountTimes(#drawCircle,
          chart == RecapChart.line ? 4 : 0));
      expect(art, paintsExactlyCountTimes(#drawRRect,
          chart == RecapChart.bars ? 4 : 0));
    }
    expect(slides.first.history, [1, 4, 2, 8]);
  });

  testWidgets('centered presets keep highlights centered in tall cards',
      (tester) async {
    final pick = buildRecap(period: 'May', metrics: const [
      RecapMetric.highlight('Genre', 'SF', caption: 'Top pick')
    ]).single;
    for (final style in [RecapTemplate.midnight, RecapTemplate.retro]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: RecapStories(
                  slides: [pick],
                  autoplay: false,
                  template: style,
                  exportSize: const Size(1080, 1920),
                  formatValue: (_) => fail('Unexpected numeric value')))));
      final center = tester.getCenter(find.byType(RecapCard)).dx;
      for (final text in ['May', 'Genre', 'SF', 'Top pick']) {
        expect(tester.getCenter(find.text(text)).dx, closeTo(center, .01));
      }
    }
  });
}
