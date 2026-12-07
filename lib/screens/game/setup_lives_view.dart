// ===============================
//  file: lib/screens/setup_lives_step.dart
// ===============================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/game_contoller.dart';
import '../../models/caregory_result.dart';
import '../../repositories/question_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/studio.dart';
import '../category_screen.dart';

// First wizard‑like step where the user selects the number of lives and may
// open the category picker or stats / hiscore.
class SetupLivesView extends StatefulWidget {
  final GameController ctrl;
  const SetupLivesView({super.key, required this.ctrl});

  @override
  State<SetupLivesView> createState() => _SetupLivesStepState();
}

class _SetupLivesStepState extends State<SetupLivesView> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    final ctrl = context.read<GameController>();
    _c = TextEditingController(text: ctrl.lives.toString());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _openCategory() async {
    final repo = context.read<QuestionRepository>();
    final res = await Navigator.push<CategoryResult>(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryScreen(
          allCategories: repo.allCategories,
          initialSelection: repo.selectedCategories,
          includeAI: repo.includeAI,
          counts: repo.categoryCounts,
        ),
      ),
    );

    if (res != null) {
      repo.applyCategorySelection(res.sel, res.ai);
    }
  }

  @override
  Widget build(BuildContext context) {
    // listen to repository to repaint counts once loaded / filtered
    final repo = context.watch<QuestionRepository>();
    final ctrl = context.watch<GameController>();
    final t = Theme.of(context);

    void goNext(int lives) {
      ctrl.setLives(lives, syncExisting: true);
      if (ctrl.players.isEmpty) ctrl.addEmptyPlayer();
      ctrl.setPhase(GamePhase.setupPlayers);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: Gap.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Hero(),
                const SizedBox(height: Gap.xl),
                // question pool status
                Center(
                  child: repo.isReady
                      ? Pill(
                          'Załadowano ${repo.availableCount} pytań (użytych ${repo.recentCount})',
                          icon: Icons.quiz_outlined,
                          color: t.colorScheme.onSurfaceVariant)
                      : const Pill('Ładowanie pytań…',
                          icon: Icons.hourglass_top),
                ),
                const SizedBox(height: Gap.l),
                Row(
                  children: [
                    if (repo.isReady) ...[
                      Expanded(
                        child: _TileButton(
                          icon: Icons.category_outlined,
                          label: 'Kategorie',
                          onTap: _openCategory,
                        ),
                      ),
                      const SizedBox(width: Gap.m),
                    ],
                    Expanded(
                      child: _TileButton(
                        icon: Icons.emoji_events_outlined,
                        label: 'Hiscore',
                        onTap: () => Navigator.pushNamed(context, '/hiscore'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.l),
                StudioCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Wybierz liczbę szans:',
                          style: t.textTheme.titleMedium),
                      const SizedBox(height: Gap.m),
                      TextField(
                        controller: _c,
                        enabled: !ctrl.tournament,
                        keyboardType: TextInputType.number,
                        style: t.textTheme.headlineSmall,
                        decoration: const InputDecoration(hintText: 'np. 3'),
                        onChanged: (v) {
                          final n = int.tryParse(v);
                          if (n != null) ctrl.setLives(n);
                        },
                      ),
                      if (!ctrl.tournament) ...[
                        const SizedBox(height: Gap.m),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(
                            5,
                            (i) => _LivesChip(
                              label: '${i + 2}',
                              onTap: () => goNext(i + 2), // buttons 2‑6
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Gap.m),
                StudioCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Gap.l, vertical: Gap.xs),
                  child: Row(
                    children: [
                      Icon(Icons.military_tech_outlined,
                          color: t.colorScheme.primary),
                      const SizedBox(width: Gap.m),
                      Expanded(
                          child:
                              Text('Turniej', style: t.textTheme.titleMedium)),
                      Switch(
                        value: ctrl.tournament,
                        onChanged: (v) {
                          ctrl.setTournament(v); // updates lives too
                          if (v) {
                            _c.text = '3'; // reflect in field
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.s),
        CtaButton(
          icon: Icons.arrow_forward,
          label: 'Dalej',
          expand: true,
          onPressed: () => goNext(int.tryParse(_c.text) ?? ctrl.lives),
        ),
      ],
    );
  }
}

/// "1 z 10" logo lock-up.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.studio;
    return Padding(
      padding: const EdgeInsets.only(top: Gap.s),
      child: Column(
        children: [
          Text('JEDEN Z DZIESIĘCIU',
              style: t.textTheme.labelMedium?.copyWith(
                  letterSpacing: 4,
                  fontWeight: FontWeight.w800,
                  color: t.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Stack(
            alignment: Alignment.center,
            children: [
              if (s.dark)
                Container(
                  width: 300,
                  height: 140,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Palette.gold.withValues(alpha: 0.30),
                        Colors.transparent
                      ],
                    ),
                  ),
                ),
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: s.dark
                      ? const [Color(0xFFFFE690), Color(0xFFFFA81C)]
                      : s.cta,
                ).createShader(r),
                child: Text('1 z 10',
                    style: t.textTheme.displayLarge?.copyWith(
                        fontSize: 64, letterSpacing: -1, color: Colors.white)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TileButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _TileButton(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return StudioCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: Gap.l, horizontal: Gap.m),
      radius: Radii.m,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: t.colorScheme.primary),
          const SizedBox(height: Gap.s),
          Text(label, style: t.textTheme.titleSmall),
        ],
      ),
    );
  }
}

class _LivesChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _LivesChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.studio;
    return Material(
      color: s.cardHigh,
      shape: CircleBorder(
          side: BorderSide(
              color: t.colorScheme.primary.withValues(alpha: 0.7), width: 1.5)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Center(
            child: Text(label,
                style: t.textTheme.titleLarge?.copyWith(
                    color: t.colorScheme.primary, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}
