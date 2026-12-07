import 'package:flutter/material.dart';
import 'package:jeden_z_dziesieciu/models/caregory_result.dart';

import '../theme/app_theme.dart';
import '../widgets/studio.dart';

class CategoryScreen extends StatefulWidget {
  final List<String> allCategories;
  final Set<String> initialSelection;
  final Map<String, int> counts;
  final bool includeAI;

  const CategoryScreen({
    super.key,
    required this.allCategories,
    required this.initialSelection,
    required this.counts,
    required this.includeAI,
  });

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  late Set<String> _current;
  late bool _includeAI;

  @override
  void initState() {
    super.initState();
    _current = {...widget.initialSelection};
    _includeAI = widget.includeAI;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return StudioScaffold(
      title: 'Kategorie pytań',
      padding: const EdgeInsets.fromLTRB(Gap.l, Gap.s, Gap.l, 0),
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (val) => setState(() {
            switch (val) {
              case 'all': // Zaznacz wszystko
                _current = {...widget.allCategories};
                break;
              case 'none': // Odznacz wszystko
                _current.clear();
                break;
              case 'invert': // Odwróć
                final allSet = widget.allCategories.toSet();
                _current = allSet.difference(_current).toSet();
            }
          }),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'all',
              child: Text('Zaznacz wszystko'),
            ),
            const PopupMenuItem(
              value: 'none',
              child: Text('Odznacz wszystko'),
            ),
            const PopupMenuItem(
              value: 'invert',
              child: Text('Odwróć zaznaczenie'),
            ),
          ],
        ),
      ],
      body: Column(children: [
        Expanded(
            child: ListView(
          padding: const EdgeInsets.only(bottom: Gap.m),
          children: [
            StudioCard(
              radius: Radii.m,
              padding: const EdgeInsets.symmetric(vertical: Gap.xs),
              child: SwitchListTile(
                title: const Text('Pytania generowane przez 🤖'),
                value: _includeAI,
                onChanged: (v) => setState(() => _includeAI = v),
              ),
            ),
            const SizedBox(height: Gap.m),
            StudioCard(
              radius: Radii.m,
              padding: const EdgeInsets.symmetric(vertical: Gap.xs),
              child: Column(
                children: [
                  for (var i = 0; i < widget.allCategories.length; i++) ...[
                    if (i > 0) const Divider(indent: Gap.l, endIndent: Gap.l),
                    Builder(builder: (context) {
                      final cat = widget.allCategories[i];
                      final checked = _current.contains(cat);
                      return CheckboxListTile(
                        title: Row(
                          children: [
                            Expanded(child: Text(cat)),
                            Text('(${widget.counts[cat] ?? 0})',
                                style: t.textTheme.bodySmall),
                          ],
                        ),
                        value: checked,
                        onChanged: (v) {
                          setState(() {
                            if (v == true) {
                              _current.add(cat);
                            } else {
                              _current.remove(cat);
                            }
                          });
                        },
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],
        )),
        const SizedBox(height: Gap.s),
        CtaButton(
          icon: Icons.check,
          label: 'Użyj',
          expand: true,
          onPressed: () =>
              Navigator.pop(context, CategoryResult(_current, _includeAI)),
        ),
        const SizedBox(height: Gap.l),
      ]),
    );
  }
}
