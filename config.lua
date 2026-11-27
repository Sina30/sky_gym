Config = {}

-- Gruppen, die Geräte platzieren/entfernen und den Tuning-Modus nutzen dürfen
Config.AdminGroups = { 'admin', 'superadmin' }

-- /gymplace mit object_gizmo (falls die Resource läuft). false = immer das einfache Platzieren mit Mausrad
Config.UseGizmo = true

-- Energie als Zeile im sky_hud-Status anzeigen (falls sky_hud läuft). false = eigene Leiste oben links
Config.UseSkyHud = true

-- Ab dieser Entfernung werden die Geräte für den Spieler gespawnt/entfernt
Config.StreamDistance = 60.0
-- Reichweite der [E]-Interaktion (ox_lib Ring)
Config.InteractDistance = 1.6

-- Tasten (Control-IDs) + Anzeige im HUD
Config.Keys = {
    lift  = { control = 24, label = 'LMB' },   -- Halten = Bewegung ausführen
    beat  = { control = 22, label = 'SPACE' }, -- Cardio: im richtigen Moment drücken
    stop  = { control = 73, label = 'X' },     -- Aufstehen / Beenden
}

-- Mitgliedschaft
Config.Membership = {
    enabled  = true,
    price    = 500,
    days     = 7,
    accounts = { money = 'Bargeld', bank = 'Bank' }, -- ESX-Konto = Anzeigename
}

-- Skills (0 - max). Werte werden in der DB gespeichert
Config.Skills = {
    max = 100.0,
    labels = { strength = 'Kraft', stamina = 'Ausdauer' },
}

-- Energie (server-seitig geprüft). Leer = "Du brauchst Zeit, um dich zu erholen"
Config.Energy = {
    max            = 100.0,
    regenPerSecond = 0.8,
}

-- Wie stark die Skills ingame wirken
Config.Effects = {
    meleeDamageBonus = 0.5, -- +50% Nahkampfschaden bei Kraft = max
}

-- Alle wie viele Wiederholungen in die DB gespeichert wird (zusätzlich beim Beenden/Verlassen)
Config.SaveEveryReps = 10

-- Cardio-Programm (Laufband / Ergometer): Ring erscheint, im richtigen Moment [SPACE]
Config.Cardio = {
    program  = 60,    -- Sekunden pro Programm
    beatTime = 1.4,   -- so lange füllt sich der Ring
    window   = 0.30,  -- letzter Anteil des Rings, in dem der Druck zählt
    pause    = { 0.5, 1.2 }, -- Pause zwischen zwei Ringen (min, max)
}

-- Eigene Animationen (stream/sky_gym@anims.ycd)
local GYM_DICT = 'sky_gym@anims'

--[[
    Stationen
    model     = Prop des Geräts
    interact  = Interaktionspunkt relativ zum Gerät (x, y, z)
    parts     = bewegliche Teile
        mode = 'static' : liegt nur da
               'attach' : wird beim Training an die Hand (bone) gehängt
               'move'   : folgt der Wiederholung (dir * amount * Phase)
               'spin'   : dreht sich mit der Animation (speed = Grad pro Animationsdurchlauf)
        restHidden = true -> nur sichtbar während des Trainings
    exercises
        mode      = 'hold'   : eigene Animation, Halten von [LMB] führt die Bewegung aus (wie GTA VI)
                    'loop'   : GTA-Animation, läuft solange [LMB] gehalten wird
                    'cardio' : Programm mit Score (Ring + [SPACE])
        reps      = Wiederholungen pro Satz (Cardio: maximaler Score)
        labels    = Anzeige der beiden Bewegungshälften (hold) bzw. der Aktion (loop)
        pedOffset = Position (x, y, z) + Heading des Spielers relativ zum Gerät (mit /gymtune feinjustieren)
        repTime   = Sekunden pro Wiederholung (bei 'hold' = Länge der Animation)
        gain      = Skill-Zuwachs pro Wiederholung (wird bei hohem Skill kleiner)
        energy    = Energie-Kosten pro Wiederholung
]]
Config.Stations = {
    bench_press = {
        label = 'Hantelbank',
        model = 'sky_gym_bench_press',
        interact = vec3(0.45, -0.1, 0.0),
        parts = {
            -- Ablage auf den J-Haken; beim Training in der rechten Hand (wie vms: prop_barbell_60kg an 28422)
            { model = 'sky_gym_barbell', offset = vec3(0.0, 0.56, 1.068), rot = vec3(0.0, 0.0, 0.0),
              mode = 'attach', bone = 28422, attachPos = vec3(0.0, 0.0, 0.0), attachRot = vec3(0.0, 0.0, 0.0) },
        },
        exercises = {
            -- Liegehöhe wie bei vms_gym: 0,51 m unter Stehhöhe
            { label = 'Bankdrücken', icon = 'dumbbell', mode = 'loop', reps = 10, labels = { 'Heben' },
              skill = 'strength', gain = 0.15, energy = 4.0, repTime = 3.2,
              pedOffset = vec4(0.0, 0.05, 0.49, 180.0),
              anim = { dict = 'amb@prop_human_seat_muscle_bench_press@idle_a', clip = 'idle_a' } },
        },
    },

    squat_rack = {
        label = 'Squat-Rack',
        model = 'sky_gym_squat_rack',
        interact = vec3(0.0, -1.15, 0.0),
        parts = {
            -- liegt auf den J-Haken, beim Training auf dem oberen Rücken (SKEL_Spine3, aus der Animation berechnet)
            { model = 'sky_gym_barbell', offset = vec3(0.0, -0.33, 1.50), rot = vec3(0.0, 0.0, 0.0),
              mode = 'attach', bone = 24818, attachPos = vec3(0.176, -0.087, -0.006), attachRot = vec3(0.0, 90.0, 0.0) },
        },
        exercises = {
            { label = 'Kniebeugen', icon = 'dumbbell', mode = 'hold', reps = 10, labels = { 'Runter', 'Hoch' },
              skill = 'strength', gain = 0.18, energy = 5.0, repTime = 2.8,
              pedOffset = vec4(0.0, -0.8, 1.0, 180.0),
              anim = { dict = GYM_DICT, clip = 'squat' } },
        },
    },

    pullup_station = {
        label = 'Klimmzugstation',
        model = 'sky_gym_pullup_station',
        interact = vec3(0.0, -0.6, 0.0),
        parts = {},
        exercises = {
            { label = 'Klimmzüge', icon = 'dumbbell', mode = 'hold', reps = 8, labels = { 'Hochziehen', 'Ablassen' },
              skill = 'strength', gain = 0.18, energy = 5.0, repTime = 2.6,
              pedOffset = vec4(0.015, -0.232, 1.201, 0.0),
              anim = { dict = GYM_DICT, clip = 'pullup' } },
        },
    },

    curl_rack = {
        label = 'Curl-Ständer',
        model = 'sky_gym_curl_rack',
        interact = vec3(0.0, -0.75, 0.0),
        parts = {
            -- liegt im Ständer, beim Training an SKEL_R_Hand (Offset aus der Curl-Animation berechnet,
            -- beide Hände liegen an den äußeren SZ-Griffen)
            { model = 'sky_gym_ez_bar', offset = vec3(0.0, 0.0, 1.04), rot = vec3(0.0, 0.0, 0.0),
              mode = 'attach', bone = 57005, attachPos = vec3(0.0987, -0.1076, -0.1732), attachRot = vec3(-41.1, -106.09, -7.97) },
        },
        exercises = {
            { label = 'SZ-Curls (20 kg)', icon = 'dumbbell', mode = 'hold', reps = 12, labels = { 'Heben', 'Senken' },
              skill = 'strength', gain = 0.14, energy = 3.5, repTime = 2.6,
              pedOffset = vec4(0.0, -0.55, 1.0, 180.0),
              anim = { dict = GYM_DICT, clip = 'curl' } },
        },
    },

    lat_machine = {
        label = 'Latzug',
        model = 'sky_gym_lat_machine',
        interact = vec3(0.45, -0.8, 0.0),
        parts = {
            { model = 'sky_gym_weight_stack', offset = vec3(0.0, 0.55, 0.06), mode = 'move', dir = vec3(0.0, 0.0, 1.0), amount = 0.35 },
            { model = 'sky_gym_lat_bar',      offset = vec3(0.0, -0.72, 1.6), mode = 'move', dir = vec3(0.0, 0.0, -1.0), amount = 0.45 },
        },
        exercises = {
            { label = 'Latziehen', icon = 'dumbbell', mode = 'hold', reps = 12, labels = { 'Ziehen', 'Zurück' },
              skill = 'strength', gain = 0.14, energy = 3.5, repTime = 2.4,
              pedOffset = vec4(0.015, -0.902, 0.671, 0.0),
              anim = { dict = GYM_DICT, clip = 'lat_pulldown' } },
        },
    },

    leg_press = {
        label = 'Beinpresse',
        model = 'sky_gym_leg_press',
        interact = vec3(0.5, -0.6, 0.0),
        parts = {
            { model = 'sky_gym_leg_press_sled', offset = vec3(0.0, 0.189, 0.699), mode = 'move', dir = vec3(0.0, -0.7071, -0.7071), amount = 0.3 },
        },
        exercises = {
            { label = 'Beinpresse', icon = 'dumbbell', mode = 'hold', reps = 10, labels = { 'Absenken', 'Drücken' },
              skill = 'strength', gain = 0.14, energy = 4.0, repTime = 2.6,
              pedOffset = vec4(0.015, -0.782, 0.621, 0.0),
              anim = { dict = GYM_DICT, clip = 'leg_press' } },
        },
    },

    dumbbell_rack = {
        label = 'Kurzhanteln',
        model = 'sky_gym_dumbbell_rack',
        interact = vec3(0.0, -0.75, 0.0),
        parts = {
            -- Hammergriff, Werte aus der Animation 'db_curl' (SKEL_R_Hand / SKEL_L_Hand)
            { model = 'sky_gym_dumbbell', offset = vec3(0.0, 0.0, 0.0), mode = 'attach', restHidden = true,
              bone = 57005, attachPos = vec3(0.0569, 0.0085, -0.0074), attachRot = vec3(-69.42, -126.44, -31.89) },
            { model = 'sky_gym_dumbbell', offset = vec3(0.0, 0.0, 0.0), mode = 'attach', restHidden = true,
              bone = 18905, attachPos = vec3(0.0569, 0.0085, 0.0074), attachRot = vec3(-110.58, -126.45, -31.89) },
        },
        exercises = {
            { label = 'Kurzhantel-Curls (10 kg)', icon = 'dumbbell', mode = 'hold', reps = 12, labels = { 'Heben', 'Senken' },
              skill = 'strength', gain = 0.12, energy = 3.0, repTime = 2.4,
              pedOffset = vec4(0.0, -0.9, 1.0, 180.0),
              anim = { dict = GYM_DICT, clip = 'db_curl' } },
        },
    },

    treadmill = {
        label = 'Laufband',
        model = 'sky_gym_treadmill',
        interact = vec3(0.6, -0.6, 0.0),
        parts = {},
        exercises = {
            { label = 'Laufen', icon = 'person-running', mode = 'cardio', reps = 30,
              skill = 'stamina', gain = 0.16, energy = 2.0, repTime = 1.4,
              pedOffset = vec4(0.0, -0.1, 1.17, 0.0),
              anim = { dict = 'amb@world_human_jog_standing@male@base', clip = 'base' } },
        },
    },

    bike = {
        label = 'Ergometer',
        model = 'sky_gym_bike',
        interact = vec3(0.5, -0.2, 0.0),
        parts = {
            -- dreht sich synchron zur Animation (eine Kurbelumdrehung pro Durchlauf, vorwärts)
            { model = 'sky_gym_bike_pedals', offset = vec3(0.0, 0.05, 0.35), mode = 'spin', speed = -360.0 },
        },
        exercises = {
            { label = 'Radfahren', icon = 'bicycle', mode = 'cardio', reps = 30,
              skill = 'stamina', gain = 0.15, energy = 1.8, repTime = 1.4,
              pedOffset = vec4(0.015, -0.372, 1.131, 0.0),
              anim = { dict = GYM_DICT, clip = 'bike' } },
        },
    },

    mat = {
        label = 'Trainingsmatte',
        model = 'sky_gym_mat',
        interact = vec3(0.5, 0.0, 0.0),
        parts = {},
        exercises = {
            { label = 'Liegestütze', icon = 'dumbbell', mode = 'loop', reps = 15, labels = { 'Drücken' },
              skill = 'strength', gain = 0.10, energy = 3.0, repTime = 2.4,
              pedOffset = vec4(0.0, 0.0, 1.0, 0.0),
              anim = { dict = 'amb@world_human_push_ups@male@base', clip = 'base' } },
            { label = 'Sit-ups', icon = 'dumbbell', mode = 'loop', reps = 15, labels = { 'Hochkommen' },
              skill = 'stamina', gain = 0.10, energy = 2.5, repTime = 2.6,
              pedOffset = vec4(0.0, 0.0, 1.0, 0.0),
              anim = { dict = 'amb@world_human_sit_ups@male@base', clip = 'base' } },
        },
    },

    bench_incline = {
        label = 'Bank mit Beinrollen',
        model = 'sky_gym_bench_incline',
        interact = vec3(0.45, -0.1, 0.0),
        parts = {
            { model = 'sky_gym_barbell', offset = vec3(0.0, 0.56, 1.068), rot = vec3(0.0, 0.0, 0.0),
              mode = 'attach', bone = 28422, attachPos = vec3(0.0, 0.0, 0.0), attachRot = vec3(0.0, 0.0, 0.0) },
        },
        exercises = {
            { label = 'Bankdrücken', icon = 'dumbbell', mode = 'loop', reps = 10, labels = { 'Heben' },
              skill = 'strength', gain = 0.15, energy = 4.0, repTime = 3.2,
              pedOffset = vec4(0.0, 0.05, 0.49, 180.0),
              anim = { dict = 'amb@prop_human_seat_muscle_bench_press@idle_a', clip = 'idle_a' } },
        },
    },

    pec_deck = {
        label = 'Butterfly',
        model = 'sky_gym_pec_deck',
        interact = vec3(0.5, 0.05, 0.0),
        parts = {
            { model = 'sky_gym_weight_stack', offset = vec3(0.0, -0.5, 0.06), mode = 'move', dir = vec3(0.0, 0.0, 1.0), amount = 0.3 },
            -- Schwenkarme drehen um die senkrechte Achse über der Schulter
            { model = 'sky_gym_pec_arm', offset = vec3(0.123, -0.12, 1.55), rot = vec3(0.0, 0.0, 8.06), mode = 'swing', axis = 'z', amp = 86.9 },
            { model = 'sky_gym_pec_arm', offset = vec3(-0.123, -0.12, 1.55), rot = vec3(0.0, 0.0, 171.94), mode = 'swing', axis = 'z', amp = -86.9 },
        },
        exercises = {
            { label = 'Butterfly', icon = 'dumbbell', mode = 'hold', reps = 12, labels = { 'Zusammenführen', 'Öffnen' },
              skill = 'strength', gain = 0.14, energy = 3.5, repTime = 2.6,
              pedOffset = vec4(0.015, -0.152, 0.681, 0.0),
              anim = { dict = GYM_DICT, clip = 'pec_fly' } },
        },
    },

    leg_ext = {
        label = 'Beinstrecker',
        model = 'sky_gym_leg_ext',
        interact = vec3(-0.5, 0.1, 0.0),
        parts = {
            { model = 'sky_gym_weight_stack', offset = vec3(0.0, -0.6, 0.06), mode = 'move', dir = vec3(0.0, 0.0, 1.0), amount = 0.25 },
            -- Hebel dreht um die Kniehöhe
            { model = 'sky_gym_leg_ext_arm', offset = vec3(0.0, 0.35, 0.6), mode = 'swing', axis = 'x', amp = 72.0 },
        },
        exercises = {
            { label = 'Beinstrecken', icon = 'dumbbell', mode = 'hold', reps = 12, labels = { 'Strecken', 'Absenken' },
              skill = 'strength', gain = 0.13, energy = 3.5, repTime = 2.6,
              pedOffset = vec4(0.015, -0.152, 0.721, 0.0),
              anim = { dict = GYM_DICT, clip = 'leg_extension' } },
        },
    },

    calf_raise = {
        label = 'Wadenheben',
        model = 'sky_gym_calf_raise',
        interact = vec3(0.45, -0.35, 0.0),
        parts = {
            -- Kniepolster-Hebel geht mit den Knien hoch (Winkel aus der Animation berechnet)
            { model = 'sky_gym_calf_lever', offset = vec3(0.0, -0.1, 0.68), mode = 'swing', axis = 'x', amp = 15.25 },
        },
        exercises = {
            { label = 'Wadenheben', icon = 'dumbbell', mode = 'hold', reps = 15, labels = { 'Hoch', 'Runter' },
              skill = 'strength', gain = 0.10, energy = 2.5, repTime = 2.0,
              pedOffset = vec4(0.015, -0.432, 0.681, 0.0),
              anim = { dict = GYM_DICT, clip = 'calf_raise' } },
        },
    },

    elliptical = {
        label = 'Crosstrainer',
        model = 'sky_gym_elliptical',
        interact = vec3(0.55, -0.1, 0.0),
        parts = {
            -- Pedale laufen auf einer Ellipse, Griffhebel schwingen gegengleich
            { model = 'sky_gym_ell_pedal', offset = vec3(0.12, 0.0, 0.33), mode = 'orbit', a = vec3(0.0, 0.22, 0.0), b = vec3(0.0, 0.0, 0.07), speed = -1.0, shift = 0.0 },
            { model = 'sky_gym_ell_pedal', offset = vec3(-0.12, 0.0, 0.33), mode = 'orbit', a = vec3(0.0, 0.22, 0.0), b = vec3(0.0, 0.0, 0.07), speed = -1.0, shift = math.pi },
            { model = 'sky_gym_ell_handle', offset = vec3(0.2, 0.45, 0.95), mode = 'swing', axis = 'x', amp = 18.0, wave = 'cos', shift = 0.0 },
            { model = 'sky_gym_ell_handle', offset = vec3(-0.2, 0.45, 0.95), mode = 'swing', axis = 'x', amp = 18.0, wave = 'cos', shift = math.pi },
        },
        exercises = {
            { label = 'Crosstrainer', icon = 'person-running', mode = 'cardio', reps = 30,
              skill = 'stamina', gain = 0.16, energy = 1.8, repTime = 1.4,
              pedOffset = vec4(0.015, -0.042, 1.291, 0.0),
              anim = { dict = GYM_DICT, clip = 'elliptical' } },
        },
    },

    cable_tower = {
        label = 'Kabelzug',
        model = 'sky_gym_cable_tower',
        interact = vec3(0.0, 0.9, 0.0),
        parts = {
            [1] = { model = 'sky_gym_weight_stack', offset = vec3(1.35, 0.0, 0.06), mode = 'move', dir = vec3(0.0, 0.0, 1.0), amount = 0.3 },
            [2] = { model = 'sky_gym_weight_stack', offset = vec3(-1.35, 0.0, 0.06), mode = 'move', dir = vec3(0.0, 0.0, 1.0), amount = 0.3 },
            -- Griffe hängen an der Rolle, beim Training in der Hand (Offsets aus der Animation berechnet)
            [3] = { model = 'sky_gym_cable_handle', offset = vec3(1.09, 0.0, 1.45), mode = 'attach',
                    bone = 57005, attachPos = vec3(0.053, 0.003, 0.011), attachRot = vec3(0.0, 0.0, -90.0) },
            [4] = { model = 'sky_gym_cable_handle', offset = vec3(-1.09, 0.0, 1.45), mode = 'attach',
                    bone = 18905, attachPos = vec3(0.053, 0.003, -0.011), attachRot = vec3(0.0, 0.0, -90.0) },
            -- Seile: je 3 überlappende Stücke von der oberen Rolle zum Griff
            [5]  = { model = 'sky_gym_cable', mode = 'cable', from = vec3(1.09, 0.0, 2.08), toPart = 3, at = 0.0, length = 0.6 },
            [6]  = { model = 'sky_gym_cable', mode = 'cable', from = vec3(1.09, 0.0, 2.08), toPart = 3, at = 0.5, length = 0.6 },
            [7]  = { model = 'sky_gym_cable', mode = 'cable', from = vec3(1.09, 0.0, 2.08), toPart = 3, at = 1.0, length = 0.6 },
            [8]  = { model = 'sky_gym_cable', mode = 'cable', from = vec3(-1.09, 0.0, 2.08), toPart = 4, at = 0.0, length = 0.6 },
            [9]  = { model = 'sky_gym_cable', mode = 'cable', from = vec3(-1.09, 0.0, 2.08), toPart = 4, at = 0.5, length = 0.6 },
            [10] = { model = 'sky_gym_cable', mode = 'cable', from = vec3(-1.09, 0.0, 2.08), toPart = 4, at = 1.0, length = 0.6 },
        },
        exercises = {
            { label = 'Cable Fly', icon = 'dumbbell', mode = 'hold', reps = 12, labels = { 'Zusammenführen', 'Zurück' },
              skill = 'strength', gain = 0.15, energy = 4.0, repTime = 2.6,
              pedOffset = vec4(0.015, 0.018, 0.961, 0.0),
              anim = { dict = GYM_DICT, clip = 'cable_fly' } },
        },
    },

    -- Deko ohne Übung
    plate_tree = {
        label = 'Scheibenständer',
        model = 'sky_gym_plate_tree',
        parts = {},
        exercises = {},
    },
}
