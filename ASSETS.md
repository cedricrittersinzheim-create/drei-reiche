# Herkunft aller Assets

Es wurden keine Inhalte aus kommerziellen Spielen verwendet, nachgezeichnet oder extrahiert.

| Asset | Quelle | Lizenz |
|---|---|---|
| `assets/icons/app_icon.svg`, `assets/icons/build_icons.svg` | Eigenständig für dieses Projekt als SVG geschrieben | Projekteigen |
| Alle 3D-Modelle (Bäume, Felsen, Flagge, Grenzstein, Baustelle, Rohbauten, Gebäude, Pflanzen, Träger, Handwerker, Lasttier, Wild, Felder, Fundschilder, Waren, Militärgebäude, Banner, Soldaten, Palmen, Schiffe, Steg, Hafen, Werft) | Zur Laufzeit erzeugt in `src/view/asset_library.gd`, `src/view/industry_models.gd`, `src/view/ship_models.gd` und `src/view/military_models.gd` | Projekteigen |
| Gelände-, Wasser- und Objektshader | `shaders/` | Projekteigen |
| `assets/images/menue.jpg` | Bildschirmfoto dieses Spiels, `tools/shots.gd` Szene `menuebild` | Projekteigen |
| Alle Dateien in `assets/sounds/` | Berechnet von `tools/make_sounds.py`, siehe unten | Projekteigen |
| Rauschtexturen | Zur Laufzeit mit `FastNoiseLite` aus Godot erzeugt | Projekteigen, Engine: MIT |
| Schrift der Oberfläche | Standardschrift von Godot (Open Sans) | SIL Open Font License 1.1 |
| Spiel-Engine | Godot Engine 4.7.2 | MIT |

## Ton

`tools/make_sounds.py` berechnet jeden Klang und jedes Musikstück aus Formeln, ohne Aufnahmen oder fremde Dateien.
Das Skript braucht Python mit `numpy` und `ffmpeg` mit `libvorbis`; gleicher Code ergibt gleiche Klänge.

| Dateien in `assets/sounds/` | Verwendung |
|---|---|
| `faellen_*`, `baum_faellt`, `haemmern_*`, `saegen`, `picken_*`, `graben`, `ernten`, `angeln`, `jagen`, `schmieden`, `feuer` | Arbeit, hörbar in der Nähe der Kamera |
| `schwerter_*`, `alarm` | Zweikampf und Angriff auf eigene Gebäude |
| `klick`, `setzen`, `verboten`, `meldung`, `warnung`, `sieg`, `niederlage` | Oberfläche |
| `wiese`, `brandung` | Umgebung, läuft in Schleife |
| `musik_morgen`, `musik_handwerk`, `musik_nebel` | Eigene Kompositionen, nur für dieses Spiel geschrieben |

## Modelle austauschen

Eine Datei mit passender Kennung in `assets/models/` ersetzt den Platzhalter, ohne Codeänderung.
Erlaubt sind `.res`, `.tres`, `.glb` und `.tscn`; verwendet wird das erste Mesh.
Maßstab: Knotenabstand 2 Einheiten, Ursprung am Boden, Tür in Richtung +Z.
Vertexfarbe = Grundfarbe, Alpha = Bewegung im Wind, UV.x = 1 = Fläche in Spielerfarbe.

Kennungen: `tree_0` bis `tree_4` (4 = Palme, je auch mit `_far`), `rock_0` bis `rock_2`, `grass`, `flowers`, `reed`,
`flag`, `border`, `carrier`, `donkey`, `source`, `sink`, `ware_` + Kennung aus `data/wares.json`,
`site_2` bis `site_6` und `ghost_2` bis `ghost_6` (2 klein, 3 mittel, 4 groß, 5 Bergwerk, 6 Hafen),
`frame_` + Größe + `_1` bis `_3` (Rohbau), `house_` + Kennung aus `data/buildings.json` (Gebäude mit Aufgabe, übrige nutzen `ghost_`),
`person_level`, `person_build`, `person_fell`, `person_plant`, `person_quarry`, `person_craft`,
`person_fish`, `person_hunt`, `person_farm`, `person_mine`, `person_geologist`, `person_soldier_0` bis `person_soldier_3` (Rang), `banner_militaer_1` bis `banner_militaer_4` (besetzt), `pip` (Gesundheitspunkt), `smoke` (Rauchballen), `deer`, `field_0` bis `field_3` (Wuchsstufe),
`sign_` + Vorkommen (0 bis 4) + `_` + Menge (0 bis 3),
`ship_sail` und `ship_rest` (unter Segeln und vor Anker, Bug in Richtung +Z, Wasserlinie bei 0), `hull_1` bis `hull_3` (Rohbau an der Werft), `pier` (ein Stück Steg, eine Einheit lang).

Gebäude, Siedler und Schiffe haben je Volk einen eigenen Stil: `house_hafen@nebelfjord` gilt nur für dieses Volk,
`house_hafen` für alle. Völker stehen in `data/peoples.json`.
