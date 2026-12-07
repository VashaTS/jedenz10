// lib/screens/about_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_info_service.dart';
import '../theme/app_theme.dart';
import '../widgets/studio.dart';

// ───── helper model ───────────────────────────────────────────
class Contributor {
  final String name;
  final String note;
  final IconData icon;
  const Contributor(this.name, this.note, {this.icon = Icons.person});
}

// hard-coded data for the list
const contributors = <Contributor>[
  Contributor(
    'Kamil Wysocki',
    'Pytania z oryginalnego teleturnieju „1 z 10”',
  ),
  Contributor(
    'Amelia Barczyk',
    'Nowe pytania, kategorie Harry Potter i Star Wars',
  ),
  Contributor(
    'CharGPT o3',
    'Nowe pytania',
    icon: Icons.smart_toy_outlined,   // 🤖
  ),
];

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final version = context.watch<AppInfoService>().version;
    final t = Theme.of(context);
    final s = context.studio;
    return StudioScaffold(
      title: 'O aplikacji / Podziękowania',
      padding: const EdgeInsets.fromLTRB(Gap.l, 0, Gap.l, 0),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxl),
        children: [
          const SizedBox(height: Gap.m),
          Center(
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: s.cta, begin: Alignment.topCenter, end: Alignment.bottomCenter),
                boxShadow: [BoxShadow(color: s.cta.last.withValues(alpha: 0.4), blurRadius: 28)],
              ),
              child: const CircleAvatar(radius: 48, backgroundImage: AssetImage('assets/brand/host.png')),
            ),
          ),
          const SizedBox(height: Gap.l),
          Text(
            'Jeden z Dziesięciu\n© 2025 Szymon Marciniak',
            textAlign: TextAlign.center,
            style: t.textTheme.titleLarge,
          ),
          const SizedBox(height: Gap.s),
          Center(child: Pill('Wersja $version', icon: Icons.tag)),
          const SectionTitle('Współtwórcy pytań:', icon: Icons.groups_outlined),
          StudioCard(
            radius: Radii.m,
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Column(
              children: [
                for (var i = 0; i < contributors.length; i++) ...[
                  if (i > 0) const Divider(indent: Gap.l, endIndent: Gap.l),
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: t.colorScheme.primary.withValues(alpha: 0.16),
                      child: Icon(contributors[i].icon, color: t.colorScheme.primary),
                    ),
                    title: Text(contributors[i].name),
                    subtitle: Text(contributors[i].note),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Gap.m),
          StudioCard(
            radius: Radii.m,
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: ListTile(
              leading: const Icon(Icons.policy_outlined),
              title: const Text('Polityka prywatności'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pushNamed(context, '/privacy'),
            ),
          ),
        ],
      ),
    );
  }
}
