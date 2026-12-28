# Meilensteine

Nach jedem Meilenstein: Bericht, dann auf „Weiter“ warten.

| Nr. | Inhalt | Status |
|---|---|---|
| M1 | Gelände, Bauklassen, Kamera, Bauvorschau | **fertig** |
| M2 | Flaggen, Straßen, Träger, einzelne Waren, Staus | offen, als Nächstes |
| M3 | Hauptquartier, Bauphasen, Holz- und Steinkette | offen |
| M4 | Nahrung, Bergbau, Metall, Werkzeuge, Geologen | offen |
| M5 | Militär, Gebiet, Kampf, Sieg | offen |
| M6 | KI, vollständige Partie | offen |
| M7 | Drei Völker, Hafen und Schiffe | offen |
| M8 | Finale Grafik, Sound, Tutorial, Balancing, Export | offen |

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

## M2: geplant

- [ ] Straßenbau mit Vorschau, Wegsuche über das Gelände, Steigungskosten
- [ ] Straßennetz aus Abschnitten, Routen mit Cache und gezielter Invalidierung
- [ ] Waren als einzelne Objekte mit Ort, Ziel und Zustand; höchstens 8 je Flagge
- [ ] Ein Träger je Abschnitt, Rückweg mit Ware, Lasttier bei Dauerlast
- [ ] Straßenabriss: neue Route oder Verlust; Transportreihenfolge einstellbar
- [ ] Bauregeln: Straßen belegen Knoten
- [ ] Testaufbau mit Quelle und Senke als Entwicklerwerkzeug, bis M3 das Hauptquartier bringt
- [ ] Tests: Warenerhalt, Staus, Wegänderungen, Speichern unterwegs

## Vorgemerkt

- M3: Hauptquartier ersetzt das feste Startgebiet; Planieren über `WorldMap.set_height()`.
- M4: Vorkommen je Bergknoten in Kartenerzeugung und Spielstand.
- M5: Gegnerische Gebäude im erkundeten Gebiet mit letztem bekannten Stand zeigen.
- M7: Karte mit Fluss für das Wüstenvolk.
- M8: Helligkeit der niedrigsten Browser-Stufe (ohne Schatten) angleichen.
- M8: Uferlinie glätten, fernes Baummodell verfeinern, Bildrate auf dem Zielgerät messen.
