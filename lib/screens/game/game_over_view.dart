// ===============================
//  file: lib/screens/game/game_over_view.dart
// ===============================
import 'dart:math';

import 'package:flutter/material.dart';

import '../../controllers/game_contoller.dart';
import '../../models/player.dart';
import '../../theme/app_theme.dart';
import '../../widgets/studio.dart';

class GameOverView extends StatelessWidget {
  final GameController ctrl;
  const GameOverView({super.key, required this.ctrl});

  // ────────────────────────── helpers ──────────────────────────
  List<Player> _tournamentWinners() {
    final alive = ctrl.players.where((p) => p.lives > 0).toList();

    // 1️⃣  At least one life left → last survivor wins
    if (alive.length == 1) return alive;

    // 2️⃣  40-question limit reached → most points wins
    final maxPts = ctrl.players.map((p) => p.points).reduce(max);
    return ctrl.players.where((p) => p.points == maxPts).toList();
  }

  @override
  Widget build(BuildContext context) {
    // ───────────────── winner list ─────────────────
    final List<Player> winners = ctrl.tournament
        ? _tournamentWinners()
        : () {
      final bestCA =
      ctrl.players.map((p) => p.correctAnswers).reduce(max);
      return ctrl.players
          .where((p) => p.correctAnswers == bestCA)
          .toList();
    }();

    // ───────────────── UI ─────────────────────────
    final t = Theme.of(context);
    final s = context.studio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: Gap.m, bottom: Gap.m),
            children: [
              Center(
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: s.cta,
                    ),
                    boxShadow: [BoxShadow(color: s.cta.last.withValues(alpha: 0.45), blurRadius: 36, spreadRadius: 2)],
                  ),
                  child: Icon(Icons.emoji_events, size: 52, color: s.ctaText),
                ),
              ),
              const SizedBox(height: Gap.l),
              Text('Gra zakończona!',
                  textAlign: TextAlign.center,
                  style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: Gap.xl),
              ...ctrl.players.map((p) {
                final win = winners.contains(p);
                return Padding(
                  padding: const EdgeInsets.only(bottom: Gap.m),
                  child: StudioCard(
                    radius: Radii.m,
                    padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: Gap.m),
                    borderColor: win ? s.gold : null,
                    color: win ? Color.alphaBlend(Palette.gold.withValues(alpha: s.dark ? 0.14 : 0.10), s.card) : null,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 32,
                          child: win ? Icon(Icons.emoji_events, color: s.gold, size: 28) : null,
                        ),
                        const SizedBox(width: Gap.s),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.textTheme.titleMedium?.copyWith(
                                      fontWeight: win ? FontWeight.w800 : FontWeight.w600, fontSize: 18)),
                              if (ctrl.tournament)
                                Text('Punktów: ${p.points}', style: t.textTheme.bodySmall),
                            ],
                          ),
                        ),
                        Text('${p.correctAnswers}/${p.answeredCount}',
                            style: t.textTheme.titleLarge?.copyWith(
                                color: win ? s.gold : t.colorScheme.onSurface, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: Gap.s),
        CtaButton(
          icon: Icons.refresh,
          label: 'Zagraj ponownie',
          expand: true,
          onPressed: ctrl.reset,
        ),
      ],
    );
  }
}
