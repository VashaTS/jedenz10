// ===============================
//  file: lib/screens/highscore_screen.dart
// ===============================
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/highscore_service.dart';   // local storage
import '../models/highscore_entry.dart';
import '../theme/app_theme.dart';
import '../widgets/studio.dart';

class HighscoreScreen extends StatefulWidget {
  const HighscoreScreen({super.key});

  @override
  State<HighscoreScreen> createState() => _HighscoreScreenState();
}

class _HighscoreScreenState extends State<HighscoreScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  /// -1  → tournament bucket
  int _bucket = 3;                 // default: 3 lives
  List<HighscoreEntry> _local  = [];
  List<HighscoreEntry> _online = [];

  bool   _onlineLoading = false;
  String? _onlineError;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _loadAll();
  }

  // ─────────────────────────── loaders ──────────────────────────────

  Future<void> _loadAll() async {
    await Future.wait([_loadLocal(), _loadOnline()]);
  }

  Future<void> _loadLocal() async {
    _local = await HighscoreService.load(_bucket);
    if (mounted) setState(() {});
  }

  Future<void> _loadOnline() async {
    setState(() {
      _onlineLoading = true;
      _onlineError   = null;
    });

    final String docId = _bucket == -1 ? 'T' : _bucket.toString();

    try {
      final qs = await FirebaseFirestore.instance
          .collection('highscore')
          .doc(docId)
          .collection('scores')
          .orderBy('score', descending: true)
          .limit(10)
          .get();

      _online = qs.docs.map((d) {
        final data = d.data();
        return HighscoreEntry(
          data['name']  as String,
          data['score'] as int,
          (data['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
        );
      }).toList();
    } catch (e) {
      _onlineError = 'Błąd pobierania wyników';
    } finally {
      if (mounted) {
        _onlineLoading = false;
        setState(() {});
      }
    }
  }

  // ─────────────────────────── UI ───────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: StudioScaffold(
        title: 'Tablica wyników',
        padding: const EdgeInsets.fromLTRB(Gap.l, Gap.s, Gap.l, 0),
        bottom: const TabBar(
          tabs: [Tab(text: 'Lokalne'), Tab(text: 'Online')],
        ),
        body: Column(
          children: [
            _bucketSelector(),
            Expanded(
              child: TabBarView(
                children: [_buildList(_local), _buildOnlineTab()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Drop-down to choose 1 – 10 lives OR “Turniej”
  Widget _bucketSelector() {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.m),
      child: StudioCard(
        radius: Radii.m,
        padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: Gap.xs),
        child: Row(
          children: [
            Text('Kategoria:', style: t.textTheme.titleSmall),
            const SizedBox(width: Gap.m),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _bucket,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(Radii.m),
                  icon: Icon(Icons.expand_more, color: t.colorScheme.primary),
                  style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.primary, fontWeight: FontWeight.w800),
                  items: [
                    const DropdownMenuItem(value: -1, child: Text('Turniej')),
                    ...List.generate(
                      10,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text('${i + 1} szans'),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _bucket = v);
                    _loadAll();
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(List<HighscoreEntry> data) {
    final t = Theme.of(context);
    final s = context.studio;
    if (data.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.emoji_events_outlined, size: 56, color: t.colorScheme.onSurfaceVariant),
            const SizedBox(height: Gap.m),
            Text('Brak wyników 😔', style: t.textTheme.titleMedium),
          ],
        ),
      );
    }
    final medal = [
      s.gold,
      s.dark ? const Color(0xFFC3CCE6) : const Color(0xFF5F6B9C),
      s.dark ? const Color(0xFFD08A4E) : const Color(0xFF9A5A22),
    ];
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      itemCount: data.length,
      separatorBuilder: (_, __) => const SizedBox(height: Gap.s),
      itemBuilder: (_, i) {
        final e = data[i];
        final top = i < 3;
        final c = top ? medal[i] : t.colorScheme.onSurfaceVariant;
        return StudioCard(
          radius: Radii.m,
          padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.m),
          borderColor: top ? c.withValues(alpha: 0.8) : null,
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.withValues(alpha: top ? 0.2 : 0.0),
                  border: Border.all(color: c.withValues(alpha: top ? 0.9 : 0.4), width: 1.5),
                ),
                child: Text('${i + 1}',
                    style: t.textTheme.titleMedium?.copyWith(color: top ? c : t.colorScheme.onSurface, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: Gap.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 17)),
                    Text('${e.date.day}.${e.date.month}.${e.date.year}', style: t.textTheme.bodySmall),
                  ],
                ),
              ),
              Text('${e.score} pkt',
                  style: t.textTheme.titleMedium?.copyWith(
                      color: top ? c : t.colorScheme.onSurface, fontWeight: FontWeight.w800, fontSize: 18)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOnlineTab() {
    if (_onlineLoading)   return const Center(child: CircularProgressIndicator());
    if (_onlineError != null) return Center(child: Text(_onlineError!));
    return _buildList(_online);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }
}
