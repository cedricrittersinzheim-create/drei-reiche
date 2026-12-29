# Arbeitsregeln für „Drei Reiche“

Aufbauspiel in Godot 4 mit typisiertem GDScript. Stand und nächste Schritte: `PLAN.md`.
Annahmen: `DECISIONS.md`. Herkunft aller Assets: `ASSETS.md`.

## Befehle

Benötigt Godot 4.7.2 (Standard-Version, kein .NET). Liegt es nicht als `godot` im Pfad, die Variable `GODOT` setzen.

| Zweck | Befehl |
|---|---|
| Einmalig importieren | `godot --headless --path . --import` |
| Spiel starten | `godot --path .` |
| Alle Tests | `tools/test.sh` |
| Einzelne Tests | `tools/test.sh test_grid` |
| Messwerte ohne Grafik | `godot --headless --path . -s tools/benchmark.gd [-- Teil ...]` |
| Bilder des echten Spiels | `godot --path . -s tools/shots.gd -- Zielordner [Szene ...]` |
| Browser-Version bauen | `tools/build_web.sh`, Ergebnis in `build/web` |
| Windows und Linux bauen | `tools/build_desktop.sh`, Ergebnis in `build/windows` und `build/linux` |
| Klänge neu berechnen | `tools/make_sounds.py`, danach importieren |

Ohne Grafikkarte: `xvfb-run -a -s "-screen 0 1600x900x24"` voranstellen (Software-Vulkan nötig).

## Aufbau

- `data/` Regeln, Völker, Gebäude, Waren, Untergründe, Farben. Wird beim Start geprüft (`GameData`, `VisualConfig`).
- `src/sim/` Simulation. Nur `RefCounted`, kein Szenenbaum, keine Grafik.
  - `RoadRules` Wegsuche und Bauprüfung, `RoadNetwork` Flaggen, Abschnitte und Routen, `Transport` Waren und Träger.
  - `Houses` Gebäudeverzeichnis und Bedarf, `Economy` Baustellen, Betriebe, Lager und Siedler, `Forest` Bäume und Felder.
  - `Production` was ein Betrieb als Nächstes herstellt und woran es hakt, `PlayerSettings` Vorgaben des Spielers.
  - `Territory` wem welches Land gehört und was beim Verlust untergeht, `Military` Soldaten, Angriff und Sieg.
  - `Shipping` Schiffe, Fracht und Fahrten (`Ship`, `Voyage`), `SeaRoutes` Kurse und Ankerplätze.
  - `ai/` Computergegner: `AiPlayer` entscheidet und gibt Befehle, `AiSites` sucht Bauplätze und Straßen, `AiSea` Seefahrt, `AiRules` Vorgaben aus `data/ai.json`.
  - `DepositPlacer` Vorkommen, `Geology` Schilder des Geologen, `Wildlife` Wild und Fische.
- `src/view/` 3D-Darstellung. Liest die Simulation, ändert sie nie. `WorldSound` macht Arbeit, Kampf und Umgebung hörbar.
- `src/ui/` Oberfläche. `Tutorial` Einführung, `GameMenu` Menü während der Partie.
- `src/app/` Einstieg, Tastenbelegung, Taktgeber. `SoundBoard` Musik und Klänge der Oberfläche, `UserSettings` Vorlieben des Spielers.
- `assets/models/` Ersatzmodelle, `assets/sounds/` berechnete Klänge, siehe `ASSETS.md`.
- `tests/` je Datei ein eigener Prozess, laufen parallel. `EconomyCase` Hilfen für Betriebe, `AiCase` Partien mit Computergegnern, `MilitaryCase` zwei Reiche auf ebener Karte, `SeaCase` zwei Küsten mit Meer dazwischen, `SettlementBuilder` baut Siedlungen wie ein Spieler.

## Feste Regeln

1. Eingriffe in die Simulation nur über `SimCommand`. Spieler und KI nutzen dieselben Befehle.
2. Die Simulation rechnet ganzzahlig und nutzt nur `SimRng`. Kein `randi()`, keine Uhrzeit, keine Kommazahlen.
3. Siedler werden nie direkt gesteuert. Waren und Siedler sind einzelne Objekte, nichts wird teleportiert.
4. Zahlenwerte des Spiels gehören nach `data/` und bekommen eine Prüfung beim Laden.
5. Jeder neue Zustand muss in `GameSim.to_dict()`/`from_dict()`. Ändert sich das Format, `SaveGame.VERSION` erhöhen und alte Stände umwandeln.
   Es gilt stets: erzeugte = verbrauchte + verlorene + vorhandene Waren; `TransportCase.consistency_errors()` prüft das und mehr.
6. Kartenänderungen nur über die Setter von `WorldMap`; sie melden der Darstellung und den Bauregeln, was neu zu berechnen ist.
7. Alles typisiert; fehlende Typen sind als Fehler eingestellt.
8. Keine TODOs, leeren Funktionen oder vorgetäuschten Funktionen. Tests nie löschen oder abschwächen, um sie grün zu bekommen.
9. Keine Inhalte aus dem Vorbild (Grafik, Ton, Text, Namen). Neue Assets sofort in `ASSETS.md` eintragen.
10. Oberfläche und Dokumentation auf Deutsch, Bezeichner im Code auf Englisch.
11. Kleine Commits, keine destruktiven Git-Befehle.

## Stolperfallen

- Betriebe nie über `data.buildings` für einen Spieler nachschlagen: Kosten und Zutaten hängen vom Volk ab, daher `Houses.def_of()` oder `Houses.people_of()`.
- Modelle, die ein Volk eigen baut, über `AssetLibrary.house_key()` und `AssetLibrary.styled()` ansprechen.
- Gebäude im Spiel nur über `Territory.raze()` entfernen und über `GameSim.check_placement()` prüfen; `Economy.remove()` allein lässt Land und Sicht zurück.
- `PackedInt32Array`-Literale in konstanten, typisierten Dictionaries liefern in Godot 4.7.2 falsche Werte. Einzelne Konstanten verwenden.
- `"text".contains("")` ist in Godot `false`.
- Neue `class_name`-Klassen sind erst nach `--import` bekannt; `tools/test.sh` erledigt das.
- Browser-Renderer (Compatibility) weicht ab: Er rechnet in sRGB, liest von `CUSTOM0` (RGBA8) nur einen Kanal und setzt `COLOR` bei MultiMesh ohne Instanzfarben auf Schwarz. Farben in Shadern daher immer über `color_space.gdshaderinc` umrechnen und Grafikänderungen in beiden Renderern prüfen (`--rendering-method gl_compatibility`).

## GitHub

`.github/workflows/spiel.yml` testet jede Änderung, baut die Browser-Version und veröffentlicht sie von `main` auf GitHub Pages. Einmalig nötig: Settings → Pages → Source „GitHub Actions“.
