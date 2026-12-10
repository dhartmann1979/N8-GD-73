<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Änderungen

## 2.1.0 – 10.12.2026 – N8-Optik: Menüs und Hauptanzeige, Zonen und Kanäle im CPS

**Daniel (10.12.):** „… die CPS Software fertigstellen und den Patch flashbar machen, so dass die komplette Optik
übernommen wird.“

- **Menüs im N8-Stil (Optik Stufe 2):** Der Patch merkt sich beim Zeichnen Titel, Menüzeilen und Bildlaufleiste der
  Originalfirmware und setzt daraus eine N8-Liste zusammen: invertierte Kopfleiste mit Titel und Position (z. B.
  „3/8“), zwei Zeilen in der N8-Schrift mit dem Symbol der Originalfirmware, gewählte Zeile invertiert mit runden
  Ecken, schmale gepunktete Bildlaufleiste, überall 1 Punkt Luft. Zeichnet die Originalfirmware danach noch etwas
  (Meldungen), bleibt das Originalbild stehen; ebenso bei chinesischer Menüsprache.
- **Hauptanzeige (Optik Stufe 3):** Zonenname und Frequenz groß und geglättet in der N8-Schrift, darunter keine
  gestrichelte, sondern eine durchgehende Linie; die Symbolzeile der Originalfirmware bleibt. Jede neu gezeichnete
  Zeile wird über eine Prüfsumme abgesichert: Steht dort etwas anderes, zeigt der Patch das Original. Die
  Zonenauswahl erscheint als N8-Liste.
- **Zonen und Kanäle des Original-Codeplugs bearbeiten (CPS, neu):** Nach *Vom Gerät lesen* oder *Datei laden*
  zeigt die App die Zonen (Name, Kanäle) und Kanäle (Name, RX/TX). Bearbeitbar: Namen (8 Zeichen, UTF-16),
  Frequenzen, Kanalbelegung der Zonen; neue Kanäle und Zonen anhängen. Alle übrigen Bytes eines Kanals bleiben wie
  gelesen. Vor dem Schreiben prüft die App die Angaben. CLI: `n8gd73 original inhalt <datei>` (JSON). Aufbau in
  `docs/spec/original-codeplug.md` (im Simulator erschlossen).
- **Simulator:** Testcodeplug mit Zone und Kanal, damit die Hauptanzeige echte Werte zeigt; Vergleichsbilder
  Original/N8 in `docs/screenshots/optik/`.
- N8-Firmware unverändert gegenüber 2.0.0 (nur Versionsnummer).

**Bitte testen:** v1.06 + N8-Optik flashen und durch Hauptanzeige, Menü, Einstellungen und Zonenauswahl blättern.
Wo etwas falsch aussieht: Foto schicken. Und den eigenen Codeplug mit *Vom Gerät lesen* sichern und die Datei
schicken, dann folgen die übrigen Kanalfelder und Kontakte.

<img src="docs/screenshots/optik/vergleich-original-n8.png" width="520" alt="Original v1.06 und mit N8-Optik im Simulator">

## 2.0.0 – 10.12.2026 – N8-Optik für die Originalfirmware, Original-Codeplug im CPS, Simulator

**Daniel (10.12.):** „… die CPS Software fertigstellen und den Patch flashbar machen, so dass die komplette Optik
übernommen wird.“

- **N8-Optik für die Originalfirmware v1.06 (Stufe 1, neu):** Beim Flashen der Originalfirmware wendet die App
  einen kleinen Patch auf **deine eigene** v1.06-Datei an (Schalter *N8-Optik einbauen*, Knopf *Original v1.06 +
  N8-Optik*). Im Repository und im Release steht nur unser Code und eine Liste von Adressen, kein Byte der
  Herstellerfirmware. Enthalten: eigene Display-Schicht als Task (alles, was v1.06 zeichnet, landet erst in einem
  Schattenbild und geht flackerfrei ans Display), N8-Schrift statt der Herstellerschrift, N8-Startlogo statt des
  Startbilds. Funk, Menüs und Bedienung bleiben die der Originalfirmware. Aufbau und Einsprungstellen:
  `docs/optik.md`.
- **Codeplug der Originalfirmware lesen, sichern, schreiben (neu):** App › Grundeinstellungen › *Codeplug der
  Originalfirmware v1.06*, CLI `n8gd73 original info|lesen <datei>|schreiben <datei>`. Das USB-Protokoll der v1.06
  ist erschlossen und beschrieben (`docs/spec/original-codeplug.md`: Rahmen 0x68 … 0x10, 2628 Blöcke zu 53 Byte ab
  Datenflash 0x52C). Jeder Lesevorgang und der Stand vor jedem Schreiben werden automatisch als Datei gesichert.
  Kanäle, Zonen und Kontakte darin bearbeiten folgt.
- **Simulator für die Originalfirmware (neu, `tools/emu`):** v1.06 läuft mit oder ohne Patch auf dem PC – Start,
  Hauptanzeige, Menüs per Tastenskript, Bilder als PNG. Er fand vor dem ersten Gerätetest einen Fehler in der
  Display-Schicht (Bild blieb nach dem ersten Aufbau leer), der in diesem Release behoben ist.
- N8-Firmware unverändert gegenüber 1.9.0 (nur Versionsnummer).

**Bitte testen:** (1) v1.06 + N8-Optik flashen: Startlogo, Schrift, läuft alles wie gewohnt? Rückweg: ohne
Schalter *N8-Optik* flashen. (2) Mit v1.06 (mit oder ohne Optik) *Vom Gerät lesen* und die gesicherte Datei
schicken – damit werden Kanäle/Zonen/Kontakte im CPS bearbeitbar und der Simulator zeigt eine echte Hauptanzeige.

<img src="docs/screenshots/optik/vergleich-original-n8.png" width="520" alt="Original v1.06 und mit N8-Optik im Simulator">

## 1.9.0 – 09.12.2026 – DMR-Senden (im Menü gesperrt, ungetestet)

**Daniel (09.12., Entscheidungskarte):** DMR-Senden einbauen, im Menü gesperrt.

- **DMR-Senden (neu, ungetestet):** Gruppenruf auf AFU-DMR-Simplexkanälen an die Sprechgruppe des Kanals (ohne
  Eintrag TG 9), mit eigener DMR-ID aus dem CPS, Zeitschlitz und Farbcode aus dem Kanal. Das Mikrofon läuft durch den
  Encoder des Codecs aus der Spenderfirmware v1.06 (nur beim Flashen aus der eigenen Datei, nichts davon im Repo).
  Ablauf nach RadioFoundry: 3 Sprachköpfe, Sprachbursts A–F, Abschluss (`docs/dmr.md#senden-ab-190`).
- **Menü › DMR-SENDEN:** zusätzliche Sperre nur für DMR, nach jedem Einschalten AUS und nie gespeichert. Ohne
  *Senden = AN*, *DMR-Senden = AN*, DMR-ID oder Codec gibt es einen Hinweis statt Sendung.
- Freifunk-DMR (PMR446) bleibt nur Empfang.
- **Erster Test nur an einer Dummy-Last.** Offen am Gerät: Mikrofon-Takt (0x3B0 Bit 4), Pegel am Encoder,
  Dauerträger statt Tastung je Burst.

## 1.8.0 – 09.12.2026 – Einstellungen bleiben gespeichert, CTCSS, Kontakte im CPS

**Daniel (09.12.):** alle offenen Punkte fertigstellen.

- **Einstellungen bleiben erhalten:** Lautstärke, Mikrofonstufe, gewählter Kanal, Betriebsart (AFU / Frei FM /
  Frei DMR), Squelch, Licht-Abschaltzeit, Leistung, FM-Ton und Kontrast speichert das Gerät 5 s nach der letzten
  Änderung und beim Ausschalten im Codeplug (Einstellungsblock ab Byte 78, `docs/spec/einstellungsblock.md`).
  Geschrieben wird nur der erste 4-KB-Sektor des Codeplugs, nie während des Sendens.
- **CTCSS beim Senden:** Hat ein Kanal im CPS einen CTCSS-Ton, sendet die Firmware ihn mit (AT1846S wie das
  Original: 0x59 = 0x0992, 0x4A = Ton, 0x4D = 0x5500, 0x4E = 0x2602).
- **Leistung je Kanal:** Die Kanalleistung aus dem CPS ist die Obergrenze für die Menüleistung.
- **CPS › Kontakte & Sprechgruppen (neu):** Kontakte aus CSV einlesen (z. B. radioid.net `user.csv`, Filter nach
  Rufzeichen-Anfang, höchstens 600), Sprechgruppen bearbeiten (höchstens 64). Beides wird mit „Zum Gerät schreiben“
  übertragen und mit „Vom Gerät laden“ zurückgelesen (Block N8K1).
- Tests: `cp_test` prüft Eintragen und Wiederherstellen des Gerätezustands, `codeplug_test` den CSV-Import und N8K1.

## 1.7.0 – 09.12.2026 – Codeplug vom und zum Gerät, Lautstärke feiner und lauter, Mikrofon leiser

**Daniel (09.12., mit 1.6.0):** FM-Ton über den C7000 und die Lautstärke gehen. Das CPS kann den Codeplug aber weder vom
Gerät laden noch zum Gerät schreiben, die Lautstärke ist zu grob und nicht laut genug, das Mikrofon ist immer noch
stark übersteuert.

- **Codeplug per USB (neu):** Im CPS stehen unter *Grundeinstellungen* und *Kanäle* die Knöpfe **Vom Gerät laden** und
  **Zum Gerät schreiben**. Übertragen werden Grundeinstellungen (Betriebsart, Rufzeichen, DMR-ID, Startzeilen,
  Leistung, Squelch, Licht) und bis zu 200 Kanäle (FM/DMR, Farbcode, Zeitschlitz, Sprechgruppe). Das Gerät übernimmt
  den Codeplug sofort und lädt ihn bei jedem Einschalten. Format und USB-Befehle 7–11: `docs/spec/codeplug.md`.
- **Ablage im Datenflash:** oberste 64 KB des Datenflash, mit Besitzmarke. Liegen dort fremde Daten, schreibt die
  Firmware nichts. Unterhalb 1 MB wird nie gelöscht – der Abgleich bleibt unberührt.
- **Kanalliste aus dem CPS** ersetzt die eingebaute AFU-Liste. Gesendet wird weiter nur auf Simplex-Kanälen im
  70-cm-Band, Relaiskanäle sind nur zum Hören. Die Hauptanzeige zeigt jetzt den echten Farbcode (CC0–CC15).
- **Startbild:** Startzeile 1 und 2 aus den Grundeinstellungen.
- **Lautstärke:** 16 statt 8 Stufen, je 3 dB, von −14 dB bis +31 dB am Codec (Original höchstens +22 dB). AT1846S
  0x44 bleibt fest auf dem Höchstwert des Originals, damit jede Stufe gleich groß ist. Vorgabe Stufe 8.
- **Mikrofon:** 10 Stufen statt 6, Vorgabe 3. Die unteren Stufen senken zusätzlich die Vorverstärkung des
  Mikrofoneingangs (0x44 Bits 11:8, Original immer 0xF); Stufen 7–10 entsprechen den Original-Stufen 2–6.
- CPS/CLI-Kern: `Codeplug`, `CodeplugLink` (lesen, schreiben, Datenflash roh lesen); Tests gegen das Abbild der
  Firmware (`firmware/n8/test/cp_test.c`).

## 1.6.0 – 09.12.2026 – DMR-Empfang und FM-Ton nach RadioFoundry

Daniels Vorgabe (09.12.): mit [RadioFoundry](https://github.com/RadioFoundry/RadioFoundry) als Vorlage alles
fertigstellen, ohne weitere Testrunden. RadioFoundry steht unter MIT und passt zur GPL der Firmware; übernommene Teile
sind in `firmware/n8/THIRD_PARTY.md` vermerkt.

- **DMR-Empfang neu (`dmr_hw.c`):** Das Basisband läuft jetzt als Schicht-2-Modem wie bei RadioFoundry, dort an
  mehreren HR_C7000-Funkgeräten gemessen: einmalige Grundeinstellung (u. a. RF_MODE, RF_CONTROL,
  Empfangsverzögerung, Erkennung auch der TDMA-Direktsynchronwörter), jeder Farbcode, Empfangsstart über
  WORK_MODE/LAYER2-Register, Neustart bei Abriss. In jedem Empfangszeitschlitz setzt die Firmware für Schlitze mit
  laufendem Ruf den **Sprachzugriff (0x8040)** – ohne ihn schreibt der Chip keine neue Sprache in den Sprachspeicher.
  Jeder entschlüsselte Burst wird über RX_TYPE_INFO eingeordnet: Sprache (27 Byte) geht an den Decoder, LC-Kopf und
  Ende an die Anzeige, eingebettete LC (Talker Alias, Position) ebenfalls.
- **DMR-Sprache** läuft, solange auf einem Schlitz Sprache kommt (auch ohne gelesenen Kopf), dekodiert mit dem Codec
  aus deiner v1.06 und über den Wiedergabepuffer abgespielt.
- **FM-Ton über den HR_C7000:** Der direkte Weg vom Funkchip zum Verstärker blieb am Gerät stumm. Ab 1.6.0 läuft der
  HR_C7000 bei FM-Kanälen im FM-Betrieb (wie im Original, WORK_MODE Bit 7) und spielt die NF über seinen Codec ab
  (wie RadioFoundry). Damit wirkt auch die Lautstärke über den Codec wie im Original. **Menü › FM-TON** schaltet
  zwischen C7000 (Vorgabe) und ANALOG um. Beim Senden bleibt der Mikrofonweg wie im Original (B18 = 1).
- **DMR-TEST:** RX_TYPE_INFO, LAYER2_STATUS, SPRACHE, IRQ (TX-/RX-Schlitz, Systemliste, Neustarts), LC/Fehler.

## 1.5.1 – 09.12.2026 – FM-Ton: Subton-Auswertung wie im Original

**Daniel (09.12., mit 1.5.0):** INFO zeigt für die Lautstärkestufen 0–8 genau die erwarteten Werte von 0x44
(0700 … 07EE), es kommt aber bei FM gar kein Ton.

- **FM-Empfang:** Nach dem Kanalwechsel richtet das Original bei jedem FM-Empfang noch die Subton-Auswertung des
  AT1846S ein. Für Kanäle ohne Subton schreibt es 0x4A = 0x3480, 0x4D = 5500, **0x3A = 0x40C9**,
  **0x4E = 0x2602**, **0x58 = 0x8404**, 0x5B = 0x1314 und löscht danach Bit 3 von 0x58. Die N8-Firmware ließ das
  weg und behielt 0x3A = 0x40C3 und 0x58 = 0x8405. Vermutung: In diesem Zustand gibt der Chip die NF nur bei
  erkanntem Subton frei. Ab 1.5.1 schreibt die Firmware den Satz wie das Original.
- Die Lautstärke selbst war schon richtig (Rücklesen bestätigt), sie war nur nicht zu hören.

## 1.5.0 – 09.12.2026 – Mikrofon, Kanalwechsel, DMR-Sprache ohne Kopfdaten

**Rückmeldung Daniel (09.12., mit 1.4.2):** FM-Empfang läuft, aber das Mikrofon ist beim Senden stark übersteuert,
die Lautstärke lässt sich nicht anpassen, beim Kanalwechsel rauscht es (beim Original nicht), DMR tut noch nichts.

- **Mikrofon wie im Original abgestimmt:** Vor dem Senden schreibt die Firmware jetzt den vollständigen FM-Sendesatz
  der Originalfirmware in den AT1846S: 0x58 = 0x800D (Sendefilter), 0x0A = 0x7720, 0x44 = 0x0FFF, 0x41 = Stufe aus
  Menü › Mikrofon, 0x59 = Hub, 0x4E = 0x2082 (ohne Subton). Bisher fehlten 0x58, 0x0A und 0x4E – daher die
  Übersteuerung. Stufen und Hub-Werte nachgeprüft (docs/at1846s.md, „Senden“). Erst in eine Dummy-Last testen.
- **Kein Rauschen mehr beim Kanalwechsel:** Lautsprecher zu (B22/B21), dann umstimmen; der AT1846S kommt wie im
  Original mit 0x30 = 0x4026 (NF aus) auf den neuen Kanal. Die Rauschsperre misst danach neu (erste Messung nach
  30 ms, ohne die alten Mittelwerte) und gibt die NF erst bei Signal frei.
- **Lautstärke:** Der Ablauf (Codec 0xDF und AT1846S 0x44 = 0x07xx bei FM) ist Byte für Byte mit dem Original
  verglichen und gleich, auch die Tabellen. Zur Fehlersuche zeigt **INFO** jetzt die Zeile **NF**: den
  zurückgelesenen Wert von 0x44 (Stufe 4 = 0788, Stufe 8 = 07EE) und die Tonquelle (ANALOG/CPU). Ändert sich der
  Wert mit + / −, aber nicht der Ton, liegt die Lautstärke woanders.
- **DMR-Sprache startet auch ohne erkannte Kopfdaten:** Sobald das Basisband Rahmen meldet (Unterbrechungsbits in
  SYS 0x3B0), läuft der Decoder, nicht erst nach einem gelesenen LC; nach 0,4 s ohne Rahmen wieder aus.
- **DMR-TEST** zeigt statt 404/408 die Zeile **SPRACHE**: geholte Bursts / dekodierte Rahmen / davon fehlerhaft.

## 1.4.2 – 09.12.2026 – DMR-Sprache über den Wiedergabepuffer

**Am Gerät bestätigt (Daniel, 09.12. 00:45, mit 1.4.1):** CODEC-TEST zeigt SLOT BEREIT, CHIP 0X7A ANTWORTET,
Echtheitsprüfung beim ersten Durchlauf bestanden (Rückgabe 0, Merker 1, 48 ms), DEKODER 27 ms für 200 ms Sprache
(gut siebenmal schneller als nötig), keine Fehler. Im AUDIO-TEST piept **TON PUFFER A0**, der Tonpuffer
0x16000980 bleibt stumm.

- **Sprache jetzt über den Wiedergabepuffer 0x180000A0** (80 Samples, 10 ms), wie im Original. Das Original füllt
  ihn in Unterbrechung 59 nach; die N8-Firmware läuft ohne Unterbrechungen und beobachtet stattdessen SYS 0x3B0
  Bit 5: ändert es sich von selbst, füllt sie nach und setzt es wieder (wie die Unterbrechung des Originals).
  Ändert es sich nie, füllt sie nach eigener Uhr alle 10 ms nach.
- **AUDIO-TEST, TON TAKT A0** (ersetzt TON FIFO 980): 440 Hz laufend nachgefüllt. Sauberer Ton = Takt stimmt,
  Knacken = Nachfüllen im falschen Moment. Die Zeile zeigt „AN HW“ (Takt aus der Hardware) oder „AN UHR“
  (eigene Uhr).
- Die DMR-Abfrage quittiert Bit 5 von SYS 0x3B0 nicht mehr mit (gehört der Wiedergabe).

## 1.4.1 – 09.12.2026 – Fehlersuche Codec-Slot „FALSCH“

Daniels Foto vom CODEC-TEST (Firmware 1.3.1): SLOT V1.06 **FALSCH**, Kopf „N8CODEC1“ an 0x3022000 ist da, aber die
Prüfung schlägt fehl. Am PC gegengeprüft: Der Slot, den die App aus v1.06 baut, ist richtig (Kopf, beide CRC-32).
Also kommt im Flash des Geräts etwas anderes an. Um die Stelle zu finden:

- **App:** hängt hinter den Codec eine Liste mit der CRC-32 jedes 1-KB-Blocks (91 Blöcke, „N8BLK1“). Der Slot
  bleibt sonst gleich, ältere Firmware stört die Liste nicht.
- **CODEC-TEST bei FALSCH:** zeigt jetzt den **Grund** (KOPF / CRC CODE / CRC TABELLEN), die im Gerät gerechnete
  CRC des Codes und den **ersten schlechten Block** samt Zahl der schlechten Blöcke (z. B. „17/91 X75“). Ein
  einzelner Block deutet auf einen Schreibfehler, alle Blöcke ab einer Stelle auf eine Verschiebung (doppelt oder
  gar nicht geschriebenes Paket beim Flashen).
- **Bitte:** App auf 1.4.1 aktualisieren, Firmware neu flashen, CODEC-TEST fotografieren.

## 1.4.0 – 08.12.2026 – DMR-Sprache mit dem Codec aus v1.06

Daniel: „Reste auch alles abarbeiten“. Erster großer Rest: die Dekodierkette für DMR-Sprache. Alles in der
Originalfirmware nachgesehen und in eigenen Worten in docs/codec.md (Abschnitt „Dekodieren in der N8-Firmware“)
beschrieben; kein Byte des Codecs im Repository.

- **DMR-Sprache abspielen (neu, am Gerät noch zu bestätigen):** Während eines DMR-Rufs holt die Firmware jeden
  Sprachburst (27 Byte = drei AMBE-Rahmen) aus dem Sprachpuffer des HR_C7000 (0x16000960), dekodiert jeden
  Rahmen mit dem Codec aus der Spenderfirmware (Fehlerkorrektur → Parameter → Synthese von 2 × 80 Samples) und
  gibt die Samples über den Tonpuffer aus. Tonquelle B18 steht dabei auf „Prozessor“, die Lautstärke regelt nur
  den Codec-Pegel (wie im Original). Die Echtheitsprüfung des Codecs läuft beim ersten Ruf, nicht beim Einschalten.
- **CODEC-TEST, neue Zeile DEKODER:** dekodiert zehnmal einen DMR-Stille-Rahmen (200 ms Sprache) und zeigt Zeit,
  Fehlerzahl und Spitzenwert. So lässt sich ohne Funksignal prüfen, ob der Decoder läuft und schnell genug ist
  (Zeit unter 200 ms).
- **AUDIO-TEST:** Der Mikrofon-Schalter ist durch **TON PUFFER A0** ersetzt: 1 kHz fest im Wiedergabepuffer
  0x180000A0 (Weg des Originals für DMR-Sprache), daneben **TON FIFO 980** über den Tonpuffer (Weg des Originals
  für Pieptöne). Beide schalten den Lautsprecher selbst ein. **Bitte melden, welcher der beiden Töne zu hören ist**
  – davon hängt ab, über welchen Weg die Sprache endgültig läuft.
- Neue Module voice.c (Sprachweg) und Decoder in codec.c; docs/firmware.md, docs/dmr.md und Handbuch ergänzt.
- **Noch offen:** Einstellungen dauerhaft speichern (braucht Schreiben in den Datenflash; erst, wenn das Lesen des
  Abgleichs am Gerät bestätigt ist – INFO „ABGLEICH OK“), DMR-Senden (Kodieren + Basisband, nur nach Freigabe in
  eine Dummy-Last).

## 1.3.1 – 08.12.2026 – FM-Ton, Rauschsperre und Codec-Spender

Daniels Rückmeldung zu 1.3.0: Codec-Test „FEHLT“, kein Ton aus dem Gerät (nur der vorletzte Audio-Schalter macht
Krach), S-Meter zu hoch, Rauschsperre schließt nie. Alles in der Originalfirmware nachgesehen (in eigenen Worten in
docs/originalfirmware-analyse.md, Abschnitte NF-Weg, Rauschsperre, AT1846S-Einschaltfolge):

- **FM-Ton:** B18 ist die **Tonquelle**, nicht der Verstärker. Das Original legt B18 bei FM auf 1 (Ton vom AT1846S)
  und nur bei DMR und Pieptönen auf 0 (Ton aus dem HR_C7000). Die N8-Firmware hatte B18 bei FM auf 0 – der
  Lautsprecher hing am stummen Prozessorausgang. Jetzt wie im Original, bei DMR-Kanälen automatisch 0.
- **Ton aus dem Prozessor:** Wiedergabe ist SYS 0x080 **Bit 5** (Bit 4 ist das Mikrofon). Der 1-kHz-Testton nutzt
  jetzt Bit 5, B18 = 0 und schaltet den Lautsprecher selbst ein. Damit ist der Weg für die DMR-Sprache bereit.
- **Audio-Test:** Schalter heißen jetzt QUELLE B18 CPU, SCHALTER B21, STUMM AUS B22, RF-NF 0x30, TON 1 KHZ,
  MIKRO 080.4, CODEC DF.7.
- **Rauschsperre wie im Original:** Öffnungsschwelle je Frequenzbereich aus dem Abgleich des Geräts (Datenflash ab
  Byte 0x7A), in den AT1846S geschrieben (Register 0x49) und in der Firmware verglichen. Stufe 1 = Abgleichwert,
  jede Stufe darüber +2 dB; ohne Abgleich -120 dBm. Die Rauschpegel-Spur nimmt dieselbe Schwelle. INFO zeigt die
  Schwelle als „Q“ hinter den RSSI-Rohwerten.
- **AT1846S-Einschaltfolge** Register für Register mit dem Original verglichen: 0x57 = 0x1C00 (war 0x00E0),
  zusätzlich 0x33 = 0x45F5; Register 0x05 bei 511,875 MHz korrigiert. Die Frequenzformel ist identisch mit dem
  Original (Hz / 62,5), auch das Original hat keinen Frequenzabgleich.
- **Codec-Spender:** Die App erkennt die N8-Firmware jetzt am Text im Abbild statt am Dateinamen, lädt v1.06 beim
  Flashen selbst von Radioddity, wenn sie fehlt (SHA-256 geprüft), und nimmt eine von Hand geladene v1.06 als
  Spender (die N8-Firmware bleibt gewählt). CODEC-TEST zeigt bei FEHLT Slot-Adresse und erstes Wort
  (FFFFFFFF = nichts mitgeschrieben).
- **Bitte zuerst die App auf 1.3.1 aktualisieren, dann flashen.** Ältere Apps schreiben den Codec nicht mit.

## 1.3.0 – 08.12.2026 – DMR-Codec aus der Spenderfirmware v1.06

Daniels Entscheidung: Der N8schicht-Vocoder ist am GD-73 zu langsam (226,8 ms je 20-ms-Rahmen), der DMR-Codec kommt
beim Flashen aus **seiner** Originalfirmware v1.06. Kein Byte davon steht im Repository oder in den Releases. Alles,
was dafür nachgesehen wurde, steht in eigenen Worten in der neuen Seite **docs/codec.md**.

- **Codec gefunden und abgegrenzt:** In v1.06 liegt der Sprachcodec als geschlossener Block von 81 040 Byte im
  RAM-Code (0x16EB0–0x2AB3F) plus 11 492 Byte Tabellen im Modem-SRAM (0x180011B0). Er ruft nach außen nur vier
  Dienste auf (I2C lesen, I2C schreiben, Pause, Zufallszahl) und enthält nur drei absolute Codezeiger, lässt sich
  also verschieben und anschließen.
- **Sicherheitschip:** Der Codec prüft beim Start einen Baustein auf der Platine (I2C-Adresse 0x7A an einem
  Software-I2C auf GPIO A5/A6). Diese Prüfung wird **nicht umgangen**: Die N8-Firmware stellt nur den I2C-Zugang
  bereit, der Chip im Gerät antwortet selbst.
- **App:** Beim Schreiben der N8-Firmware hängt die App den Codec als „Codec-Slot“ an, wenn die Originalfirmware
  v1.06 geladen ist (Prüfung per SHA-256 der Datei und CRC-32 beider Teile). Die Displayzeile CODEC zeigt
  „aus v1.06 · wird mitgeschrieben“ bzw. „Spender v1.06 fehlt · nur FM“. Lädt man v1.06, während die N8-Firmware
  gewählt ist, bleibt diese gewählt (v1.06 dient dann nur als Spender).
- **Kommandozeile:** `n8gd73 write n8-gd73.bin --codec GD-73_v1.06.bin`.
- **Firmware:** sucht den Slot hinter dem eigenen Abbild (4-KB-Grenze), prüft ihn, kopiert den Code nach 0x10000
  und die Tabellen an ihre feste Adresse, prüft jede Anschlussstelle und biegt sie auf eigene Dienste um. Die
  Firmware liegt dafür jetzt ab 0x24000 im RAM; der Bereich ab 0x50000 gehört dem Codec.
- **Menü › CODEC-TEST** (ersetzt den Vocoder-Test): SLOT (FEHLT / FALSCH / ANSCHLUSS? / BEREIT), CHIP 0X7A
  (ANTWORTET / STUMM), Ergebnis der Echtheitsprüfung, Merker, Dauer. **Bitte am Gerät mit geladener v1.06 flashen
  und ein Foto vom Codec-Test schicken.**
- Software-I2C als eigenes Modul (si2c.c) für beide Busse (AT1846S an A7/A8, Sicherheitschip an A5/A6).
- Der N8schicht-Vocoder ist nicht mehr in die Firmware gelinkt (Quelltext und PC-Test bleiben); die Firmware ist
  dadurch nur noch 31 KB groß.
- Noch nicht drin: Sprache dekodieren und ausgeben (Dekodierkette vom DMR-Empfangspuffer bis zum Tonpuffer) und
  DMR-Senden. Die Vorlage aus v1.06 ist in docs/codec.md beschrieben.

## 1.2.1 – 08.12.2026 – Flash-Seite als Funkdisplay

- **Firmware › Firmware flashen sieht jetzt aus wie ein Funkdisplay (Daniels Wunsch, Vorbild N8-GD-88-CPS):** links
  ein Display im N8-Stil mit Statusleiste (BEREIT / UPDATE / FERTIG / FEHLER), Gerätezeile mit „Abfragen“
  (Chip-ID im Update-Modus), Firmware-Zeile mit Version alt → neu und Segmentbalken wie das S-Meter, Codec-Zeile,
  letzter Meldung und „Nächster Schritt“, unten die Softkey-Zeile mit Hilfe. Rechts die Schritte: 1. Firmware
  wählen, 2. Codec-Spender und Rückweg (Originalfirmware v1.06/v1.05), 3. Schreiben. Dateiangaben und Bereich
  darunter.
- Die Codec-Zeile zeigt, ob die Spenderdatei v1.06 schon geladen ist. Der Einbau des DMR-Codecs aus v1.06 ist noch
  in Arbeit; bis dahin läuft die N8-Firmware mit FM und DMR-Anzeige ohne Sprache.

## 1.2.0 – 08.12.2026 – NF-Weg, S-Meter und Sendeleistung wie im Original

Daniels Befunde von 1.1.x: kein Ton aus dem Lautsprecher, man wird nicht gehört, S-Meter immer voll, die Spur
darunter in Ruhe leer. Alles noch einmal im Original nachgesehen (Erkenntnisse in eigenen Worten in
docs/originalfirmware-analyse.md, Abschnitt „Grundeinstellung vor dem Codec und S-Meter“).

- **NF-Weg:** Das Original stellt beim Start, **vor** dem Codec, den Basisband-/Audioteil des HR_C7000 grundsätzlich
  ein (SYS 0x000, 0x070, 0x074, 0x084), egal ob FM oder DMR. Die eigene Firmware tat das bisher nur beim Wechsel auf
  DMR. Jetzt im Audio-Start wie im Original. Außerdem wie im Original: beim FM-Kanal AT1846S 0x44 = 0x0AD1 und
  0x3A = 0x40C3, beim DMR-Kanal 0x4E = 0x20C2, und bei offenem Squelch wird die Lautstärke neu gesetzt.
  **Am Gerät noch zu prüfen.**
- **S-Meter wie das Original:** Das Original zeigt fünf Balken ab den Rohwerten 21/31/45/55/64. Die Firmware rechnet
  jetzt dBm = Rohwert − 157 (vorher − 135), damit der oberste Balken des Originals bei S9 liegt. INFO zeigt in der
  RF-Zeile beide Bytes von Register 0x1B (R hoch / niedrig) zum Vergleich am Gerät.
- **Rauschpegel-Spur (Daniel):** zeigt in Ruhe jetzt den Pegel am Empfänger live, volle Breite = Squelch-Schwelle.
  Vorher zeigte sie den Abstand zum gemerkten Grundrauschen und blieb bei gleichmäßigem Rauschen leer.
- **Sendeleistung (Daniel):** neuer Menüpunkt **LEISTUNG** mit 0.5W, 0.8W, 1W, 1.5W und 2W. Das Original kennt nur
  zwei Stufen aus dem Abgleich des Geräts (Tabellen ab 0x46 und 0x57); die kleinere ist 0,5 W, die größere 2 W, die
  drei Zwischenstufen sind gerechnet. **Im Freifunk immer 0,5 W** (Menü zeigt „0.5W FEST“). Das Badge auf der
  Hauptanzeige zeigt die gewählte Leistung. Erste Tests weiter nur in eine Dummy-Last.

## 1.1.3 – 08.12.2026 – Mikrofonpegel beim Senden

- **S-Meter wird beim Senden zum Mikrofonpegel (Daniels Wunsch):** Feld „M“ statt „S“, Überschrift „MIKROFON“,
  die 13 Kästchen zeigen den Pegel weich animiert mit Spitzenwert-Marke, darüber rechts der Rohwert. Die
  gepunktete Spur darunter zeigt jetzt die Restzeit bis zur Sendezeitgrenze, rechts stehen weiter die Sekunden.
- Quelle: AT1846S Register 0x1A, Bits 15:8, 20-mal je Sekunde (so lesen es freie Firmwares für andere Geräte mit
  diesem Chip). Am GD-73 noch nicht bestätigt; die Skala (8 Rohwert-Schritte je Kästchen) ist eine Annahme und wird
  nach Daniels Messung (Rohwert still und laut gesprochen) angepasst.

## 1.1.2 – 08.12.2026 – Akku in Prozent, Lade-LED, Licht-Abschaltzeit

- **Akku in Prozent:** Die Kopfleiste zeigt den Ladestand jetzt zusätzlich in Prozent vor dem Akku-Symbol (kleine
  Schrift, neues Zeichen „%“), auch in *Menü › Info* neben der Spannung. Grundlage sind die Schwellen des Originals:
  Messwert 354 und darunter = 0 %, 481 (voll) = 100 %, dazwischen linear. Das ist eine Schätzung, keine Messung des
  Ladezustands.
- **LED zeigt beim Laden den Ladestand (Daniels Wunsch, nur beim Laden):** rot unter 34 %, gelb 34–89 %, grün ab
  90 %. Senden (rot), Empfang (grün) und ein offener Hinweis (gelb blitzend) haben Vorrang. Ohne Ladekabel bleibt
  die LED in Ruhe aus wie bisher.
- **Hintergrundlicht mit einstellbarer Abschaltzeit (Daniels Wunsch):** *Menü › Display* hat zwei Zeilen: Kontrast
  und „LICHT AUS NACH“. MENU wählt die Zeile, ▲▼ ändert den Wert. Stufen: AUS, 5 S, 10 S, 15 S, 20 S, 30 S, 1 MIN,
  2 MIN, IMMER AN; Vorgabe 10 S. Jede Taste, offener Squelch/DMR-Empfang, Senden und Hinweise halten das Licht an.
  Der erste Tastendruck im Dunkeln wirkt sofort (wird nicht verschluckt).
- Kopfleiste: mehr Abstand zwischen Lautstärke-Stufe und Prozentangabe.

## 1.1.1 – 08.12.2026 – Audio-Test

Daniels Test von 1.0.2: Lautstärke, Ton und Mikrofon gehen weiter nicht. Der Vocoder-Test spielte den Ton nach
Meldung der Firmware ab (der Tonpuffer nahm alle Blöcke an), zu hören war aber nichts. Die Schaltfolge im Original
(Verstärker B18 = 0, Audioschalter B21 = 1, 60 ms, Stummschaltung B22 = 0, Codec-Pegel 0xDF, AT1846S 0x44) bildet
die Firmware schon genau nach. Deshalb gibt es jetzt eine Testseite, auf der jedes Glied einzeln schaltbar ist.

- **Menü › Audio-Test:** sieben Schalter – Verstärker B18, Schalter B21, Stummschaltung B22, NF des AT1846S
  (0x30 Bit 7), 1-kHz-Ton über den Tonpuffer (läuft, solange er an ist), Aufnahmeweg (SYS 0x084 Bit 1 und 0x080 Bit 5,
  so schaltet das Original bei offenem Squelch zusätzlich) und Codec 0xDF Bit 7. ▲▼ wählen, MENU schaltet, P1 alle
  an/aus, + / − Lautstärke. Beim Verlassen stellt die Firmware den Normalzustand wieder her.
- Nachgesehen: Das Original schaltet bei offenem Squelch außer den Pins auch einen Aufnahmeweg im HR_C7000 ein
  (SYS 0x084 Bit 1, 0x080 Bit 5, DMR-Interrupt 0x3B0 Bit 5); für Töne spielt es Samples über den Tonpuffer mit
  Interrupt (0x084 Bit 0, 0x080 Bit 4, 0x3B0 Bit 4). Ob FM-Ton im GD-73 durch den HR_C7000 läuft, klärt der
  Audio-Test.

## 1.1.0 – 08.12.2026 – App aktualisiert sich selbst, neueste Firmware von GitHub

- **Selbst-Update wie beim N8-Client:** Beim Start fragt die App das neueste Release auf GitHub ab. Ist es neuer,
  lädt sie das Paket für dieses System (Linux tar.gz, Windows zip, macOS zip), prüft die SHA-256-Prüfsumme von GitHub,
  entpackt es und startet ein kleines Skript, das nach dem Beenden die Dateien austauscht und die App neu startet.
  Abschaltbar unter **System › Aktualisierung**; dort auch „Jetzt prüfen“ und „Aktualisieren“. Ohne Schreibrechte
  auf den App-Ordner (z. B. unter /opt) bleibt es beim Hinweis. Unter Linux an einem Testordner durchgespielt;
  Windows und macOS sind noch ungetestet.
- **Neueste N8-Firmware automatisch:** Jedes Release trägt jetzt `n8-gd73-firmware.json` (Version, CPS-Format,
  Prüfsumme). Ist die Firmware dort neuer als die in der App und hat sie dasselbe CPS-Format, lädt die App sie beim
  Start, prüft sie und bietet sie unter Firmware › flashen als „N8-Firmware x.y.z (GitHub)“ an. Braucht sie ein
  neueres CPS, sagt die App „erst die App aktualisieren“.
- **Releases liefen nicht mehr:** 1.0.0, 1.0.1 und 1.0.2 wurden nicht veröffentlicht, weil der macOS-Bau bei GitHub
  abbrach und die Bedingung des Release-Schritts daran hing. Jetzt reichen Linux, Windows und die Firmware (geprüft
  über die Dateien).
- **Firmware 1.1.0:** wie 1.0.2, dazu die Pinfunktion für die Ladeerkennung (SYS 0x03C Bits 19/22) wie im Original.
- Übersicht und Firmware-Seite beschreiben die Firmware jetzt richtig (sie sendet nach Freigabe im Menü);
  Datenschutz nennt die Abfrage bei GitHub.

## 1.0.2 – 08.12.2026 – richtige Zeit, Akku, Mikrofon

Nach Daniels Test von 1.0.1 (Vocoder-Test „6 ms“, Lautstärke und Kanalwahl gingen nicht) in der Originalfirmware
nachgesehen und neu gebaut.

- **Ursache gefunden: Die Uhr der Firmware lief falsch.** Bis 1.0.1 nahm die Firmware den Kerntimer des CK803
  (CORET). Der zählt im HR_C7000 nicht, deshalb hat die Firmware die Zeit nur aus Schleifendurchläufen geschätzt, und
  die Schätzung lief viel zu schnell. Folgen: Der Vocoder-Test zeigte „6 ms“ (es waren 250 Durchläufe ÷ 40), und
  bei ▲▼ und + / − setzte die Tastenwiederholung schon nach Sekundenbruchteilen ein und lief sehr schnell. Ein
  kurzer Druck sprang so mehrere Kanäle weiter oder die Lautstärke gleich bis 0 bzw. 8. Auch die 180-s-Sendegrenze
  und „Ein/Aus 3 s“ waren dadurch zu kurz.
- **Neu: Zeitgeber wie im Original.** Die Originalfirmware nimmt Zeitgeber 1 des HR_C7000 (0x14000000, zählt mit
  dem APB-Takt 42 MHz). 1.0.2 lässt ihn frei laufen und liest ihn ohne Interrupt. Info zeigt jetzt „TAKT/APB“; nur
  wenn er wider Erwarten nicht zählt, steht dort „TAKT/CORET“ oder „TAKT (GESCH.)“.
- **Akku-Anzeige** oben rechts mit drei Balken, Schwellen wie im Original (ADC-Kanal 2): über 450 drei Balken,
  411–444 zwei, 381–404 einer, 361–374 keiner, ab 354 abwärts blinkt das Symbol. Dazwischen bleibt die Stufe stehen,
  damit nichts flackert. Gemessen wird einmal je Sekunde, beim Senden nicht.
- **Laden:** Steckt das Ladegerät (Eingang C18 = 1, wie im Original), laufen die Balken durch; ab Messwert 481 stehen
  drei Balken (voll). Info › Akku zeigt die geschätzte Spannung, den Messwert und „LÄDT“ bzw. „VOLL“.
- **Mikrofonverstärkung:** Menü › Mikrofon 1–6 (Vorgabe 3), Stufen wie im Original (AT1846S 0x41). Beim Senden
  setzt die Firmware wie das Original den Sendepegel (0x44) und den Hub (0x59); danach stellt sie die Lautstärke
  wieder her.
- **Fehler behoben:** In der Einschaltfolge des AT1846S stand der Hub (0x59) auf 0x00B9 statt 0x0B90 (falsch
  abgeschrieben). Damit hätte FM fast ohne Hub gesendet.
- Lautstärke und Kanalwahl sonst wie im Original nachgesehen: Lautstärke 0–8 schreibt Codec 0xDF und AT1846S 0x44
  mit denselben Tabellen, in DMR nur den Codec; das passte schon.

## 1.0.1 – 08.12.2026 – Startlogo, Iconset und Banner

Daniel hat das neue Erscheinungsbild freigegeben; es gilt ab jetzt überall.

- **Startlogo der Firmware 1.0.1:** Mondsichel mit Sternen, fettes geglättetes „N8“ (Scale4x), darunter GD-73 und die
  Version in der kleinen Schrift.
- **Iconset N8-GD-73** (Nachtblau, hellblauer Mond mit Sternen, Handfunkgerät) in 16–1024 px und als .ico – jetzt das
  App-Symbol unter Linux, Windows und macOS sowie die Web-Symbole in `docs/icons`.
- **Bannerlogos** 21:9, 4:1 und breites Logo in `docs/branding`; das README zeigt das 4:1-Banner. Alles erzeugt
  `tools/branding.py`.

## 1.0.0 – 08.12.2026 – First Release: N8-Firmware 1.0 mit Handbuch

Das erste richtige Release des N8-GD-73: eigene Firmware im N8-Design für das Radioddity GD-73 und das PC-Werkzeug
(App für Linux, Windows, macOS und Kommandozeile).

- **Handbuch** (`docs/de/handbuch.md`): Sicherheit und Senderegeln, Firmware aufspielen und zurück zur
  Originalfirmware, Tasten, **Display-Erklärung mit nummerierten Bereichen** (FM-Kanal und DMR-Ruf), Betriebsarten,
  Menü, DMR, LED, Testseiten und bekannte Grenzen. Die nummerierten Bilder erzeugt `tools/display-legende.py` aus den
  Simulator-Bildern.
- **Firmware 1.0:** FM-Empfang mit S-Meter, Squelch und Rauschabstand; FM-Senden nur mit Abgleich auf erlaubten
  Kanälen (AFU-Simplex, Freifunk PMR446 mit 500 mW und 180 s); Betriebsarten AFU, Frei FM und Frei DMR; DMR-Anzeige
  mit Kontakten, Sprechgruppen, Talker Alias, Position, Zeitschlitz- und Farbcode-Badges; DMR-Empfangstest am
  Basisband; N8schicht-Vocoder an Bord; LED grün/rot/gelb; schlanke N8-Optik mit geglätteter großer Schrift.
- **Fehler behoben:** Beim Kanalwechsel blieb der letzte DMR-Ruf („ZULETZT …“) vom alten Kanal stehen; jetzt
  beginnt jeder Kanal leer.
- Noch offen (folgt in 1.x): DMR-Sprache hören, DMR senden, Kanalliste und Kontakte per CPS, Akkuanzeige.

## 0.6.18 – 08.12.2026 – N8-Firmware 0.18: Zeitschlitz-Badge

- **TS-Badge auf allen DMR-Kanälen:** TS1 oder TS2 auf Relaiskanälen, **TS1/2** im Direktbetrieb mit beiden
  Zeitschlitzen (AFU-Kanal „DMR DIREKT“) und in Frei DMR auf PMR446. Auch beim laufenden Ruf steht das Badge rechts.
- Rauschabstand-Spur bleibt auch bei einem DMR-Ruf leer (bisher nur bei offenem FM-Squelch).

## 0.6.17 – 08.12.2026 – N8-Firmware 0.17: immer 1 Pixel Luft

Neue feste Gestaltungsregel von Daniel: zwischen allen Abteilen mindestens ein Pixel Luft. Alle Ansichten nachgezogen:

- **Hauptanzeige:** Kanalname eine Zeile höher, Frequenz-/TG-Zeile mit Badges eine Zeile höher, Trennlinie über dem
  S-Meter eine Zeile höher – die Skalenziffern berühren die Linie nicht mehr.
- **Menü:** Werte rechts (AN, 4, FREI FM) und der markierte Balken halten 1 Pixel Abstand zur Bildlaufleiste.
- **Kontakte / Sprechgruppen:** 5 Zeilen à 10 Punkte statt 6 à 9 – zwischen Schrift und gepunkteter Trennlinie ist
  jetzt oben und unten Luft.
- Regeln stehen in docs/firmware.md („Gestaltungsregeln“).

## 0.6.16 – 08.12.2026 – N8-Firmware 0.16: schlanke Belegungsleiste

- **Belegungsleiste unten** in der kleinen Schrift wie die Zonenzeile: die Taste als dunkles Badge mit runden Ecken
  ([MENU], [P1], [PTT]), daneben die Aufgabe. Links steht MENU, rechts bündig P1 BETRIEB, PTT SENDEN oder NUR EMPFANG.
- Hinweise (z. B. KEIN SENDEKANAL) als dunkle Leiste mit runden Ecken und kleiner Schrift, beim Ruf ID/Dauer,
  Position und ZULETZT ebenfalls klein. Die Lautstärkeanzeige bleibt mit Balken.

## 0.6.15 – 08.12.2026 – N8-Firmware 0.15: schlanke Zonen- und Statuszeile

- **Zonenzeile** (z. B. „SIMPLEX 70CM“, beim Ruf „→TG 262 DEUTSCHLAND“) und Zähler (1/6) in der kleinen 3×5-Schrift,
  Großbuchstaben; lange Ziele werden passend gekürzt statt nach Zeichenzahl. Dadurch passt jetzt meist der ganze Name.
- **Statuszeile:** Betriebsart (FM/DMR, AFU/FREI) und Lautstärkestufe ebenfalls klein; Lautsprecher- und Akku-Symbol
  bleiben.
- Kleine Schrift um J, Q, X, Ä, Ö, Ü, Pfeil, Doppelpunkt, Plus und Klammern ergänzt; Kleinbuchstaben werden groß
  dargestellt.

## 0.6.14 – 08.12.2026 – N8-Firmware 0.14: weiche große Schrift

- **Große Schrift weicher** (Daniel): Die doppelt große Schrift (Kanalname, Rufzeichen, Testseiten) wird nicht mehr nur
  verdoppelt, sondern nach dem Scale2x/EPX-Verfahren geglättet: An Treppenstufen nimmt ein Viertel des Doppelpunkts
  die Farbe der beiden Nachbarn an. Schrägen und Rundungen (A, R, S, 0, 8, 9, X, Y …) wirken dadurch runder,
  senkrechte und waagrechte Striche bleiben scharf.

## 0.6.13 – 08.12.2026 – N8-Firmware 0.13: schlankere Badges

Daniels Rückmeldung zu 0.12: kleine Schrift und Badges schlanker, damit nichts gedrückt aussieht; die
Rauschabstand-Anzeige beim Empfang nicht ausblenden, sondern leer stehen lassen.

- **Badges** (12.5K, 0.5W, TS1, CC1): 7 statt 9 Punkte hoch, kleine 3×5-Schrift, runde Ecken, rechtsbündig mit gleichem
  Abstand gesetzt. Der Zustand oben im Feld bekommt mehr Luft.
- **Rauschabstand:** die gepunktete Spur unter dem S-Meter steht immer da; in Ruhe füllt sie sich live, beim Empfang
  und Senden bleibt sie leer. Mehr Abstand zwischen Spur, Kästchen und Fußzeile.

## 0.6.12 – 08.12.2026 – N8-Firmware 0.12: stimmigere Optik und LED

- **Kopfleiste durchgehend:** Der Zustand (RUHE / EMPFANG / SENDEN) steht jetzt in kleiner Schrift (eigene 3×5-Schrift)
  in einem hellen Feld mit runden Ecken, rundum vom dunklen Rand umschlossen. Die Leiste wird nicht mehr unterbrochen.
- **Trennleiste zur Fußzeile:** durchgehende Linie unter dem S-Meter; der Rauschabstand (nur in Ruhe) macht sie nach
  unten dicker statt einer gepunkteten Spur. In Frei DMR sitzt „CC1“ direkt neben „0.5W“.
- **LED:** grün bei Empfang (FM: Squelch offen, DMR: laufender Ruf), rot beim Senden, gelb blitzt bei einem Hinweis
  (z. B. „Kein Sendekanal“, „Zeit um“), bis eine Taste ihn bestätigt. Der Hinweis bleibt so lange auch in der Fußzeile.
- **LED-Pins:** in der Originalfirmware nachgesehen: B0 und B1 (siehe docs/originalfirmware-analyse.md). Welche Farbe an
  welchem Pin hängt, ist noch nicht bestätigt; dafür gibt es **Menü › LED-Test** (aus, nur B0, nur B1, beide,
  wechselnd). Vermutung bis dahin: B0 grün, B1 rot.
- Simulator: Menü-Szenen springen jetzt per Name zum Menüpunkt; Display-Hinweis „ESC“ nicht mehr abgeschnitten.

## 0.6.11 – 08.12.2026 – N8-Firmware 0.11: DMR auch im Freifunk (PMR446)

Daniel kann nur auf PMR446 testen (Kanal 1). Deshalb gibt es DMR jetzt auch in der Betriebsart Freifunk:

- **Betriebsart umschalten:** P1 schaltet weiter **AFU → Frei FM → Frei DMR → AFU**; dasselbe geht im neuen
  Menüpunkt **Betrieb** (zeigt AFU / FREI FM / FREI DMR). Zwischen Frei FM und Frei DMR bleibt der PMR-Kanal stehen.
- **Frei DMR:** die 16 PMR446-Kanäle (446,00625 MHz + n × 12,5 kHz) mit DMR-Empfang (Farbcode 1, jeder Farbcode wird
  angenommen), Anzeige „PMR446 DMR“ mit Frequenz und CC1; Rufe erscheinen wie im AFU-DMR (Rufzeichen, Ziel, Alias).
  Der DMR-Test im Menü funktioniert damit auch auf PMR446 Kanal 1.
- **Senden:** in Frei DMR noch gesperrt („Nur Empfang“), DMR-Senden folgt. FM-Senden bleibt an die Freifunk-Regeln
  gebunden (nur PMR446, 500 mW, 180 s).
- Die Firmware stellt den Empfang jetzt auch dann neu ein, wenn nur FM ↔ DMR wechselt (gleiche Frequenz).
- CI: Das Release erscheint auch, wenn GitHub den macOS-Builder nicht startet (dann ohne macOS-Download).

## 0.6.10 – 08.12.2026 – N8-Firmware 0.10: N8schicht-Vocoder an Bord

- **Vocoder:** Der Decoder des N8schicht-Vocoders (AMBE+2 half-rate aus N8Crosslink 2.0.0, GPL-3.0-or-later) ist in
  der Firmware (`firmware/n8/vocoder`). Ohne C++-Bibliothek: eigene kleine Ersatz-Header, fester Speicher (6,6 KB),
  kein `new`. Am PC bitgleich zum Original; `make -C firmware/n8 test` prüft das bei jedem Bau.
- **Menü › Vocoder-Test:** dekodiert 250 Rahmen (5 s Sprache), zeigt die Rechenzeit je Rahmen und ob das Ergebnis
  bitgleich mit dem PC ist; danach 1 s Ton (1 kHz) über den Tonpuffer des HR_C7000 – der Weg für die DMR-Sprache
  (in der Originalfirmware nachgesehen, siehe docs/dmr.md).
- C++-Compiler für C-SKY gebaut (GCC 14.2, nur der Compiler); die Vocoder-Bibliothek liegt fertig im Repo, weil die
  CI keinen C++-Compiler für C-SKY hat (reproduzierbar, Anleitung in firmware/n8/vocoder/README.md).
- Kleinigkeiten: „ZURÜCK“ im Display-Menü war abgeschnitten, Hinweis gekürzt.


## 0.6.9 – 08.12.2026 – N8-Firmware 0.9: erster DMR-Empfangstest

Daniel hat die DMR-Optik von 0.8 abgenommen; jetzt geht es an den Empfang. In der Originalfirmware nachgesehen (nur
gelesen, alles selbst geschrieben), wie der HR_C7000 DMR empfängt; die Erkenntnisse stehen in eigenen Worten in
[docs/dmr.md](docs/dmr.md#basisband-im-hr_c7000-nachgesehen-am-08122026).

- **Basisband:** Das DMR-Teil des HR_C7000 liegt als Register ab SYS + 0x100 (nicht wie beim HR_C6000 am SPI), mit
  Synchronwörtern, Farbcode, Zeitschlitz-Steuerung, Unterbrechungsstatus und einem Empfangspuffer ab 0x160004B0
  (Link Control, Embedded-Daten, Sprachrahmen).
- **Firmware:** Auf DMR-Kanälen stellt sie den AT1846S (Filter aus, AGC wie im Original) und das Basisband so ein wie
  die Originalfirmware, liest die Link Control und gibt sie an die Anzeige (Rufzeichen/ID, Ziel). Beim Wechsel auf
  FM schreibt sie die alten Registerwerte zurück.
- **Menü › DMR-Test:** zeigt die Rohwerte des Basisbands (Status, Unterbrechungen, LC-Puffer) für den ersten Test am
  Gerät; Testablauf in docs/dmr.md.
- Noch ohne Sprache (Vocoder folgt), der Lautsprecher bleibt auf DMR-Kanälen zu; kein Senden auf DMR-Kanälen.


## 0.6.8 – 08.12.2026 – N8-Firmware 0.8: DMR-Anzeige, Kontakte, Sprechgruppen, Talker Alias, Position

Wunsch von Daniel: DMR-Teil mit ID-Kontakten, Sprechgruppenliste, Talker Alias und Position, Geschwindigkeit und
Richtung, wenn inband GPS mitgesendet wird. Vorher als Simulator-Bilder zum Anschauen
([docs/dmr.md](docs/dmr.md)).

- **DMR-Protokollschicht** (eigene Umsetzung nach ETSI TS 102 361): Gruppen- und Einzelruf aus der Full LC,
  Embedded LC aus vier Fragmenten, Talker Alias (Kopf + 3 Blöcke, beliebige Reihenfolge, 7 Bit / 8 Bit / UTF-8 /
  UTF-16), GPS-Info mit Maidenhead-Locator, Geschwindigkeit und Richtung aus zwei Positionen.
- **Anzeige:** Rufzeichen groß, Name, Ziel-TG mit Namen, ID und Rufdauer; ohne Kontakt der Talker Alias; mit GPS
  Locator, km/h und Himmelsrichtung in der Fußzeile; nach dem Ruf „Zul.“ mit Sekunden seitdem. DMR-Kanäle in Ruhe
  mit Chips TS, CC und Leistung.
- **Kontakte und Sprechgruppen:** neuer Datenblock „N8K1“ ([docs/spec/kontakte.md](docs/spec/kontakte.md)) mit bis zu
  600 Kontakten und 64 Gruppen, binäre Suche; neue Menüpunkte Kontakte und Sprechgruppen (Menü rollt jetzt). Ohne
  CPS-Daten fünf eingebaute Gruppen (9, 91, 92, 262, 9990).
- **Kanäle:** zwei DMR-Kanäle (DMR Direkt 433,450 MHz TG 9, Relais DMR 439,100 MHz TG 262). Auf DMR-Kanälen wird
  nicht gesendet.
- **Tests:** `make -C firmware/n8 test` prüft LC, Embedded LC, Talker Alias, GPS, Bewegung und den Kontaktblock; läuft
  jetzt auch in der CI.
- **Lizenz:** `firmware/n8` steht ab jetzt unter **GPL-3.0-or-later** (Entscheidung Daniel), damit der Vocoder der
  N8schicht aus N8Crosslink hinein darf. App, CPS und Werkzeuge bleiben MIT.
- **Noch nicht drin:** DMR-Funkteil des HR_C7000 und der Vocoder auf dem Gerät. Am Gerät zeigt 0.8 auf DMR-Kanälen
  nur die Ruhe-Anzeige. FM, Squelch und Senden unverändert wie 0.7.1 (am Gerät weiter ungetestet).


## 0.6.7 – 08.12.2026 – N8-Firmware 0.7.1: Rauschabstand nur in Ruhe

- Der Rauschabstand unter dem S-Meter läuft nur noch in Ruhe live mit (Wunsch Daniel). So zeigt er schwache Signale
  unter der Squelch-Schwelle; bei Empfang und beim Senden ist er ausgeblendet.
- Simulator-Bilder und Animation neu.


## 0.6.6 – 08.12.2026 – N8-Firmware 0.7: Hauptanzeige wie beim N8-GD-88

Wunsch von Daniel: Die Hauptanzeige soll genauso aussehen wie beim N8-GD-88, nur schwarzweiß, mit S-Meter für die
Empfangsgüte und schmal darunter dem Rauschabstand, alles flüssig animiert
([docs/firmware.md](docs/firmware.md#leitlinie-daniel-08122026)).

- **Aufbau wie GD-88:** Statuszeile mit hell abgesetztem Zustand (RUHE / EMPFANG / SENDEN), Betriebsart, Band,
  Lautstärke und Akku; Zone mit Zähler; Kanalnummer und Name groß; Ziel (Frequenz) mit Chips für Raster und
  Leistung; S-Meter mit Skala 1 3 5 7 9 +40; Rauschabstand als schmaler Balken; Fußzeile mit Tastenhinweisen.
- **Animation:** Pegel und Rauschabstand laufen zeitbasiert weich nach, Kästchen füllen sich stufenlos, die
  Spitzenwert-Marke hält 1,5 s und sinkt dann. Beim Senden zeigt der Balken die Restzeit.
- **Schrift:** eigene Kleinbuchstaben, ä ö ü, Pfeil, Lautsprecher, Signalbalken; kleine 3 × 5-Ziffern für die Skala.
- **Rauschabstand:** geschätzt als Pegel über dem gemessenen Grundrauschen (die Originalfirmware hat dafür kein
  eigenes Register).
- Simulator: neue Bilder und eine Animation des Empfangs (`docs/screenshots/firmware/empfang.gif`).
- Funk unverändert gegenüber Firmware 0.6 (am Gerät noch ungetestet).


## 0.6.5 – 08.12.2026 – N8-Firmware 0.6: Squelch, Lautstärke, NF-Weg wie das Original, Senden zum Testen

Über Nacht weiter in der Originalfirmware nachgesehen (nur gelesen, alles selbst neu gebaut; Abläufe in eigenen Worten
in [docs/originalfirmware-analyse.md](docs/originalfirmware-analyse.md#nf-weg-nachgesehen-am-08122026) und
[docs/at1846s.md](docs/at1846s.md)):

- **NF-Weg:** Der NF-Verstärker B18 ist bei **0 an**; Firmware 0.5 hatte ihn mit 1 also eher ausgeschaltet. Dazu
  kommen der Audioschalter B21 und die Stummschaltung B22 (mit 60 ms Pause gegen Knacken, bisher als LEDs vermutet)
  und die Einschaltfolge des Codecs im HR_C7000.
- **Fehler in 0.5:** Register 0x05 des AT1846S stand fest auf 0x8543; richtig ist normal 0x8763 (0x8543 nur auf
  wenigen festen Frequenzen).
- **Antennenweg:** B2–B4 bekommen wie beim Original die GPIO-Funktion (SYS 0x038 Bits 27–29).
- **Senden:** Reihenfolge der Umschaltung, AT1846S 0x30 = 0x4046, Leistung über DAC-Kanal 2 mit weicher Rampe, Zielwert
  aus dem Geräteabgleich im Datenflash (Adresse 0, zwei Tabellen mit 7 Stützstellen).

Firmware 0.6 (am Gerät noch ungetestet):
- **Squelch** über den gemittelten RSSI, Menü › Squelch 0–9 (0 = aus, 4 = Schwelle des Originals). Bei offenem
  Squelch zeigt die Fußzeile „FM RX“ und der Lautsprecher geht an.
- **Lautstärke** mit + / − (Stufe 0–8, Vorgabe 4), kurz als Balken in der Fußzeile.
- **Senden zum Testen**, mit festen Grenzen:
  - nach jedem Einschalten **aus**, einschalten unter Menü › Senden;
  - nur **PMR446** (Freifunk) bzw. die **70-cm-Simplex-Kanäle** (AFU); Relaiskanäle nur Empfang;
  - immer die **kleinste Leistung** aus dem Abgleich des Geräts; ohne lesbaren Abgleich wird nicht gesendet;
  - höchstens **180 s** am Stück, danach erst PTT loslassen;
  - beim Senden Rahmen oben und „SENDEN 173S“ mit Restzeit, bei Sperre der Grund in der Fußzeile.
- **Info:** Abgleich gelesen? DAC-Wert der kleinen Leistung für den gewählten Kanal.
- Menü › Lautsprecher entfällt (Lautstärke 0 = stumm).
- App: Knopf „N8-Firmware 0.6 (Test)“. Screenshots der Firmware neu.


## 0.6.4 – 08.12.2026 – N8-Firmware 0.5: Empfang mit Live-S-Meter

Weiter aus der Originalfirmware nachgesehen ([docs/at1846s.md](docs/at1846s.md)): I2C-Ablauf zum AT1846S,
Frequenzformel (Hz / 62,5 in 0x29/0x2A), Empfang (0x30 = 0x40A6), Kanalbandbreiten-Satz, RSSI (0x1B Bits 15:8),
Antennenweg (Empfang B2 = 0, B3 = 0, B4 = 1), NF-Verstärker B18. Korrigiert: 0x04 = 0x0FD0, 0x31 = 0x0031.

Firmware 0.5:
- **Empfang (FM)** auf dem gewählten Kanal (AFU-Liste bzw. PMR446), Frequenzwechsel mit ▲▼.
- **Live-S-Meter** aus dem RSSI, 20-mal je Sekunde, Spitzenwert-Marke. Die dBm-Umrechnung ist vorläufig.
- **Menü › Lautsprecher** schaltet den NF-Verstärker (B18).
- **Info:** Chip-Kennung des AT1846S und RSSI-Rohwert.
- **Sicher:** Der Sender wird nie eingeschaltet (B2/B3 = 0, 0x30 Bit 6 = 0), PTT zeigt weiter „Senden gesperrt“.


## 0.6.3 – 08.12.2026 – N8-Firmware 0.4: Display gut lesbar

Test von 0.3: Mit Licht auf B17 und B27 und **Kontrast 26** ist das Display gut lesbar (Daniel). Invertieren war
nicht nötig.

- Kontrast 26 ist jetzt die feste Vorgabe (die Originalfirmware nutzt 28), im Menü › Display weiter einstellbar.
- Die Invertieren-Einstellung ist wieder entfernt.


## 0.6.2 – 08.12.2026 – N8-Firmware 0.3: Hintergrundlicht wie das Original, Display invertierbar

Test von 0.2: Das Gerät bleibt an und das Display arbeitet, ist aber sehr dunkel. In der Originalfirmware
nachgesehen: Das Licht besteht aus **B17 und B27**, beide werden immer gemeinsam auf 1 (an) bzw. 0 gelegt. 0.2 hatte
nur B17 geschaltet.

- Licht an/aus schaltet jetzt B17 und B27 zusammen.
- Menü › Display: P1 invertiert die Darstellung (ST7565 0xA7/0xA6), ▲▼ ändern den Kontrast. So finden wir am Gerät die
  beste Einstellung, bevor sie fest eingebaut wird.
- Doku: B17/B27 als Hintergrundlicht gesichert, Kontrast der Originalfirmware fest 0x1C, nie invertiert.
- AT1846S: Anschluss und Einschaltfolge aus der Originalfirmware in [docs/at1846s.md](docs/at1846s.md).


## 0.6.1 – 08.12.2026 – N8-Firmware 0.2: Selbsthaltung, Display-Start wie das Original

Erster Test von Firmware 0.1 am Gerät: Display schwarz, Gerät nur an, solange Ein/Aus gedrückt war. In der
Originalfirmware nachgesehen ([docs/originalfirmware-analyse.md](docs/originalfirmware-analyse.md#einschalten-nachgesehen-am-08122026-nach-dem-ersten-test-der-eigenen-firmware)):

- **Selbsthaltung:** Die Originalfirmware legt gleich nach dem Start GPIO B20 als Ausgang auf 1. Firmware 0.2 tut das
  jetzt als allererstes im Einsprung (vor Kopie ins RAM und Takt), samt Pin-Funktion in CLK_MGR 0x038.
- **Display:** Start mit genau dem Zeitablauf der Originalfirmware (Reset 10 ms low, 20 ms high, 100 ms warten,
  Befehle ohne Pausen), Licht (B17) beim Einrichten aus und erst nach dem ersten Bild an.
- **Ein/Aus:** schaltet erst aus, wenn die Taste nach dem Einschalten einmal losgelassen wurde.
- **Roadmap:** Für DMR kommt der Vokoder der N8schicht in die Firmware (Entscheidung Daniel).


## 0.6.0 – 08.12.2026 – Erste eigene Firmware: N8-GD-73 Firmware 0.1

Mit der gemessenen Tastenbelegung und dem in Sonde 0.13 erprobten Start entsteht die eigene Firmware
([docs/firmware.md](docs/firmware.md), Quelltext `firmware/n8`). **Stand 0.1 funkt noch nicht.**

- **Start:** Signatur, Kopie ins SRAM, eigene Ausnahmetabelle, Takt wie die Originalfirmware (168 MHz, USB 48 MHz).
- **Display:** eigener Treiber mit Bildspeicher (128 × 64), eigene Schrift in 1- bis 4-facher Größe, N8-Startbild.
- **Tasten:** alle 11 Tasten, direkt (B8–B12) und als Matrix (B13/B24 × B14–B16), entprellt, mit „lang drücken“ und
  Wiederholung.
- **Hauptanzeige nach Daniels Vorgabe:** kein DualWatch, nur Simplex, eine große Anzeige wie der Haupt-VFO beim
  N8-GD-88: Kanalname, Frequenz in dreifacher Größe, Live-S-Meter mit Spitzenwert-Marke (füllt sich, sobald der
  RF-Teil dazukommt), Fußzeile mit Modulation, Leistung und „SIMPLEX“. Flüssig: bis 40 Bilder je Sekunde, gesendet
  werden nur geänderte Display-Seiten.
- **Oberfläche:** Statuszeile mit Betriebsart, Kanal und Frequenz sind noch reine Anzeige, P1 schaltet
  AFU/Freifunk (PMR446), PTT zeigt „Senden gesperrt“, Menü mit Tastentest, Display (Kontrast, Licht), Info und
  Ausschalten (Ein/Aus 3 s, prüft die vermutete Selbsthaltung B20).
- **USB-Diagnose:** meldet sich wie die Sonde (1209:0001, „N8-GD-73 Firmware 0.1“), die App liest weiter Register und
  Pins; neuer Befehl 6 liefert den Tastenzustand.
- **Simulator:** `make -C firmware/n8 sim` spielt die Oberfläche auf dem PC durch und erzeugt die Bildschirmfotos
  in `docs/screenshots/firmware/`.
- **App:** Firmware › Firmware flashen hat den Knopf „N8-Firmware 0.1 (Test)“.
- **CI:** baut die Firmware mit, prüft das Abbild in der App und hängt `n8-gd73.bin` ans Release.


## 0.5.7 – 08.12.2026 – Tastenbelegung gemessen

Daniel hat mit dem Tasten-Assistenten und der Pin-Beobachtung alle Tasten gemessen. Ergebnis
([docs/originalfirmware-analyse.md](docs/originalfirmware-analyse.md#tastenbelegung-gemessen-am-08122026-mit-sonde-013-und-dem-tasten-assistenten)):

- Direkt an Pins, gedrückt = 0: PTT B11, Lauter B9, Leiser B10, Ein/Aus B12, Seitentaste unter der PTT B8.
- Fronttasten als Matrix mit 2 Spalten (B13, B24) und 3 Zeilen (B14, B15, B16): MENU B13×B15, ▲ B13×B16,
  ESC B13×B14, P1 B24×B15, ▼ B24×B16, P2 B24×B14. B7 und B27 haben am GD-73 keine Taste.
- Kopfhörer-/Headset-Buchse: keine Steckererkennung. Beim Stecken zucken nur B11 (PTT-Leitung des Headsets) und C16
  kurz. Die eigene Firmware muss PTT deshalb entprellen, damit ein Stecken nicht sendet.

Außerdem:
- **Tasten-Assistent:** Bei Matrix-Tasten meldete er zusätzlich die Spalte als „direkt, gedrückt = 1“. Das ist nur
  eine Folge der Matrix (die nicht getriebene Spalte liest die Zeile) und wird jetzt weggelassen. Neuer Test mit
  den gemessenen Pegeln.


## 0.5.6 – 08.12.2026 – Seitentaste unter der PTT, reguläres Release mit Downloads und Screenshots

- **Tasten-Assistent:** Die kleine Taste links unter der PTT (Hinweis Daniel) ist jetzt in der Skizze und im Ablauf
  („Seitentaste“, Beschriftung „S“). Damit misst der Assistent 12 Bedienelemente.
- **Release-Text:** Jedes Testrelease beginnt jetzt mit einer Download-Tabelle (direkte Links für Windows, Linux,
  macOS, Sonde und Prüfsummen), dann folgen die Änderungen der Version und Screenshots der App. Erzeugt von
  `tools/release-notes.sh`, das die CI aufruft.
- **Releases:** ab dieser Version reguläre Releases (nicht mehr als Test/Vorabversion markiert), gebaut direkt aus
  `main` ohne Pull Request (Entscheidung Daniel).
- **README:** direkte Download-Links zur aktuellen Version, Screenshot der Sonde-Seite ergänzt.
- Alle Screenshots mit dem aktuellen Stand neu aufgenommen.


## 0.5.5 – 08.12.2026 – Tasten-Assistent: Taste anklicken, drücken, Pin steht fest

Neue App-Seite **Firmware › Tasten-Assistent** ([docs/sonde.md](docs/sonde.md#tasten-assistent-app-ab-055)):

- Eigene Skizze des GD-73 (nach Handbuch gezeichnet, kein Herstellerbild): PTT links, lauter/leiser/Ein-Aus rechts,
  MENU, ▲, ESC, P1, ▼, P2 vorne, Kopfhörerbuchse und LED oben, USB unten.
- Die App hebt die nächste Taste blau hervor, man drückt sie am Gerät, die App erkennt den Pin selbst und springt
  weiter. Gemessene Elemente werden grün, übersprungene gelb. Ein Klick auf die Skizze misst ein Element (nochmal).
- Matrix-Abtastung über die Sonde: Spalten B7, B13, B24, B27 (aus der Analyse der Originalfirmware) werden
  nacheinander auf 0 gelegt, so lassen sich auch Matrix-Tasten eindeutig als „Spalte × Zeile“ zuordnen. Direkt
  angeschlossene Tasten (z. B. PTT an B11) erscheinen als „direkt, gedrückt = 0“. Beim Anhalten stellt die App
  GPIO B wieder her.
- Ergebnis als Tabelle zum Kopieren oder als Datei `gd73-tastenbelegung.txt`.
- Kern: neue Bibliothek `tasten.dart` (Bedienelemente, Erkennung, Matrix-Abtaster) mit Tests.

Erstes Release aus `main`: Ab dieser Version entsteht bei jeder neuen VERSION automatisch ein Testrelease.


## 0.5.4 – 08.12.2026 – Sonde 0.13 zeigt ihren Zustand auf dem Display

Auch Sonde 0.12 kam am USB nicht über `device descriptor read/64, error -110` hinaus. Ohne Einblick ins Gerät
bleibt jede weitere Änderung geraten. Deshalb nutzt **Sonde 0.13 (`n8-gd73-sonde.bin`, 5.388 Byte)** das Display als
Diagnosekanal:

- Eigener Display-Treiber nach der Analyse der Originalfirmware: 128 × 64 monochrom, ST7565-Befehlssatz, SPI-Controller
  0x140E0000, A0 an GPIO C6, Reset an GPIO C2, Hintergrundlicht (vermutlich) an GPIO B17.
- Eigene, von Hand gezeichnete 5×7-Schrift (`firmware/sonde/font5x7.py` erzeugt `font5x7.h`).
- Statusseite mit Startschritt, CPU-Ausnahmen, Takt, GINTSTS, DSTS, DCTL, GGPIO und Zählern für USB-Resets,
  Enumerationen, RX-FIFO-Ereignisse und SETUP-Pakete, etwa alle halbe Sekunde neu. Bedeutung jeder Zeile in
  [docs/sonde.md](docs/sonde.md).
- USB wie 0.12, zusätzlich Interrupt-Maske und globale Freigabe wie in der Originalfirmware (die CPU fragt weiter ab).

**Ergebnis am Gerät (08.12.2026, 00:55): Die Sonde läuft am USB.** Register lesen und Pins beobachten
funktionieren, Tasten ändern die Eingänge B8–B13 (Pins 40–45).

Die Sonde stellt damit erstmals Pins ein, aber nur die drei Display-Pins. Sender und alle übrigen Pins bleiben
unberührt.


## 0.5.3 – 08.12.2026 – Sonde 0.12 startet wie die Originalfirmware; Analyse der Originalfirmware

Ab heute dürfen wir in die Originalfirmware hineinsehen (Entscheidung Daniel): **nur nachsehen, alles neu bauen**,
keinen Code und keine Bytes übernehmen, die Erkenntnisse in eigenen Worten festhalten. Herstellerdateien bleiben
außerhalb des Repos. Neue Seite [docs/originalfirmware-analyse.md](docs/originalfirmware-analyse.md) mit Werkzeug,
Einzelschritten und Ergebnissen.

**Was die Originalfirmware nach dem Sprung tut (in eigenen Worten):**
- Startcode: Ausnahmetabelle ins RAM, Befehls-Cache für den Flash an, Programmteile ins SRAM ab 0x10000 kopieren,
  Daten in einen zweiten RAM bei 0x18000800.
- Takt: **24-MHz-Quarz** (nicht 29 MHz), PLL 672 MHz, CPU 168 MHz, Peripherie 42 MHz, USB 48 MHz. Am Ende schaltet sie
  **alle Taktfreigaben** ein (0x1100002C = 0xFFFFFFFF). Die Sonde hatte nur Bit 16 und 17 gesetzt.
- USB: 10-ms-Impuls auf dem Pad (GGPIO Bits 29:21), Kern-Reset, Full-Speed-PHY in GUSBCFG (Bits 5 und 6, Turnaround 9),
  FIFOs 51/16/32/23 Worte, Full Speed in DCFG. DCTL und PCGCCTL fasst sie nie an.
- Danach meldet sie sich selbst als **1206:0227** („walkie-talkie-C7000“), mit denselben Kennungen wie der
  Bootloader. Ein Normalstart sieht im dmesg also aus wie der Bootloader.

**Sonde 0.12 (`n8-gd73-sonde.bin`, 3.768 Byte):** folgt diesem Ablauf Schritt für Schritt in eigenem Code. Die
Takt-Suche aus 0.10/0.11 entfällt. Befehl 5 meldet (Byte 63 = 12), ob der Takt umgestellt wurde, ob der PLL
einrastete und wie viele gültige Anfragen ankamen. App und Kommandozeile zeigen das als Text an.

**Display und Verdrahtung (Schritt 5 und 6 der Analyse):**
- Display: **128 × 64 Punkte, monochrom**, Controller mit ST7565/UC1701-Befehlssatz an SPI (SSI 0x140E0000),
  A0 = GPIO C6, Reset = GPIO C2. Einschaltfolge, Seiten- und Spaltenadressierung in eigenen Worten dokumentiert.
  Startbilder liegen als 1-Bit-BMP im externen SPI-Datenflash.
- Busse: externer Datenflash an SSI 0x140A0000 (Chip-Select GPIO A18), AT1846S an Software-I2C A7/A8 (Adresse 0x71),
  ein zweiter Software-I2C an A5/A6 und ein Hardware-I2C (0x14080000) mit einem Baustein an 0x70.
- Pinliste aller Ein- und Ausgänge mit Funktion, getrennt nach gesichert und Vermutung (Tastenmatrix, PTT,
  Ein/Aus-Taste, Selbsthaltung, LEDs, Hintergrundlicht). Die Vermutungen bestätigt die Sonde am Gerät.

Doku: Hardware-Seite um den Systemtakt ergänzt, Fahrplan Schritt 8 aktualisiert, Sonden-Doku mit Testanleitung 0.12.

## 0.5.2 – 07.12.2026 – Sonde 0.11: übernimmt den laufenden USB-Kern des Bootloaders, Startbefehl 0x33

Zweiter Test am GD-73: Sonde 0.2 geschrieben, ohne PTT eingeschaltet. Am USB hing nur der Bootloader `1206:0227`,
keine Sonde. Pull-ups und udev scheiden damit aus. Diese Version macht den Start der Sonde unabhängig davon, in
welchem Zustand der Bootloader das Funkgerät übergibt, und bringt ein Werkzeug, mit dem sich am Gerät klären lässt,
ob der Bootloader die Sonde überhaupt startet.

**Neuer Befund (dmesg, 07.12.2026):** Nach dem Einschalten ohne PTT meldet sich zuerst der Bootloader
(`1206:0227`), dann **meldet er sich ab** („USB disconnect“), und gut 2 s später erscheint wiederholt ein neues
Full-Speed-Gerät, dessen Gerätebeschreibung nie ankommt (`device descriptor read/64, error -110`, beim ersten Test
auch `-32`). Damit ist klar: **Der Bootloader startet die Sonde.** Die Sonde schaltet ihren Pull-up ein, der Rechner
sieht sie, aber ihr USB-Kern antwortet nicht. Vermutung A ist vom Tisch.

**Sonde 0.11 (`n8-gd73-sonde.bin`, 3.896 Byte):** Verdacht: Der Bootloader übergibt USB laufend, und erst der
Kern-Reset der Sonde legt den Kern lahm (ob die Originalfirmware beim Sprung ohne „USB disconnect“ auskommt, ist
noch zu messen). 0.11 übernimmt den Kern deshalb so, wie er ist: kein Kern-Reset, kein Eingriff
ins Pad (GGPIO), GUSBCFG und Geschwindigkeit bleiben. Nur kurz abmelden (damit der Rechner die Sonde neu aufzählt),
Adresse 0, Slave-Modus, eigene FIFOs, wieder anmelden. Bleibt trotzdem jede Anfrage aus, probiert die Sonde nach je
etwa 8 s USB-Teiler bzw. PLL-Einstellungen für 24, 25, 26 und 29 MHz Quarz durch (Takt-Suche aus 0.10), ohne die
CPU umzuschalten.

**Sonde 0.10 (Zwischenstand, nur im Branch):** Takt-Suche wie oben, noch mit Kern-Reset.

**Sonde 0.9 (Zwischenstand, nur im Branch):** Das Morsen mit 0.8 ging am Gerät nicht: Der Rechner hing nach der
ersten Anmeldung 90 s in Wiederholungen (`-110`, nach dem Port-Power-Cycle `-62`), übersah alle weiteren Signale und
gab den Port dann ganz auf („unable to enumerate USB device“). 0.9 morst deshalb nicht mehr (die Messbits liefert
Befehl 5, sobald USB läuft) und setzt zusätzlich die **Suspend-Steuerung des USB-Pads** (GGPIO Bits 18:17) auf 0.
Schickt der Bootloader beim Abmelden das Pad in den Suspend, zieht der Pull-up weiter an (das Gerät erscheint), der
Empfänger aber schläft: Der Kern sieht keine Anfrage, nicht einmal SET_ADDRESS. Genau das Bild am GD-73. Befehl 5
meldet GGPIO, wie der Bootloader es hinterließ.

**Sonde 0.8 (Zwischenstand, nur im Branch):** Erster Morse-Lauf mit 0.7: Ein Schlitz dauerte etwa 4,5 s (CPU
also grob 40–50 MHz, nicht 168 MHz). Der Rechner hing aber nach der ersten Anmeldung 17 s in Wiederholungen
(`-110`, `-32`) und übersah dabei die folgenden Bits. 0.8 nimmt deshalb 4-mal so lange Schlitze (etwa 18 s) mit nur
einem kurzen Puls am Anfang (etwa 2 s). Der ganze Morse-Lauf dauert so rund 3,5 Minuten.

**Sonde 0.7 (Zwischenstand, nur im Branch):** Sonde 0.6 zeigte am Gerät dasselbe Bild: Bootloader meldet sich
ab, Sonde meldet sich an, `device descriptor read/64, error -110`, nach dem Port-Power-Cycle `device not accepting
address, error -62`. Der Kern antwortet also auf gar nichts, auch nicht auf SET_ADDRESS. Der globale NAK war es
nicht; ein fehlender oder falscher PHY-Takt ist wieder wahrscheinlicher. Weil die Sonde sich nie meldet, sehen wir nicht
in den Chip. 0.7 **morst** deshalb vor dem USB-Start 10 Bits über den D+-Pull-up: Jedes Bit ist ein Zeitschlitz, bei
1 ist der Pull-up die halbe Zeit an (dmesg: „new full-speed USB device“), bei 0 bleibt er aus. Die ersten zwei Bits
sind immer 1 (Takt und Startmarke), dann folgen 8 Messbits: USB-Kern erreichbar, Systemtakt vom Quarz, PLL
eingerastet, Kern-Reset fertig (PHY-Takt läuft), AHB frei, USB-Teiler 6, PCGCCTL gesetzt, PHY-Takt-Freigabe an. Aus
dem Abstand der ersten beiden Bits folgt auch der CPU-Takt. Danach startet USB wie 0.6.

**Sonde 0.6 (Zwischenstand, nur im Branch, am Gerät gescheitert):** Sonde 0.5 hat am Gerät gar nichts mehr am USB gezeigt. Das
Umstellen des Takts hat sie lahmgelegt; der Bootloader hinterlässt PLL und Teiler also anders als angenommen. Mit 0.4
kam der Rechner dagegen bis zur Gerätebeschreibung, und `-110` ist eine Zeitüberschreitung, kein Protokollfehler:
Der Kern nimmt das SETUP an, liefert die Daten aber nie. Der Takt reicht also. 0.6 geht deshalb auf 0.4 zurück und
ändert keinen Takt mehr, dazu:
- **Globales NAK löschen:** Beim Verbinden und immer, wenn der Kern es meldet, löscht die Sonde globales IN- und
  OUT-NAK (DCTL CGINAK/CGONAK). Hat der Bootloader vor dem Sprung „global IN NAK“ gesetzt, beantwortet der Kern jedes
  IN mit NAK: genau das Bild `device descriptor read/64, error -110`.
- Befehl 5 liest den Takt nur noch ab (keine Änderung) und meldet zusätzlich DCTL beim Start, wie oft ein globales
  NAK gelöscht wurde und wie viele SETUP-Pakete die Sonde verarbeitet hat.

**Sonde 0.5 (Zwischenstand, nur im Branch, am Gerät gescheitert):** Sonde 0.4 brachte am Gerät dasselbe Bild (`error -110`). 0.5 stellt
deshalb den 48-MHz-USB-Takt selbst her, wie RadioFoundry (`hardware-dm32.md` 1.1, `platform/hrc7000/clock.c`):
- Läuft der Chip noch auf dem 24-MHz-Quarz oder ist der PLL nicht eingerastet: PLL auf 672 MHz VCO (168 MHz
  Systemtakt), USB-Teiler 6 = 48 MHz.
- Läuft er auf dem PLL und ergibt VCO / 2 ein ganzes Vielfaches von 48 MHz: nur den USB-Teiler passend setzen.
- Sonst kurz auf den Quarz, PLL auf 672 MHz, zurück.
- Neuer Befehl 5 (Takt): meldet, wie der Bootloader CTRL, PLL, Teiler und Freigaben hinterließ, was die Sonde tat und
  den USB-Takt vorher und nachher. `n8gd73 sonde info` und die App zeigen das beim Verbinden.
- Annahme: 24-MHz-Systemquarz wie bei den anderen HR_C7000-Geräten. Der Flash-Controller bleibt unberührt, die
  Sonde läuft aus dem RAM.

**Sonde 0.4 (Zwischenstand, nur im Branch):** wie 0.3, dazu:
- **USB-Takt im Kern freigeben:** PCGCCTL (0x13000E00) auf 0, beim Start, bei jedem USB-Reset und beim Aufwachen.
  Ein Bootloader, der sich vor dem Sprung abmeldet, legt den Kern typischerweise schlafen (StopPclk: PHY-Takt aus).
  Der Kern-Reset löscht dieses Register nicht. Ohne PHY-Takt zieht der Kern den Pull-up an, empfängt aber nichts:
  genau das Bild aus dmesg.
- INFO meldet PCGCCTL so, wie der Bootloader es hinterließ.

**Sonde 0.3 (Zwischenstand, nur im Branch):**
- **Läuft ganz aus dem RAM.** Im Flash steht nur noch der Einsprung; er kopiert Code, Konstanten und Daten ins SRAM
  (ab 0x20000) und springt dorthin. Lässt der Bootloader den Flash-Controller langsam (Einzelbit-Modus, ohne Cache,
  so beim DM-32 gemessen), brauchte die Wartezeit am Anfang der Sonde 0.2 viele Sekunden.
- **Watchdog sofort füttern**, als ersten Befehl nach der Startsignatur, und in jeder Wartezeit. Ein scharf
  gelassener Watchdog (4 s) hätte die langsame Sonde 0.2 sonst vorher zurückgesetzt.
- **Eigene Ausnahmetabelle** (VBR, 128 Einträge). Eine CPU-Ausnahme landet nicht mehr in fremdem Code, sondern in
  der Sonde: Sie merkt sich Nummer, Adresse und Startschritt, startet ihren USB-Teil neu (danach ohne Eingriff ins
  USB-Pad) und meldet sich trotzdem.
- **Startschritte:** Die Sonde zählt mit, wie weit der Start kam (main, USB-Takt, USB-Pad, Kern-Reset, angemeldet,
  aufgezählt, konfiguriert). `n8gd73 sonde info` und die App zeigen Schritt und Ausnahmen.
- Die Startsignatur steht jetzt als echte Befehle im Quelltext (`lrw r1, [psr_start]; mtcr r1, psr`) statt als
  Zahlen; der Assembler erzeugt genau `2C 11 01 C0 20 64`, `check_image.py` prüft alle 6 Byte.

**Startbefehl 0x33:**
- Neuer Befehl `n8gd73 start`: Bootloader im Update-Modus bitten, die Anwendung zu starten. Er liest die Chip-ID
  (zeigt, dass der Bootloader antwortet), sendet 0x33, liest 300 ms mögliche Antworten und sieht danach unter Linux
  15 s zu, was am USB passiert: mit Zeitstempeln („Bootloader 1206:0227 weg“, „Sonde 1209:0001 am USB“) und einem
  Urteil. `n8gd73 write <datei> --start` macht dasselbe nach dem Schreiben.
- App, *Firmware › Sonde*: Knopf **Starten (0x33)**, Ergebnis im Protokoll. Nach dem Schreiben mit Start gibt
  auch die App die USB-Beobachtung aus.

**Fehlersuche:**
- [docs/sonde.md](docs/sonde.md): Stand des Tests, drei Vermutungen (Bootloader startet nicht, früher Absturz,
  zu langsam und Watchdog), was sie unterscheidet, Messplan mit Ergebnistabelle.
- Die Originaldateien v1.05A und v1.06 haben keinen Kopf, keine Prüfsumme und kein Längenfeld und enden auf
  Nullbytes. Geprüft nur über Metadaten, ohne den Code zu zerlegen. Eine Prüfsumme oder Endmarke fehlt der Sonde
  also nicht.

**Werkzeuge:** Der C-SKY-Compiler (GCC 14.2.0) lässt sich ohne Docker aus dem unveränderten GCC-Quellarchiv bauen;
so gebaut kam die Sonde 0.2 bytegleich heraus (Anleitung in docs/sonde.md, Bauen). Die CI baut weiter mit dem
RadioFoundry-Image.

**Messen (Daniel):** siehe [docs/sonde.md](docs/sonde.md), Messplan. Kurz: Sonde 0.3 mit
`n8gd73 write n8-gd73-sonde.bin --start` schreiben, dann einmal ohne und einmal mit USB-Kabel ohne PTT einschalten,
LED und Display beobachten, `lsusb` und `dmesg` schicken.

## 0.5.1 – 07.12.2026 – Sonde 0.2: USB-Pad einschalten, Fehlersuche

Erster Test der Sonde am GD-73: Sie hat sich nicht gemeldet.

**Geändert:**
- **Sonde 0.2:** Sie schaltet das USB-Pad jetzt ausdrücklich ein und überlässt die Pull-ups dem USB-Kern (Register
  GGPIO). Ein Bootloader, der sich vor dem Sprung in die Anwendung vom USB abmeldet, kann die Pull-ups fest
  abgeschaltet haben; dann sieht der Rechner nie ein Gerät. Die Info-Antwort enthält GGPIO zur Kontrolle.
- **Fehlersuche unter Linux:** Findet die App oder `n8gd73 sonde` keine Sonde, sagen sie, was am USB hängt: die Sonde
  ohne Zugriff (udev-Regel fehlt), der Bootloader (Update-Modus, die Sonde lief nicht) oder gar nichts. libusb meldet
  „nicht da“ und „kein Zugriff“ sonst gleich.
- [docs/sonde.md](docs/sonde.md): Abschnitt Fehlersuche.

## 0.5.0 – 07.12.2026 – Erste eigene Firmware: die N8-GD-73-Sonde

Die eigene Firmware entsteht im Repository N8-GD-73. Der erste Schritt ist ein Messwerkzeug, die **Sonde**. Sie läuft
statt der Originalfirmware auf dem GD-73, meldet sich per USB und lässt den Rechner Register und Pins des laufenden
Funkgeräts lesen. So finden wir heraus, welche Taste, LED und welcher Baustein an welchem Pin hängt. Ohne diese
Pinbelegung gibt es kein Display, keine Tasten und keinen Funk.

**Die Sonde (`firmware/sonde`, `n8-gd73-sonde.bin`, etwa 2,5 KB):**
- Sie startet aus dem Bootloader wie die Originalfirmware, weil sie mit derselben Startsignatur `2C 11 01 C0` beginnt.
- Eigener USB-Treiber für den DWC2-Kern des HR_C7000, ohne Interrupts, im Polling. Gerät `1209:0001`, Bulk-Endpunkte
  `0x02` und `0x81`. Unter Windows bindet WinUSB von selbst.
- Befehle: Info, Worte und Bytes lesen, Wort mit Maske schreiben. Einen Neustart-Befehl gibt es bewusst nicht: Ein
  Watchdog-Reset würde das Funkgerät bis zum Aus- und Einschalten immer wieder zurücksetzen.
- **Sicher:** Sie ändert keinen Pin und keinen Takt und schaltet keinen Sender. Der Bootloader bleibt unberührt,
  zurück zur Originalfirmware geht es immer über den Update-Modus.
- Gebaut mit GCC 14.2 für C-SKY aus dem öffentlichen RadioFoundry-Image. Die CI baut die Sonde und prüft, dass das
  Abbild in der App dasselbe ist. Jedes Release enthält es.

**App, neue Seite *Firmware › Sonde: am Gerät messen*:**
- Sonde wählen und schreiben, verbinden.
- **Pins beobachten:** alle 96 GPIO 20-mal je Sekunde. Jede Änderung erscheint mit Pin, Index und Pegel, etwa
  „PTB13 (45): 1 → 0, Eingang“.
- Register lesen und schreiben (Schreiben nur in der Peripherie, mit Rückfrage).

**Kommandozeile:** `n8gd73 sonde info | gpio | lesen | bytes | schreiben | neustart`.

**Flasher:** Er prüft jetzt die Startsignatur, die der Bootloader verlangt, statt des Anfangs der Originalfirmware. Ein
Abbild ohne `2C 11 01 C0` würde der Bootloader nicht starten; App und Kommandozeile warnen dann.

**Linux:** Die udev-Regel enthält auch die Sonde (`1209:0001`). Dafür `install-udev.sh` erneut ausführen.

**Doku:** [docs/sonde.md](docs/sonde.md) mit Ablauf, Sicherheit, Protokoll und Quellen; Fahrplan und README
aktualisiert.

**Ungetestet:** Die Sonde ist am Funkgerät noch nicht gelaufen. Startet sie nicht oder meldet sie sich nicht, bleibt
das Display dunkel und der Rechner findet kein Gerät. Dann PTT halten, einschalten und v1.06 zurückschreiben.

## 0.4.2 – 07.12.2026 – RepeaterMap: Umkreissuche mit Bemerkungen, CTCSS und Farbcode

Der Knopf **„RepeaterMap um … laden“** unter *CPS › Relais & RepeaterMap* nutzt jetzt die Umkreissuche von
repeatermap.de (`aroundme.php`) statt der Textsuche. Auch sie braucht keinen Zugangsschlüssel.

**Neu:**
- Die App fragt gezielt **FM und DMR auf 70 cm** an, also nur das, was das GD-73 kann. Mittelpunkt ist dein Locator.
- Der Umkreis wird auf die Stufen der Seite aufgerundet (25, 50, 100 oder 150 km). Danach filtert die App genau auf
  den eingestellten Umkreis.
- Die **Bemerkungen** der Einträge werden übernommen und in der Liste gezeigt (Echolink-Node, Netz, Sysop-Hinweise).
- **CTCSS-Ton aus den Bemerkungen:** „CTCSS 88,5 Hz“, „Subton 67 Hz“ oder „123 Hz“ werden erkannt und als Ton des
  FM-Kanals übernommen. Nur die 50 üblichen Töne zählen, der Rufton 1750 Hz nicht.
- **Farbcode aus den Bemerkungen:** „CC1“, „Color Code 3“ oder „Farbcode 7“ setzt den Farbcode des DMR-Kanals. Ohne
  Angabe bleibt CC 1.
- Der Parser findet die Spalten über die Kopfzeile. Er liest damit die Such- und die Umkreisseite, auch als
  gespeicherte Datei (Import nimmt jetzt auch `.html`).
- Test gegen eine echte Umkreisseite um JO41OR (51 Einträge, 38 davon FM/DMR).

**Hardware:** Ein erstes Platinenfoto zeigt RF-Chip **AT1846S** und SPI-Flash **ST M25PE16** (2 MB). Eingetragen in
[docs/hardware-gd73.md](docs/hardware-gd73.md).

## 0.4.1 – 07.12.2026 – Flasher: Wiederholung nach 10 ms

Zweiter vollständiger Lauf am GD-73 mit 0.4.0: v1.06 in **7 Minuten** statt 49 (8241 Pakete in 428 s). Die Firmware
startet normal.

**Was der Vergleich zeigt:** 2542 Pakete brauchten eine Wiederholung, fast genauso viele wie mit 300 ms (2571). Im
Mittel waren es 3,0 Wiederholungen je betroffenes Paket, mit 300 ms 3,7. Das Funkgerät braucht also eine Anzahl
weiterer Sendungen, keine Wartezeit. Von den 428 s waren 389,5 s Warten auf die nächste Wiederholung.

**Geändert:**
- Ein Paket ohne Bestätigung geht nach **10 ms** noch einmal raus statt nach 50 ms. Bleibt die Zahl der Wiederholungen
  gleich, sinkt die Laufzeit auf rund 2 Minuten.
- `n8gd73 write --resend-ms` steht jetzt standardmäßig auf 10.
- [docs/update-protokoll.md](docs/update-protokoll.md): beide Läufe im Vergleich.

## 0.4.0 – 07.12.2026 – Flasher am GD-73 bestätigt, Originalfirmware v1.06, schnelleres Schreiben

**Erster vollständiger Lauf am Funkgerät.** Mit 0.3.6 lief das Schreiben am GD-73 durch: v1.05 auf ein Gerät mit
v1.06 (Downgrade), 8240 Pakete in 49 min. Danach startete die Firmware normal. Der Flasher funktioniert also, und der
Update-Weg ist am Gerät bestätigt.

**Was der Lauf zeigt:**
- 2571 der 8240 Pakete brauchten eine Wiederholung, insgesamt 9567 Wiederholungen. Meist reichte eine, einzelne
  Pakete brauchten bis zu sieben.
- Das Funkgerät übernimmt jedes Paket nur einmal, auch wenn es mehrfach ankommt. Sonst hätte die Firmware nicht
  gestartet. Wiederholungen sind also sicher.
- Fast die ganzen 49 Minuten waren Warten auf die nächste Wiederholung (300 ms).

**Neu:**
- **Originalfirmware v1.06** (27.01.2021, neueste von Radioddity) lädt die App und die Kommandozeile direkt bei
  Radioddity und prüft die Prüfsumme. Änderung laut Radioddity: Beim Suchlauf auf Digitalkanälen zeigt das Display
  den Kanalnamen statt der Frequenz.
- **v1.05 bleibt wählbar**, zum Beispiel für ein Downgrade. Unter *Firmware › Firmware flashen* gibt es je einen Knopf
  für v1.06 und v1.05; geladene Versionen werden gespeichert und beim nächsten Start wieder erkannt.
- Die Seite zeigt bei einer Originalfirmware Version, Datum und die Änderungen laut Radioddity.
- Kommandozeile: `n8gd73 fetch --version 1.05` lädt eine ältere Version, ohne Angabe die neueste.

**Schneller:**
- Ein Paket ohne Bestätigung geht schon nach **50 ms** noch einmal raus statt nach 300 ms. Rechnerisch sinkt die
  Wartezeit damit von rund 48 auf etwa 8 Minuten oder weniger, falls die Wiederholungen nur das Abholen der
  Bestätigung anstoßen.
- Kommandozeile: `n8gd73 write <datei> --resend-ms 50 --gap-ms 3` zum Feinabstimmen.
- Am Ende steht im Protokoll eine Verteilung („Wiederholungen je Paket: 1×: …, 2×: …, 5+×: …“) und die Wartezeit
  dafür. Damit lässt sich der nächste Schritt bewerten.

**Doku:** [docs/update-protokoll.md](docs/update-protokoll.md) mit dem gemessenen Lauf und einer Tabelle der
Originalfirmwares, Fahrplan Schritt 6 erledigt, README und Hardware-Seite auf v1.06 ergänzt.

## 0.3.6 – 07.12.2026 – Flasher: verlorene Pakete schnell nachschicken

Vierter Test am GD-73 mit 0.3.5: Die meisten Pakete waren jetzt nach 2–3 ms bestätigt (Pakete 2–5, 7, 9, 10, 12–19 …).
Einzelne Pakete (1, 6, 8, 11, 20, 21, 28, 31, 36, 37) bekamen aber nie eine Bestätigung, solange der Flasher nur las –
erst nach einer Wiederholung kam sie, sofort. Mit 6 s bis zur Wiederholung war das elendig langsam, bei Paket 37 reichten
auch vier Wiederholungen in 30 s nicht.

**Deutung:** Das erste Exemplar dieser Pakete geht verloren, während das Funkgerät noch Flash schreibt.

**Geändert:**
- Wiederholung schon nach **300 ms** ohne Bestätigung statt nach 6 s.
- **3 ms Pause** nach jeder Bestätigung, bevor das nächste Paket rausgeht, damit das Funkgerät fertig schreiben kann.
- Späte Bestätigungen eines früheren Pakets werden übersprungen statt als Bestätigung des aktuellen gezählt.
- Das Protokoll bleibt kurz: höchstens 30 Zeilen zu Wiederholungen, am Ende eine Zusammenfassung („Fertig: … Pakete in
  … s, … davon mit Wiederholung“).
- Tests: Pakete gehen beim ersten Mal verloren (Muster vom GD-73) – Schreiben unter 2 s, Abbild unverändert; späte
  Bestätigung wird übersprungen.

## 0.3.5 – 06.12.2026 – Flasher liest die Bestätigungen richtig (schnell statt 6 s je Paket)

Dritter Test am GD-73 mit 0.3.4: Das Schreiben lief, aber elendig langsam und brach bei Paket 81 nach 30 s ab. Das
Protokoll zeigt das Muster: Fast jede Bestätigung kam erst unmittelbar nach einer Wiederholung (6 s), und einige
„Antworten ohne ACK“ begannen mit Nullen.

**Ursache:** Der Flasher hat bis zu 1024 Byte auf einmal gelesen. Das GD-73 schickt, solange die Bestätigung noch
nicht bereit ist, volle 64-Byte-Pakete aus Nullbytes. Bei einer 1024-Byte-Lesung wartet libusb nach jedem vollen Paket
auf weitere; die kurze Bestätigung hing dann hinten an den Nullen (und wurde übersehen) oder ging bei einer
Zeitüberschreitung ganz verloren.

**Behoben:**
- Jede Lesung holt höchstens ein USB-Paket (64 Byte).
- Die Antwort wird ab dem ersten `h!` gesucht, auch wenn Nullbytes davor stehen.
- Daten, die bei einer Zeitüberschreitung schon angekommen sind, werden nicht mehr verworfen.
- Neuer Test: Null-Pakete und Bestätigung in einer Lesung – das Schreiben läuft ohne Wiederholung durch.
- [docs/update-protokoll.md](docs/update-protokoll.md) beschreibt die 64-Byte-Regel.

## 0.3.4 – 06.12.2026 – Flasher wartet, während das GD-73 Flash schreibt

Zweiter Test am GD-73 mit 0.3.3: Pakete 1 bis 4 wurden bestätigt, bei Paket 5 brach das Schreiben mit „Keine
Bestätigung für Paket 5“ ab. Das Protokoll zeigt, warum:

- Die Bestätigung sieht aus wie erwartet: `68 21 00 06 84 d8 02 00 01 00 10` (ACK, Zähler 1).
- Bei Paket 5 – nach gut 256 Byte, also der ersten vollen Flash-Seite – antwortet das Funkgerät eine Weile nur mit
  **Nullbytes**, während es die Seite schreibt. Der Flasher hat diese als „fremde Antwort“ gezählt und nach 100 davon
  aufgegeben, nach wenigen Millisekunden.

**Behoben:**
- Nullbytes und leere Lesungen zählen jetzt als „Funkgerät beschäftigt“. Der Flasher wartet weiter (kurze Pause
  zwischen den Abfragen), wiederholt dasselbe Paket erst nach 6 s ohne gültige Antwort und gibt erst nach 30 s auf.
- Die Zeitgrenzen sind jetzt echte Zeiten statt Zählern, unabhängig davon, wie schnell USB antwortet.
- Das Protokoll fasst Nullbytes zusammen („bestätigt nach … ms und … Null-Antworten“) statt jede einzeln
  aufzuführen.
- Neue Tests: 500 Null-Antworten bei Paket 5 (kein Abbruch, nichts doppelt), Wiederholung nach Zeit, Abbruch nach Zeit.
- [docs/update-protokoll.md](docs/update-protokoll.md): gemessene Bestätigung und das Verhalten beim Seitenschreiben.

## 0.3.3 – 06.12.2026 – Freenet entfernt

Das GD-73 ist ein UHF-Gerät; Freenet (149 MHz) kann es nicht senden. Deshalb ist Freenet für dieses Gerät komplett
entfernt:

- **Regeln:** Freifunk heißt jetzt nur noch PMR446 (16 Kanäle, FM und DMR446, höchstens 500 mW). 149 MHz ist kein
  anmeldefreies Band mehr, auch nicht für ein anderes Geräteprofil.
- **Grenzstreifen Belgien/Polen** entfällt (betraf nur Freenet): kein Schalter mehr unter *Betriebsart*, kein Feld in
  den Grundeinstellungen. Bit 1 im Einstellungsblock ist jetzt reserviert (0). Ältere Sicherungen mit „grenzgebiet“
  lassen sich weiter laden, der Wert wird ignoriert.
- **Pläne:** kein Freenet-Abschnitt im Bandplan, kein Frequenzplan „Freenet“.
- **Oberfläche:** Texte auf *Betriebsart AFU / Freifunk* und in den Grundeinstellungen nennen nur noch PMR446.
- Spezifikation ([docs/spec/betriebsart.md](docs/spec/betriebsart.md)), Einstellungsblock, README, Hardware-Notizen
  und Screenshots angepasst. Das N8-GD-88 behält Freenet und Grenzstreifen.

## 0.3.2 – 06.12.2026 – Flasher: Zeitverhalten wie das Herstellerprogramm

Erster Test am GD-73: Chip-ID lesen und Update-Modus klappen (Chip-ID `0X34009550`), der Dateikopf wird bestätigt,
dann brach das Schreiben bei Paket 2 mit „Keine Bestätigung für Paket 2“ ab.

**Ursache:** Der Flasher wartete nach jedem Paket nur 3 s und schickte das Paket bei jeder Antwort ohne ACK sofort noch
einmal. Das Herstellerprogramm macht das anders: Es fragt mit 60 ms Zeitlimit ab, überliest fremde Antworten (etwa ein
nachlaufendes „h!C“ nach dem Dateikopf) ohne zu wiederholen und schickt ein Paket erst nach ~6 s Stille erneut – so
lange braucht das Funkgerät, wenn es Flash löscht. Doppelte Pakete und zu kurze Wartezeit haben das Funkgerät aus dem
Takt gebracht.

**Behoben:**
- Dateikopf und Datenpakete laufen jetzt mit genau dem Zeitverhalten des Originals (Details:
  [docs/update-protokoll.md](docs/update-protokoll.md)): fremde Antworten nur zählen, Wiederholung nach 100 leeren
  Lesungen, Abbruch nach ~30 s Stille.
- Der Paketzähler steigt wie beim Original nur, wenn das Funkgerät ihn bestätigt.
- **Protokoll:** Die App schreibt jede Abweichung mit den empfangenen Bytes ins Protokoll (*System › Protokoll*, Zeilen
  mit „USB:“), dazu die Antwort auf Paket 1. Die Kommandozeile gibt sie auf stderr aus.
- Tests mit dem simulierten Funkgerät: nachlaufendes „h!C“ (kein Paket doppelt), 5,4 s Pause beim Löschen (kein
  vorzeitiges Wiederholen), Wiederholung nach 6 s, falsch bestätigter Zähler.

**Nach einem Abbruch:** Funkgerät ausschalten, mit gedrückter PTT neu in den Update-Modus starten und das Schreiben
neu beginnen. Der Bootloader bleibt erhalten.

## 0.3.1 – 06.12.2026 – RepeaterMap nach Locator

- **Relais im Umkreis direkt von repeatermap.de**, ohne Zugangsschlüssel: *CPS › Relais & RepeaterMap* lädt mit dem
  eingetragenen Locator (z. B. JO41OR) die Umkreissuche (`repeatermap.de/search.php?q=JO41OR`). FM- und DMR-Relais
  kommen nach Entfernung sortiert mit Locator, Entfernung und Standort an; C4FM, D-STAR und Co. lässt der Import weg.
  CTCSS und Farbcode nennt die Suchseite nicht (DMR: CC 1) – bitte im Kanal prüfen. Eine im Browser gespeicherte
  Suchseite lässt sich auch als Datei laden.
- Kern: `repeatermapSucheUrl`, `parseRepeatermapSuche` (erkennt auch `parseRelaisDatei`), Test mit einer Seite gleichen
  Aufbaus; an einer echten Suche geprüft (31 Relais um JO41OR, 21 davon für das GD-73A im Umkreis von 50 km).
- Spezifikation: N8-GD-88 v26.12b13 hat jetzt dieselben Regeln (Freenet digital, Grenzstreifen, Umschalten am Gerät
  und im CPS); die GD-73-Firmware übernimmt sie von dort.
- Doku, Datenschutzerklärung und Screenshot der Relais-Seite angepasst.
- **Test-Releases automatisch:** Steht in `VERSION` eine neue Version, baut GitHub Actions bei einem Push auf `main`
  die Pakete für Linux, Windows und macOS und veröffentlicht sie als Vorabversion mit Prüfsummen (`SHA256SUMS`) und
  diesem Abschnitt als Text – wie beim N8-GD-88.

## 0.3.0 – 06.12.2026 – Betriebsart AFU/Freifunk, Grundeinstellungen, Band- und Frequenzpläne, RepeaterMap

**Betriebsart Amateurfunk / Freifunk**
- Neue Seite *Gerät › Betriebsart AFU / Freifunk* zum Umschalten, Anzeige `AFU` (N8-Blau) oder `FREI` (Grün) in der
  Kopfzeile.
- Freifunk: Senden nur auf PMR446 (16 Kanäle zu 12,5 kHz, FM und DMR446, höchstens 500 mW) und Freenet (6 Kanäle zu
  12,5 kHz, FM und DMR, höchstens 1 W; im 10-km-Grenzstreifen zu Belgien/Polen 0,5 W). Empfang bleibt überall frei.
- Amateurfunk: alles im Sendebereich des Geräts frei; auf den PMR446-Kanälen gelten trotzdem 500 mW und 12,5 kHz.
- Jede Aussendung auf einem anmeldefreien Kanal endet nach spätestens 180 s (Vfg. 45/2025 verweist auf ETSI EN 303 405).
- Freenet ist nach Vfg. 45/2025 (gültig bis 30.09.2035) auf den 12,5-kHz-Kanälen auch digital erlaubt – das ist
  eingebaut. Das GD-73 ist ein UHF-Gerät und kann Freenet nicht senden; das CPS zeigt das an.
- Geräteprofile GD-73A (406,1–470 MHz, 0,5/2 W) und GD-73E (PMR446, fest 0,5 W).
- Spezifikation für die Firmware: [docs/spec/betriebsart.md](docs/spec/betriebsart.md) – Menüeintrag, Statuszeile,
  Entscheidung beim Senden, Leistungstaste.

**Grundeinstellungen (CPS)**
- Rufzeichen, DMR-ID, Gerätename, zwei Startzeilen, Sprache, Leistung, Squelch, VOX, Sendezeitbegrenzung,
  Beleuchtung, Farbcode, Zeitschlitz, Tastenton, automatische Tastensperre, Akku sparen; Prüfung mit Fehlern und
  Hinweisen.
- **Sichern und laden** als JSON-Datei, **Profile** in der Datenbank, **Voreinstellungen**: N8-Standard, Amateurfunk DL,
  Freifunk PMR446, GD-73E.
- **Einstellungsblock** (128 Byte, CRC-16) für die Firmware exportieren:
  [docs/spec/einstellungsblock.md](docs/spec/einstellungsblock.md).

**Kanäle, Band- und Frequenzpläne, Relais**
- Kanalliste mit Sendeprüfung je Kanal (frei, Leistung begrenzt, gesperrt, nur hören), Leistung je Kanal wählbar,
  Export als Frequenzplan.
- Bandplan IARU Region 1 (DL) mit PMR446 und Freenet; eigene Bandpläne als JSON oder CSV importieren.
- Frequenzpläne: PMR446 FM, DMR446, Freenet, 70 cm FM-Simplex, 70 cm DMR-Simplex, 70-cm-Relais-Raster; eigene als
  JSON, CSV oder CHIRP-CSV importieren. Beispieldateien in [docs/import](docs/import).
- Relais: repeatermap.de (JSON-Export oder URL mit eigenem Zugangs-Token), RadioID.net (rptrs.json), CHIRP-CSV;
  Filter nach Sendebereich, Locator und Umkreis; Übernahme als Kanäle (DMR je Zeitschlitz ein Kanal).

**Datenbank und Sicherheit**
- Alle CPS-Daten in einer verschlüsselten SQLite-Datenbank (SQLite3MultipleCiphers, ChaCha20-Poly1305, Schlüssel per
  PBKDF2-HMAC-SHA256). Beim ersten Start legt ein Schritt-für-Schritt-Assistent das Salz an, ein Passwort ist optional.
- Konfiguration und Datenbank werden auf Linux/macOS auf `600` (nur der Nutzer) gesetzt und geprüft.
- Neue Seite *System › Datenbank & Sicherheit*: Status der Verschlüsselung, Passwort ändern oder entfernen.

**Oberfläche**
- Menübaum um die Gruppe *CPS* erweitert; gleich hohe Blöcke werden jetzt wirklich ausgemessen (vorher konnten
  Eingabefelder in zwei Spalten überlaufen).

**Tests**
- Kern: 38 Tests (neu: Freifunk-Regeln, Grundeinstellungen mit Block und CRC, Pläne, Relais-Formate, Locator,
  Beispieldateien). App: Umschalten der Betriebsart, verschlüsselte Datenbank (falsches Passwort, Daten bleiben,
  Dateirechte).

## 0.2.0 – 06.12.2026 – Alles in Dart

Das ganze Projekt läuft jetzt auf Dart. Die Python-Werkzeuge aus 0.1.0 sind entfernt; ihre Aufgaben übernehmen der
Dart-Kern, die Kommandozeile und die neue Flutter-App.

**Kern `packages/n8_gd73`**
- `protocol.dart`: Pakete, RFC-1071-Prüfsumme und Aufteilung des Abbilds. Die gebauten Pakete sind byte-gleich mit
  der Python-Fassung aus 0.1.0 (nachgeprüft an der Originalfirmware: 8.241 Pakete).
- `libusb.dart`: USB über `dart:ffi` direkt an libusb-1.0 – keine weiteren Pakete nötig. Sucht die Bibliothek neben
  der App (Windows, macOS-Bundle) und im System (Linux, Homebrew).
- `flasher.dart`: Ablauf Chip-ID → Update-Modus → Dateikopf → Datenpakete, bricht bei falschem Paketzähler ab;
  austauschbarer Übertragungsweg für Tests.
- `analyze.dart`: Ladeadresse und Funktionskarte gegen die DM-32UV-Analyse (gleiches Ergebnis wie 0.1.0: 168
  Funktionen, 85 exakt).
- `stock.dart`: lädt die Originalfirmware v1.05 von Radioddity, entpackt sie und prüft die SHA-256.
- Kommandozeile `n8gd73` mit `id`, `write`, `packets`, `fetch`, `analyze`. `write` verweigert Dateien, die nicht wie
  die Originalfirmware beginnen, außer mit `--force`.
- Tests: Prüfsumme, Paketaufbau, Reste im Puffer wie beim Original, Abbild in Originalgröße, kompletter Schreibvorgang
  gegen ein simuliertes Funkgerät (prüft jedes Paket), Abbruch bei falschem Zähler, Größengrenze, Originalfirmware.

**App `app` – N8-GD-73 Flasher (Flutter, Windows/Linux/macOS)**
- N8-Design wie beim N8-GD-88: Kopfzeile nach Vorbild des ADN-FRN-Servers, Menübaum links mit standardmäßig
  zugeklappten Gruppen, gleich hohe Blöcke über die ganze Breite.
- Seiten: Übersicht, Verbindung (Chip-ID lesen), Firmware flashen (Originalfirmware laden oder Datei wählen,
  Prüfsumme, Fortschritt), Firmware-Analyse, Protokoll, Über & Impressum mit Datenschutz.
- USB läuft in einem eigenen Isolate, die Oberfläche bleibt während des Schreibens flüssig.
- Sicherheitsabfrage vor dem Schreiben; Hinweis, wenn eine Datei nicht wie die Originalfirmware beginnt.
- Vollständiges N8-Icon-Set für Windows (`app_icon.ico`), macOS (16–1024 px) und das Linux-Fenster; Programmname
  `n8-gd73`, Fenstertitel „N8-GD-73“.
- macOS: Berechtigungen für USB, Netzwerk (Download) und gewählte Dateien.

**Linux**
- udev-Regel `packaging/linux/60-n8-gd73.rules` und `install-udev.sh`, das Besitzer und Rechte der Regel prüft und
  korrigiert, die Gruppe `plugdev` anlegt und den Nutzer einträgt ([docs/linux-udev.md](docs/linux-udev.md)).

**Builds**
- GitHub Actions: Tests für Kern und App, Pakete für Linux (tar.gz), Windows (zip mit `libusb-1.0.dll`) und macOS
  (App mit gebündelter libusb). Ein Tag `v*` erzeugt ein Release mit dem passenden Abschnitt aus diesem Changelog.

**Doku**
- README mit Screenshots der App, Bauanleitung und Installation je System; Protokoll- und Hardware-Doku auf die
  Dart-Dateien umgestellt; Fahrplan um einen Hinweis zur Firmware-Basis (C auf dem Funkgerät, Clean-Room-Regeln von
  RadioFoundry) ergänzt.

## 0.1.0 – 06.12.2026 – Analyse-Grundlage

Erster Stand des Projekts. Noch keine Firmware zum Flashen.

**Herstellerfirmware untersucht** (`GD_73_V1.05A.bin` aus dem Radioddity-Paket v1.05)
- Das Abbild ist **nicht verschlüsselt**; uC/OS und die Kennung `walkie-talkie-C7000` sind direkt lesbar.
- **Ladeadresse 0x0301A000** bestimmt: 98,4 % der absoluten Flash-Zeiger fallen ins Abbild, und nur mit dieser Basis
  zeigen Zeiger auf alle Menütexte. Darunter liegt ein 104 KB großer Bootloader, den das Update nicht anfasst.
- Interner Gerätename **SD530K** (aus den Codeplug-Vorlagen der CPS).

**Update-Protokoll dokumentiert** (`docs/update-protokoll.md`)
- Aus dem .NET-Herstellerprogramm `UsbUpgrade.exe` übernommen: USB-Bulk mit VID 0x1206 / PID 0x0227, Ein-Byte-Befehle
  (Update-Modus, Chip-ID, Start), 64-Byte-Pakete mit RFC-1071-Prüfsumme, 53 Byte Nutzdaten je Paket.
- Keine Verschlüsselung, keine Signatur.

**Werkzeuge**
- `tools/gd73_flash.py` – N8-Flasher für die Kommandozeile (pyusb, Windows/Linux/macOS): Chip-ID lesen, Firmware
  schreiben, Pakete ohne Gerät bauen (`--dry-run`, `--dump`). Bricht bei falschem Paketzähler ab, statt wie das
  Original weiterzuschreiben. **Am Gerät noch ungetestet.**
- `tools/gd73_analyze.py` – Ladeadresse und Funktionskarte gegen die DM-32UV-Analyse (awkaplan/dm32uv-re).
- `tools/fetch_stock.sh` – lädt das Herstellerpaket und prüft die SHA-256; Herstellerdateien bleiben außerhalb des Repos.
- `data/gd73_function_map.json` – 168 wiedererkannte Funktionen (85 byte-gleich), darunter der Modem-/Vokoder-Block
  bei 0x03069000–0x03073000.
- `tests/test_flash_protocol.py` – Prüfsumme, Paketaufbau, Aufteilung eines Abbilds in Originalgröße.

**Projekt**
- README, Hardware-Notizen, Fahrplan, Impressum, Datenschutzerklärung, vollständiges N8-Icon-Set (`docs/icons/`).
