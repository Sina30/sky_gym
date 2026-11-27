--[[
    Feste Trainingspunkte an Geräten, die schon auf der Map stehen (Werte aus vms_gym übernommen).
    Hier werden keine eigenen Props gespawnt: der Spieler wird an 'coords' (activityCoord aus vms,
    Höhe = Boden/Füße) gesetzt, 'interact' ist der [E]-Punkt (vms 'position', Höhe = Körpermitte).
    Neue Punkte: einfach unten in Config.MapPoints ergänzen.
]]

local function point(kind, activity, position)
    return { type = kind, coords = activity, interact = vec3(position.x, position.y, position.z) }
end

-- Gerätetypen ohne eigenes Modell (mapOnly = nicht über /gymplace platzierbar)
local MAP_TYPES = {
    map_bench = {
        label = 'Hantelbank', mapOnly = true,
        parts = {
            { model = 'prop_barbell_60kg', offset = vec3(0.0, 0.0, 0.0), mode = 'attach', restHidden = true,
              bone = 28422, attachPos = vec3(0.0, 0.0, 0.0), attachRot = vec3(0.0, 0.0, 0.0) },
        },
        exercises = {
            { label = 'Bankdrücken', icon = 'dumbbell', mode = 'loop', reps = 10, labels = { 'Heben' },
              skill = 'strength', gain = 0.15, energy = 4.0, repTime = 3.2, pedOffset = vec4(0.0, 0.0, 0.0, 0.0),
              anim = { dict = 'amb@prop_human_seat_muscle_bench_press@idle_a', clip = 'idle_a' } },
        },
    },
    map_pullup = {
        label = 'Klimmzugstange', mapOnly = true,
        parts = {},
        exercises = {
            { label = 'Klimmzüge', icon = 'dumbbell', mode = 'loop', reps = 8, labels = { 'Ziehen' },
              skill = 'strength', gain = 0.12, energy = 4.0, repTime = 3.0, pedOffset = vec4(0.0, 0.0, 0.0, 0.0),
              anim = { dict = 'amb@prop_human_muscle_chin_ups@male@base', clip = 'base' } },
        },
    },
    map_curl = {
        label = 'Curlstange', mapOnly = true,
        parts = {
            { model = 'prop_curl_bar_01', offset = vec3(0.0, 0.0, 0.0), mode = 'attach', restHidden = true,
              bone = 28422, attachPos = vec3(0.0, 0.0, 0.0), attachRot = vec3(0.0, 0.0, 0.0) },
        },
        exercises = {
            { label = 'Bizeps-Curls', icon = 'dumbbell', mode = 'loop', reps = 12, labels = { 'Heben' },
              skill = 'strength', gain = 0.14, energy = 3.5, repTime = 2.8, pedOffset = vec4(0.0, 0.0, 0.0, 0.0),
              anim = { dict = 'amb@world_human_muscle_free_weights@male@barbell@base', clip = 'base' } },
        },
    },
    map_dumbbells = {
        label = 'Kurzhanteln', mapOnly = true,
        parts = {
            { model = 'prop_barbell_01', offset = vec3(0.0, 0.0, 0.0), mode = 'attach', restHidden = true,
              bone = 28422, attachPos = vec3(-0.24, 0.0, -0.03), attachRot = vec3(0.0, -50.0, 0.0) },
            { model = 'prop_barbell_01', offset = vec3(0.0, 0.0, 0.0), mode = 'attach', restHidden = true,
              bone = 60309, attachPos = vec3(0.05, 0.0, 0.0), attachRot = vec3(0.0, -90.0, 120.0) },
        },
        exercises = {
            { label = 'Kurzhanteln', icon = 'dumbbell', mode = 'loop', reps = 12, labels = { 'Heben' },
              skill = 'strength', gain = 0.10, energy = 2.5, repTime = 2.6, pedOffset = vec4(0.0, 0.0, 0.0, 0.0),
              anim = { dict = 'amb@world_human_muscle_free_weights@male@barbell@base', clip = 'base' } },
        },
    },
    map_pushup = {
        label = 'Liegestütze', mapOnly = true,
        parts = {},
        exercises = {
            { label = 'Liegestütze', icon = 'dumbbell', mode = 'loop', reps = 15, labels = { 'Drücken' },
              skill = 'strength', gain = 0.08, energy = 2.0, repTime = 2.4, pedOffset = vec4(0.0, 0.0, 0.0, 0.0),
              anim = { dict = 'amb@world_human_push_ups@male@base', clip = 'base' } },
        },
    },
    map_treadmill = {
        label = 'Laufband', mapOnly = true,
        parts = {},
        exercises = {
            { label = 'Laufen', icon = 'person-running', mode = 'cardio', reps = 30,
              skill = 'stamina', gain = 0.16, energy = 1.0, repTime = 1.4, pedOffset = vec4(0.0, 0.0, 0.0, 0.0),
              anim = { dict = 'amb@world_human_jog_standing@male@base', clip = 'base' } },
        },
    },
}
for name, cfg in pairs(MAP_TYPES) do Config.Stations[name] = cfg end

Config.MapPoints = {
    -- ========== Gym Plaza (Vespucci) ==========
    point('map_bench', vector4(-1200.64, -1562.11, 3.10, 125.29), vec3(-1201.55, -1562.81, 4.5)),
    point('map_bench', vector4(-1207.11, -1560.81, 3.10, 212.49), vec3(-1206.53, -1561.62, 4.5)),
    point('map_bench', vector4(-1201.3, -1575.02, 3.10, 216.27), vec3(-1200.68, -1575.89, 4.5)),
    point('map_bench', vector4(-1197.96, -1568.22, 3.10, 305.69), vec3(-1197.13, -1567.6, 4.5)),
    point('map_pullup', vector4(-1204.74, -1564.35, 3.585, 35.88), vec3(-1204.74, -1564.35, 4.5)),
    point('map_pullup', vector4(-1200.02, -1571.14, 3.585, 213.62), vec3(-1200.19, -1570.93, 4.5)),
    point('map_curl', vector4(-1199.03, -1574.59, 3.61, 215.48), vec3(-1198.97, -1574.5, 4.5)),
    point('map_curl', vector4(-1197.01, -1572.9, 3.61, 214.71), vec3(-1197.01, -1572.9, 4.5)),
    point('map_curl', vector4(-1202.67, -1565.53, 3.61, 32.46), vec3(-1202.67, -1565.53, 4.5)),
    point('map_curl', vector4(-1210.31, -1561.34, 3.61, 77.1), vec3(-1210.31, -1561.34, 4.5)),
    point('map_pushup', vector4(-1204.48, -1561.15, 3.61, 29.36), vec3(-1204.48, -1561.15, 4.5)),
    point('map_dumbbells', vector4(-1202.6, -1572.78, 3.61, 127.31), vec3(-1202.6, -1572.78, 4.5)),
    point('map_dumbbells', vector4(-1209.33, -1559.18, 3.61, 48.95), vec3(-1209.33, -1559.18, 4.5)),
    point('map_dumbbells', vector4(-1198.32, -1565.38, 3.62, 240.3), vec3(-1198.32, -1565.41, 4.5)),

    -- ========== Pump & Run GYM ==========
    point('map_treadmill', vector4(-1257.63, -366.56, 36.12, 207.75), vec3(-1258.33, -365.23, 36.96)),
    point('map_treadmill', vector4(-1259.15, -367.3, 36.11, 207.75), vec3(-1259.76, -366.11, 36.96)),
    point('map_treadmill', vector4(-1260.75, -368.02, 36.11, 207.75), vec3(-1261.32, -366.99, 36.96)),
    point('map_treadmill', vector4(-1262.14, -368.9, 36.11, 207.75), vec3(-1262.67, -367.88, 36.96)),
    point('map_treadmill', vector4(-1263.46, -369.66, 36.11, 207.75), vec3(-1264.11, -368.58, 36.96)),
    point('map_treadmill', vector4(-1264.84, -370.34, 36.11, 210.35), vec3(-1265.42, -369.34, 36.96)),
    point('map_pushup', vector4(-1263.23, -363.06, 35.99, 281.81), vec3(-1263.24, -363.07, 36.99)),
    point('map_pushup', vector4(-1262.22, -359.14, 35.99, 225.7), vec3(-1262.35, -359.08, 36.99)),
    point('map_dumbbells', vector4(-1261.55, -353.61, 35.96, 293.97), vec3(-1261.55, -353.61, 36.96)),
    point('map_dumbbells', vector4(-1268.76, -357.8, 35.96, 298.89), vec3(-1268.7, -357.75, 36.96)),
    point('map_dumbbells', vector4(-1266.69, -356.9, 35.96, 118.72), vec3(-1266.69, -356.9, 36.96)),
}
