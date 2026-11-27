# sky_gym

Gym-System im GTA-VI-Stil mit eigenen Props und eigenen Animationen (ESX + ox_lib + oxmysql).

## Installation
1. Ordner `sky_gym` nach `resources/` kopieren
2. In der `server.cfg` **nach** `es_extended`, `ox_lib`, `oxmysql`:
   ```
   ensure sky_gym
   ```
   Optional für das Platzieren mit Gizmo: `ensure object_gizmo` (Release-Zip v3.1.1, Ordnername `object_gizmo`) vor `sky_gym`
3. Die Datenbank-Tabellen werden beim ersten Start automatisch angelegt (alternativ `sql/install.sql` importieren)

Mit dem NoPixel-V-ox_lib erscheinen die Geräte als [E]-Ring (`lib.addInteractionCoords`).
Mit dem normalen ox_lib wird automatisch auf `[E]`-TextUI umgeschaltet.

## Befehle
| Befehl | Wer | Funktion |
|---|---|---|
| `/gym` | alle | Statistik (Kraft, Ausdauer, Wiederholungen, Mitgliedschaft) |
| `/gymplace` | Admin | Gerät auswählen und platzieren. Mit [object_gizmo](https://github.com/DemiAutomatic/object_gizmo): W verschieben, R drehen, LAlt auf Boden, Enter bestätigen, Esc abbrechen (nur die Drehung um Z wird gespeichert). Ohne object_gizmo: E platzieren, Mausrad/Pfeile drehen, Bild↑↓ Höhe, Backspace abbrechen |
| `/gymremove` | Admin | Nächstes Gerät (max. 3 m) löschen |
| `/gymtune` | Admin | Während einer Übung Spieler- und Hantelposition justieren, Werte landen in der F8-Konsole |
| `/gymprops` / `/gympropsclear` | alle | Nur zum Testen: alle Props vor dir spawnen/entfernen |

## Übungsarten
| Art | Geräte | Steuerung |
|---|---|---|
| `hold` (eigene Animation) | Latzug, Beinpresse, Klimmzüge, Kniebeugen, SZ-Curls, Kurzhantel-Curls, Butterfly, Beinstrecker, Wadenheben, Kabelzug | **[LMB] halten** führt die Bewegung aus (z. B. „Ziehen“), oben neu halten für die Rückbewegung („Zurück“). Gewicht/Stange/Schlitten bewegen sich exakt mit. |
| `loop` (GTA-Animation) | Hantelbank, Matte | **[LMB] halten** = Übung läuft, Loslassen pausiert |
| `cardio` | Laufband, Ergometer | Programm (60 s): Ring füllt sich, im pinken Bereich **[SPACE]** = +1 Score. Die Pedale drehen sich synchron. |

Ein Satz endet nach `reps` Wiederholungen („Satz geschafft“). Ist die Energie leer: „Du brauchst Zeit, um dich zu erholen“.
**[X]** = Aufstehen.

## Eigene Animationen
`stream/sky_gym@anims.ycd` enthält 12 Clips: `lat_pulldown`, `leg_press`, `bike`, `pullup`, `squat`, `pec_fly`, `leg_extension`,
`calf_raise`, `elliptical`, `cable_fly`, `curl`, `db_curl` (gebaut auf dem MALE RIG mit
`sky_gym_tools/anims/gym_anims.py`). Die Spielerposition (`pedOffset`) ist exakt passend zu den Geräten berechnet.
Bei Kniebeugen hängt die Langhantel an `SKEL_Spine3` (Offset aus der Animation berechnet).

## Map-Gyms (aus vms_gym)
`config_map.lua` enthält feste Punkte an Geräten, die schon auf der Map stehen (Gym Plaza + Pump & Run),
mit den Positionen und Prop-Offsets aus vms_gym. Diese Punkte brauchen keine eigenen Props,
können nicht per `/gymremove` gelöscht werden und erscheinen nicht in `/gymplace`.
Weitere Punkte: einfach `point('map_bench', activityCoord, position)` ergänzen.

## Positionen feinjustieren
Die Positionen der GTA-Animationen (Bank, Matte, Laufband) sind Startwerte.
Übung starten → `/gymtune` → mit Pfeilen/Bild↑↓/Q/E justieren → `/gymtune` erneut → Werte aus F8 in `config.lua` übernehmen.

## Sicherheit
Der Server prüft bei jeder Wiederholung Tempo, Satzgröße, Entfernung zum Gerät, Mitgliedschaft und Energie.
Platzieren/Entfernen ist nur für `Config.AdminGroups` erlaubt.
