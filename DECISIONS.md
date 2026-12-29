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
| 30 | Freie Siedler können jeden Beruf, sofern das Lager das Werkzeug dafür hat | Seit M4, siehe 40. |
| 31 | Sind weniger als 10 Siedler frei, zieht alle 45 Sekunden einer ins Hauptquartier | Verhindert Stillstand; Werte in `data/rules.json`. |
| 32 | Mittlere und große Bauplätze werden zuerst eingeebnet, kleine nicht. Fremde Gebäude bleiben unberührt, kein Hang wird steiler, als Straßen erlauben | Gelände ändert sich sichtbar, ohne Bestehendes zu zerstören. |
| 33 | Abriss vernichtet gelagerte und verbaute Waren, der Siedler geht heim | Kein Kostentrick durch Bauen und Abreißen. |
| 34 | Hauptquartier weder baubar noch abreißbar; sein Gebiet fällt mit ihm | Seit M5, siehe 50 und 57. |
| 35 | Testquelle und Testabnehmer gibt es nur noch als Befehl für Tests, Messungen und alte Spielstände | Ersetzt durch echte Lager. |
| 36 | Alte Spielstände bekommen ihr Hauptquartier auf dem nächsten freien großen Platz, sonst wird der Startplatz geräumt; Baustellen beginnen von vorn | Straßen und Waren bleiben erhalten. |
| 37 | Wird eine Straße abgerissen, deren Träger gerade an einer vollen Flagge tauschen wollte, geht auch die zugesagte Ware verloren | Ihr Platz ist bereits vergeben; sonst liefe die Flagge über. |
| 38 | Wer alle Bretter ohne Holzfäller und Sägewerk verbaut, kann nicht weiterbauen | Bewusst offen; Hinweis im Tutorial (M8). |
| 39 | Startgebiet Radius 12 statt 9, der garantierte Berg liegt näher | Bergbau muss vor der Gebietserweiterung (M5) möglich sein. |
| 40 | Der Siedler nimmt das Werkzeug aus demselben Lager mit, aus dem er kommt; neues Werkzeug geht zum Hauptquartier | Dort kommen auch neue Siedler an. |
| 41 | Der Schlosser fertigt zuerst, worauf ein Betrieb wartet, dann den eingestellten Vorrat, sonst nichts | Kein Eisen wird ungefragt verbraucht. |
| 42 | Träger, Planierer und Bauarbeiter brauchen kein Werkzeug | Sonst könnte ein Spieler sich ganz festfahren. |
| 43 | Bergwerke nehmen Fisch, Brot oder Fleisch, eine Einheit je Fund | Einfache Regel, jede Nahrungskette zählt gleich viel. |
| 44 | Vorkommen sind endlich, höchstens 30 je Knoten, ein Bergwerk erreicht zwei Knoten Umkreis | Bergwerke müssen umziehen, Geologen bleiben nützlich. |
| 45 | Knappe Waren: Baustellen zuerst, dann der im Verhältnis zu seinem Anteil am schlechtesten versorgte Betrieb | Anteile 0 bis 5, Standard 3. |
| 46 | Bestandsgrenzen zählen nur, was im Lager liegt | Was unterwegs ist, kommt noch dazu. |
| 47 | Die Waffenschmiede fertigt Schwert und Schild abwechselnd | Das Militär braucht beides. |
| 48 | Schilder des Geologen sieht nur sein Spieler; sie verschwinden nach 10 Minuten | Vorkommen ändern sich durch Abbau. |
| 49 | Alte Spielstände bekommen Werkzeuge, Vorkommen, Wild und das größere Startgebiet, aber kein neues Gelände | Liegt der Berg dort weiter weg, ist Bergbau erst mit der Gebietserweiterung (M5) möglich. |
| 50 | Ein neues Militärgebäude nimmt nur herrenloses Land. Land wechselt erst durch Eroberung oder Fall; dann entscheidet das nähere Gebäude | Niemand verliert Häuser, nur weil nebenan gebaut wird. |
| 51 | Was auf verlorenem Land steht, geht unter; seine Bewohner laufen heim | Land ist der eigentliche Einsatz des Kampfes. |
| 52 | Keine Kaserne: Ausgebildet wird im Hauptquartier. Bier, Schwert und Schild gehen dorthin, Münzen zu den Militärgebäuden | Eine Lieferkette weniger zu erklären. |
| 53 | Am Tor kämpft immer nur ein Paar. Wer zuschlägt, entscheidet der Zufall im Verhältnis der Stärke | Jeder Kampf ist sichtbar und nachvollziehbar. |
| 54 | Ein Mann bleibt immer im Haus. Nachbargebäude helfen bei der Verteidigung nicht mit | Bewusst einfach; M6 zeigt, ob die KI mehr braucht. |
| 55 | Angriffsweite 20 Knoten; Militärgebäude sehen 9 Knoten über ihr Gebiet hinaus | Benachbarte Reiche liegen rund 17 Knoten auseinander und müssen sich sehen. |
| 56 | Ein belagertes Gebäude lässt sich nicht abreißen | Sonst ließe sich jede Eroberung im letzten Moment vereiteln. |
| 57 | Das Hauptquartier wird zerstört, nicht erobert. Besiegt ist, wer kein Gebiet mehr hält | Klares Ende; mit weiteren Militärgebäuden spielt man ohne Hauptquartier weiter. |
| 58 | Je Lager bleiben 5 freie Siedler vom Militär verschont, einstellbar | Die Wirtschaft soll nicht am Heer ersticken. |
| 59 | Katapulte, Fernkämpfer und Verwundete, die sich zurückziehen, gibt es nicht | Nicht Teil von M5. |
| 60 | Die KI rechnet in der Simulation mit und wird gespeichert; sie gibt dieselben Befehle wie der Spieler | Gleicher Startwert ergibt dieselbe Partie. |
| 61 | Die KI bekommt keine Waren, keine Sicht und keine schnelleren Siedler. Die Stufen unterscheiden sich in Tempo, Zahl der Baustellen, Dauer des Friedens und Angriffslust | Ein Gegner, der schummelt, ist nicht nachvollziehbar. |
| 62 | Friede am Anfang: 60, 30 oder 15 Minuten. Er bindet nur die KI, nicht den Spieler | Zeit zum Aufbauen. Wer selbst früher angreift, darf das. |
| 63 | Die KI nimmt eine volle Besatzung an, lernt aus jedem Angriff und wird mit jeder Kampfpause wagemutiger | Fremde Besatzungen sind nicht zu sehen; ohne Wagemut endete keine Partie. |
| 64 | Computergegner kämpfen auch untereinander, Bündnisse gibt es nicht | Einfache Regel, letzter gewinnt. |
| 65 | Neue Siedler kommen alle 15 statt 45 Sekunden | Ohne genug Träger und Arbeiter stand jede größere Siedlung still. |
| 66 | Will auf beiden Seiten einer vollen Flagge eine Ware hinüber, tauscht der Träger sie | Sonst ließ ein starker Strom zum Lager die Gegenrichtung nie durch. |
| 67 | Wartet im Lager noch ein Auftrag, übernimmt ihn die frische Ware und das Lager behält seine | Halbiert die Wege durch das Hauptquartier, in dem nur ein Mann Waren ausgibt. |
| 68 | In alten Spielständen erwachen untätige Reiche auf mittlerer Stufe; ihr Friede beginnt beim Laden | Die Partie soll spannend weitergehen, aber nicht überfallen. |
| 69 | Gehaltene Militärgebäude ohne Straßenanschluss bekommen Verstärkung querfeldein aus dem nächsten Lager | Sonst blieb jede Eroberung jenseits von Gebirge oder Landenge ohne Nachschub. |
| 70 | Militärgebäude, Rohstoffe und Grundbetriebe haben alle Völker gemeinsam; sie unterscheiden sich in einigen Betrieben, Kosten und im Trunk der Rekruten | Drei Völker bleiben vergleichbar und erklärbar. |
| 71 | Reiche aus alten Spielständen gehören zu Eichmark | Es entspricht den bisherigen Gebäuden und Kosten. |
| 72 | Auf gewöhnlichen und Flusskarten sind alle Startplätze zu Fuß erreichbar, auf Inselkarten nie; jeder Startplatz hat dort einen Hafenplatz | Niemand sitzt fest, und nur Inseln verlangen Schiffe. |
| 73 | Schiffe brauchen keine Mannschaft und können nicht kämpfen oder sinken, außer ihr Reich geht unter | Eine Regel weniger; Seekrieg entscheidet sich an Land. |
| 74 | Fracht fährt nach Bedarf, nicht nach festen Linien: Jeder Landesteil meldet, was fehlt, ein anderer packt es ein | Der Spieler plant Häfen, keine Fahrpläne. |
| 75 | Ausrüstung für Soldaten sammelt sich im Landesteil mit dem Hauptquartier, übrige Waren bleiben, wo sie sind | Ausgebildet wird nur dort. |
| 76 | Der Hafen einer Expedition sichert Land wie ein Militärgebäude, auch ohne Besatzung. Greift jemand an, wird er zerstört statt erobert | Sonst könnte drüben niemand bauen; eine Wache schickt die Fracht nach. |
| 77 | Expeditionen landen nur an herrenlosen, schon entdeckten Ufern; ist der Platz vergeben, kehrt das Schiff mit allem um | Nichts geht durch Pech verloren. |
| 78 | Beim Seeangriff ziehen Soldaten aus den Lagern beim Hafen, höchstens 24. Nach zweieinhalb Minuten fährt, wer da ist | Besatzungen an der Grenze bleiben auf ihrem Posten. |
| 79 | Soldaten landen ohne Steg höchstens 16 Knoten vor dem Ziel; Überlebende gehen zurück an Bord, das Schiff wartet | Kein Heer strandet. |
| 80 | Computergegner nutzen Schiffe nur auf Inselkarten und sparen für Expeditionen Bretter an | Anderswo lohnt der Aufwand nicht. |
| 81 | Auf Inselkarten hält der Computergegner höchstens zehn Militärgebäude mit kleiner Besatzung und räumt nach fünf Minuten ohne Kampf Posten im Hinterland, an denen höchstens drei Betriebe hängen | Übers Meer ziehen nur Soldaten aus den Lagern; sonst endet keine Partie. |
| 82 | Wer auf einer Insel ohne eigenes Lager zurückbleibt, wartet dort, bis sein Reich wieder ein Lager auf der Insel hat | Niemand wird versetzt, und Schiffe legen nur an Häfen an. |
| 83 | Ist das Meer entdeckt, fährt eine Erkundung Küsten ab, die gerade niemand sieht, zuerst dort, wo zuletzt fremdes Land lag | Ein später gegründeter Hafen bliebe sonst für immer unbemerkt. |
| 84 | Kam es bis zehn Minuten nach dem Frieden nie zum Kampf, baut der Computergegner auch auf anderen Karten Häfen und greift übers Meer an | Eine Meerenge trennte Reiche sonst für immer. Ersetzt 80. |
| 85 | Wer weder Waffen noch Eisen, Erz oder ein ergiebiges Eisenbergwerk hat, räumt auch wichtige Posten und greift nach zehn Minuten Ruhe mit jedem Mann an | Zwei ausgeblutete Reiche belauerten sich sonst ohne Ende. |
| 86 | Alle Klänge und Musikstücke berechnet ein Skript | Sichere Herkunft und kleine Dateien. |
| 87 | Man hört nur, was nahe der Bildmitte und in Sicht geschieht | Ton verrät nichts, was der Nebel verdeckt. |
| 88 | Die Einführung erkennt Schritte am Zustand der Partie, nicht an Klicks. Sie wird nicht gespeichert und überspringt beim Neustart Erledigtes | Jeder Weg zum Ziel zählt; das Format der Spielstände bleibt davon frei. |
| 89 | Rauch steigt nur auf, während ein Betrieb wirklich arbeitet | Man sieht auf einen Blick, wo etwas stockt. |

## Offen

- **Bildrate:** Auf echter Grafikhardware noch zu messen (F3 im Spiel).
