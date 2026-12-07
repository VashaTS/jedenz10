import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../controllers/game_contoller.dart';
import '../models/player.dart';
import '../theme/app_theme.dart';
import 'studio.dart';

/// Player tile on the game board: avatar, name, lives as lights and score.
/// [bgColor] is the accent for this player (progress colour); an eliminated
/// player is shown muted.
class PlayerCard extends StatelessWidget {
  final Player player;
  final VoidCallback? onTap;
  final Color bgColor;

  const PlayerCard({super.key, required this.player, this.onTap, required this.bgColor});

  @override
  Widget build(BuildContext context) {
    final bool isTournament = context.select<GameController, bool>((c) => c.tournament);
    final t = Theme.of(context);
    final s = context.studio;
    final out = player.lives <= 0;
    final accent = out ? t.colorScheme.outline : bgColor;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: out ? 0.62 : 1,
      child: StudioCard(
        onTap: onTap,
        radius: Radii.l,
        padding: const EdgeInsets.fromLTRB(Gap.m, Gap.l, Gap.m, Gap.m),
        borderColor: accent.withValues(alpha: out ? 0.35 : 0.75),
        color: Color.alphaBlend(accent.withValues(alpha: s.dark ? 0.16 : 0.10), s.card),
        shadows: out
            ? const []
            : [BoxShadow(color: accent.withValues(alpha: s.dark ? 0.28 : 0.20), blurRadius: 20, offset: const Offset(0, 6))],
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PlayerAvatar(image: player.icon, radius: 26, ring: accent, dimmed: out),
            const SizedBox(height: Gap.s),
            Text(
              player.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                decoration: out ? TextDecoration.lineThrough : null,
                decorationColor: t.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Gap.s),
            SizedBox(
              height: 18,
              child: out
                  ? Icon(Icons.close_rounded, size: 18, color: t.colorScheme.onSurfaceVariant)
                  : FittedBox(fit: BoxFit.scaleDown, child: LivesPips(lives: player.lives, size: 13)),
            ),
            const SizedBox(height: Gap.s),
            Text(
              isTournament ? 'Pkt: ${player.points}' : 'Odp ${player.correctAnswers} / ${player.answeredCount}',
              style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
