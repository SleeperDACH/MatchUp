import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/league_chat.dart';
import '../../auth/providers.dart';
import '../models/fantasy_models.dart';
import '../models/roster_move.dart';
import '../models/trade.dart';
import '../../../core/models/chat_message.dart';
import '../providers.dart';
import '../../tippspiel/providers.dart' show chatLastReadProvider;
import 'kader_meldung.dart';
import 'manager_profile_screen.dart';
import 'player_profile_sheet.dart';
import 'trade_screen.dart' show TradeCard;

/// Ligainterner Chat einer Fantasy-Liga (nur Mitglieder, Realtime).
/// Nutzt das geteilte [LeagueChat]-Widget; Namen werden über die
/// Managerliste aufgelöst.
/// Präfix der Chat-IDs abgeschlossener Trades.
const tradeMeldungPraefix = 'trade:';

class FantasyChatScreen extends ConsumerStatefulWidget {
  const FantasyChatScreen({super.key, required this.league});

  final FantasyLeague league;

  @override
  ConsumerState<FantasyChatScreen> createState() => _FantasyChatScreenState();
}

class _FantasyChatScreenState extends ConsumerState<FantasyChatScreen> {
  /// Lesemarke **von vor dem Öffnen** — für die Linie „Neue Nachrichten".
  late final DateTime? _neuAb = ref.read(
    chatLastReadProvider(widget.league.id),
  );

  FantasyLeague get league => widget.league;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final nachrichten = ref.watch(fantasyMessagesProvider(league.id));
    // **Kaderbewegungen zwischen den Nachrichten** (17.10.2026) — aus dem
    // Kaderprotokoll, nach Zeit einsortiert. Fehlt das Protokoll noch, steht
    // der Chat ohne sie da, statt zu warten.
    final moves =
        ref.watch(rosterMovesProvider(league.id)).valueOrNull ??
        const <RosterMove>[];
    final meldungen = kaderMeldungen(moves);
    // **Abgeschlossene Trades als Trade-Karte** (16.12.2026, auf Ansage) —
    // zum Zeitpunkt des Annehmens, mit Spielern und Picks. Seit 0176 sieht
    // die ganze Liga angenommene Trades.
    final trades = {
      for (final t
          in ref.watch(leagueTradesProvider(league.id)).valueOrNull ??
              const <TradeOffer>[])
        if (t.status == TradeStatus.accepted)
          '$tradeMeldungPraefix${t.id}': ChatMessage(
            id: '$tradeMeldungPraefix${t.id}',
            userId: null,
            body: '',
            createdAt: t.resolvedAt ?? t.createdAt,
            isSystem: true,
          ),
    };
    final messages = nachrichten.whenData(
      (ms) => [
        ...ms,
        for (final m in meldungen.values) m.nachricht,
        ...trades.values,
      ]..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
    );
    final pool =
        ref.watch(playerPoolProvider).valueOrNull ?? const <FantasyPlayer>[];
    final spieler = {for (final p in pool) p.id: p};
    final clubIcons =
        ref.watch(clubIconsProvider).valueOrNull ?? const <String, String?>{};
    final besitzer = {
      for (final r
          in ref.watch(leagueRosterProvider(league.id)).valueOrNull ??
              const <RosterEntry>[])
        r.playerId: r.managerId,
    };
    final managers =
        ref.watch(fantasyManagersProvider(league.id)).valueOrNull ??
        const <FantasyManager>[];
    final myId = ref.watch(currentUserProvider)?.id;

    // **Offen heißt gelesen** (12.12.2026, gemeldet: „Ich war auf dem
    // Liga-Chat und der rote Punkt ist immer noch da"). Der Fantasy-Chat
    // setzte die Lesemarke nie — nur der Chat im Draft-Raum und der des
    // Tippspiels taten es. Jetzt bis zur jüngsten Nachricht, solange der
    // Schirm offen ist; neue Nachrichten während des Lesens zählen mit.
    final geladen = nachrichten.valueOrNull;
    if (geladen != null && geladen.isNotEmpty) {
      final juengste = geladen
          .map((m) => m.createdAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(chatLastReadProvider(league.id).notifier).markRead(juengste);
        }
      });
    }

    final names = {for (final m in managers) m.userId: m.display};
    final avatars = {
      for (final m in managers)
        m.userId: (
          url: m.avatarUrl,
          emoji: m.avatarEmoji,
          color: m.avatarColor,
        ),
    };

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Column(
          children: [
            const Text('Liga-Chat'),
            Text(
              league.name,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      body: LeagueChat(
        messages: messages,
        names: names,
        avatars: avatars,
        myId: myId,
        neuAb: _neuAb,
        // Bild oder Name antippen → Ligaprofil mit Team und Saison.
        onAutor: (id) => showManagerProfile(
          context,
          league: league,
          managerId: id,
          managerName: names[id] ?? '?',
        ),
        systemBuilder: (context, m) {
          if (trades.containsKey(m.id)) {
            return Padding(
              padding: const EdgeInsets.only(right: 32, top: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TradeCard(
                  tradeId: m.id.substring(tradeMeldungPraefix.length),
                ),
              ),
            );
          }
          final e = meldungen[m.id]?.ereignis;
          if (e == null) return null;
          return KaderMeldung(
            ereignis: e,
            namen: names,
            spieler: spieler,
            clubIcons: clubIcons,
            onSpieler: (p) => showPlayerProfile(
              context,
              league: league,
              player: p,
              clubIcon: clubIcons[p.club],
              isMine: besitzer[p.id] == myId,
            ),
          );
        },
        onSend: (text, replyTo) => ref
            .read(fantasyLeagueRepositoryProvider)
            .sendMessage(league.id, text, replyTo: replyTo),
        onRetry: () => ref.invalidate(fantasyMessagesProvider(league.id)),
      ),
    );
  }
}
