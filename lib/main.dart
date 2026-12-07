import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:firebase_core/firebase_core.dart';
import 'package:jeden_z_dziesieciu/repositories/question_repository.dart';
import 'package:jeden_z_dziesieciu/screens/about_screen.dart';
import 'package:jeden_z_dziesieciu/services/app_info_service.dart';
import 'package:jeden_z_dziesieciu/services/theme_service.dart';
import 'package:jeden_z_dziesieciu/theme/app_theme.dart';
import 'package:jeden_z_dziesieciu/widgets/web_view_screen.dart';
import 'controllers/game_contoller.dart';
import 'firebase_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jeden_z_dziesieciu/screens/hiscore_screen.dart';
import 'package:provider/provider.dart';

import 'models/game_settings.dart';
import 'screens/game/game_screen.dart';
import 'screens/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 15+ (and 16 when targeting API 36) draws edge-to-edge with no opt-out.
  // Transparent system bars + SafeArea/MediaQuery padding keep controls clear of
  // the status and navigation bars. Do not call the deprecated
  // Window.setStatusBarColor / setNavigationBarColor APIs.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Montserrat (bundled UI font) is SIL OFL 1.1 – list it on the licences page.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Montserrat'], text);
  });
  final settings = await GameSettings.load();
  // await settings.load();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppInfoService>(
          create: (_) {
            final svc = AppInfoService();
            svc.init();                       // fire-and-forget
            return svc;
          },
        ),
        // 0️⃣  the single, already-loaded instance
        ChangeNotifierProvider.value(value: settings),

        // 1️⃣  repository that depends on GameSettings
        ChangeNotifierProvider(
          create: (_) => QuestionRepository(settings)..load(),
        ),

        // 2️⃣  controller that needs BOTH settings & repo
        ChangeNotifierProxyProvider<QuestionRepository, GameController>(
          create: (ctx) => GameController(
            ctx.read<GameSettings>(),
            ctx.read<QuestionRepository>(),
          ),
          update: (_, __, ctrl) => ctrl!,
        ),
        ChangeNotifierProvider(create: (_) => ThemeService()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeService>().isDark;

    // Transparent system bars: the Flutter UI paints behind them. Icon
    // brightness is the supported replacement for the deprecated bar-color APIs.
    final overlayStyle = AppTheme.overlayFor(isDark);

    return MaterialApp(
      title: 'Jeden z Dziesięciu',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final bottomInset = media.padding.bottom;
        // Keep Scaffold/AppBar edge-to-edge at the top (AppBar handles the
        // status-bar inset). Pad the bottom so buttons stay above the nav bar,
        // and consume that padding so individual screens are not double-padded.
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: ColoredBox(
            color: Theme.of(context).extension<Studio>()!.backdrop.last,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: MediaQuery(
                data: media.copyWith(
                  padding: media.padding.copyWith(bottom: 0),
                  viewPadding: media.viewPadding.copyWith(bottom: 0),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
      routes: {
        '/':        (_) => const GameScreen(),
        '/settings':(_) => const SettingsScreen(),
        '/hiscore': (_) => const HighscoreScreen(),
        '/about':     (_) => const AboutScreen(),
        '/privacy': (_) => const WebViewScreen(
          url: 'https://vashats.github.io/jedenz10/privacypolicy.html',
        ),
      },
    );

  }
}
