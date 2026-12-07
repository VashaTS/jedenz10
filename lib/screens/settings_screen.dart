import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/game_settings.dart';
import '../services/theme_service.dart';
import '../theme/app_theme.dart';
import '../widgets/studio.dart';
import 'voice_settings_section.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final gs = context.watch<GameSettings>();

    return StudioScaffold(
      title: 'Ustawienia',
      padding: const EdgeInsets.fromLTRB(Gap.l, 0, Gap.l, 0),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxl),
        children: [
          // --- timer ---
          const SectionTitle('Czas', icon: Icons.timer_outlined),
          _Group(children: [
            // timer master switch
            SwitchListTile(
              title: const Text('Używaj licznika czasu'),
              value: gs.useTimer,
              onChanged: (_) => gs.toggleTimer(),
            ),
            // seconds picker – enabled only if timer ON
            ListTile(
              enabled: gs.useTimer || gs.voiceMode,
              title: const Text('Czas na pytanie (sekundy)'),
              subtitle: Text(gs.voiceMode
                  ? 'W trybie głosowym: czas na odpowiedź liczony po przeczytaniu pytania'
                  : 'Zostanie doliczony dodatkowy czas zależnie od długości pytania'),
              trailing: _Dropdown<int>(
                value: gs.timeSeconds,
                onChanged: (gs.useTimer || gs.voiceMode)
                    ? (v) {
                        if (v != null) gs.setTimeSeconds(v);
                      }
                    : null,
                items: const [5, 10, 15, 20, 25, 30]
                    .map((s) => DropdownMenuItem(value: s, child: Text('$s')))
                    .toList(),
              ),
            ),
            SwitchListTile(
              title: const Text('Auto-fail przy 0 s'),
              subtitle: const Text('Po upływie czasu pytanie liczy się jako błędne'),
              value: gs.autoFail,
              onChanged: gs.useTimer ? (_) => gs.toggleAutoFail() : null,
            ),
          ]),

          // --- game ---
          const SectionTitle('Rozgrywka', icon: Icons.sports_esports_outlined),
          _Group(children: [
            ListTile(
              title: const Text('Domyślna liczba szans:'),
              trailing: _Dropdown<int>(
                value: gs.defaultLives,
                items: List.generate(
                  10,
                  (i) => DropdownMenuItem(
                    value: i + 1,
                    child: Text('${i + 1}'),
                  ),
                ),
                onChanged: (v) {
                  if (v != null) gs.setDefaultLives(v);
                },
              ),
            ),
            ListTile(
              title: const Text('Pytania nie powtórzą się przez:'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Dropdown<int>(
                    value: gs.recencyWindow,
                    items: const [10, 20, 30, 50, 75, 100, 200, 500]
                        .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) gs.setRecencyWindow(v);
                    },
                  ),
                  const SizedBox(width: 6),
                  const Text('pytań'),
                ],
              ),
            ),
          ]),

          // --- players ---
          const SectionTitle('Gracze', icon: Icons.groups_outlined),
          _Group(children: [
            SwitchListTile(
              title: const Text('Nie usuwaj graczy'),
              subtitle: const Text('Przy nowej grze zostaw istniejących'),
              value: gs.keepPlayers,
              onChanged: (_) => gs.toggleKeepPlayers(),
            ),
            SwitchListTile(
              title: const Text('Zapisuj na urządzniu'),
              subtitle: const Text('Lista graczy będzie przywracana przy uruchamieniu aplikacji'),
              value: gs.savePlayers,
              onChanged: gs.keepPlayers ? (_) => gs.toggleSavePlayers() : null,
            ),
          ]),

          // --- look ---
          const SectionTitle('Wygląd i dźwięk', icon: Icons.palette_outlined),
          _Group(children: [
            SwitchListTile(
              title: const Text('Dźwięk'),
              value: gs.soundEnabled,
              onChanged: (_) => gs.toggleSound(),
            ),
            Consumer<ThemeService>(
              builder: (_, themeSvc, __) => SwitchListTile(
                title: const Text('Tryb ciemny'),
                value: themeSvc.isDark,
                onChanged: (_) => themeSvc.toggle(),
                secondary: const Icon(Icons.brightness_6_outlined),
              ),
            ),
          ]),

          const SectionTitle('Tryb głosowy (AI)', icon: Icons.mic_none),
          const VoiceSettingsSection(),
        ],
      ),
    );
  }
}

/// Card that groups related settings rows, separated by hairlines.
class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(const Divider(indent: Gap.l, endIndent: Gap.l));
      rows.add(children[i]);
    }
    return StudioCard(
      padding: const EdgeInsets.symmetric(vertical: Gap.xs),
      radius: Radii.m,
      child: Column(children: rows),
    );
  }
}

/// Compact dropdown used in settings rows.
class _Dropdown<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  const _Dropdown({required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        items: items,
        onChanged: onChanged,
        borderRadius: BorderRadius.circular(Radii.m),
        icon: Icon(Icons.expand_more, color: t.colorScheme.primary),
        style: t.textTheme.titleMedium?.copyWith(
          color: onChanged == null ? t.colorScheme.onSurface.withValues(alpha: 0.38) : t.colorScheme.primary,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
