# Nachtwache (StepAway)

**Dein Mac arbeitet weiter, auch wenn du kurz weg bist.**

[Webseite](https://keepthekiwi.github.io/stepaway/?lang=de) | [Download](https://github.com/keepthekiwi/stepaway/releases/latest) | [English](README.md)

Nachtwache macht alle Bildschirme schwarz und hält deinen Mac wach. Deine Programme und Agenten laufen weiter. Sieht die Kamera jemanden, macht Nachtwache ein Foto. Auf Englisch, auf GitHub und im Download heißt die App StepAway.

## So funktioniert’s

![Animation: Ein Mac wird schwarz und arbeitet weiter, während die Besitzerin weg ist. Jemand kommt näher, und die Kamera macht ein Foto. Als die Person tippt, sperrt sich der Mac. Die Besitzerin kommt zurück und gibt ihr Passwort ein. Die Arbeit ist fertig.](docs/img/so-funktioniert-es-animation.webp)

- **Einschalten.** Klick auf das Auge in der Menüleiste und wähle „Jetzt aktivieren“.
- **Wenn jemand vorbeikommt.** Über die eingebaute Kamera erkennt Nachtwache Menschen und macht bis zu drei Fotos pro Besuch. Wenn du zurückkommst, kann die Kamera auch dich fotografieren.
- **Wenn jemand tippt.** Die erste falsche Taste oder ein Klick löst ein Foto aus. Für Tasten und Klicks gibt es höchstens alle 3 Sekunden ein Foto, auch wenn schon drei vom Besuch da sind. Bei der zweiten falschen Taste sperrt sich der Mac. Er bleibt wach. Du entsperrst ihn wie gewohnt mit deinem Passwort.
- **Wenn du zurückkommst.** Solange der Mac noch entsperrt ist, drück deinen Buchstaben dreimal zügig, mit höchstens 2 Sekunden Pause. Voreingestellt ist G. Such dir im Menü einen eigenen Buchstaben aus, damit ihn nicht jeder kennt.

Wenn jemand näher kommt, geht auf dem schwarzen Bildschirm ein Auge auf und schaut der Person hinterher. Vor dem Mac erscheint für ein paar Sekunden ein Spruch, aus nächster Nähe wird das Auge rot. Tippt oder klickt jemand oder bewegt die Maus, erscheinen Auge und Spruch auch, und wenn die Person weggeht, wird der Bildschirm wieder schwarz. Den Standardspruch „Geh weg, lass mich in Ruhe arbeiten.“ kannst du unter „Einstellungen …“ ändern.

Falsche Tasten zählen erst 2 Sekunden nach dem Einschalten. Die Kamera braucht meist höchstens 10 Sekunden.

## Was du wissen solltest

- Bis zur zweiten falschen Taste sind die Bildschirme nur verdeckt. Wer deinen Buchstaben kennt, kommt rein. Programme, die schon laufen, können Nachtwache beenden. Wenn du etwas Sensibles offen hast, nutz den Sperrbildschirm von macOS.
- Agenten, die den Bildschirm brauchen, sehen Schwarz. Terminal, Editoren und Hintergrundjobs laufen weiter. Screenshots vom ganzen Bildschirm bleiben schwarz. Apps mit Zugriff auf die Bildschirmaufnahme können einzelne Fenster weiter aufnehmen. Tools, die tippen oder klicken, können Fotos auslösen und deinen Mac sperren.
- Ein MacBook kann zugeklappt oder im Akkubetrieb einschlafen. Auch bei schwarzem Bild brauchen die Bildschirme und die Kamera Strom.
- Die Kamera kann jemanden übersehen, etwa im Dunkeln, von der Seite oder wenn sie verdeckt ist. Ihr grünes Licht leuchtet, solange sie läuft.
- Je nach Ort musst du anderen Bescheid sagen, wenn du sie fotografierst, oder das Fotografieren ist dort verboten. Im Menü kannst du die Fotos abschalten.

## Voraussetzungen

- macOS 15 (Sequoia) oder neuer. Getestet auf macOS 27 mit Apple-Chip.
- Für Fotos brauchst du die eingebaute Kamera eines MacBook oder iMac. Der Rest funktioniert auch ohne Kamera.
- Im Download ist auch eine ungetestete Version für Intel-Macs.
- Zum Selbstbauen brauchst du Xcode 26 oder neuer (Swift 6.2).

## Installieren

1. Lade `StepAway.zip` von der [neuesten Version](https://github.com/keepthekiwi/stepaway/releases/latest). Entpack die Datei und zieh die App in den Ordner „Programme“.
2. Öffne die App. Klick bei der Warnung von macOS auf „Fertig“.
3. Geh innerhalb von etwa einer Stunde zu „Datenschutz & Sicherheit“ in den Systemeinstellungen. Scroll nach unten, klick auf „Dennoch öffnen“, bestätige und gib dein Mac-Passwort ein.
4. Klick im ersten Fenster auf „Später“. Klick dann auf das Auge in der Menüleiste und wähle „Testfoto machen“. Erlaube den Kamerazugriff. Nach jedem Update fragt macOS noch mal.

Apple hat die App nicht geprüft. StepAway hat weder eine Developer ID noch eine Beglaubigung von Apple. Dafür wäre ein bezahltes Entwicklerkonto nötig. Öffne die App nur, wenn du der Quelle vertraust. Du kannst dir auch den Code ansehen und die App selbst bauen.

```bash
git clone https://github.com/keepthekiwi/stepaway.git
cd stepaway
scripts/install.sh
```

`scripts/uninstall.sh` entfernt die selbst gebaute App. Die Fotos bleiben dabei erhalten.

## Datenschutz

Nachtwache geht nie online. Du brauchst kein Konto, und es gibt weder Tracking noch eine Update-Prüfung. Mit Apples Vision-Framework erkennt Nachtwache Menschen direkt auf deinem Mac.

Nachtwache speichert die Fotos standardmäßig in `~/Pictures/StepAway` (im Finder unter Bilder > StepAway). Dort kann nur dein Benutzerkonto die Fotos lesen. Unter „Einstellungen …“ kannst du den Ordner ändern und festlegen, wie lange die Fotos bleiben (1 bis 10 Tage, voreingestellt sind 10). Beim Start und dann alle 6 Stunden, solange es läuft, löscht Nachtwache Fotos, die mindestens so alt sind, direkt ohne Papierkorb. Wenn du ein Foto behalten willst, benenn es um oder verschieb es in einen anderen Ordner. Wenn iCloud oder ein Backup den Ordner sichert, können die Fotos auch dort landen.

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
