// ===============================
//  file: lib/screens/game/gameplay_view.dart
// ===============================
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/studio.dart';
import 'package:jeden_z_dziesieciu/widgets/player_card.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/game_contoller.dart';
import '../../models/game_settings.dart';
import '../../services/app_info_service.dart';
import '../../voice/voice_engine.dart';
import 'voice_question_view.dart';

class GameplayView extends StatelessWidget {
  // final GameController ctrl;
  const GameplayView({super.key});

  @override
  Widget build(BuildContext context) {
    final version = context.watch<AppInfoService>().version;
    final gs   = context.watch<GameSettings>();
    final ctrl  = context.watch<GameController>();

    String tourRoundLabel(TourRound r) {
      switch (r) {
        case TourRound.finale: return 'Finał';
        case TourRound.round1: return 'Runda 1';
        case TourRound.round2: return 'Runda 2';
        default:               return '';
      }
    }

    String capitalize(String s) =>
        s.isNotEmpty ? s[0].toUpperCase() + s.substring(1) : s;


    // ── AUTO-ASK for tournament round-1 ────────────────────────────────
    final voice = gs.voiceMode && VoiceEngine.platformSupported;
    if (ctrl.tournament &&
        ctrl.tourRound == TourRound.round1 &&
        ctrl.currentQuestion == null &&
        !(voice && ctrl.voicePaused)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // use read() so we don’t trigger another rebuild
        ctrl.nextAutoQuestion();
      });
    }

    final alive            = ctrl.players.where((p) => p.lives > 0).toList();
    final distinctCounts   = alive.map((p) => p.answeredCount).toSet().toList()
      ..sort();                                   // ascending

    final s = context.studio;
    final t = Theme.of(context);
    const Color startClr   = Palette.electric;    //  lowest answeredCount
    final Color endClr     = s.good;              //  highest answeredCount
    const int   steps      = 5;                   //  palette granularity

    final palette = List<Color>.generate(
      steps,
          (i) => Color.lerp(startClr, endClr, i / (steps - 1))!,
    );

    final Map<int, Color> countColor = {};
    for (var i = 0; i < distinctCounts.length; i++) {
      countColor[distinctCounts[i]] = palette[i % palette.length];
    }
    if (ctrl.currentQuestion == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Gap.m,
            runSpacing: Gap.s,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text("Nowa gra"),
                onPressed: ctrl.reset,
                style: OutlinedButton.styleFrom(
                  foregroundColor: s.bad,
                  side: BorderSide(color: s.bad.withValues(alpha: 0.7), width: 1.2),
                ),
              ),
              if (ctrl.LastAction != null && !ctrl.tournament)                     // pokaż tylko gdy jest co cofnąć
                OutlinedButton.icon(
                  onPressed: ctrl.undoLast,
                  icon: const Icon(Icons.undo),
                  label: const Text("Zmień ost. Odp"),
                ),
              if (ctrl.tournament) Pill(tourRoundLabel(ctrl.tourRound), icon: Icons.military_tech_outlined),
              if (ctrl.tourRound == TourRound.finale)
                Text('${ctrl.finaleLeft}', style: t.textTheme.titleLarge?.copyWith(color: t.colorScheme.primary)),
            ],
          ),
          if (voice) Padding(
            padding: const EdgeInsets.only(top: Gap.m),
            child: StudioCard(
              radius: Radii.m,
              padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.s),
              child: Row(children: [
                Icon(Icons.mic, color: t.colorScheme.primary),
                const SizedBox(width: Gap.m),
                Expanded(
                  child: Text(ctrl.voicePaused
                      ? 'Tryb głosowy wstrzymany'
                      : (ctrl.tournament && ctrl.tourRound != TourRound.round1
                          ? 'Tryb głosowy: wybierz gracza'
                          : 'Tryb głosowy: zaraz kolejne pytanie…'),
                      style: t.textTheme.bodyMedium),
                ),
                if (ctrl.voicePaused)
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Wznów'),
                    onPressed: ctrl.resumeVoice,
                  ),
              ]),
            ),
          ),
          const SizedBox(height: Gap.m),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: Gap.l),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                childAspectRatio: 0.84,
                mainAxisSpacing: Gap.m,
                crossAxisSpacing: Gap.m,
              ),
              itemCount: ctrl.players.length,
              itemBuilder: (_, i) {
                final p = ctrl.players[i];
                return PlayerCard(
                  player: p,
                  onTap: () {
                    if (p.lives > 0) {
                      ctrl.voicePaused = false;
                      ctrl.ask(p);
                    }
                  },
                  bgColor: countColor[p.answeredCount] ?? Palette.electric,  // alive → gradient
                );
              },
            ),
          ),
        ],
      );
    }
    if (voice) {
      // new key per question → fresh read/listen/judge cycle
      return VoiceQuestionView(key: ValueKey(ctrl.questionSerial));
    }
    final q = ctrl.currentQuestion!;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  PlayerAvatar(image: ctrl.currentPlayer!.icon, radius: 26),
                  const SizedBox(width: Gap.m),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Pytanie dla:', style: t.textTheme.labelSmall),
                      Text(ctrl.currentPlayer!.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      if (ctrl.tournament)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Pill(tourRoundLabel(ctrl.tourRound), icon: Icons.military_tech_outlined),
                        ),
                    ]),
                  ),
                  if (gs.useTimer) ...[
                    const SizedBox(width: Gap.m),
                    _TimerRing(serial: ctrl.questionSerial, remaining: ctrl.remainingSeconds),
                  ],
                ]),
                const SizedBox(height: Gap.l),
                StudioCard(
                  padding: EdgeInsets.all(wide ? Gap.xl : Gap.l + 2),
                  borderColor: t.colorScheme.primary.withValues(alpha: 0.55),
                  shadows: [BoxShadow(color: s.glow, blurRadius: 30, offset: const Offset(0, 8))],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (q.category.isNotEmpty) ...[
                        Pill(q.category, icon: Icons.category_outlined),
                        const SizedBox(height: Gap.m),
                      ],
                      Text(capitalize(q.text),
                          style: t.textTheme.headlineSmall?.copyWith(
                            fontSize: wide ? 28 : 23,
                            height: 1.35,
                          )),
                      if (q.musicAsset != null) ...[            // ④ replay button
                        const SizedBox(height: Gap.l),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Odtwórz ponownie'),
                          onPressed: () => ctrl.playClip(q.musicAsset!),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Gap.l),
                OutlinedButton.icon(
                  icon: Icon(ctrl.showAnswer ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: ctrl.revealAnswer,
                  label: const Text('Pokaż odpowiedź'),
                ),
                if (ctrl.showAnswer) ...[
                  const SizedBox(height: Gap.m),
                  StudioCard(
                    color: s.good.withValues(alpha: 0.14),
                    borderColor: s.good.withValues(alpha: 0.7),
                    shadows: const [],
                    child: Row(children: [
                      Icon(Icons.lightbulb_outline, color: s.good),
                      const SizedBox(width: Gap.m),
                      Expanded(
                        child: Text('Odpowiedź: ${q.answer}',
                            style: t.textTheme.titleMedium?.copyWith(color: s.good, fontWeight: FontWeight.w800, fontSize: 18)),
                      ),
                    ]),
                  ),
                  const SizedBox(height: Gap.m),
                  Wrap(spacing: Gap.m, runSpacing: Gap.s, children: [
                    TextButton.icon(
                      icon: const Icon(Icons.report_gmailerrorred_outlined),
                      label: const Text('Zgłoś błąd w pytaniu'),
                      onPressed: () {
                        final body = Uri.encodeComponent(
                          'Pytanie: ${q.text}\nOdpowiedź: ${q.answer}\n\nTwoje uwagi:\n\n\n\n--\nWersja aplikacji: $version\n--',
                        );

                        final uri = Uri.parse(
                          'mailto:sajmon313@gmail.com'
                              '?subject=Błąd w pytaniu'
                              '&cc=kamil.wysocki101997@gmail.com'
                              '&body=$body',
                        );

                        launchUrl(uri, mode: LaunchMode.externalApplication);
                      },
                    ),
                    // ------- POMIŃ PYTANIE -------
                    OutlinedButton.icon(
                      icon: const Icon(Icons.skip_next),
                      label: const Text('Pomiń pytanie'),
                      onPressed: ctrl.skipQuestion,
                    ),
                  ]),
                ],
                const SizedBox(height: Gap.m),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.s),
        Row(children: [
          Expanded(
            child: VerdictButton(
              good: true,
              icon: Icons.check_circle,
              label: 'Dobra',
              onPressed: () => ctrl.answer(true),
            ),
          ),
          const SizedBox(width: Gap.m),
          Expanded(
            child: VerdictButton(
              good: false,
              icon: Icons.cancel,
              label: 'Zła',
              onPressed: () => ctrl.answer(false),
            ),
          ),
        ]),
      ],
    );
  }
}

/// Countdown ring that remembers the largest value seen for this question
/// (the controller only exposes the seconds left) to draw the arc.
class _TimerRing extends StatefulWidget {
  final int serial;
  final int remaining;
  const _TimerRing({required this.serial, required this.remaining});

  @override
  State<_TimerRing> createState() => _TimerRingState();
}

class _TimerRingState extends State<_TimerRing> {
  late int _max = widget.remaining;

  @override
  void didUpdateWidget(_TimerRing old) {
    super.didUpdateWidget(old);
    if (old.serial != widget.serial) {
      _max = widget.remaining;
    } else if (widget.remaining > _max) {
      _max = widget.remaining;
    }
  }

  @override
  Widget build(BuildContext context) =>
      CountdownRing(remaining: widget.remaining, total: _max, size: 82, caption: 's');
}
