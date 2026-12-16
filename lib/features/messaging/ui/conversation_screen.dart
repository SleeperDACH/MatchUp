import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/ui/app_avatar.dart';
import '../../../core/ui/league_chat.dart';
import '../../auth/providers.dart';
import '../../fantasy/providers.dart';
import '../../fantasy/ui/trade_screen.dart';
import '../../friends/ui/user_profile_screen.dart';
import '../../tippspiel/providers.dart';
import '../models/direct_message.dart';
import '../providers.dart';
import '../../../app/farben.dart';
import '../../../app/theme.dart';
import '../../../app/typografie.dart';
import '../../../app/widgets/schraege_kante.dart';

/// 1:1-Direktnachrichten mit einem Nutzer. Nutzt das geteilte
/// [LeagueChat]-Widget; die eigenen Nachrichten werden aus dem globalen
/// DM-Stream nach diesem Partner gefiltert. Nachrichten mit verknüpftem
/// Trade-Angebot zeigen eine Aktionskarte (annehmen/ablehnen).
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({
    super.key,
    required this.partnerId,
    required this.partnerName,
  });

  final String partnerId;
  final String partnerName;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  String get partnerId => widget.partnerId;
  String get partnerName => widget.partnerName;

  /// **Der Lesestand von vor dem Öffnen.**
  ///
  /// Der Schirm setzt die Marke beim Aufbau auf *jetzt* — richtig, denn wer
  /// den Verlauf offen hat, liest ihn. Nur waren die ungelesenen Nachrichten
  /// damit verschwunden, bevor man sie sehen konnte: Gemeldet als „ich kann
  /// nicht erkennen, welche gemeint sind". Der alte Stand wird deshalb
  /// **einmal** festgehalten und zieht im Verlauf die Linie „Neue
  /// Nachrichten".
  DateTime? _standVorherGesetzt;
  DateTime? _standVorher;

  @override
  Widget build(BuildContext context) {
    final myId = ref.watch(currentUserProvider)?.id;
    final gemerkt = ref.watch(dmLastReadProvider(partnerId));
    if (_standVorherGesetzt == null) {
      // Erst merken, wenn die Marke aus den Einstellungen geladen ist —
      // sonst hielte man das `null` des ersten Frames fest und die Linie
      // stünde über der allerersten Nachricht des Verlaufs.
      if (gemerkt != null) {
        _standVorher = gemerkt;
        _standVorherGesetzt = gemerkt;
      }
    }
    // Solange der Chat offen ist, gilt er als gelesen (roter Punkt verschwindet).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(dmLastReadProvider(partnerId).notifier)
            .markRead(DateTime.now());
      }
    });
    // Liga-Einladungen dieses Gesprächs (Nachricht-ID → Einladung) für die
    // Beitreten-Karte.
    final invites = <String, DirectMessage>{
      for (final m in ref.watch(directMessagesProvider).valueOrNull ?? const [])
        if ((m.senderId == partnerId || m.recipientId == partnerId) &&
            m.isLeagueInvite)
          m.id: m,
    };
    final messages = ref
        .watch(directMessagesProvider)
        .whenData(
          (all) => [
            for (final m in all)
              if (m.senderId == partnerId || m.recipientId == partnerId)
                ChatMessage(
                  id: m.id,
                  userId: m.senderId,
                  body: m.body,
                  createdAt: m.createdAt,
                  tradeId: m.tradeId,
                ),
          ],
        );

    final partnerAvatars =
        ref.watch(conversationAvatarsProvider).valueOrNull ?? const {};
    final partnerAvatar = partnerAvatars[partnerId];

    return Scaffold(
      appBar: AppBar(
        // Kopf antippen → Profil des Partners (mit „Freund hinzufügen").
        title: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => UserProfileScreen(
                userId: partnerId,
                name: partnerName,
                avatar: partnerAvatar,
                showMessageButton: false,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppAvatar(
                imageUrl: partnerAvatar?.url,
                emoji: partnerAvatar?.emoji,
                colorHex: partnerAvatar?.color,
                fallbackText: partnerName,
                size: 30,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(partnerName, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
      body: LeagueChat(
        neuAb: _standVorher,
        messages: messages,
        names: {partnerId: partnerName},
        avatars: {partnerId: ?partnerAvatar},
        myId: myId,
        hintText: 'Nachricht an $partnerName …',
        emptyText: 'Noch keine Nachrichten.\nSchreib $partnerName als Erster!',
        enableReply: false,
        onSend: (text, _) =>
            ref.read(messagingRepositoryProvider).sendMessage(partnerId, text),
        onRetry: () => ref.invalidate(directMessagesProvider),
        extraBuilder: (context, msg) {
          if (msg.tradeId != null) return TradeCard(tradeId: msg.tradeId!);
          final inv = invites[msg.id];
          if (inv != null) {
            return _LeagueInviteCard(invite: inv, mine: inv.senderId == myId);
          }
          return null;
        },
      ),
    );
  }
}

/// Tippbare Beitreten-Karte für eine Liga-Einladung im Chat.
class _LeagueInviteCard extends ConsumerStatefulWidget {
  const _LeagueInviteCard({required this.invite, required this.mine});

  final DirectMessage invite;
  final bool mine;

  @override
  ConsumerState<_LeagueInviteCard> createState() => _LeagueInviteCardState();
}

class _LeagueInviteCardState extends ConsumerState<_LeagueInviteCard> {
  bool _joining = false;
  bool _joined = false;

  Future<void> _join() async {
    setState(() => _joining = true);
    final messenger = ScaffoldMessenger.of(context);
    final code = widget.invite.inviteCode!;
    // Einladung kann zu einer Fantasy-Liga ODER einer Tipprunde gehören —
    // erst Fantasy versuchen, sonst als Tipprunde beitreten.
    try {
      try {
        await ref.read(fantasyLeagueRepositoryProvider).joinLeague(code);
      } catch (e) {
        if (!e.toString().contains('Ungültiger Einladungscode')) rethrow;
        await ref.read(tipRoundRepositoryProvider).joinRound(code);
        ref.invalidate(myRoundsProvider);
      }
      if (!mounted) return;
      setState(() {
        _joining = false;
        _joined = true;
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('Liga beigetreten 🎉')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _joining = false);
      messenger.showSnackBar(
        SnackBar(content: Text('Beitreten fehlgeschlagen: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final leise = MatchUpColors.gedaempft(!context.istHell);
    const knopfStil = TextStyle(
      fontSize: Schrift.text,
      fontWeight: Schrift.ueberschriftGewicht,
      fontStyle: Schrift.ueberschriftStil,
      letterSpacing: 0.4,
    );
    final Widget action;
    if (widget.mine || _joined) {
      action = Text(
        widget.mine ? 'GESENDET' : 'BEIGETRETEN',
        style: TextStyle(
          fontSize: Schrift.label,
          fontWeight: Schrift.ueberschriftGewicht,
          fontStyle: Schrift.ueberschriftStil,
          color: _joined ? context.farben.gruen : leise,
        ),
      );
    } else {
      action = FilledButton(
        style: FilledButton.styleFrom(
          shape: const SchraegeKante(),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
        ),
        onPressed: _joining ? null : _join,
        child: _joining
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('BEITRETEN', style: knopfStil),
      );
    }
    // **Schräg wie die Chatblasen** (12.12.2026, auf Ansage: „Liga-Einladung
    // auch kursiv"), Titel in schrägen Versalien.
    return Container(
      margin: const EdgeInsets.only(top: 8, left: 4, right: 4),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.82,
      ),
      decoration: ShapeDecoration(
        color: Theme.of(context).cardColor,
        shape: SchraegeKante(
          neigung: 12,
          radius: 6,
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.sports_esports_outlined, color: scheme.primary),
          const SizedBox(width: 8),
          const Flexible(
            child: Text(
              'LIGA-EINLADUNG',
              style: TextStyle(
                fontSize: Schrift.titel,
                fontWeight: Schrift.ueberschriftGewicht,
                fontStyle: Schrift.ueberschriftStil,
              ),
            ),
          ),
          const SizedBox(width: 16),
          action,
        ],
      ),
    );
  }
}
