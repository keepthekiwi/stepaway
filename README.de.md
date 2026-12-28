# Nachtwache (StepAway)

**Dein Mac arbeitet weiter, auch wenn du kurz weg bist.**

[Webseite](https://keepthekiwi.github.io/stepaway/?lang=de) | [Download](https://github.com/keepthekiwi/stepaway/releases/latest) | [English](README.md)

Nachtwache macht alle Bildschirme schwarz und hält deinen Mac wach. Deine Programme und Agenten laufen weiter. Sieht die Kamera jemanden, macht Nachtwache ein Foto. Auf Englisch, auf GitHub und im Download heißt die App StepAway.

## So funktioniert’s

![Animation: Ein Mac wird schwarz und arbeitet weiter, während die Besitzerin weg ist. Jemand kommt näher, und die Kamera macht ein Foto. Als die Person tippt, sperrt sich der Mac. Die Besitzerin kommt zurück und gibt ihr Passwort ein. Die Arbeit ist fertig.](docs/img/so-funktioniert-es-animation.webp)

- **Einschalten.** Klick auf das Auge in der Menüleiste. Mit einem Rechtsklick öffnest du das Menü. Solange es nichts zu zeigen gibt, geht die Beleuchtung deines MacBook-Displays ganz aus und sofort wieder an, wenn jemand näher kommt oder deinen Mac anfasst. Externe Monitore zeigen Schwarz und bleiben beleuchtet, deine Fenster bleiben, wo sie sind, und dein Mac arbeitet weiter. Damit du Zeit zum Weggehen hast, macht Nachtwache in den ersten 30 Sekunden keine automatischen Fotos, auch wenn jemand tippt oder klickt. Bleibst du länger am Mac, wartet es mit Fotos von Leuten in der Nähe, bis die Kamera 10 Sekunden lang niemanden mehr am Mac gesehen hat. Die Wartezeit kannst du in den Einstellungen ändern, und bei der zweiten falschen Taste sperrt sich dein Mac trotzdem.
- **Wenn jemand vorbeikommt.** Über die eingebaute Kamera erkennt Nachtwache Menschen und macht bis zu drei Fotos pro Besuch, danach eins pro Minute, wenn jemand bleibt.
- **Wenn jemand tippt.** Die erste falsche Taste oder ein Klick löst ein Foto aus. Für Tasten und Klicks gibt es höchstens alle 3 Sekunden ein Foto, auch wenn schon drei vom Besuch da sind. Bei der zweiten falschen Taste sperrt sich der Mac. Er bleibt wach. Du entsperrst ihn wie gewohnt mit deinem Passwort.
- **Wenn du zurückkommst.** Solange der Mac noch entsperrt ist, drück deinen Buchstaben dreimal zügig, mit höchstens 2 Sekunden Pause. Voreingestellt ist G. Such dir im Menü einen eigenen Buchstaben aus, damit ihn nicht jeder kennt. Wenn du entsperrst, löscht Nachtwache die automatischen Fotos der letzten 15 Sekunden, bevor sie bei Telegram landen. Warst du seit dem Einschalten gar nicht weg, löscht es alle automatischen Fotos auf dem Mac und meldet nichts. Es wartet 15 Sekunden mit dem Versand, aber wenn falsche Tasten deinen Mac sperren, bleiben die Fotos von davor erhalten und gehen sofort raus. Das kannst du in den Einstellungen abschalten, und mit „Foto“ bekommst du weiter wie gewohnt ein Bild.
- **Fotos per Telegram bekommen.** Wenn du jedes neue Foto bekommen oder bei deinem eigenen Bot mit „Foto“ eins anfordern willst, klick in den Einstellungen auf „Anleitung“. Du kannst beide Optionen einzeln einschalten. Das geht auch bei normalem Bildschirm, solange Nachtwache läuft und dein Mac wach und online ist.
- **Alarm per Telegram auslösen.** Wenn du in den Einstellungen „Lauter Alarm, wenn ich ‚Alarm‘ schreibe“ einschaltest und deinem Bot „Alarm“ schickst, spielt dein Mac 10 Sekunden lang eine Sirene in voller Lautstärke. Sie kommt aus den eingebauten Lautsprechern, auch wenn der Ton aus ist oder Kopfhörer verbunden sind. Danach ist die Lautstärke wieder wie vorher.
- **Kurz warnen.** Wenn du in den Einstellungen „Lauter Piepton, wenn ich ‚Piep‘ schreibe“ einschaltest und deinem Bot „Piep“ schickst, piept dein Mac einmal 1 Sekunde lang, genauso laut wie beim Alarm.
- **Alle Wörter anzeigen.** Schreib deinem Bot „Help“ oder „Hilfe“, dann bekommst du alle Wörter, die du eingeschaltet hast, mit einer kurzen Beschreibung. Dieselbe Liste kommt, wenn der Bot mit deiner Nachricht nichts anfangen kann. /foto, /piep und /alarm kannst du darin direkt antippen.

Wenn jemand näher kommt, geht auf dem schwarzen Bildschirm ein Auge auf und schaut der Person hinterher. Kommt sie noch näher, erscheint für ein paar Sekunden ein Spruch, aus nächster Nähe wird das Auge rot. Tippt oder klickt jemand oder bewegt die Maus, erscheinen Auge und Spruch auch, und wenn die Person weggeht, wird der Bildschirm wieder schwarz. Den Standardspruch „Geh weg, lass mich in Ruhe arbeiten.“ kannst du in den Einstellungen ändern oder abschalten.

Wenn es sehr dunkel ist, leuchten die Bildschirme die ganze Zeit schwach, damit die Kamera etwas sieht. Wenn sich etwas bewegt, werden sie für ein paar Sekunden heller. Im Dunkeln werden die Bildschirme heller, wenn jemand näher kommt. Fürs Foto werden sie kurz ganz weiß, damit du die Person erkennst. Nach jedem Foto laufen kleine Wellen um die Kamera.

Hängt dein Mac am Netzteil, läuft die Kamera durchgehend. Im Akkubetrieb schaltet Nachtwache von selbst um: Über 50 % bleibt die Kamera an, prüft aber seltener, und bei 21 bis 50 % schaut sie etwa alle 30 Sekunden kurz hin. Bei 20 % oder weniger geht sie erst an, wenn jemand die Maus oder Tastatur benutzt. Solange jemand zu sehen ist, bleibt die Kamera an, aber bei 50 % oder weniger kann sie jemanden verpassen, der vorbeikommt, ohne etwas anzufassen.

In den Einstellungen kannst du die Kamera wie gewohnt anlassen, mit automatischem Stromsparen im Akkubetrieb, oder unter „Kamera“ den Energiesparmodus wählen. Den findest du auch per Rechtsklick aufs Auge. Im Energiesparmodus geht die Kamera bei einer Taste, einem Klick oder einer Mausbewegung an und macht sofort ein Foto. Auge, Spruch und weitere Fotos gibt’s wie gewohnt. Ist 1, 2 oder 3 Minuten lang niemand zu sehen und bleiben Maus und Tastatur unbenutzt, geht die Kamera aus. Solange sie aus ist, gibt’s kein Foto, wenn jemand nur vorbeigeht oder auf deinen Bildschirm schaut.

In den Einstellungen unter „Reichweite“ ist der Raum-Modus (70 %) voreingestellt. Dann reagiert Nachtwache auch auf Leute, die ein paar Schritte entfernt sind. Im Nah-Modus (30 %) macht es erst Fotos und zeigt das Auge, wenn jemand bis auf etwa einen Meter an deinen Mac herankommt. Im Eigen-Modus stellst du die Empfindlichkeit von 10 bis 100 % selbst ein: Je höher der Wert, desto weiter reicht sie, und die Wellen zeigen dir die Reichweite des gewählten Modus. Tasten, Klicks und Mausbewegungen wirken in allen drei Modi gleich. Mit einem Rechtsklick aufs Auge kannst du den Modus wählen und den Fotoversand per Telegram ein- oder ausschalten.

Falsche Tasten und Klicks zählen erst 2 Sekunden nach dem Einschalten. Die Kamera braucht meist höchstens 10 Sekunden.

## Was du wissen solltest

- Bis zur zweiten falschen Taste sind die Bildschirme nur verdeckt. Wer deinen Buchstaben kennt, kommt rein. Programme, die schon laufen, können Nachtwache beenden. Wenn du etwas Sensibles offen hast, nutz den Sperrbildschirm von macOS.
- Agenten, die den Bildschirm brauchen, sehen Schwarz. Terminal, Editoren und Hintergrundjobs laufen weiter. Screenshots vom ganzen Bildschirm bleiben schwarz. Apps mit Zugriff auf die Bildschirmaufnahme können einzelne Fenster weiter aufnehmen. Tools, die tippen oder klicken, können Fotos auslösen und deinen Mac sperren.
- Ein MacBook kann zugeklappt oder im Akkubetrieb einschlafen. Auch bei schwarzem Bild brauchen die Bildschirme und die Kamera Strom.
- Die Kamera kann jemanden übersehen, etwa im Dunkeln, von der Seite oder wenn sie verdeckt ist. Ihr grünes Licht leuchtet, solange sie läuft.
- Je nach Ort musst du anderen Bescheid sagen, wenn du sie fotografierst, oder das Fotografieren ist dort verboten. In den Einstellungen kannst du die Fotos abschalten. Für Fotoanfragen per Telegram gibt es dort einen eigenen Schalter.

## Voraussetzungen

- macOS 15 (Sequoia) oder neuer. Getestet auf macOS 27 mit Apple-Chip.
- Für Fotos brauchst du die eingebaute Kamera eines MacBook oder iMac. Der Rest funktioniert auch ohne Kamera.
- Im Download ist auch eine ungetestete Version für Intel-Macs.
- Zum Selbstbauen brauchst du Xcode 26 oder neuer (Swift 6.2).

## Installieren

1. Lade `StepAway.zip` von der [neuesten Version](https://github.com/keepthekiwi/stepaway/releases/latest). Entpack die Datei und zieh die App in den Ordner „Programme“.
2. Öffne die App. Klick bei der Warnung von macOS auf „Fertig“.
3. Geh innerhalb von etwa einer Stunde zu „Datenschutz & Sicherheit“ in den Systemeinstellungen. Scroll nach unten, klick auf „Dennoch öffnen“, bestätige und gib dein Mac-Passwort ein.
4. Klick im ersten Fenster auf „Später“. Mach dann einen Rechtsklick auf das Auge in der Menüleiste, öffne die Einstellungen und klick auf „Testfoto machen“. Erlaube den Kamerazugriff. Nach jedem Update fragt macOS noch mal.

Apple hat die App nicht geprüft. StepAway hat weder eine Developer ID noch eine Beglaubigung von Apple. Dafür wäre ein bezahltes Entwicklerkonto nötig. Öffne die App nur, wenn du der Quelle vertraust. Du kannst dir auch den Code ansehen und die App selbst bauen.

```bash
git clone https://github.com/keepthekiwi/stepaway.git
cd stepaway
scripts/install.sh
```

`scripts/uninstall.sh` entfernt die selbst gebaute App und deinen Telegram-Zugangscode. Deine Fotos bleiben.

## Datenschutz

Telegram ist standardmäßig aus. Ohne Telegram geht Nachtwache nie ins Netz. Wenn du Fotoanfragen, den Piepton oder den Alarm einschaltest, schaut Nachtwache laufend bei Telegram nach neuen Nachrichten. Ist alles drei aus, verbindet es sich nur, wenn du auf „Verbinden“ klickst oder es ein Foto sendet. Für Nachtwache brauchst du kein Konto, und es gibt weder Tracking noch eine Update-Prüfung. Mit Apples Vision-Framework erkennt Nachtwache Menschen direkt auf deinem Mac.

Nachtwache speichert die Fotos standardmäßig in `~/Pictures/StepAway` (im Finder unter Bilder > StepAway). Dort kann nur dein Benutzerkonto die Fotos lesen. In den Einstellungen kannst du den Ordner ändern und festlegen, wie lange die Fotos bleiben (1 bis 10 Tage, voreingestellt sind 10). Beim Start und dann alle 6 Stunden, solange es läuft, löscht Nachtwache Fotos, die mindestens so alt sind, direkt ohne Papierkorb. Wenn du ein Foto behalten willst, benenn es um oder verschieb es in einen anderen Ordner. Wenn iCloud oder ein Backup den Ordner sichert, können die Fotos auch dort landen.

Gesendete Fotos liegen auch bei Telegram und erscheinen im Chat mit deinem Bot, der nicht Ende-zu-Ende-verschlüsselt ist. Wenn Nachtwache ein Foto auf dem Mac löscht, bleibt es im Chat, bis du es dort löschst. Nachtwache speichert den Zugangscode nur auf deinem Mac in `~/Library/Application Support/StepAway/telegram.json`, unverschlüsselt und nur für dein Benutzerkonto lesbar. Um ihn zu löschen, leer das Feld und klick auf „Sichern“. Ohne Internet versucht Nachtwache bis zu einen Tag lang, das Foto zu senden, solange es läuft. Wenn Fotoanfragen an sind, kann jeder mit Zugriff auf dein Telegram-Konto ein Foto anfordern. Dasselbe gilt für den Piepton und den Alarm. Nachtwache reagiert nur auf Anfragen aus dem verbundenen Chat und ignoriert Nachrichten von anderen Leuten.

Nachtwache läuft ohne die App-Sandbox von macOS. Es nutzt die Hardened Runtime. Die Kamera ist die einzige Berechtigung.

## Für Entwickler

Nachtwache nutzt Swift und AppKit und hat keine Abhängigkeiten. Mit `swift test` startest du die Tests. Die Codekommentare sind auf Deutsch.

Zum Sperren nutzt Nachtwache `SACLockScreenImmediate` aus Apples privatem `login.framework`. Dafür gibt es keine öffentliche Funktion. Ein macOS-Update kann die Funktion kaputt machen. Wenn das Sperren fehlschlägt, versucht Nachtwache, den Bildschirm auszuschalten. Normalerweise bleiben die Bildschirme schwarz, und Nachtwache sagt dir bei deiner Rückkehr Bescheid.

Blockiert ein anderes Programm die Tastatur länger als 5 Sekunden, versucht Nachtwache ebenfalls, den Mac zu sperren. Klappt das nicht, gibt es die Bildschirme frei, damit du deinen Mac wieder bedienen kannst. Der Mac bleibt entsperrt.

`open -a StepAway --args -activate YES` startet Nachtwache direkt mit schwarzen Bildschirmen, wenn es noch nicht läuft.

## Danke sagen

Nachtwache ist für alle kostenlos. Wenn es dir hilft, freue ich mich über einen Stern auf GitHub oder über [einen Kaffee per PayPal](https://paypal.me/keepthekiwi).

## Lizenz

Copyright (C) 2026 keepthekiwi

[GPL-3.0](LICENSE). Du kannst StepAway nutzen, den Code lesen, es ändern und weitergeben. Bei jeder Weitergabe muss der Quellcode unter derselben Lizenz verfügbar sein. Es gibt keine Garantie, soweit das Gesetz das erlaubt.
