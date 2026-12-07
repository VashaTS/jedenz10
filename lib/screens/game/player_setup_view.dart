// ===============================
//  file: lib/screens/game/player_setup_view.dart
// ===============================
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../controllers/game_contoller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/nameFIeld.dart';
import '../../widgets/studio.dart';

class PlayerSetupView extends StatefulWidget {
  final GameController ctrl;
  const PlayerSetupView({super.key, required this.ctrl});

  @override
  State<PlayerSetupView> createState() => _PlayerSetupViewState();
}

class _PlayerSetupViewState extends State<PlayerSetupView> {
  final picker = ImagePicker();

  Future<void> _pick(int idx) async {
    final xFile = await picker.pickImage(source: ImageSource.gallery);
    if (xFile == null) return;
    widget.ctrl.updatePlayer(idx, avatar: FileImage(File(xFile.path)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(top: Gap.xs, bottom: Gap.m),
            itemCount: widget.ctrl.players.length,
            separatorBuilder: (_, __) => const SizedBox(height: Gap.m),
            itemBuilder: (_, i) {
              final p = widget.ctrl.players[i];
              return StudioCard(
                key: ValueKey('player_$i'),
                radius: Radii.m,
                padding: const EdgeInsets.fromLTRB(Gap.m, Gap.m, Gap.xs, Gap.m),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Tooltip(
                        message: 'Zmień zdjęcie',
                        child: GestureDetector(
                          onTap: () => _pick(i),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              PlayerAvatar(image: p.icon, radius: 24),
                              Positioned(
                                right: -4,
                                bottom: -4,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: t.colorScheme.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: context.studio.card, width: 2),
                                  ),
                                  child: Icon(Icons.photo_camera, size: 12, color: t.colorScheme.onPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.m),
                    Expanded(
                      child: NameField(
                        key: ValueKey('name_$i'),        // keep state when list rebuilds
                        initial: p.name,
                        label: 'Gracz ${i + 1}',
                        onChanged: (v) => widget.ctrl.updatePlayer(i, name: v),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Usuń tego gracza',
                      icon: const Icon(Icons.delete_outline),
                      color: t.colorScheme.onSurfaceVariant,
                      onPressed: () => widget.ctrl.removePlayer(i),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Row(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.person_add),
              label: const Text('Dodaj gracza'),
              onPressed: widget.ctrl.addEmptyPlayer,
            ),
            const SizedBox(width: Gap.m),
            Expanded(
              child: CtaButton(
                icon: Icons.rocket_launch,
                label: 'Start gry',
                expand: true,
                onPressed: widget.ctrl.startGame,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
