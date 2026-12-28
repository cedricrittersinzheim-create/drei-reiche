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
| 19 | Träger erscheinen bis M3 an der Flagge ihres neuen Abschnitts | Ohne Hauptquartier gibt es keinen Ort, von dem sie kommen könnten. |
| 20 | Eine Ware wird erst geholt, wenn am anderen Ende ein Platz für sie freigehalten ist | Kein Träger blockiert mit Ware in der Hand; Flaggen laufen nie über. |
| 21 | Warten volle Flaggen im Kreis aufeinander, holen alle Träger des Kreises gleichzeitig | Sonst stünden Ringstraßen für immer. |
| 22 | Bergauf kostet Zeit, bergab geht es so schnell wie eben | Einfach zu verstehen, Umwege um Hügel lohnen sich. |
| 23 | Straßen queren weder Bäume noch Felsen, höchstens 4 Höhenstufen je Kante, höchstens 40 Kanten | Grenzwerte in `data/rules.json`. |
| 24 | Beim Abriss geht nur die gerade getragene Ware verloren; Waren ohne erreichbaren Abnehmer nach 2 Minuten | Zeit genug, eine Straße zu reparieren. |
| 25 | Lasttier nach einer Minute mit mindestens 85 % Auslastung und wartenden Waren; es bleibt dauerhaft | Belohnt genutzte Straßen und vermeidet Hin und Her. |
| 26 | Bei gleich schnellen Routen gewinnt der ältere Abschnitt | Gleiche Routen vor und nach dem Laden. |
| 27 | Große Gebäude dürfen an Straßen grenzen, solange ihre eigene Fläche frei ist | Sonst würde jede Straße Bauplätze ringsum zerstören. |
| 28 | Jedes Gebäude gibt seine Bestellung im nächsten Lager auf; ältere Baustellen zuerst. Was kein Gebäude braucht, geht ins nächste Lager | Einfach nachvollziehbar. Einstellbare Verteilung folgt mit M4. |
| 29 | Waren trägt der Träger bis ins Gebäude; hinaus bringt sie dessen Bewohner | Jeder Weg ist sichtbar, nichts springt. Ein Lager gibt nur eine Ware nach der anderen aus. |
| 30 | Freie Siedler können jeden Beruf; Werkzeuge kommen mit M4 | M3 bleibt ohne Metallkette spielbar. |
| 31 | Sind weniger als 10 Siedler frei, zieht alle 45 Sekunden einer ins Hauptquartier | Verhindert Stillstand; Werte in `data/rules.json`. |
| 32 | Mittlere und große Bauplätze werden zuerst eingeebnet, kleine nicht. Fremde Gebäude bleiben unberührt, kein Hang wird steiler, als Straßen erlauben | Gelände ändert sich sichtbar, ohne Bestehendes zu zerstören. |
| 33 | Abriss vernichtet gelagerte und verbaute Waren, der Siedler geht heim | Kein Kostentrick durch Bauen und Abreißen. |
| 34 | Hauptquartier weder baubar noch abreißbar; Startgebiet bleibt vorerst fest | Gebietswechsel gehört zu M5. |
| 35 | Testquelle und Testabnehmer gibt es nur noch als Befehl für Tests, Messungen und alte Spielstände | Ersetzt durch echte Lager. |
| 36 | Alte Spielstände bekommen ihr Hauptquartier auf dem nächsten freien großen Platz, sonst wird der Startplatz geräumt; Baustellen beginnen von vorn | Straßen und Waren bleiben erhalten. |
| 37 | Wird eine Straße abgerissen, deren Träger gerade an einer vollen Flagge tauschen wollte, geht auch die zugesagte Ware verloren | Ihr Platz ist bereits vergeben; sonst liefe die Flagge über. |
| 38 | Wer alle Bretter ohne Holzfäller und Sägewerk verbaut, kann nicht weiterbauen | Bewusst offen; Hinweis im Tutorial (M8). |

## Offen

- **Bildrate:** Auf echter Grafikhardware noch zu messen (F3 im Spiel).
- **Baukosten** sind Startwerte und werden in M8 ausbalanciert.
