# Nachtwache (StepAway)

**Geh ruhig weg vom Mac. Deine Agenten arbeiten weiter.**

[Webseite](https://keepthekiwi.github.io/stepaway/?lang=de) | [Download](https://github.com/keepthekiwi/stepaway/releases/latest) | [English](README.md)

Agenten, Builds und Exporte laufen nur, solange dein Mac wach ist. Ein wacher Mac zeigt aber jedem alles, der vorbeigeht, und jeder kann sich davorsetzen und ihn benutzen. Genau für diese Lücke ist Nachtwache da: Sie macht deine Bildschirme schwarz, hält deinen Mac wach und passt auf ihn auf, bis du zurück bist.

Auf Englisch, auf GitHub und im Download heißt die App StepAway.

## So funktioniert es

- **Gehen:** Drück ⌃⌥⌘G, oder klick auf das Auge in der Menüleiste und wähle „Jetzt aktivieren“. Alle Bildschirme werden schwarz, deine Programme laufen weiter.
- **Jemand kommt nah:** Die eingebaute Kamera macht ein Foto, bis zu drei pro Besuch. Sie achtet auf Menschen, nicht auf Bewegung.
- **Jemand drückt eine Taste:** Eine falsche Taste oder ein Klick macht ein Foto, höchstens eines alle 3 Sekunden. Die zweite falsche Taste sperrt deinen Mac. Dann musst du ihn wie gewohnt entsperren. Wach bleibt dein Mac trotzdem.
- **Zurückkommen:** Drück dreimal zügig hintereinander deine Taste, mit höchstens 2 Sekunden Pause dazwischen. Am Anfang ist es G. **Such dir im Menü einen eigenen Buchstaben aus**, denn das G kann hier jeder nachlesen.

Falsche Tasten in den ersten 2 Sekunden zählen nicht, damit du dich nicht aussperrst, wenn du noch tippst. Die Kamera ist meist innerhalb von 10 Sekunden bereit. Auch deine eigene Rückkehr kann fotografiert werden.

## Was sie nicht kann

- **Sie ist nicht von Anfang an eine Sperre.** Bis zur zweiten falschen Taste ist dein Mac nur verdeckt. Wer deinen Buchstaben kennt, kommt hinein, und ein Programm, das schon auf deinem Mac läuft, kann Nachtwache beenden. Für wirklich Sensibles nimm den Sperrbildschirm von macOS (⌃⌘Q).
- **Agenten, die deinen Bildschirm bedienen, sehen Schwarz.** Arbeit im Terminal, in Editoren und im Hintergrund läuft weiter. Fotos vom ganzen Bildschirm zeigen Schwarz. Programme mit Erlaubnis können einzelne Fenster weiter aufnehmen. Werkzeuge, die für dich tippen oder klicken, lösen Fotos aus und können deinen Mac sperren.
- **Lass den Deckel offen und steck das Netzteil an.** Zugeklappt oder im Akkubetrieb kann dein Mac einschlafen. Bildschirm und Kamera bleiben an und brauchen Strom.
- **Die Kamera kann jemanden übersehen**, im Dunkeln, von der Seite oder wenn sie abgeklebt ist. Ihr grünes Licht leuchtet die ganze Zeit.
- **Du fotografierst andere Menschen.** Je nach Ort musst du sie darauf hinweisen oder darfst es gar nicht. Im Menü kannst du die Fotos ausschalten.

## Voraussetzungen

- Ein Mac mit macOS 15 (Sequoia) oder neuer. Getestet auf macOS 27 mit Apple-Chip.
- Für Fotos: die eingebaute Kamera eines MacBook oder iMac. Alles andere geht auch ohne.
- Der Download enthält auch eine Fassung für Intel-Macs. Sie ist nicht getestet.
- Zum Selbstbauen: Xcode 26 oder neuer (Swift 6.2).

## Installieren

1. `StepAway.zip` von der [neuesten Version](https://github.com/keepthekiwi/stepaway/releases/latest) laden, entpacken und die App in den Ordner „Programme“ ziehen.
2. Öffnen. macOS meldet, dass es die App nicht prüfen kann. Klick auf „Fertig“.
3. Innerhalb etwa einer Stunde die Systemeinstellungen öffnen, dort „Datenschutz & Sicherheit“. Nach unten scrollen, „Dennoch öffnen“ klicken, bestätigen und das Anmeldepasswort eingeben.
4. Auf das Auge in der Menüleiste klicken, „Testfoto machen“ wählen und die Kamera erlauben. Nach jedem Update fragt macOS erneut.

Die Warnung kommt, weil die App keine Apple-Entwicklerkennung (Developer ID) hat und nicht von Apple beglaubigt ist. Dafür bräuchte es ein bezahltes Entwicklerkonto. Öffne sie nur, wenn du der Quelle vertraust, oder bau sie selbst:

```bash
git clone https://github.com/keepthekiwi/stepaway.git
cd stepaway
scripts/install.sh
```

`scripts/uninstall.sh` entfernt die selbst gebaute App. Deine Fotos bleiben.

## Datenschutz

Es gibt kein Konto, kein Tracking, keine Update-Prüfung und keinen Code, der online geht. Menschen erkennt die App direkt auf deinem Mac, mit Apples Vision-Framework. Die Fotos liegen in `~/Pictures/StepAway` (im Finder: Bilder > StepAway) und sind nur für dein Benutzerkonto lesbar. Nach 10 Tagen löscht die App sie, ohne Papierkorb. Sie prüft das beim Start und danach alle 6 Stunden, solange sie läuft. Willst du ein Foto behalten, benenne es um oder verschiebe es in einen anderen Ordner. Sichert iCloud oder ein Backup diesen Ordner, landen die Fotos auch dort.

Nachtwache läuft nicht in der App-Sandbox von macOS. Sie nutzt die Hardened Runtime, und die Kamera ist ihre einzige Berechtigung.

## Für Entwickler

Swift und AppKit, keine Abhängigkeiten. `swift test` führt die Tests aus. Die Kommentare im Code sind deutsch. Zum Sperren ruft die App `SACLockScreenImmediate` aus Apples privatem `login.framework` auf, weil es dafür keine öffentliche Funktion gibt. Ein macOS-Update könnte das kaputt machen. Lässt sich der Mac nicht sperren, schaltet die App den Bildschirm aus, bleibt schwarz und sagt es dir nach der Rückkehr. Hält ein anderes Programm die Tastatur länger als 5 Sekunden fest, sperrt die App den Mac zur Sicherheit.

`open -a StepAway --args -activate YES` startet die App und macht die Bildschirme sofort schwarz, wenn sie noch nicht läuft.

## Danke sagen

Nachtwache kostet nichts, und du bist mir nichts schuldig. Wenn sie dir eine entspannte Kaffeepause schenkt und du magst, kannst du mir über PayPal [einen Kaffee spendieren](https://paypal.me/keepthekiwi). Auch über einen Stern hier auf GitHub freue ich mich. Die App ist für alle gleich. Es ist ein persönliches Dankeschön.

## Lizenz

Copyright (C) 2026 keepthekiwi

[GPL-3.0](LICENSE). Du darfst StepAway nutzen, ansehen, ändern und weitergeben. Gibst du es weiter, verändert oder nicht, muss der Quellcode unter derselben Lizenz verfügbar sein. Eine Garantie gibt es nicht, soweit das Gesetz das erlaubt.
