import '../../../app/farben.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/skelett.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/transfer_deal.dart';
import '../providers.dart';
import '../../../app/widgets/segmented_tab_bar.dart';
import '../../../app/widgets/pill_selector.dart';

/// „Transfers": strukturierte, finalisierte Bundesliga-Transfers aus Sportmonks
/// — getrennt nach Zugängen/Abgängen, mit Vereinswappen und Filter nach Verein.
class TransfersScreen extends ConsumerStatefulWidget {
  const TransfersScreen({super.key});

  @override
  ConsumerState<TransfersScreen> createState() => _TransfersScreenState();
}

class _TransfersScreenState extends ConsumerState<TransfersScreen> {
  /// Gewählter Filter-Verein (null = alle).
  String? _club;

  /// Gewählte Liga: 1 = Bundesliga, 2 = 2. Bundesliga.
  int _division = 1;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(doneDealsProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Transfers'),
          bottom: const SegmentedTabBar(
            tabs: [
              Tab(text: 'Zugänge'),
              Tab(text: 'Abgänge'),
            ],
          ),
        ),
        body: async.when(
          loading: () => const Skelett(),
          error: (e, _) => _centered(
            'Transfers konnten nicht geladen '
            'werden.\n$e',
          ),
          data: (deals) {
            // Filter-Vereine der gewählten Liga (Bundesliga-Seite) inkl. Wappen.
            final clubs = <String, String?>{};
            for (final d in deals) {
              if (d.toBundesliga && d.toDivision == _division) {
                clubs[d.toTeam] = d.toLogo;
              }
              if (d.fromBundesliga && d.fromDivision == _division) {
                clubs[d.fromTeam] = d.fromLogo;
              }
            }
            final clubList = clubs.keys.toList()..sort();

            final zugaenge = deals
                .where(
                  (d) =>
                      d.toBundesliga &&
                      d.toDivision == _division &&
                      (_club == null || d.toTeam == _club),
                )
                .toList();
            final abgaenge = deals
                .where(
                  (d) =>
                      d.fromBundesliga &&
                      d.fromDivision == _division &&
                      (_club == null || d.fromTeam == _club),
                )
                .toList();

            return Column(
              children: [
                _DivisionSelector(
                  division: _division,
                  onSelect: (d) => setState(() {
                    _division = d;
                    _club = null; // Vereinsliste wechselt mit der Liga
                  }),
                ),
                _ClubFilterBar(
                  clubs: clubList,
                  logos: clubs,
                  selected: _club,
                  onSelect: (c) => setState(() => _club = c),
                ),
                const Divider(height: 1),
                Expanded(
                  child: TabBarView(
                    children: [
                      _DealList(
                        deals: zugaenge,
                        incoming: true,
                        empty: 'Keine Zugänge für diese Auswahl.',
                      ),
                      _DealList(
                        deals: abgaenge,
                        incoming: false,
                        empty: 'Keine Abgänge für diese Auswahl.',
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _centered(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}

/// Umschalter zwischen 1. und 2. Bundesliga.
class _DivisionSelector extends StatelessWidget {
  const _DivisionSelector({required this.division, required this.onSelect});

  final int division;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      child: PillSelector<int>(
        options: const {1: '1. Bundesliga', 2: '2. Bundesliga'},
        value: division,
        onSelect: onSelect,
      ),
    );
  }
}

/// Vereinswappen (Sportmonks-Logo) mit Fallback-Icon.
class ClubCrest extends StatelessWidget {
  const ClubCrest({super.key, required this.url, this.size = 34});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      Icons.shield_outlined,
      size: size * 0.8,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    if (url == null || url!.isEmpty)
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: fallback),
      );
    return SizedBox(
      width: size,
      height: size,
      child: Image.network(
        url!,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Center(child: fallback),
      ),
    );
  }
}

/// Horizontale Filter-Leiste: „Alle" + je Verein ein Chip mit Wappen.
class _ClubFilterBar extends StatelessWidget {
  const _ClubFilterBar({
    required this.clubs,
    required this.logos,
    required this.selected,
    required this.onSelect,
  });

  final List<String> clubs;
  final Map<String, String?> logos;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        children: [
          PillChip(
            label: 'Alle',
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
          const SizedBox(width: 8),
          // Vereine nur als Wappen; die Auswahl wird durch einen Ring markiert.
          for (final c in clubs) ...[
            GestureDetector(
              onTap: () => onSelect(selected == c ? null : c),
              child: Tooltip(
                message: c,
                child: Container(
                  width: 40,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // Gewählt ist hell, wie jede Auswahl in dieser App.
                    color: selected == c
                        ? context.farben.auswahlFlaeche
                        : Colors.transparent,
                    border: Border.all(
                      color: selected == c
                          ? Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: 0.75)
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClubCrest(url: logos[c], size: 28),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

class _DealList extends ConsumerWidget {
  const _DealList({
    required this.deals,
    required this.incoming,
    required this.empty,
  });

  final List<TransferDeal> deals;
  final bool incoming;
  final String empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (deals.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            empty,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(doneDealsProvider),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: deals.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, indent: 12, endIndent: 12),
        itemBuilder: (context, i) =>
            _DealTile(deal: deals[i], incoming: incoming),
      ),
    );
  }
}

class _DealTile extends StatelessWidget {
  const _DealTile({required this.deal, required this.incoming});

  final TransferDeal deal;
  final bool incoming;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = incoming ? context.farben.gruen : context.farben.rot;
    // Beim Zugang ist das aufnehmende Team der Bundesligist (Wappen links),
    // beim Abgang das abgebende.
    final clubLogo = incoming ? deal.toLogo : deal.fromLogo;
    final otherName = incoming ? deal.fromTeam : deal.toTeam;
    final otherLogo = incoming ? deal.fromLogo : deal.toLogo;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          ClubCrest(url: clubLogo, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deal.player,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      incoming ? Icons.south_west : Icons.north_east,
                      size: 13,
                      color: accent,
                    ),
                    const SizedBox(width: 4),
                    ClubCrest(url: otherLogo, size: 16),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        otherName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                deal.amountLabel,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              if (deal.date != null) ...[
                const SizedBox(height: 2),
                Text(
                  _date(deal.date!),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.';
}
