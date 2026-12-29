# Drei Reiche

Aufbauspiel in Godot 4 mit drei Völkern, einzelnen Waren und echten Wegen. Version 1.0; Entstehung und Stand: `PLAN.md`.

![Eine junge Siedlung](docs/screenshots/siedlung.jpg)

- **Im Browser spielen:** Adresse unter Settings → Pages, sobald GitHub Pages eingeschaltet ist.
- **Windows und Linux:** Unter Actions den letzten Lauf öffnen und `DreiReiche-Windows` oder `DreiReiche-Linux` laden. Die Dateien sind nicht signiert, Windows fragt daher beim ersten Start nach. Selbst bauen: `tools/build_desktop.sh`.
- **Lokal starten:** Godot 4.7.2 installieren, dann `godot --headless --path . --import` und `godot --path .`

Steuerung: WASD bewegen, Q/E drehen, Mausrad zoomen, Leertaste Baumodus, R Straße (Umschalt: mit Flaggen), F Flagge, G Geologe, X Abriss, T Wirtschaft und Militär, P Pause, Esc Menü mit Speichern, Lautstärke und allen Tasten.

**Erste Schritte:** Am leichtesten gelingt der Einstieg mit „Einführung“ im Hauptmenü. In Kürze:

1. Leertaste öffnet den Baumodus. Einen Holzfäller nahe am Wald abstecken.
2. R drücken und die Flagge des Hauptquartiers mit der Flagge der Baustelle verbinden. Mit Umschalt entstehen Flaggen und damit mehr Träger.
3. Ebenso Sägewerk, Förster und Steinmetz (nahe an Felsen) bauen.
4. Für den Bergbau erst Nahrung: Brunnen, Bauernhof, Mühle und Bäckerei, dazu Fischer oder Jäger.
5. G drücken und eine Flagge am Berg anklicken: Der Geologe zeigt mit Schildern, wo Kohle, Eisen, Gold und Granit liegen.
6. Kohle- und Eisenbergwerk, Eisenschmelze und Schlosserei liefern fehlende Werkzeuge. Verteilung und Vorräte regelt das Wirtschaftsfenster (T).
7. Militärgebäude nahe der Grenze bauen und anschließen: Zieht ein Soldat ein, wächst dein Land. Neue Soldaten brauchen Bier, Schwert und Schild, Münzen befördern sie.
8. Gegner baut der Computer auf. Zahl und Stärke stellst du im Hauptmenü ein; während des Friedens greifen sie nicht an.
9. Ein gegnerisches Militärgebäude anklicken, Soldaten wählen, angreifen. Wer kein Land mehr hält, ist besiegt.
10. Auf Inselkarten: Hafen und Werft am Ufer bauen. Klick auf den Hafen startet Erkundung und Expedition; Fracht fährt danach von selbst. Gegner jenseits des Meeres greifst du über ihr Gebäudefenster an.
11. Ohne Werkzeug ein Gebäude anklicken: Das Fenster zeigt Bestand und woran es hakt.

**Die Völker:**

- **Eichmark** lebt vom Wald: alle klassischen Betriebe, Bier für die Soldaten.
- **Nebelfjord** wohnt an der Küste: Blockhäuser aus viel Holz, schnelle Fischer und Schiffbauer, Imker und Met statt Schweinen und Bier.
- **Sonnenau** kommt aus der Wüste: baut mit Ziegeln aus Lehm und spart Holz, Datteln ernähren die Bergleute.

![Hafen und Schiff beim Beladen](docs/screenshots/hafen.jpg)

![Zweikampf vor einem gegnerischen Wachturm](docs/screenshots/kampf.jpg)

![Siedlung eines Computergegners](docs/screenshots/gegner.jpg)

![Bergbau mit Schildern des Geologen](docs/screenshots/bergbau.jpg)
