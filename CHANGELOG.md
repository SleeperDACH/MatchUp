# Änderungen

Patchnotes je Version, jeweils vom vorigen Release bis zur nächsten
Buildnummer. Die Nummer hinter dem `+` teilen sich iOS und Android und zählt
fortlaufend weiter — Play nimmt denselben `versionCode` kein zweites Mal an.

Sortiert nach dem, was sich an der App ändert, nicht nach der Reihenfolge, in
der es entstand. Zwischenstände, die es nie in ein Release geschafft haben,
stehen deshalb nicht drin — wer 1.1.0 benutzt hat, hat sie nie gesehen.

## 1.9.0+16 — 16. Dezember 2026

21 Commits seit 1.8.2+15. Großes Design-Update: **ruhiger, einheitlicher,
weniger Kästen** — dazu ein Draft-Raum für die Rückrunde und Trades für die
ganze Liga.

### Neu

- **Startbildschirm im neuen Look.** Ligen und Tippspiele als einheitliche
  Zeilen mit leisem Farbhauch, darunter direkt dein aktuelles Duell.
  „Mein Wochenende" nach Tagen gegliedert.
- **Fantasy-Übersicht neu:** „Diese Woche" mit Duell, Spieltagspunkten
  und den Bundesliga-Spielen, darunter leise die Saison. Die
  Spieltagspunkte bleiben stehen, bis 24 Stunden vor dem nächsten
  Spieltag.
- **Tippspiel-Übersicht neu:** „Diese Woche" oben, die ganze Tabelle offen,
  Bonustipps, Prognosen und Chat unten.
- **Draft-Raum für die Rückrunde:** Schon in der Hinrunde Warteschlange
  vorbereiten. Spieler nach Gesamtpunkten der laufenden Saison sortiert,
  mit Punkten und Ø, Spielerprofil per Tipp.
- **Trades für die ganze Liga:** Angenommene Trades stehen als Karte im
  Liga-Chat, mit Spielern und Picks. Die ganze Liga bekommt eine kurze
  Mitteilung.
- **Chat im neuen Stil:** schräge Nachrichtenblasen, Nachrichten gruppiert,
  Profilbild antippen öffnet das Team des Mitglieds. Trade-Angebote und
  Liga-Einladungen als schräge Karten.
- **Spielerkarten schräg** im MatchUp, Kader und überall, wo Spieler stehen.
- **S11, Bank oder X** in der Punktebox vor Anpfiff, sobald die Aufstellung
  gemeldet ist.
- **Ausfälle im Spielerprofil:** was ein Spieler hatte und warum er wieder
  fit ist.

### Verbessert

- Einheitliche Abstände und Ecken, ruhigere Abschnittsköpfe, kursiv nur
  noch für Überschriften.
- Kürzere Mitteilungen: oben die Liga, darunter die Nachricht
  (Trade, Wochenrückblick, Tipp-Erinnerung).
- Auto-Pick wählt nach derselben Reihenfolge wie der Draft-Raum.

### Behoben

- Roter Punkt am Liga-Chat verschwindet nach dem Lesen.
- Startelf-Spieler zeigten nach Anpfiff das Bank-Zeichen.
- Zwei Trades eines Managers zur selben Zeit fehlten im Chat und in den
  Transfers.

## 1.8.2+15 — 26. November 2026

11 Commits seit 1.8.1+13. Kleines Update: **Länderspiele**, ein
aufgeräumtes **Tippspiel** mit **Spieltagswertung** und **Live-Spieler im
MatchUp** auf einen Blick. (Build 14 wurde zurückgezogen und hat die Nutzer
nie erreicht; sein Inhalt steckt vollständig in 15.)

### Neu

- **Spieltag in der Tippspiel-Übersicht.** Die Punkte aller Mitspieler am
  aktuellen Spieltag, Bester oben. 24 Stunden vor dem nächsten Spieltag
  geht es wieder bei null los.
- **Länderspiele.** Deutschland im Live-Tab mit Aufstellungen, Ereignissen
  und Statistiken. Unter *Favoriten › Nationalmannschaften* lässt sich
  Deutschland auswählen, dann stehen die Spiele auch auf dem Homescreen.
- **Live im MatchUp.** Spieler, deren Spiel gerade läuft, bekommen einen
  roten Schimmer, die Spielminute und eine Spieluhr am unteren Rand.
- **Tippspiel neu sortiert.** Reiter Übersicht, Tippen, Tabelle und Duelle;
  oben eine kompakte „Als nächstes"-Karte mit Fortschritt („2 von 5
  getippt"). Einladen sitzt jetzt im Zahnrad.

### Verbessert

- **Tipp-Tabelle** moderner: eigene Zeile hervorgehoben, Punkte als
  Plaketten, laufende Spiele rot — alle Tipps aller Mitspieler bleiben
  sichtbar.
- **Kopfkarte in der Pause** zeigt das nächste Spiel statt nichts.
- **Tor-Mitteilungen** nennen den richtigen Torschützen; ist er schon
  bekannt, kommt die Meldung sofort, sonst nach höchstens einer Minute.
- **Trikotfarben für Nationalteams** in den Aufstellungen.
- **Frauen-Bundesliga:** Tabellenzonen für Champions League und Abstieg.
- **Große Tippspiele** laden schnell: Die Tabelle des Globalen Tippspiels
  kommt vom Server, die App holt nur die Spitze und die Plätze um dich.
- **Tipp-Erinnerung** gilt für alle Wettbewerbe einer Runde, nicht nur den
  ersten.
- **Fantasy:** Spieler, die aus der zweiten Mannschaft oder U19 bei den
  Profis im Kader stehen, sind jetzt auch im Spielerpool.

### Behoben

- Weißes Leuchten unten an der Navigationsleiste.
- Länderspiele ab Oktober: Die Kopfkarte findet auch die Spiele des
  nächsten Jahres.
- In Runden mit sehr vielen Mitspielern fehlten Tipps (Grenze von 1000
  Zeilen je Abfrage).
- Lange Namen in der Kopfkarte brachen mitten im Wort um
  („DEUTSCHLAN / D").

## 1.8.1+13 — 4. November 2026

23 Commits seit 1.8.0+12. Der Schwerpunkt: **leichterer Einstieg** —
reinschauen ohne Konto, Lieblingsvereine beim ersten Start, Liga anlegen in
Schritten, Freunde per Link einladen —, dazu ein **Tippspiel für alle**, der
**helle Modus** und deutlich zuverlässigere **Live-Meldungen**.

### Neu

- **Heller Modus.** Unter *Profil › Darstellung*. Dunkel bleibt Standard.
- **Globales Tippspiel.** Ein Tippspiel für alle MatchUp-Nutzer zur
  1. Bundesliga, mit fester Wertung (exakt 4, Tordifferenz 3, Sieger 2).
  Auf dem Homescreen unter *Für alle* — ein Tipp auf *Mitspielen* genügt.
- **Freunde einladen per Link.** Über WhatsApp und Co., aus jeder Liga und
  jedem Tippspiel und oben auf dem Homescreen. Der Link öffnet die App und
  fragt, ob man beitreten will.
- **Erst mal reinschauen.** Ohne Konto ist der Live-Tab voll nutzbar.
- **Erster Start.** Neue Nutzer wählen zuerst ihre Lieblingsvereine, danach
  fragt die App, ob sie bei Toren und vor dem Tippen Bescheid geben darf.
- **Liga und Tippspiel anlegen in Schritten.** Fantasy in vier Schritten
  (Liga, Draft, Saison, Mitspieler), Tippspiel in drei. Zeit je Pick,
  Runden, Reihenfolge und Playoffs gibt es jetzt schon beim Anlegen, und
  das ligainterne Tippspiel lässt sich gleich mit einrichten.
- **Vereins-Limit.** Höchstens so viele Spieler desselben Vereins pro Kader
  — beim Anlegen und in den Liga-Einstellungen.
- **Bilanz statt Punkte.** Ist *Unentschieden* aus, zählen nur Siege und
  Niederlagen, und die Tabelle steht nach Bilanz („5-2") wie in der NFL.
- **Glossar** im Profil, alphabetisch und mit Suche, dazu kurze Erklärungen
  hinter den Fragezeichen.
- **Form auf der Tippkarte.** Die letzten fünf Spiele beider Teams (S/U/N);
  ein Tipp aufs Team zeigt Spielplan und Tabelle.
- **Englische Woche.** Spiele unter der Woche (Pokal, Nachholspiele) stehen
  auf dem Homescreen, bis Freitag *Mein Wochenende* übernimmt.
- **„❌ VAR"**: Wird ein Tor zurückgenommen, kommt eine eigene Meldung.

### Geändert

- **Live-Meldungen** kommen schneller (Abgleich alle 10 Sekunden) und kürzer:
  „⚽ Dortmund (34. Bellingham)", darunter der Stand mit Kurznamen.
- **Tipp-Erinnerung** einmal je Anstoß für alle Tippspiele zusammen:
  „Noch nicht getippt (5 Spiele, 15:30)".
- **Anmeldeschirm**: Umschalter *Registrieren / Anmelden*, „Weiter mit
  Google / Apple".
- **Spielernamen** in Versalien und kursiv, beim vollen Namen der Nachname
  groß; im MatchUp und Kader ohne H/A. Die Leiste in den Ligen ist kursiv.
- **Punkte** weiß, nur Minuspunkte rot. Nach dem Spieltag zeigt der
  MatchUp-Kasten nur noch das Ergebnis.
- **Draft**: Ein Satz sagt, dass kein gemeinsamer Termin nötig ist. Eine neue
  Liga erklärt, was als Nächstes kommt.
- **News-Bilder** in voller Auflösung.
- **Vereinsnamen überall gleich**: ein Wort je Verein, in Versalien und
  kursiv — im Live-Tab, im Tippspiel, auf den Vereinsseiten, in Tabellen und
  Spielplänen. Das Datum oben im Live-Tab steht genauso.
- **Heller Modus**: Im MatchUp-Kasten sind Namen, Platz und Bilanz wieder
  gut lesbar — die Linien des Stadions stehen dort nur noch angedeutet.
- **App-Name** unter Android jetzt „MatchUp".

### Behoben

- Die Anpfiff-Meldung kam bei gleichzeitigem Anstoß mehrfach.
- Ein Tor kam doppelt, wenn die Datenquelle es neu anlegte, und nach einem
  VAR-Entscheid fehlte das nächste Tor.
- Wer eine Fantasy-Liga verließ, bekam weiter Tipp-Erinnerungen ihres
  Tippspiels.
- Auto-Pick aus einem früheren Draft galt im nächsten weiter.
- Nach dem Löschen des Kontos blieb der Bildschirm schwarz.
- Ausfälle: Steht ein Spieler im offiziellen Kader, gilt seine Verletzung
  als beendet; ein Fehler der Quelle löscht keine Ausfälle mehr.

## 1.8.0+12 — 21. Oktober 2026

15 Commits seit 1.7.1+11. Der Schwerpunkt: **Reset zur Winterpause** — eine
zweite Saisonhälfte mit neuem Draft, und Picks dafür, die man schon in der
Hinrunde handeln kann. Dazu ein deutlich ruhigeres Design in der ganzen App.

### Neu

- **Reset zur Winterpause.** Ligaeinstellung unter *Draft*. Am 24.12. werden
  alle Kader geleert, die Tabelle bleibt. Danach startet der Admin den
  Reset-Draft im Snake — der Tabellenletzte pickt zuerst.
- **Picks für den Reset-Draft handeln.** Während der Hinrunde lassen sich
  die eigenen Picks tauschen — gegen Picks, gegen Spieler oder gemischt. Im
  Trade-Schirm stehen sie unter den Spielern, im Kader unter der Bank.
  Gehandelt wird der Pick eines Teams („Runde 1 · Big Bang"), nicht eine
  feste Nummer: Steigt das Team in der Tabelle, wandert der Pick mit. Bis
  zum Reset steht die Nummer deshalb als „aktuell 1.01" dabei. Das
  **Draft-Board** auf der Übersicht zeigt, wo du nach der aktuellen Tabelle
  stündest, und wem gehandelte Picks jetzt gehören.
- **Nach jedem Draft steht eine Elf.** Wer nichts macht, spielt mit seinen
  ersten Picks in einer 4-3-3. Was du selbst aufstellst, gilt immer. Endet
  der Draft mitten im Spieltag, zählt die Elf ab dem nächsten.
- **Aufstellen per Ziehen, auch über Positionen.** Spieler kurz halten und
  auf einen Platz ziehen. Ein Mittelfeldspieler auf einen Sturmplatz macht
  aus 3-4-3 ein 3-5-2 — die Formation passt sich an.
- **Unentschieden bei knappem Ausgang.** Je Liga einstellbar (5 bis 50
  Punkte Abstand, Standard 10).
- **Spieler-Bereich** statt Free Agency, mit den Reitern *Verfügbar* und
  *Leaders*.
- **Kaderbewegungen, Waiver und Trades als Karten im Liga-Chat.**
- **Der Admin kann den Draft pausieren** und fortsetzen; die Restzeit bleibt
  erhalten.
- **Wochenrückblick mit Push**, sobald der Spieltag umstellt.
- **Live-Benachrichtigungen ohne Favorit** — für einzelne Vereine oder ganze
  Wettbewerbe, über die Glocke im Live-Tab.
- **Tipp-Erinnerung individuell:** beliebige Zeitpunkte vor Anpfiff,
  Standard 2 Stunden und 30 Minuten.
- **Anmeldung mit Google** auf iPhone und Android.
- **Tabellenzonen** in den Ligatabellen (Meister, Europa, Relegation,
  Abstieg).

### Geändert

- **Ruhigeres Design überall:** weniger Kästen, vier Schriftgrößen,
  Überschriften schräg, Farbe nur, wo sie etwas bedeutet.
- **Liga-Reiter in neuer Reihenfolge:** MatchUp · Kader · Übersicht ·
  Tabelle. Die Tabelle zeigt oben alle Duelle des Spieltags.
- **Spielerprofil nach Sleeper** mit Übersicht, Rang und den nächsten
  Gegnern.
- **Draft-Board ohne Farbflächen:** Position als Strich am Rand, oben rechts
  das Vereinswappen, deine eigenen Picks grün umrandet.
- **Trade-Partnerwahl** ohne Positionsfarben, mit Punkteschnitt je Spieler.
- **Einstellungen der Fantasy-Liga** nach Themen geordnet: Liga, Mein Team,
  Draft, Spielregeln.
- **Rückfragen und Eingaben** erscheinen als Blatt von unten statt als
  Kasten in der Mitte.
- **Favoriten-Tab** aufgeräumt; Spiele ohne feste Anstoßzeit zeigen „Zeit
  offen" statt „01:00".
- **Wettbewerbs-Kacheln im Live-Tab** ohne Farbflächen.
- **Kader:** Die Spieler stehen ohne Kasten auf dem Rasen — Wappen,
  darunter Name und eine Zeile mit Heim/Auswärts, Gegner und Ø. Die Bank
  sieht genauso aus; ein verletzter oder gesperrter Spieler hat dort ein
  goldenes bzw. rotes Namensschild.
- Avatar-Emojis werden immer bunt angezeigt.

### Behoben

- **Jedes Gerät zeigt dieselbe Ligatabelle** — vorher konnten nach einem
  Spieltag verschiedene Stände auf verschiedenen Handys stehen.
- Der Aufstellungs-Editor setzt nie mehr selbst einen Spieler in eine Lücke.
- Der Punkteschnitt eines Spielers zählt nur Spiele, in denen er gespielt hat.
- Die Kopfkarte auf dem Startbildschirm zeigt den Live-Stand.
- Ligen mit Kader lassen sich wieder löschen.
- Tipp-Erinnerungen kommen nicht mehr doppelt.

## 1.7.1+11 — 14. Oktober 2026

9 Commits seit 1.7.0+10. Der Schwerpunkt: **Der MatchUp-Tab erzählt das
Duell** — Stand, Hochrechnung und Siegchance auf einen Blick, auch für die
kommenden Wochen.

### Neu

- **MatchUp-Tab neu.** Oben ein Kasten mit beiden Managern, Stand,
  Hochrechnung und Siegchance je Seite sowie Platz, Bilanz und Serie. Die
  Siegchance schärft sich mit jedem Abpfiff.
- **Kommende Spieltage ansehen.** Über der Startelf lässt sich die Woche
  wechseln; künftige Duelle zeigen die Prognose.
- **Mehr auf den Spielerkarten.** Gegner und Anstoß, laufender Stand oder
  Endergebnis, dazu Minuten, Tore, Vorlagen und Karten — und der
  Punkteschnitt, auch auf der Bank.
- **Saison im Managerprofil.** Neuer Reiter mit Bilanz, Platz, Punkteschnitt,
  allen Ergebnissen und dem restlichen Spielplan.
- **Punkteschnitt in der Ligatabelle.**

### Geändert

- **Neue Schrift: Inter** in der ganzen App; „MATCHUP" oben und im
  Ladebildschirm in Großbuchstaben und kursiv.
- **Liga-Reiter** in Großbuchstaben, ohne Symbole.
- **Der Duell-Kasten führt direkt in den MatchUp-Tab**, statt eine eigene
  Detailseite zu öffnen. Ein Tipp auf einen Namen öffnet das Ligaprofil.
- **Live-Stände aktualisieren sich schneller** (alle 10 Sekunden).

### Behoben

- **Falsche Bilanzen** (z. B. 4-0-1 statt 5-0): Die Saisonstatistik wurde
  nach 1000 Einträgen abgeschnitten.
- **Sperren aus anderen Wettbewerben** (z. B. Rot in der Champions League)
  werden nicht mehr als Bundesliga-Sperre angezeigt; Gelb-Rot-Sperren heißen
  jetzt so.
- Ausfallgründe durchgehend auf Deutsch.
- Eigene Chatnachrichten stehen sofort im Verlauf.
- Aufstellungen und Kader laden auch ohne Echtzeit-Verbindung.

## 1.7.0+10 — 7. Oktober 2026

24 Commits seit 1.6.0+9. Der Schwerpunkt: **Die App meldet sich jetzt von
selbst** — mit Push-Benachrichtigungen, die man Sorte für Sorte abschalten
kann. Dazu eine Prognose für die Woche, bevor ein Ball rollt.

### Neu

- **Push-Benachrichtigungen.** Im Profil unter *Benachrichtigungen*, in vier
  Bereichen mit je einem Schalter pro Sorte:
  - **Fantasy** — du bist im Draft am Zug, Trade-Angebote und -Antworten,
    Ergebnis deines Waiver-Antrags, ein aufgestellter Spieler fällt aus,
    Liga-Chat, Beitrittsanfragen an Ligen, die du verwaltest. Ein
    angenommener Trade geht an die ganze Liga, nicht nur an die beiden
    Beteiligten.
  - **Tippspiel** — **drei Stunden vor Anpfiff**, wenn dein Tipp für dieses
    Spiel noch fehlt; wer getippt hat, hört nichts. Dazu Tipprunden-Chat und
    Beitrittsanfragen.
  - **Live** für deine Lieblingsvereine — Anpfiff, jedes Tor, Rote und
    Gelb-Rote Karten, der Stand zur Pause, der Endstand.
  - **Allgemein** — Direktnachrichten und Freundschaftsanfragen.

  Antippen öffnet den passenden Schirm, bei Live-Meldungen das Spiel. Zehn
  Chatnachrichten hintereinander werden zu einer Meldung zusammengefasst, und
  ein Tor, das wegen einer Störung über eine Viertelstunde liegen geblieben
  ist, kommt gar nicht mehr statt verspätet. Wer nichts einstellt, bekommt
  alles — wer Push erlaubt hat, hat die Entscheidung getroffen.
- **Die voraussichtliche Punktzahl deiner Startelf.** Zwischen den
  Spieltagen steht im Kader links neben dem Torwart, was die aufgestellte Elf
  im Schnitt holt. Verletzte und Gesperrte zählen nicht mit, und die Box sagt,
  auf wie vielen Spielern sie beruht („9 von 11"). Läuft der Spieltag, tragen
  die Kacheln echte Punkte und die Schätzung verschwindet.
- **MatchUp: Prognose beider Seiten und die Siegchance.** Vor dem Spieltag
  zeigt die Duellkarte die voraussichtlichen Punkte beider Manager, darunter
  ein Band mit der Gewinnwahrscheinlichkeit — im MatchUp-Tab und auf der
  Liga-Übersicht. Die Chance hängt nicht nur am Vorsprung, sondern daran, wie
  stark die Wochensummen **dieser** Liga schwanken: 30 Punkte sind in einer
  ruhigen Liga fast sicher, in einer wilden kaum mehr als ein Münzwurf. Vor
  dem zweiten gewerteten Spieltag fehlt die Grundlage, dann bleibt das Band
  weg, statt 50:50 zu behaupten.
- **Ausfälle direkt im Kader.** Verletzung und Sperre stehen als Zeichen an
  der Spielerkarte auf dem Rasen und hinter dem Namen auf der Bank — ohne
  Umweg über das Spielerprofil.
- **Vom Namen ins Managerprofil.** Ein Tipp auf den Benutzernamen im MatchUp
  führt ins Ligaprofil des Managers; bisher ging das nur über die Tabelle.

### Geändert

- **Eine Karte je Spieler auf dem Rasen.** Wappen, Name und Positionsfarbe
  stehen in einer Kachel fester Breite, der Tauschknopf sitzt im Kopf der
  Karte. Zwischen den Spieltagen zeigt sie Gegner und Anstoß statt einer
  Punktzahl, die noch nichts misst.
- **Formationen sind nie mehr ausgegraut.** Wer keine fünf Verteidiger hat,
  kann die Fünferkette trotzdem wählen — dann bleibt ein Platz offen.
- **Die Punkte auf der Bank stehen gerade**, rechtsbündig in einer festen
  Spalte. Vorher verrutschten sie je Zeile verschieden weit.
- **Spielerprofil: Tabelle statt Vereinskader.** Der Reiter zeigt jetzt, wo
  der Verein des Spielers steht.
- **Navigationsleiste ohne Umrandung.** Größere weiße Symbole, beschriftet ist
  nur der Reiter, auf dem man steht.
- **Ruhigere Spielplanzeilen.** „Bundesliga 4. Spieltag" stand über jeder
  Anstoßzeit — jetzt einmal; Datum und Uhrzeit treten zurück.

### Entfernt

- **Der Dynasty-Modus.** Neue Ligen sind immer Redraft-Ligen; mit dem Modus
  fallen der U20-Draft und der Saisonwechsel mit übernommenem Kader weg.

### Behoben

- **Spielernamen stimmen überall überein.** Live-Tab und Torjägerliste
  zeigten bei manchen Spielern (etwa Grønbæk, Mokwa) eine andere Schreibweise
  als die Aufstellung.
- **Tore und Eigentore werden richtig gezählt.** Die Statistik der Quelle
  schrieb manchem Spieler ein Tor gut, das ein anderer erzielt hatte, oder
  zählte ein Eigentor doppelt. Tore richten sich jetzt nach den
  Spielereignissen, Eigentore sind ein eigener Wert. Beides wirkt schon seit
  dem 25. September, auch in älteren App-Versionen.

## 1.6.0+9 — 9. September 2026

Zwei Tage nach 1.5.0+8. Der Schwerpunkt liegt auf einer Lücke, die im Betrieb
jede Woche auffiel: **drei bis fünf Tage ohne jede Aufstellung.**

### Neu

- **Die Elf des letzten Spieltags steht, bis die Prognose kommt.** Die
  voraussichtliche Aufstellung gibt die Quelle erst ein bis zwei Tage vor
  Anpfiff heraus — nachgemessen am 08.09. für alle neun Partien des kommenden
  Spieltags: kein einziger Eintrag. Bis dahin steht im Spielerprofil jetzt die
  zuletzt **gemeldete** Startelf des Vereins. Das ist kein Notbehelf: Über die
  Saison 2025/26 gemessen trifft die gekaufte Prognose 77,0 % der echten
  Startelf, „dieselbe Elf wie letzte Woche" 77,1 % — dieselbe Quote, nur Tage
  früher.
- **Ausfälle werden dabei ersetzt.** Verletzte, Gesperrte und Abgewanderte
  weichen dem nominellen Ersatz: gleiche Position, meiste Einsatzminuten
  dieser Saison. Er erbt den Platz im Raster und trägt ein Tauschzeichen am
  Trikot. Gibt es keinen freien Ersatz, bleibt der Platz sichtbar offen statt
  falsch besetzt.
- **Und die Anzeige sagt, was sie ist.** Über dem Feld steht „Elf des N.
  Spieltags", das Urteil heißt „Stand am N. Spieltag in der Startelf" statt
  „voraussichtlich".

### Geändert

- **Die Tabelle hat ein Podest.** Platz 1 steht größer da als 2, 2 größer als
  3, danach eine einheitliche Zeile. Dazu die Medaillenfarbe als Ring um das
  Profilbild und als schmale Kante am linken Rand.
- **Das Playoff-Bracket steht unten.** Es war die erste Zeile des
  Tabellen-Tabs und nahm der Tabelle ihren Anfang.
- **Farbige Rahmen sind weg** — im Aufstellungsbereich, an den Kacheln der
  Liga-Übersicht und an der Liga-Einladung im Chat. Die App fasst Karten
  überall mit derselben Haarlinie; Farbe trägt, was etwas will.

## 1.5.0+8 — 7. September 2026

62 Commits seit 1.4.1+7 (2. September). Der Schwerpunkt liegt auf zwei Dingen,
die im laufenden Betrieb aufgefallen sind: **Ladescreens, wo keine sein
müssten**, und **Ausfälle, die die Quelle nicht meldet**. Dazu ein
überarbeiteter Startbildschirm-Abschnitt und der neue dunkle Grund.

### Neu

- **Mein Wochenende.** Der Abschnitt „Meine Vereine" zeigte den Tag des
  nächsten Spiels und sprang nach dem Abpfiff sofort weiter. Jetzt stehen dort
  **alle** Partien deiner Vereine von Freitag bis Montag 15:00, mit
  Ergebnissen — das Wochenende bleibt stehen, solange man darüber redet. Die
  Kopfkarte oben zeigt den **nächsten Anpfiff**; stoßen zwei deiner Vereine
  gleichzeitig an, entscheidet die Favoritenreihenfolge.
- **Verletzt ausgewechselt zählt als Ausfall.** Die Ausfallliste der Quelle ist
  löchrig: Von neun Spielern, die diese Saison verletzt vom Platz gingen,
  standen **fünf** in keiner Meldung. Die App liest das jetzt aus dem
  Wechsel-Ereignis selbst. Sie behauptet dabei keine Diagnose („Vermutlich
  verletzt · Verletzt ausgewechselt in der 32. Minute"), und der Hinweis
  verschwindet, sobald der Verein den Spieler wieder einplant.
- **Voraussichtliche Rückkehr im Spielerprofil** — als Datum mit grober Spanne
  („Zurück ab 30. September · in etwa 3 Wochen") und, wo der Spielplan es
  hergibt, dem ersten Spieltag danach. Kennt die Quelle kein Datum, steht dort
  **Rückkehr unbekannt**; das ist bei vier von fünf Ausfällen der Fall.
- **Der Spielplan beginnt beim nächsten Spiel.** Favoriten- und Vereinsseite
  öffnen an der Trennstelle; nach oben wischen führt über „Vorherige Spiele
  anzeigen" in die Saison zurück, das jüngste Ergebnis unmittelbar über dem
  nächsten Spiel.
- **Ungelesene Nachrichten sind zu erkennen.** Die Gesprächsliste markiert sie,
  und im Verlauf steht eine Linie „Neue Nachrichten" vor der ersten, die seit
  dem letzten Besuch kam.

### Schneller

- **Dieselbe Frage wird nicht mehr sechsmal gestellt.** Der komplette
  Bundesliga-Spielplan (137 KB) wurde von sechs Stellen unabhängig geholt, drei
  davon nur, um eine einzige Zahl daraus zu rechnen. Fragen, die im selben
  Moment anfallen, teilen sich jetzt eine Verbindung.
- **Ein Ladekreis ersetzt den Inhalt nur, wenn es keinen gibt.** Sechs Schirme
  tauschten ihre Tabelle gegen einen Kreis, sobald irgendetwas nachlud — an
  einem Spieltag alle 30 Sekunden.
- **Geladen wird eine Bewegung früher.** Beim Öffnen eines Schirms laufen alle
  seine Reiter an, nicht nur der sichtbare; der Fantasy-Unterbau wird geholt,
  während der Startbildschirm noch steht.
- **Ein Verbindungsabbruch wirft nichts mehr weg.** Ligen, Mitglieder, Chats
  und Freundschaften holen ihren Stand über eine gewöhnliche Abfrage und
  verbinden sich im Hintergrund neu, statt eine Fehlerkarte zu zeigen.

### Behoben

- **Für sieben Vereine fehlte der Spielplan im Spielerprofil** — Köln,
  Schalke, Mainz, Werder, Union, Elversberg und Paderborn. Kader und Spielplan
  schreiben sie verschieden, und verglichen wurde buchstabengenau.
- **„Keine Spielberechtigung" war keine Sperre.** 17 Spieler standen bis
  Januar als gesperrt da; es ging um die Kaderliste eines europäischen
  Wettbewerbs, nicht um die Bundesliga. Schlimmer noch: Die falsche Sperre
  verdrängte die echte Verletzung — bei Emre Can standen fünf Monate Sperre,
  wo Adduktorenbeschwerden hingehören.
- **Bei zwei Ausfällen gewinnt nicht mehr der Zufall.** Die Quelle schließt
  einen alten Eintrag oft nicht; angezeigt wurde, was zuerst kam. Jetzt: Sperre
  vor Verletzung, und innerhalb derselben Art der jüngere Eintrag.
- **Das MatchUp-Karussell springt nicht mehr zurück**, weder beim Nachladen
  noch beim Reiterwechsel.
- **Wer keinen Torwart im Kader hat, spielt mit zehn** statt gar nicht — und
  die unbesetzte Position wird als solche angezeigt.
- **Die Bilanz zählt erst nach dem Abpfiff** und liest sich Sieg –
  Unentschieden – Niederlage.
- **Die U20-Sperre gilt nur im Dynasty-Modus.** Im Redraft gibt es keinen
  zweiten Draft, also auch nichts zu reservieren.
- **Der Waiver-Knopf veraltet nicht mehr.** Die Free Agency hat eine Uhr und
  wechselt beim Anpfiff selbst auf den Antrag.
- **Aus dem Spielerprofil führt „Traden" auf den normalen Auswahlschirm.**

### Aussehen

- **Der Grund der App ist schwarz**, überall — auch die Startbildschirme des
  Systems. Die Flächenleiter steigt in gleichen Kanälen.
- **Die untere Leiste läuft von Kante zu Kante durch**, dunkles Glas, der
  aktive Reiter trägt die helle Auswahlmarke.
- **Der Live-Tab zerfällt in Anstoßzeiten**: je Uhrzeit ein Kopf, der sagt, was
  der Block gerade tut. Die rote Wäsche über laufenden Zeilen ist weg.
- **Der Rasen ist satter, nicht bunter.** Die Tiefe kommt aus Mähbahn,
  Linienzeichnung und abgedunkelten Ecken, nicht aus mehr Farbe.
- **Richtige Trikots** auf dem Prognosefeld: ein geschlossener Umriss statt
  zusammengesetzter Kästchen.
- **Der News-Feed läuft nach unten und zeigt Titelbilder.** Nur noch Quellen,
  die welche liefern; Kicker und Google bleiben als Notnagel.
- **Im MatchUp stehen die Profilbilder**, nicht Kreise mit Buchstaben. Die Bank
  ist immer sichtbar, die Zeilen sind einzeilig, und die Tauschknöpfe auf dem
  Feld tragen nur noch den Pfeil.
- **Laufende Mannschaften tragen ihre Punkte in der Ligatabelle rot.**

## 1.4.1+7 — 2. September 2026

31 Commits seit 1.4.0+6 (31. August) — ein kleines Update vor dem 2. Spieltag.
Der größte Teil davon sind Dinge, die am ersten Spieltag aufgefallen sind.

### Behoben

- **Ein Drop verschob rückwirkend Punkte.** Wer einen Spieler abgab, der am
  Wochenende schon gespielt hatte, verlor dessen Punkte nachträglich — die
  Aufstellung wurde für den laufenden Spieltag beschnitten. Ab dem Anpfiff
  seines Vereins ist ein Spieler jetzt festgeschrieben: Er bleibt in der Elf
  und punktet weiter für den, der ihn aufgestellt hatte. Beschnittene
  Aufstellungen sind, soweit eindeutig, wiederhergestellt.
- **Die Aufstellung speichert sofort.** Ein Wechsel ging vorher erst nach
  700 ms raus; wer danach den Schirm verließ, verlor ihn. Scheitert das
  Speichern, wird es wiederholt (2, 4, 8, 16, 30 s), und die Fußzeile sagt
  das auch — vorher stand dort „Speichere …", während gar nichts unterwegs
  war.
- **Der Formationswechsel behält dieselbe Elf.** Er füllte die neue Formation
  mit den punktbesten Bankspielern auf und tauschte damit ungefragt Spieler
  aus. Jetzt bleibt, wer steht; wo ein Platz wegfällt, geht der letzte der
  Reihe, und wo einer dazukommt, bleibt die Lücke — genau dort, wo man sie
  füllen will.
- **Alte Sperren sind keine.** Eine Rotsperre aus der vorigen Saison stand am
  Spieler, als gälte sie heute („seit 34 Spielen gesperrt"). Sperren aus einer
  früheren Saison fallen jetzt heraus, Verletzungen bleiben.
- **Sieben Vereine wurden im Waiver nicht erkannt.** Spielplan und Kader
  schreiben dieselben Vereine verschieden („1. FSV Mainz 05" gegen „FSV Mainz
  05"); für sie ließ sich kein Antrag stellen.

### Kader und Transfers

- **Droppen und Traden gehen auch während des Spieltags.** Wer schon spielt,
  bleibt trotzdem in deiner Elf und punktet weiter für dich.
- **Wer die Bundesliga verlässt, verlässt auch den Kader.** Abgewanderte
  Spieler standen weiter im Pool, mit altem Verein an der Karte, holbar in der
  Free Agency und auf einem Kaderplatz, der bis Saisonende null Punkte bringt.
  Sie werden jetzt entfernt; im Transfers-Bereich steht das als „Bundesliga
  verlassen". Offene Anträge und Trade-Angebote auf sie werden aufgeräumt.
- **Von überall ins Profil.** Aus der Aufstellung, aus dem Trade-Schirm und aus
  einem Profil heraus in das nächste — und der Wisch nach unten führt dahin
  zurück, wo man war, statt aus dem Reiter heraus.
- **Im Trade steht, was ein Spieler bringt:** der Punkteschnitt je Spieltag in
  jeder Zeile und die Summe je Seite im Kopf.
- **Unter der voraussichtlichen Aufstellung steht der Rest des Kaders**, mit
  den Minuten aus dem letzten Spiel — die Prognose der Quelle trifft im Schnitt
  drei von vier Namen, und den vierten sieht man so trotzdem.

### Aussehen

- **Neue Schrift: Rajdhani.**
- **Die Kopfkarte steht im Stadion** — das nächste Spiel deines Vereins auf
  beleuchtetem Rasen, mit größeren Wappen.
- **Das Spielfeld im Kader-Tab** ist neu: Flutlicht statt flachem Grün,
  größere Wappen, lesbare Namen, deutlich größere Punktzahlen und ein
  Tauschknopf, der sagt, welchen Platz er tauscht. Steht die Elf fest, sagt
  das ein Band über dem Feld; einzelne gesperrte Spieler tragen ein Schloss.
- **Der Trade-Schirm** zeigt die Spieler als Zeilen statt als Sticker; nichts
  liegt mehr auf dem Wappen.
- **Der Hauptknopf ist hell statt grün.** Grün heißt in dieser App „hier läuft
  etwas" — ein Knopf läuft nicht. Zustimmung („Annehmen") bleibt grün.

## 1.4.0+6 — 31. August 2026

89 Commits seit 1.3.0+5 (26. August) — der erste Build **während** einer
laufenden Saison, und das merkt man ihm an: Vieles davon sind Dinge, die erst
auffielen, als der 1. Spieltag wirklich gespielt wurde.

### Neu

- **Transfers.** Ein eigener Bereich in der Liga-Übersicht und im Kader-Tab:
  auf der einen Seite deine offenen Vorgänge (eingehende Trade-Angebote,
  eigene Waiver-Anträge), auf der anderen die Kaderbewegungen der ganzen Liga.
  Zu- und Abgang stehen als **ein** Vorgang nebeneinander — wer jemanden
  geholt hat, hat meist im selben Zug jemanden abgegeben, und das gehört
  zusammen. Ein Trade steht als eine Box mit beiden Seiten.
- **Die voraussichtliche Aufstellung im Spielerprofil.** Als Formation
  aufgestellt, nicht als Liste, und sie wechselt nach dem letzten Abpfiff auf
  den nächsten Spieltag. Wer nicht in der Elf steht, sieht das sofort.
- **Verletzungen und Sperren.** Ein Symbol an der Spielerkarte, der genaue
  Grund im Profil — in der Free Agency steht er direkt in der Zeile. Einen
  verletzten Spieler zu holen ist der teuerste Fehler dort.
- **Kader-Limits je Position**, einstellbar in den Einstellungen und schon
  beim Erstellen einer Liga. Sie gelten je Position einzeln.
- **Der Waiver hat eine Frist: Montag 15:00.** Ab dem Anpfiff seines Vereins
  liegt ein Spieler auf dem Waiver; montags um 15 Uhr werden alle Anträge nach
  Priorität vergeben. Bei englischen Wochen (Spiele Dienstag *und* Mittwoch)
  Donnerstag 15 Uhr. Dazwischen gilt wieder „first come, first served".
  Gedroppte Spieler außerhalb der Frist liegen 24 Stunden auf dem Waiver.
- **Die Elf der Vorwoche wird übernommen.** Wer nichts tut, startet nicht mehr
  leer in den Spieltag — die letzte gestellte Aufstellung rückt nach, gefiltert
  auf den aktuellen Kader. Vor dem Einbau hatten elf von zwölf Managern für den
  zweiten Spieltag noch gar nichts stehen.
- **Die Free Agency zeigt jetzt alle Spieler**, auch die in fremden Kadern:
  oben die freien, darunter die vergebenen mit dem Team des Besitzers und einem
  Trade-Knopf. Sortiert nach den Punkten der laufenden Saison, die auch in der
  Zeile stehen. Die separate Spielersuche entfällt damit.
- **Eine neue Formation: 4-2-4** — von acht auf neun. (Kurz waren es elf,
  3-3-4 und 3-6-1 sind auf Wunsch wieder raus.) Wie viele davon *du* stellen
  kannst, hängt an deinem Kader: Formationen, für die dir Spieler fehlen,
  stehen gedämpft da und sagen beim Antippen, was fehlt.
- **Das Draft-Board bleibt nach dem Draft erreichbar** — wer nachsehen will,
  wer wen wann gezogen hat, kommt wieder hin.

### Wertung

- **Tore zählen 15 statt 16, Vorlagen 10.** Stürmer waren zu stark.
- **Das Mittelfeld bekommt 4 Punkte für die Null hinten**, und die
  Pass-Schwellen liegen niedriger (30 und 45). Nach Spieltag 1 gemessen liegen
  Abwehr, Mittelfeld und Sturm damit bei 13,7 / 15,0 / 14,4 — vorher war das
  Mittelfeld das Schlusslicht.
- **Torhüter bekommen keinen Einsatzbonus mehr.** Alle achtzehn spielten 90
  Minuten; der Sockel war für sie eine Konstante, die kein Spiel vom anderen
  unterschied, und hob ihren Schnitt auf 27,7. Jetzt 17,7. Schlechte
  Torwart-Tage können damit ins Minus gehen.
- **Genaue Pässe werden bepunktet**, und „abgefangene Bälle" hießen bisher
  fälschlich „Balleroberung" — zwei verschiedene Werte, jetzt beide richtig.
- **Torhüter bekamen ihre Gegentore doppelt gezählt.** Behoben, samt einer
  Nachlese, die Stats nach dem Abpfiff automatisch korrigiert, wenn die Quelle
  nachliefert.

### Behoben

- **Das Karussell im MatchUp-Tab bleibt stehen, wo man ist** — beim
  Runterscrollen, beim Nachladen und beim Wechsel in einen anderen Reiter. Drei
  verschiedene Ursachen, alle drei weg.
- **Die Aufstellung verlor Änderungen** auf vier Wegen (unter anderem beim
  schnellen Zurücktippen und beim Verlassen des Schirms). Alle vier geschlossen.
- **Live-Punkte kamen nicht überall an.** Die Kette vom Sync bis zur Anzeige
  hing an drei Stellen; alle drei angeschlossen.
- **Der Auto-Pick stolperte über die eigene Wertung** und zog gelegentlich
  Unsinn.
- **Eigentore fehlten im Spielverlauf.** Sie sind jetzt drin und als solche
  gekennzeichnet: roter Ball, kein Vorlagengeber, Hinweis „Eigentor".
- **Ein Waiver-Antrag ließ sich für sieben Vereine nicht abschicken** — der
  Spielplan und die Kader schreiben dieselben Vereine verschieden („1. FSV
  Mainz 05" gegen „FSV Mainz 05").
- **Ein 1:1-Tausch scheiterte am Kaderlimit**, obwohl er die Zahl nicht ändert.
- **Konten ohne Profil heilen sich beim nächsten Anmelden.** Wer davon
  betroffen war, stand in Ligen und Chats namenlos da.
- **Beitritte und Draft-Start kommen ohne App-Neustart an.**
- **Ein abgegebener Spieler verschwindet aus der Elf**, statt als Karteileiche
  stehen zu bleiben.
- Punktzahlen mit zwanzig Nachkommastellen (`221.10000000000002`) gibt es
  nirgends mehr.

### Aussehen

Ein Durchgang durch die ganze App, mit drei Regeln, die ab jetzt überall gelten:

- **Eine Kante für alle Karten.** Kein bunter Rand als Schmuck; Tiefe entsteht
  auf dunklem Grund über die Fläche. Farbe trägt eine Karte nur als leiser
  Schimmer aus der Ecke — und nur, wo etwas ansteht.
- **Eine Schriftleiter für die ganze App.** Vorher standen 224 hartkodierte
  Größen in über zwanzig Abstufungen im Code, darunter Halbschritte.
- **Keine grün gestochenen Flächen mehr.** Das Grün steckte in jeder grauen
  Fläche der App und war nirgends beabsichtigt.

Sichtbar wird das unter anderem hier:

- **Punktstände sind lesbarer**: Die Zehntelstelle steht kleiner und leiser
  hinter der Zahl (**128**,4 statt 128,4), und alle Ziffern sind gleich breit,
  damit in einem laufenden Spiel nichts hin und her wandert.
- **Die Reiterleiste der Liga** trägt Symbol *und* Wort bei allen vieren —
  vorher stand an zweiter Stelle ein Logo ohne Beschriftung.
- **Die Liga-Übersicht** führt mit dem Duell, die Zeilen darunter sagen, was
  ansteht („Noch nicht gestellt", „2 Wechsel in der Liga").
- **Der Favoriten-Tab hat einen Kopf**, das Seitenmenü trägt Inhalt statt drei
  Links, und die Spiele im Live-Tab sind größer.
- **Das Tippspiel spricht dieselbe Sprache**: Karten mit einer Haarlinie statt
  Material-Kästen, Tagesüberschriften als Kapitelmarken, und **Spiele mit
  demselben Anpfiff stehen zusammen** — bei fünf Samstagsspielen stand vorher
  fünfmal „15:30" untereinander.
- **Die Tipp-Tabelle glüht nicht mehr.** Vorher trug jeder Punktgewinn
  Markengrün; jetzt nur noch der Volltreffer. Namen brechen nicht mehr ab.

### Kleinkram

- **Kaderbewegungen und Trades stehen nicht mehr im Liga-Chat** — dafür gibt
  es den Transfers-Bereich. 103 automatische Meldungen sind aus dem Verlauf
  genommen; die Gespräche gingen zwischen ihnen unter.
- **Das ligainterne Tippspiel lässt sich wieder ausschalten**, und beide
  Richtungen fragen vorher nach. Vorher schaltete ein Fingertipp sofort ein —
  und die Zeile verschwand danach.
- **Der Aufstellungs-Schirm springt auf den nächsten Spieltag, sobald der
  laufende abgepfiffen ist.** Vorher gab es ein Fenster, in dem man Spieler
  holen, sie aber nirgends hinstellen konnte.
- **Ein Tipp auf den Namen öffnet überall das Spielerprofil**, auch in der Free
  Agency.
- **Jeder Verein hat eine sichtbare Farbe** — bei Dortmund fehlte sie ganz.

## 1.3.0+5 — 26. August 2026

20 Commits seit 1.2.0+4 (22. August). Zwei Schirme sind neu gebaut — der
Startbildschirm bekommt einen Kopf, der Live-Tab wird eine Tafel — und das
Anmelden geht jetzt auch mit Google und Apple.

### Neu

- **Anmeldung mit Google und Apple.** Auf iOS beide nativ (das System zeigt
  seinen eigenen Dialog), auf Android Google nativ und Apple über den
  Browser, im Web beide über den Browser. Wer sich so anmeldet, bekommt
  automatisch ein Profil mit abgeleitetem Namen — sonst stünde man in jeder
  Liga, Tabelle und jedem Chat namenlos da. Der Name ist ein Vorschlag und
  bleibt änderbar. Ein Abbruch ist kein Fehler und zeigt nichts Rotes an.
- **Der Startbildschirm hat einen Kopf: das nächste Spiel deines Vereins.**
  Die Anstoßzeit steht als große Zahl zwischen beiden Wappen, dahinter
  schimmern die Trikotfarben der beiden Vereine — Rot links heißt Bayern, und
  das sieht man, bevor man den Namen gelesen hat. Läuft das Spiel, steht dort
  das Ergebnis; heute anstehende Spiele tragen „HEUTE" in Gold, laufende
  „LIVE" in Rot. Gezeigt wird das Spiel deines **obersten** Favoriten, nicht
  das früheste des Tages: Wer Bayern über Bochum stellt, will an einem Samstag
  mit beiden Bayern oben sehen. Die übrigen Partien desselben Tages stehen
  weiter unter „Meine Vereine".
- **Der Live-Tab ist neu gebaut.** Statt einer Karte je Wettbewerb eine
  durchgehende Tafel: schmale Kopfzeile je Liga, Spiele als Zeilen darunter,
  Namen zur Mitte hin. Oben steht jetzt der gewählte Tag und, wenn etwas
  läuft, wie viele Spiele. **Die Tagesleiste zeigt, wo etwas los ist** — jeder
  Tag mit Spielen hat einen Punkt, rot, wenn dort gerade gespielt wird, und
  Tage ohne Spiele stehen gedimmt. Vorher waren es fünfzehn gleiche Zellen,
  durch die man sich tippen musste.
- **Die Wettbewerbe stehen als fünf Kacheln am unteren Rand** — Wappen,
  Kurzname, alle ohne Wischen sichtbar und direkt antippbar. Vorher fünf
  farbige Textknöpfe in zwei Reihen, die dauerhaft ein Fünftel des Schirms
  belegten.

### Geändert

- **Der Startbildschirm ist ruhiger geworden.** Die Begrüßung war die größte
  und fetteste Schrift der Seite — sie ist eine graue Zeile über der neuen
  Kopfkarte. Die Ligakarten tragen ihre Farbe nur noch als Hauch in der Ecke
  statt als volle Fläche, und die vierte Karte wird am Rand angeschnitten,
  damit man sieht, dass es seitlich weitergeht. Jeder Abschnittskopf hat einen
  schmalen Strich in der Farbe seines Bereichs — vorher standen dort fünf
  gleiche graue Zeilen ohne Takt.
- **Die Karten sagen nicht mehr, was ansteht.** Die Zustandsleiste am unteren
  Rand („Offen", „Draft läuft", „18 Tipps offen") ist auf Wunsch entfernt;
  die Karten sind dadurch deutlich flacher.
- **Die Teilnehmerzahl einer Fantasy-Liga lässt sich wieder ändern** —
  Zahnrad › Regeln & Format › Teilnehmerzahl. Die Seite dafür gab es, sie war
  nur von nirgendwo zu erreichen. Unter die Zahl der bereits beigetretenen
  Teams lässt sie sich nicht setzen.
- **Vorlesehilfen.** 24 Symbolknöpfe hatten keinen Namen und hießen für
  VoiceOver und TalkBack schlicht „Schaltfläche" — auch das Hamburger-Symbol,
  der Favoriten-Stern und das „+" oben rechts. Blätter-Pfeile nennen jetzt ihr
  Ziel („Weiter zu Spieltag 8") statt ihrer Richtung, und bei +/−-Steppern
  trägt die Beschriftung den Wert mit („Exakt getippt: 3").
- **Große Systemschrift.** Bei 1,3-facher Schrift lief der Liganame unten aus
  der Karte. Die Kartenreihen deckeln die Schrift jetzt und wachsen innerhalb
  dessen in der Höhe mit; alles, was längs steht, wächst weiter ungebremst.

### Behoben

- **Die Fantasy-Kader waren monatelang veraltet:** Zugänge fehlten, längst
  abgewanderte Spieler standen weiter im Pool. Der automatische Kader-Abgleich
  war zwar gebaut, aber nie in Betrieb genommen. Jetzt läuft er täglich — beim
  ersten Lauf kamen 68 Spieler dazu und 62 Abgänge raus. Wer gedraftet oder im
  Kader ist, wird dabei nie entfernt.
- **„Tipptest" war als „Tinntest" zu lesen.** Auf zu knappen Karten schnitt
  Flutter die Unterlängen ab — betroffen war jeder Name mit p, g, j, q oder y.
  Ohne Fehlermeldung, weil formal alles passte.
- **Der eigene Tipp auf der Kopfkarte zeigte nur einen von mehreren.** Wer
  dasselbe Spiel in zwei Runden verschieden getippt hatte, sah trotzdem nur
  eine Zahl. (Die Anzeige ist inzwischen ganz von der Kopfkarte gewichen, s. o.)

### Intern

- **Zwei Schirme lassen sich jetzt ansehen, ohne auf den eigenen Account
  angewiesen zu sein.** Homescreen und Live-Tab haben Golden-Vorschauen mit
  gesetzten Zuständen. Der Anlass war handfest: Bei der Abnahme fehlte dem
  Testaccount eine eigenständige Tipprunde, und der Live-Tab zeigte an einem
  spielfreien Mittwoch nur „Keine Spiele an diesem Tag".
- Ein Test misst, dass Kartennamen mindestens eine volle Zeile hoch sind — den
  „Tinntest"-Fehler hätte ein Bild nicht gefangen, er sah ja aus wie ein Wort.
- Die Reihenfolge der Favoriten lag doppelt vor (Favoriten-Tab und
  Homescreen); sie ist zu einer Regel zusammengezogen.
- Design-Canvas für beide Überarbeitungen unter `design/` — Diagnose des
  Ist-Zustands und die verworfenen Richtungen.

## 1.2.0+4 — 22. August 2026

47 Commits seit 1.1.0+3 (11. August). Der Schwerpunkt liegt auf dem, was man
zuerst sieht: Start, Homescreen, Favoriten.

### Neu

- **Animierter Startbildschirm.** Die grüne Markenhälfte fährt von oben ein,
  die rote von unten, sie treffen sich in der Mitte, dann erscheint die
  Wortmarke. Ein Tipp überspringt. Der Schirm bleibt danach stehen, bis der
  Homescreen wirklich geladen ist, statt nach fester Zeit abzublenden — und
  solange gewartet wird, läuft eine Welle aus drei Punkten in den Markenfarben
  von links nach rechts. Vorher stand ein Standbild, an dem nicht zu erkennen
  war, ob geladen wird oder etwas hängt. Bleiben die Daten aus, blendet er
  nach 8 Sekunden trotzdem ab; ein Logo, aus dem man nicht herauskommt, wäre
  schlimmer.
- **„Meine Vereine" auf dem Homescreen.** Zwischen Ligen und News steht das
  nächste Spiel eines favorisierten Vereins — und alle weiteren an demselben
  Tag, denn an einem Pokal-Samstag will man nicht nur den 13:00-Anstoß sehen.
  Jede Zeile trägt das Wettbewerbslogo: am selben Tag stehen Pokal und Liga
  nebeneinander, und Profis und zweite Mannschaft tragen denselben Kurznamen.
- **Jede Karte sagt selbst, was ansteht.** „9 Tipps offen · bis Fr., 20:30"
  steht auf der Karte, die es betrifft, statt in einem Kasten obendrüber, der
  immer nur für eine Runde sprach. Fristen stehen absolut, nicht als
  Countdown — eine Restdauer veraltet auf einer Karte, die minutenlang
  unverändert dasteht. Läuft ein Draft, gewinnt der: seine Uhr tickt in
  Minuten, und die Karte sagt dann auch, ob **du** dran bist.
- **Die Ligakarte zeigt den Tabellenplatz.** „Platz 3 / von 10", Rang 1 in
  Gold. „Kader steht" ist eine Auskunft für genau eine Woche im Jahr; sobald
  die Saison läuft, will man den Platz sehen. Vor dem ersten gewerteten
  Spieltag bleibt es beim Zustandswort — dort stünden sonst alle auf 1, und
  das wäre eine Reihenfolge nach Zufall.
- **„Ligen entdecken" hat einen Knopf „Mit Einladungscode beitreten".** Der
  Schirm listet nur öffentliche Ligen; eine private taucht in keinem
  Suchergebnis auf, egal wie genau man ihren Namen tippt. Wer eingeladen
  wurde, suchte dort vergeblich. Beide Leerzustände nennen den Code jetzt als
  Weg, statt nur „keine Treffer" zu melden.
- **Vereinswappen beim Tippen.** Die Spielzeilen zeigten nur Namen; jetzt
  steht links und rechts das Wappen — dasselbe Zeichen, das Tabelle, Spielplan
  und Torjägerliste schon benutzen.
- **Datenschutzerklärung im Menü**, direkt über dem Impressum.

### Geändert

- **Der Homescreen ist neu aufgeteilt.** Vorher dreimal derselbe Anblick: drei
  gleich aussehende Listen in gleichen Kästen unter gleichen Überschriften.
  Jetzt hat jeder Bereich seine eigene Form — Fantasy sind quer wischbare
  Karten, Tippspiel schlanke Karten, News eine Querleiste. Die Kartenbreite
  ist so gerechnet, dass **genau vier Ligen** ohne Wischen dastehen; ab der
  fünften wird gescrollt. Der Abschnitt mit Inhalt steht oben: Wer nur ein
  Tippspiel hat, sieht nicht mehr zuerst eine leere Ligareihe. Die
  Begrüßungskarte ist zu einer schlanken Zeile geworden, News zeigt drei
  Schlagzeilen statt fünf.
- **Liga- und Tippspiel-Karten tragen den Zustand auf einem Sockel.** Fläche,
  Farbe, Verlauf, Rahmen und Maße bleiben; neu ist die Aufteilung darin. Der
  Zustand sitzt unten in einer abgesetzten Leiste statt hinter einer dünnen
  Trennlinie, der Name führt deutlich vor dem Untertitel, und der freie Platz
  liegt über dem Namen statt unter ihm. Vorher konkurrierten zwei gleich fette
  Zeilen auf einer 88 Punkt breiten Karte.
- **Farben nach Modus, kräftiger als vorher.** Redraft grün, Dynasty rot — die
  beiden Markenfarben statt einer gewürfelten Farbe je Liga, die den
  Homescreen bunt aussehen ließ. Gemischt wird gegen den fast schwarzen
  Seitengrund statt gegen die graue Kartenfläche: Grau frisst die Sättigung,
  dieselbe Markenfarbe sah darüber aus wie stumpfes Salbeigrün. Wer zwei Ligen
  desselben Modus unterscheiden will, gibt einer ein Logo — dessen Farbe
  sticht die Modusfarbe.
- **Die „+"-Karte am Ende der Kartenreihen ist raus.** Sie stand die ganze
  Saison für etwas, das man ein- oder zweimal im Jahr tut — und war bei vier
  Ligen ausgerechnet die angeschnittene fünfte Karte am rechten Rand, also
  genau dort, wo man eine weitere Liga vermutet und wischt. Angelegt und
  beigetreten wird über das „+" oben rechts.
- **Der „+"-Schirm sagt jetzt, was der Unterschied ist.** Vorher zwei
  bildschirmfüllende Fotos mit je einem Wort darauf — hübsch, aber die eine
  Frage an dieser Stelle blieb offen. Jetzt trägt jede Karte eine Zeile
  („Spieler draften, Kader managen, Woche für Woche punkten" / „Ergebnisse
  tippen, Punkte sammeln, Tabelle klettern"), und der Beitreten-Weg ist eine
  eigene Karte statt eines Anhängsels.
- **Erstellen-Formulare und Tipprunden-Einstellungen sehen endlich gleich
  aus.** Dieselben Abschnitte mit leiser Überschrift, der Hauptknopf fest am
  unteren Rand statt am Ende der Liste — beim Tippspiel liegt dazwischen der
  ganze Wertungs-Editor; wer oben den Namen tippte, sah nicht, dass es
  überhaupt weitergeht.
- **Die Tipprunden-Einstellungen sind gruppiert.** Statt zwölf gleich fetter
  Zeilen mit demselben grünen Symbol jetzt fünf Gruppen: Meine Teilnahme,
  Mitglieder, Regeln & Wertung, Erscheinungsbild — und eine rot abgesetzte
  Gefahrenzone. Vorher stand „Löschen" einen Strich unter „Adminrechte
  übergeben".
- **Wettbewerbe wählt man am Wappen.** „Bundesliga" und „2. Bundesliga"
  unterscheiden sich als Text in zwei Zeichen, als Logo sofort.
- **Sichtbarkeit erklärt sich an der Option selbst**, eine Zeile Begründung je
  Wahlmöglichkeit. Vorher standen dort zwei Wörter, und was „öffentlich"
  bedeutet, stand in einem Hinweis darunter, der sich beim Umschalten änderte
  — man musste erst wählen, um zu erfahren, was man wählt.
- **Der Olivstich ist überall weg.** Materials Auswahlelemente färben sich aus
  einer Farbe, die sich aus dem grünen Seed ableitet; heraus kam ein stumpfes
  Oliv, das zu keiner Fläche der App passte. Betraf Umschalter, Filterpillen
  und das Seitenmenü.
- **Die Favoriten-Zeilen schreiben Vereinsnamen aus.** „ENE", „HAN", „ELV"
  sagen ohne Tabellenkontext wenig; die Anstoßzeit steht jetzt zwischen den
  Mannschaften statt am rechten Rand.
- **Torjäger stehen mit Vereinswappen statt Spielerfoto** — der Datenanbieter
  liefert für die unteren Ligen überwiegend keinen Kopf, sondern seinen
  eigenen Platzhalter, und zwar als Bild-Adresse statt als Leerwert. Die Liste
  zeigte deshalb graue Fremd-Silhouetten.

### Behoben

- **Der Live-Tab zeigte 0:0, bevor angepfiffen war.** Über Spielen, die erst
  in ein paar Minuten anfingen, stand ein Ergebnis; jetzt steht dort bis zum
  Anpfiff die Anstoßzeit. Der Datenfeed führt schon vor dem Anstoß ein 0:0,
  und die App fragte nur, ob Zahlen da sind — nicht, ob das Spiel läuft.
- **Damit wertete die Live-Tabelle Spiele, die noch nicht liefen.** Derselbe
  Fehler entschied mit, welche Spiele in die Live-Wertung einfließen: Wer 0:0
  getippt hatte, führte die Tipprunde an, bevor der Ball rollte. Das war der
  ernstere Teil und ist mit derselben Korrektur weg.
- **Die Torjägerliste zeigte Rote Karten statt Tore.** Der Datenanbieter hat
  zwei Nummernkreise für Ereignistypen, und sie überschneiden sich —
  gefiltert wurde auf die Rote Karte. Aufgefallen ist es nur in der 2. Liga,
  weil dort schon gespielt wird; die Bundesliga-Liste war leer und damit
  unauffällig.
- **Abmelden und neu anmelden führte nicht zurück zum Homescreen.** Wer sich
  aus dem geöffneten Profil abmeldete, blieb im Profil stehen, meldete sich
  über dessen Knopf neu an — und landete wieder dort. Sichtbar wurde die App
  erst nach vollständigem Beenden. Der Fehler saß nicht in der Anmeldung,
  sondern im Navigationsstapel; jetzt wird beim Wechsel des Kontos alles
  darüber weggeräumt, egal wo abgemeldet wurde.
- **Ein gelöschter Tipp blieb überall mitgezählt.** Auf der Karte stand weiter
  „Alles getippt". Die Zahl war nicht falsch gerechnet, sie war alt: Der
  Zwischenspeicher wurde beim normalen Speichern nie aufgefrischt. Betroffen
  waren auch Tipp-Tabelle, Duelle-Tab, Platzierungs-Chip und die
  Profil-Bilanz.
- **Ein Verein ließ sich nicht abwählen.** Zwei Favoriten standen mit Wappen
  da, darunter blieb alles leer, und der Stern half nicht — er traf eine
  andere Zeile als die gespeicherte. Zu manchen Favoriten gab es überhaupt
  keinen Stern, weil die Auswahl nur Vereine des aktuellen Spielplans zeigte.
  Und ein dritter Verein tauchte auf dem Homescreen auf, den nie jemand
  favorisiert hatte: Eine alte Kennung kürzte sich zufällig zu der eines
  fremden Klubs. Altlasten dieser Art sind serverseitig entfernt — wer den
  Verein weiter will, setzt den Stern einmal neu.
- **Der Favoriten-Screen verschwieg den einzigen Favoriten.** Die Wappenleiste
  erschien erst ab zwei; bei genau einem nannte der Screen ihn nirgends und
  behauptete darunter, es sei keiner ausgewählt.
- **Leerzustände zeigen den Weg.** „Kein Spielplan verfügbar." war ein nackter
  Satz — wer dort landete, musste selbst darauf kommen, dass oben rechts ein
  Plus wartet. Alle vier Zustände (kein Favorit, keine Spiele, keine News,
  Laden fehlgeschlagen) führen jetzt zur Auswahl; beim Fehler steht „Erneut
  laden" vorn.
- **Der Lüneburger SK Hansa trug das Wappen von Hansa Rostock.** Kein
  Zuordnungsfehler auf unserer Seite: Beim Datenanbieter liegt unter der ID
  des LSK Hansa Byte für Byte dieselbe Datei wie unter Hansa Rostock. Bis der
  Anbieter das korrigiert, holt die App das richtige Wappen aus einer zweiten
  Quelle.
- Lange Namen wurden auf den Karten falsch gekappt („Xcode Xcode" wurde zu
  „Xcode").
- Der gelbe Doppelstrich unter der Wortmarke im Startbildschirm ist weg. Er
  war kein Designfehler, sondern Flutters eingebauter Hinweis auf ein
  fehlendes `Material` — behoben statt übermalt.
- Der Datenschutz-Link lief ins Leere: Unter der alten Adresse fing ein früher
  registrierter Service Worker der Web-Demo jede Anfrage ab und lieferte den
  zwischengespeicherten App-Rumpf aus.

### Intern

- **Android-Release war bisher nicht auslieferbar.** Drei Lücken des
  Flutter-Templates geschlossen: `INTERNET` stand nur im Debug-Manifest (ein
  Release-Build wäre ohne Fehlermeldung nicht an den Server gekommen —
  dieselbe stumme Falle wie beim ersten TestFlight-Build), signiert wurde mit
  dem Debug-Key (ein so signiertes AAB lehnt Play ab), und `android/build/`
  lief in die Versionsverwaltung.
- Store-Assets für Google Play: Symbol, Feature-Grafiken, Screenshots,
  Werbegrafiken.
- Der native Startbildschirm ist absichtlich leer bis auf die
  Hintergrundfarbe — stünde dort das Logo, sähe man es erst fertig, dann
  verschwinden und in der Animation neu einfliegen.
