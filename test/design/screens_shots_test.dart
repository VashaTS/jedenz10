// Renders the app's main screens to PNG files (design review tool).
//
//   DESIGN_OUT=design/after flutter test test/design/screens_shots_test.dart
//
// Skipped when DESIGN_OUT is not set, so a normal `flutter test` ignores it.
// Optional: DESIGN_ROBOTO=design/tools_fonts  (registers Roboto so that the
// pre-redesign look renders with the real Android default font).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jeden_z_dziesieciu/controllers/game_contoller.dart';
import 'package:jeden_z_dziesieciu/main.dart';
import 'package:jeden_z_dziesieciu/models/game_settings.dart';
import 'package:jeden_z_dziesieciu/repositories/question_repository.dart';
import 'package:jeden_z_dziesieciu/services/app_info_service.dart';
import 'package:jeden_z_dziesieciu/services/theme_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _outDir = Platform.environment['DESIGN_OUT'];
final _shotKey = GlobalKey();

class _Dev {
  final String name;
  final Size logical;
  final double dpr;
  const _Dev(this.name, this.logical, this.dpr);
}

const _phone = _Dev('phone', Size(360, 800), 3); // 1080x2400
const _tabletP = _Dev('tablet', Size(800, 1280), 2); // 1600x2560
const _tabletL = _Dev('tabletland', Size(1280, 800), 2); // 2560x1600

void _mockChannels() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  Future<ByteData?> ok(MethodCall c) async => null;
  for (final ch in [
    'xyz.luan/audioplayers',
    'xyz.luan/audioplayers.global',
    'flutter_tts',
  ]) {
    m.setMockMethodCallHandler(MethodChannel(ch), ok as Future<dynamic> Function(MethodCall)?);
  }
  m.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (c) async => c.method == 'read' ? 'AIzaDemoKey' : null,
  );
  m.setMockMethodCallHandler(
    const MethodChannel('flutter.baseflow.com/permissions/methods'),
    (c) async => c.method == 'checkPermissionStatus' ? 1 : null,
  );
  m.setMockMethodCallHandler(
    const MethodChannel('plugin.csdcorp.com/speech_to_text'),
    (c) async => switch (c.method) {
      'initialize' => true,
      'has_permission' => true,
      'listen' => true,
      'locales' => <String>['pl_PL:Polski'],
      _ => null,
    },
  );
  m.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/package_info'),
    (c) async => <String, dynamic>{
      'appName': 'Jeden z 10',
      'packageName': 'x',
      'version': '1.6.0',
      'buildNumber': '23',
    },
  );
}

Future<void> _loadFonts() async {
  final roboto = Platform.environment['DESIGN_ROBOTO'];
  if (roboto != null) {
    final l = FontLoader('Roboto');
    for (final f in ['Regular', 'Medium', 'Bold']) {
      l.addFont(Future.value(
          ByteData.sublistView(File('$roboto/Roboto-$f.ttf').readAsBytesSync())));
    }
    await l.load();
  }
  final icons = Platform.environment['DESIGN_ICONS'] ??
      '${Platform.environment['FLUTTER_ROOT'] ?? '/home/box/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (File(icons).existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(File(icons).readAsBytesSync())));
    await l.load();
  }
  // Fonts bundled by the app (pubspec) – register explicitly for the test run.
  final manifest = await rootBundle.loadString('FontManifest.json');
  if (manifest.contains('Montserrat')) {
    final l = FontLoader('Montserrat');
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      try {
        l.addFont(rootBundle.load('assets/fonts/Montserrat-$w.ttf'));
      } catch (_) {}
    }
    await l.load();
  }
}

Future<void> _setup(WidgetTester t, _Dev d, {Map<String, Object> prefs = const {}}) async {
  t.view.devicePixelRatio = d.dpr;
  t.view.physicalSize = Size(d.logical.width * d.dpr, d.logical.height * d.dpr);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({
    'sound': false,
    'darkMode': Platform.environment['DESIGN_DARK'] == '1',
    ...prefs,
  });
  final settings = await GameSettings.load();
  final repo = QuestionRepository(settings);
  await t.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<AppInfoService>(create: (_) => AppInfoService()..init()),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: repo),
          ChangeNotifierProxyProvider<QuestionRepository, GameController>(
            create: (ctx) => GameController(ctx.read<GameSettings>(), ctx.read<QuestionRepository>()),
            update: (_, __, c) => c!,
          ),
          ChangeNotifierProvider(create: (_) => ThemeService()),
        ],
        child: const MyApp(),
      ),
    ),
  );
  await t.runAsync(() async {
    await repo.load();
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _shot(WidgetTester t, String name, _Dev d) async {
  await t.pump(const Duration(milliseconds: 500));
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  await t.pump(const Duration(milliseconds: 100));
  await t.runAsync(() async {
    final ro = _shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await ro.toImage(pixelRatio: d.dpr);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('$_outDir/${d.name}_$name.png');
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

GameController _ctrl(WidgetTester t) =>
    Provider.of<GameController>(t.element(find.byType(Scaffold).first), listen: false);

Future<void> _enterPlayers(WidgetTester t, List<String> names) async {
  await t.tap(find.text('Dalej'));
  await t.pump(const Duration(milliseconds: 400));
  while (find.byType(TextField).evaluate().length < names.length) {
    await t.tap(find.text('Dodaj gracza'));
    await t.pump(const Duration(milliseconds: 200));
  }
  for (var i = 0; i < names.length; i++) {
    await t.enterText(find.byType(TextField).at(i), names[i]);
  }
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  final skip = _outDir == null ? 'set DESIGN_OUT to render screenshots' : null;

  Future<void> bootstrap(WidgetTester t) async {
    debugDisableShadows = false; // render real blurred shadows
    addTearDown(() => debugDisableShadows = true);
    _mockChannels();
    await t.runAsync(_loadFonts);
    addTearDown(() async {
      // plugin channels are mocked: swallow their stream-listen errors
      while (t.takeException() != null) {}
    });
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 40));
    while (t.takeException() != null) {}
  }

  for (final d in [_phone, _tabletP, _tabletL]) {
    testWidgets('screens ${d.name}', skip: skip != null, (t) async {
      await bootstrap(t);
      await _setup(t, d, prefs: {
        'hiscore_3': '[{"name":"Kamil","score":14,"date":"2026-11-02T10:00:00"},'
            '{"name":"Amelia","score":11,"date":"2026-11-09T10:00:00"},'
            '{"name":"Szymon","score":9,"date":"2026-11-20T10:00:00"},'
            '{"name":"Ola","score":6,"date":"2026-12-01T10:00:00"}]',
      });
      await _shot(t, '01_home', d);

      // players
      await _enterPlayers(t, ['Anna', 'Bartek', 'Celina', 'Dawid', 'Ewa']);
      await _shot(t, '02_players', d);

      // game grid: a few answered
      await t.tap(find.text('Start gry'));
      await t.pump(const Duration(milliseconds: 500));
      final c = _ctrl(t);
      await t.runAsync(() async {
        await c.ask(c.players[0]);
      });
      c.answer(true);
      await t.runAsync(() async {
        await c.ask(c.players[1]);
      });
      c.answer(false);
      await t.runAsync(() async {
        await c.ask(c.players[2]);
      });
      c.answer(false);
      await t.runAsync(() async {
        await c.ask(c.players[2]);
      });
      c.answer(false);
      await t.runAsync(() async {
        await c.ask(c.players[2]);
      });
      c.answer(false); // Celina out
      await t.pump(const Duration(milliseconds: 300));
      await _shot(t, '03_grid', d);

      // question (classic mode)
      await t.runAsync(() async {
        await c.ask(c.players[3]);
      });
      await t.pump(const Duration(milliseconds: 300));
      await _shot(t, '04_question', d);
      await t.tap(find.text('Pokaż odpowiedź'));
      await t.pump(const Duration(milliseconds: 300));
      await _shot(t, '05_question_answer', d);

      // game over
      c.skipQuestion();
      c.setPhase(GamePhase.finished);
      await t.pump(const Duration(milliseconds: 300));
      await _shot(t, '06_gameover', d);

      // settings / about / hiscore / categories
      c.reset();
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Kategorie'));
      await t.pump(const Duration(milliseconds: 600));
      await _shot(t, '07_categories', d);
      await t.pageBack();
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.text('Hiscore'));
      await t.pump(const Duration(milliseconds: 600));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 400));
      await _shot(t, '08_hiscore', d);
      await t.pageBack();
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byTooltip('Ustawienia'));
      await t.pump(const Duration(milliseconds: 600));
      await _shot(t, '09_settings', d);
      await t.drag(find.byType(ListView).first, const Offset(0, -1400));
      await t.pump(const Duration(milliseconds: 400));
      await _shot(t, '10_settings_voice', d);
      await t.pageBack();
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byTooltip('O aplikacji'));
      await t.pump(const Duration(milliseconds: 600));
      await _shot(t, '11_about', d);
      await finish(t);
    });
  }

  testWidgets('voice + tournament phone', skip: skip != null, (t) async {
    await bootstrap(t);
    await _setup(t, _phone, prefs: {'voiceMode': true});
    // tournament
    await t.tap(find.byType(Switch).first);
    await t.pump(const Duration(milliseconds: 300));
    await _shot(t, '12_home_tournament', _phone);
    await _enterPlayers(t, ['Anna', 'Bartek', 'Celina', 'Dawid', 'Ewa', 'Filip']);
    await t.tap(find.text('Start gry'));
    await t.pump(const Duration(milliseconds: 800));
    await _shot(t, '13_voice_or_tournament', _phone);
    await t.pump(const Duration(seconds: 2));
    await _shot(t, '14_voice_2', _phone);
    await finish(t);
  });
}
