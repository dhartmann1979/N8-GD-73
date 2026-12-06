<!-- SPDX-License-Identifier: MIT -->
# Datenschutzerklärung

## Werkzeuge und Firmware

Die App und die Kommandozeile laufen lokal und senden keine Daten an Server.

- Grundeinstellungen, Profile, Kanäle, importierte Pläne und das Protokoll liegen in einer verschlüsselten Datenbank
  auf deinem Rechner (SQLite3MultipleCiphers). Nichts davon wird übertragen.
- „Originalfirmware laden“ ruft das Firmware-Paket bei Radioddity ab (radioddity.s3.amazonaws.com, Amazon S3).
- „RepeaterMap … laden“ ruft die Umkreissuche von repeatermap.de mit deinem Locator ab (repeatermap.de/search.php).
  „Relaisliste laden“ ruft die Adresse ab, die du einträgst (z. B. radioid.net). Locator und Adresse werden in der
  verschlüsselten Datenbank gespeichert.
- Bei diesen Abrufen sieht der jeweilige Anbieter deine IP-Adresse.
Die spätere N8-GD-73-Firmware läuft nur auf deinem Funkgerät. Was über Funk geht (Sprache, DMR-ID, Rufzeichen,
Nachrichten), bestimmst du mit deinem Codeplug.

Keine Telemetrie, keine Konten, keine Werbung, keine Cookies.

## Dieses Repository

Das Repository liegt bei GitHub; beim Aufruf gelten die Bedingungen und die
[Datenschutzerklärung von GitHub](https://docs.github.com/de/site-policy/privacy-policies/github-general-privacy-statement).

Verantwortlich: Dennis Prohl, info(at)auf-der-nachtschicht.de
