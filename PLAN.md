# Meilensteine

Nach jedem Meilenstein: Bericht, dann auf „Weiter“ warten.

| Nr. | Inhalt | Status |
|---|---|---|
| M1 | Gelände, Bauklassen, Kamera, Bauvorschau | **fertig** |
| M2 | Flaggen, Straßen, Träger, einzelne Waren, Staus | **fertig** |
| M3 | Hauptquartier, Bauphasen, Holz- und Steinkette | **fertig** |
| M4 | Nahrung, Bergbau, Metall, Werkzeuge, Geologen | **fertig** |
| M5 | Militär, Gebiet, Kampf, Sieg | **fertig** |
| M6 | KI, vollständige Partie | **fertig** |
| M7 | Drei Völker, Hafen und Schiffe | **fertig** |
| M8 | Finale Grafik, Sound, Tutorial, Balancing, Export | offen, als Nächstes |

## M1: erledigt

- [x] Dreiecksnetz mit 6 Nachbarn, Höhen je Knoten, 7 Untergründe
- [x] Kartenerzeugung aus Startwert, brauchbare Startplätze für 1 bis 4 Spieler
- [x] Bauklassen live, schrittweise aktualisiert, mit Begründung bei Ablehnung
- [x] Nebel: unentdeckt, erkundet, sichtbar
- [x] Fester Takt, Befehle, Prüfsumme, versionierte Spielstände, Autosave
- [x] Weiches Gelände, Wasser, wachsende Bäume, Felsen, Zierpflanzen, LOD und Instancing
- [x] Kamera, Raster und Symbole im Baumodus, Vorschau, Abstecken, Abriss
- [x] Hauptmenü, Kopfleiste, Baumenü nach Größe, Minimap, Meldungen, Tempo
- [x] Automatische Tests, 2-Stunden-Lauf, Benchmark, Bildschirmfotos
- [x] Browser-Version, GitHub-Ablauf und automatische Bildqualität

## M2: erledigt

- [x] Straßenbau mit Vorschau, Wegsuche über das Gelände, Steigungskosten
- [x] Straßennetz aus Abschnitten, Routen mit Cache und gezielter Invalidierung
- [x] Waren als einzelne Objekte mit Ort, Ziel und Zustand; höchstens 8 je Flagge
- [x] Ein Träger je Abschnitt, Rückweg mit Ware, Lasttier bei Dauerlast
- [x] Staus lösen sich immer auf, auch in vollen Ringstraßen
- [x] Straßenabriss: neue Route oder Verlust; Transportreihenfolge einstellbar
- [x] Bauregeln: Straßen belegen Knoten, Flaggen teilen Abschnitte
- [x] Testaufbau mit Quelle und Abnehmer als Entwicklerwerkzeug (F4), bis M3 das Hauptquartier bringt
- [x] Tests: Warenerhalt, Staus, Wegänderungen, Speichern unterwegs, Umwandlung alter Spielstände

## M3: erledigt

- [x] Hauptquartier mit Lager; steht von Anfang an im Startgebiet, ersetzt Testquelle und Testabnehmer im Spiel
- [x] Siedler kommen aus dem Hauptquartier und laufen über Straßen; Träger erscheinen nicht mehr an der Flagge
- [x] Baustellen bestellen Bretter und Steine, Planierer und Bauarbeiter, sichtbare Bauphasen
- [x] Holzfäller, Förster, Sägewerk, Steinmetz
- [x] Waren ohne Abnehmer gehen ins Lager statt verloren
- [x] Neue Siedler ziehen zu, wenn kaum jemand frei ist; Heimweg notfalls querfeldein
- [x] Lagerhaus als zweites Lager, Gebäudefenster, Vorratsanzeige
- [x] Tests: Waren- und Menschenbilanz, Bau, Produktion, Abriss in jeder Phase, Speichern, Umwandlung alter Stände

## M4: erledigt

- [x] 29 Waren, davon 11 Werkzeuge; 18 neue Betriebe mit Aufgabe
- [x] Nahrung: Brunnen, Bauernhof mit Feldern, Mühle, Bäckerei, Fischer, Jäger, Schweinezucht, Metzgerei, Brauerei, Lasttierzucht
- [x] Bergbau: Vorkommen je Knoten, vier Bergwerke, die Nahrung verbrauchen und sich erschöpfen
- [x] Metall: Schmelze, Schlosserei, Waffenschmiede, Münzprägerei
- [x] Jeder Beruf braucht sein Werkzeug; es kehrt mit dem Siedler ins Lager zurück
- [x] Geologe untersucht den Berg um eine Flagge und stellt Schilder auf (G)
- [x] Wild und Fischbestände, die sich erholen
- [x] Wirtschaftsfenster (T): Transport, Verteilung, Werkzeugvorrat, Bestandsgrenzen
- [x] Startgebiet reicht bis in den Berg; jeder Startplatz erreicht alle vier Vorkommen
- [x] Tests: jede Kette, Werkzeugkreislauf, Vorgaben, Geologe, Speichern in jeder Arbeit, Umwandlung alter Stände

## M5: erledigt

- [x] Aus Siedler, Bier, Schwert und Schild wird im Hauptquartier ein Soldat; 12 Soldaten zu Beginn
- [x] Vier Militärgebäude sichern Land, sobald ein Soldat einzieht; Mindestabstand untereinander
- [x] Besatzung nach Vorgabe für Grenze und Hinterland, Austausch über das Lager
- [x] Münzen befördern über vier Ränge, je Gebäude abschaltbar; Verwundete genesen
- [x] Angriff auf gesehene Gebäude in Reichweite, Zweikämpfe am Tor, Eroberung oder Rückzug
- [x] Verlorenes Land nimmt Gebäude, Flaggen und Straßen mit
- [x] Niederlage ohne Gebiet, Sieg als letztes Reich
- [x] Nebel zeigt fremde Bauwerke und Grenzen auf dem zuletzt gesehenen Stand
- [x] Tests: Gebiet, jede Kampfphase samt Speichern, Zufallskriege, ganze Partie von der Startkarte bis zum Sieg, Umwandlung alter Stände

## M6: erledigt

- [x] Computergegner bauen, verbinden, erkunden, bilden Soldaten aus und greifen an, nur mit den Befehlen des Spielers
- [x] Sie wissen nur, was ihr Reich gesehen hat, und bekommen nichts geschenkt
- [x] Drei Stufen: Tempo, Länge des Friedens und Angriffslust
- [x] Hauptmenü: 0 bis 3 Gegner und ihre Stärke
- [x] Partien von Computer gegen Computer enden mit einem Sieger
- [x] Verkehr: Gegenrichtung verhungert nicht mehr, frische Waren gehen direkt zum Besteller statt durchs Lager
- [x] Eroberte Häuser ohne Straße bekommen Verstärkung zu Fuß
- [x] Neue Siedler kommen dreimal so schnell nach
- [x] Tests: Wirtschaft aus dem Nichts, Speichern mitten im Denken, Wissen, Friede, ganze Partie bis zum Sieg, Umwandlung alter Stände

## M7: erledigt

- [x] Drei Völker mit eigenen Gebäuden, Kosten, Rekrutierung und Baustil: Eichmark, Nebelfjord, Sonnenau
- [x] Neue Waren Honig, Met, Ziegel und Datteln; Köhlerei, Imkerei, Ziegelei, Dattelhain
- [x] Landschaften: gewöhnlich, Flusstäler, Inseln; Volk, Landschaft und Völker der Gegner im Hauptmenü
- [x] Werft baut Schiffe bis zur gewünschten Zahl; Hafen ist Lager und Umschlagplatz mit Steg
- [x] Waren, Siedler, Lasttiere und Soldaten gehen einzeln an Bord und richten sich nach dem Bedarf drüben
- [x] Fahrten auf Befehl: Expedition gründet einen Hafen, Erkundung, Angriff übers Meer mit Rückfahrt
- [x] Computergegner spielen alle Völker, auf Inseln mit Hafen, Kolonien und Seeangriffen
- [x] Tests: Völker, Landschaften, Schiffbau, Fracht, jede Fahrt samt Speichern, Untergang mit Schiffen, Umwandlung alter Stände

## Vorgemerkt

- M8: Völker gegeneinander ausbalancieren, Sonnenau baut etwas langsamer auf.
- M8: Computergegner ohne Eisenerz bekommen keine Soldaten mehr; zwei ausgeblutete Reiche belauern sich dann ohne Ende. Auf Mischkarten kann eine Meerenge leichte Gegner dauerhaft trennen.
- M8: Helligkeit der niedrigsten Browser-Stufe (ohne Schatten) angleichen.
- M8: Uferlinie glätten, fernes Baummodell verfeinern, Bildrate auf dem Zielgerät messen.
