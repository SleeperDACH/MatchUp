import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/league_screen.dart';
import '../../app/match_detail_screen.dart';
import '../fantasy/providers.dart';
import '../fantasy/ui/fantasy_chat_screen.dart';
import '../fantasy/ui/fantasy_league_screen.dart';
import '../messaging/ui/conversation_screen.dart';
import '../tippspiel/providers.dart';
import '../tippspiel/ui/tipp_uebersicht_tab.dart';
import 'push_dienst.dart';

/// Öffnet den Schirm, auf den eine angetippte Benachrichtigung zeigt.
///
/// **Die Benachrichtigung trägt nur Art und ID**, nicht das fertige Objekt:
/// Zwischen dem Versand und dem Antippen können Stunden liegen, und ein
/// mitgeschickter Liganame wäre dann womöglich veraltet. Geholt wird beim
/// Öffnen — über dieselben Repositories, die auch die Liga-Suche benutzt.
///
/// Scheitert das Holen (Liga gelöscht, keine Verbindung), passiert nichts
/// weiter als ein kurzer Hinweis. Eine Benachrichtigung darf keinen roten
/// Schirm auslösen.
Future<void> pushZielOeffnen(
  BuildContext context,
  WidgetRef ref,
  PushZiel ziel,
) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    switch (ziel.art) {
      case 'fantasy':
        final liga = await ref
            .read(fantasyLeagueRepositoryProvider)
            .fetchLeague(ziel.id);
        if (!context.mounted) return;
        final chat = ziel.kategorie == 'liga_chat';
        navigator.push(
          MaterialPageRoute(
            builder: (_) => FantasyLeagueScreen(
              league: liga,
              // Der Wochenrückblick steht oben auf der Übersicht
              // (0141); alles andere öffnet wie gewohnt.
              startReiter: ziel.kategorie == 'wochenrueckblick'
                  ? LigaReiter.uebersicht
                  : null,
            ),
          ),
        );
        // Abgeschlossener Trade (0176): direkt in den Liga-Chat, die Liga
        // liegt darunter — „Zurück" führt in die Liga.
        if (chat) {
          navigator.push(
            MaterialPageRoute(builder: (_) => FantasyChatScreen(league: liga)),
          );
        }

      case 'tipprunde':
        final runde = await ref
            .read(tipRoundRepositoryProvider)
            .fetchRound(ziel.id);
        if (!context.mounted) return;
        // Wie überall beim Einstieg in eine Runde: erst aktivieren (setzt
        // Runde + Wettbewerb zusammen), dann öffnen.
        activateRound(ref, runde);
        navigator.push(
          MaterialPageRoute(
            builder: (_) => LeagueScreen(
              round: runde,
              // Offene Tipps führen auf den Tippen-Reiter, ein Chat öffnet den
              // Liga-Chat über der Übersicht; sonst die Übersicht.
              initialTab: ziel.kategorie == 'tipps'
                  ? TippReiter.tippen
                  : TippReiter.uebersicht,
              chatOeffnen:
                  ziel.kategorie == 'runden_chat' ||
                  ziel.kategorie == 'nachrichten',
            ),
          ),
        );

      case 'spiel':
        // Live-Meldungen tragen die Fixture-ID samt Präfix — genau die, die
        // auch der Live-Tab an die Spieldetails gibt.
        navigator.push(
          MaterialPageRoute(
            builder: (_) => MatchDetailScreen(fixtureId: ziel.id),
          ),
        );

      case 'nachrichten':
        // Der Name des Partners steht nicht in der Benachrichtigung — der
        // Chat-Schirm braucht ihn für seinen Kopf. Eine Zeile aus `profiles`,
        // die ohnehin öffentlich lesbar ist.
        final row = await Supabase.instance.client
            .from('profiles')
            .select('username')
            .eq('id', ziel.id)
            .maybeSingle();
        if (!context.mounted) return;
        navigator.push(
          MaterialPageRoute(
            builder: (_) => ConversationScreen(
              partnerId: ziel.id,
              partnerName: (row?['username'] as String?) ?? 'Nachricht',
            ),
          ),
        );
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Konnte nicht geöffnet werden: $e')),
    );
  }
}
