# Entscheidungen und Annahmen

| Nr. | Entscheidung | Grund |
|---|---|---|
| 1 | Godot 4.7.2 statt 4.8 | 4.8 ist gerade erschienen, 4.7.2 hat bereits zwei Fehlerkorrektur-Ausgaben. |
| 2 | Karte mit festem Rand, von Meer umgeben | Einfacher zu verstehen als eine umlaufende Karte. Randknoten sind nie bebaubar. |
| 3 | Untergrund je Dreieck, Höhe und Objekte je Knoten | Übliche Aufteilung im Dreiecksnetz; Gebäude brauchen 6 passende Dreiecke. |
| 4 | Eingang und Flagge immer im Südosten | Einheitliche, lesbare Regel für alle Gebäude. |
| 5 | Große Gebäude und Häfen belegen zusätzlich W, NW, NO | Entspricht ihrer sichtbaren Größe. |
| 6 | Mittel unterscheidet sich von klein durch die Steigung, groß zusätzlich durch freie Nachbarn | Grenzwerte in `data/rules.json`. |
| 7 | Hafenplatz: großer Bauplatz höchstens 3 Knoten von einem Gewässer mit mindestens 120 Dreiecken | Live berechnet statt fest auf der Karte. |
| 8 | Sand erlaubt nur Flaggen; Sumpf, Wasser und Schnee nichts | Sand wird später für Wege genutzt. |
| 9 | Klickt man knapp daneben, rastet die Vorschau auf einen passenden Nachbarn ein | Die Vorschau zeigt immer den tatsächlichen Bauplatz. |
| 10 | 20 Takte je Sekunde, reine Ganzzahlen in der Simulation | Gleicher Ablauf auf jeder Plattform. |
| 11 | Befehle wirken im nächsten Takt, auch nach einer Pause | Hält Eingaben reproduzierbar. |
| 12 | M1 hat ein festes Startgebiet ohne Hauptquartier | Das Hauptquartier gehört zu M3. Bis dahin werden Gebäude nur abgesteckt, und das Spiel sagt das auch. |
| 13 | Jeder Startplatz erhält garantiert Wald, Felsen und einen nahen Berg | Kein Spieler soll in eine Sackgasse geraten. |
| 14 | Entwicklerwerkzeuge (F4) bleiben sichtbar getrennt | Nebel lässt sich ohne Militärgebäude sonst nicht ausprobieren. |
| 15 | Autosave alle 5 Minuten Echtzeit, ein Platz | Getrennt vom Schnellspeichern. |
| 16 | Eigener kleiner Testläufer statt Addon | Keine Fremdabhängigkeit; Engine-Fehler lassen Tests scheitern. |
| 17 | Browser-Version ohne Threads über GitHub Pages | GitHub Pages erlaubt die für Threads nötigen Kopfzeilen nicht. |
| 18 | 60 FPS auf normalen Rechnern: Unter 55 FPS sinkt die Bildqualität in bis zu 4 Schritten | Kein bestimmtes Zielgerät genannt. Spielregeln und Tempo bleiben unberührt. |

## Offen

- **Bildrate:** Auf echter Grafikhardware noch zu messen (F3 im Spiel).
- **Baukosten** sind Startwerte und werden in M8 ausbalanciert.
