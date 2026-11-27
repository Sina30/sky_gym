-- Admin-Werkzeuge: Geräte platzieren/entfernen und Positionen feinjustieren
-- /gymplace   -> Gerät auswählen und mit Vorschau platzieren
-- /gymremove  -> nächstes Gerät (max. 3 m) entfernen
-- /gymtune    -> während eines Trainings Spieler-/Hantel-Position justieren (Werte für config.lua)

local function notify(title, text, kind)
    SendNUIMessage({ action = 'toast', title = title, text = text, type = kind or 'info' })
end

local function isAdmin()
    return lib.callback.await('sky_gym:isAdmin', false)
end

local function fmt(v) return ('%.3f'):format(v) end

-- Kamera-Raycast für die Platzierung
local function raycastFromCamera(distance)
    local camPos = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local dir = vec3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
    local dest = camPos + dir * distance
    local ray = StartExpensiveSynchronousShapeTestLosProbe(camPos.x, camPos.y, camPos.z, dest.x, dest.y, dest.z, 1 | 16, PlayerPedId(), 7)
    local _, hit, endCoords = GetShapeTestResult(ray)
    return hit == 1, endCoords
end

-- ============================================================
-- Platzieren
-- ============================================================
local function finishPlacement(cfg, stationType, pos, heading)
    local ok, res = lib.callback.await('sky_gym:placeStation', false, stationType, pos, heading)
    if ok then
        notify('Platziert', ('%s (#%s)'):format(cfg.label, res), 'success')
    else
        notify('Platzieren', res or 'Fehlgeschlagen', 'error')
    end
end

-- Platzieren mit object_gizmo (https://github.com/DemiAutomatic/object_gizmo)
-- Nur die Drehung um Z (Heading) wird übernommen, Geräte stehen immer gerade.
local function placeWithGizmo(cfg, stationType, ghost)
    local markerOn = true
    CreateThread(function()
        while markerOn and DoesEntityExist(ghost) do
            if cfg.interact then
                local c = GetEntityCoords(ghost)
                local ip = SkyGym.toWorld({ coords = c, heading = GetEntityHeading(ghost) }, cfg.interact)
                DrawMarker(25, ip.x, ip.y, ip.z + 0.02, 0, 0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 255, 79, 154, 160, false, false, 2, false, nil, nil, false)
            end
            Wait(0)
        end
    end)

    local ok, result = pcall(function()
        return exports.object_gizmo:useGizmo(ghost, { freezeEntity = true })
    end)
    markerOn = false

    if not ok or type(result) ~= 'table' then
        DeleteObject(ghost)
        notify('Platzieren', 'object_gizmo Fehler, siehe F8', 'error')
        print('[sky_gym] object_gizmo:', result)
        return
    end

    local pos = result.position or GetEntityCoords(ghost)
    local rot = result.rotation or GetEntityRotation(ghost, 2)
    DeleteObject(ghost)

    if result.cancelled or result.confirmed == false then
        notify('Platzieren', 'Abgebrochen', 'info')
        return
    end
    finishPlacement(cfg, stationType, vec3(pos.x, pos.y, pos.z), rot.z % 360.0)
end

local function startPlacement(stationType)
    local cfg = Config.Stations[stationType]
    local hash = SkyGym.loadModel(cfg.model)
    if not hash then
        notify('Platzieren', 'Modell konnte nicht geladen werden', 'error')
        return
    end

    SkyGym.placing = true
    local ped = PlayerPedId()
    local start = GetOffsetFromEntityInWorldCoords(ped, 0.0, 2.5, 0.0)
    local found, groundZ = GetGroundZFor_3dCoord(start.x, start.y, start.z + 1.0, false)
    if found then start = vec3(start.x, start.y, groundZ) end
    local ghost = CreateObjectNoOffset(hash, start.x, start.y, start.z, false, false, false)
    SetEntityAlpha(ghost, 170, false)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)
    SetEntityHeading(ghost, GetEntityHeading(ped))
    SetModelAsNoLongerNeeded(hash)

    if Config.UseGizmo ~= false and GetResourceState('object_gizmo') == 'started' then
        placeWithGizmo(cfg, stationType, ghost)
        SkyGym.placing = false
        return
    end

    local heading = GetEntityHeading(ped)
    local zOffset = 0.0
    local coords = start

    lib.showTextUI('[E] Platzieren  \n[Mausrad / ← →] Drehen  \n[Bild ↑ / ↓] Höhe  \n[Backspace] Abbrechen')

    while true do
        DisableControlAction(0, 24, true)  -- Angriff
        DisableControlAction(0, 25, true)  -- Zielen
        DisableControlAction(0, 14, true)  -- Waffenrad
        DisableControlAction(0, 15, true)
        DisableControlAction(0, 16, true)
        DisableControlAction(0, 17, true)
        DisableControlAction(0, 140, true) -- Nahkampf
        DisableControlAction(0, 141, true)
        DisableControlAction(0, 142, true)

        local hit, hitCoords = raycastFromCamera(12.0)
        if hit then coords = hitCoords end

        DisableControlAction(0, 174, true) -- Pfeil links (Telefon)
        DisableControlAction(0, 175, true) -- Pfeil rechts

        local fast = IsControlPressed(0, 21) and 5.0 or 1.0
        -- Mausrad: zu Fuß kommt es als 16/17 (Waffe wechseln) an, 14/15 nur bei offenem Waffenrad
        if IsDisabledControlJustPressed(0, 16) or IsDisabledControlJustPressed(0, 14) then heading = heading + 5.0 * fast end
        if IsDisabledControlJustPressed(0, 17) or IsDisabledControlJustPressed(0, 15) then heading = heading - 5.0 * fast end
        if IsDisabledControlPressed(0, 174) then heading = heading + 1.0 * fast end
        if IsDisabledControlPressed(0, 175) then heading = heading - 1.0 * fast end
        if IsControlJustPressed(0, 10) then zOffset = zOffset + 0.01 * fast end
        if IsControlJustPressed(0, 11) then zOffset = zOffset - 0.01 * fast end
        heading = heading % 360.0

        local pos = vec3(coords.x, coords.y, coords.z + zOffset)
        SetEntityCoordsNoOffset(ghost, pos.x, pos.y, pos.z, false, false, false)
        SetEntityHeading(ghost, heading)

        -- Interaktionspunkt anzeigen
        if cfg.interact then
            local ip = SkyGym.toWorld({ coords = pos, heading = heading }, cfg.interact)
            DrawMarker(25, ip.x, ip.y, ip.z + 0.02, 0, 0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 255, 79, 154, 160, false, false, 2, false, nil, nil, false)
        end

        if IsControlJustReleased(0, 38) then
            lib.hideTextUI()
            DeleteObject(ghost)
            local ok, res = lib.callback.await('sky_gym:placeStation', false, stationType, pos, heading)
            if ok then
                notify('Platziert', ('%s (#%s)'):format(cfg.label, res), 'success')
            else
                notify('Platzieren', res or 'Fehlgeschlagen', 'error')
            end
            break
        end
        if IsControlJustReleased(0, 177) then
            lib.hideTextUI()
            DeleteObject(ghost)
            notify('Platzieren', 'Abgebrochen', 'info')
            break
        end
        Wait(0)
    end

    SkyGym.placing = false
end

RegisterCommand('gymplace', function()
    if SkyGym.placing or SkyGym.training then return end
    if not isAdmin() then
        notify('Gym', 'Keine Berechtigung', 'error')
        return
    end

    local options = {}
    for key, cfg in pairs(Config.Stations) do
        if cfg.model and not cfg.mapOnly then
            options[#options + 1] = {
                title = cfg.label,
                description = cfg.model,
                onSelect = function() startPlacement(key) end,
            }
        end
    end
    table.sort(options, function(a, b) return a.title < b.title end)
    lib.registerContext({ id = 'sky_gym_place', title = 'Gerät platzieren', options = options })
    lib.showContext('sky_gym_place')
end, false)

RegisterCommand('gymremove', function()
    if SkyGym.placing then return end
    if not isAdmin() then
        notify('Gym', 'Keine Berechtigung', 'error')
        return
    end

    local myPos = GetEntityCoords(PlayerPedId())
    local nearest, nearestDist
    for id, st in pairs(SkyGym.stations) do
        local d = #(myPos - st.data.coords)
        if type(id) == 'number' and d < 3.0 and (not nearestDist or d < nearestDist) then
            nearest, nearestDist = id, d
        end
    end
    if not nearest then
        notify('Gym', 'Kein Gerät in der Nähe (max. 3 m)', 'error')
        return
    end

    local st = SkyGym.stations[nearest]
    local answer = lib.alertDialog({
        header = 'Gerät entfernen?',
        content = ('%s (#%s) wird dauerhaft gelöscht.'):format(st.cfg.label, nearest),
        centered = true,
        cancel = true,
        labels = { confirm = 'Entfernen', cancel = 'Abbrechen' },
    })
    if answer ~= 'confirm' then return end

    local ok, err = lib.callback.await('sky_gym:removeStation', false, nearest)
    if ok then
        notify('Gym', 'Gerät entfernt', 'success')
    else
        notify('Gym', err or 'Fehlgeschlagen', 'error')
    end
end, false)

-- ============================================================
-- Tuning-Modus (nur während eines Trainings)
-- ============================================================
local tuning = false

-- Spielerposition mit object_gizmo verschieben/drehen: der Ped hängt live an der Markerposition
local function tuneWithGizmo(t)
    local st = t.st
    local hash = SkyGym.loadModel('prop_golf_ball')
    if not hash then return false end

    local o = t.pedOffset
    local before = o
    local pos = SkyGym.toWorld(st.data, vec3(o.x, o.y, o.z))
    local marker = CreateObjectNoOffset(hash, pos.x, pos.y, pos.z, false, false, false)
    SetEntityCollision(marker, false, false)
    FreezeEntityPosition(marker, true)
    SetEntityHeading(marker, st.data.heading + o.w)
    SetModelAsNoLongerNeeded(hash)

    SkyGym.tuning = true
    local active = true
    CreateThread(function()
        local last
        while active and DoesEntityExist(marker) and SkyGym.training == t do
            local c = GetEntityCoords(marker)
            local d = c - st.data.coords
            local h = math.rad(st.data.heading)
            local cs, sn = math.cos(h), math.sin(h)
            local new = vec4(d.x * cs + d.y * sn, -d.x * sn + d.y * cs, d.z, (GetEntityHeading(marker) - st.data.heading) % 360.0)
            if not last or #(vec3(new.x, new.y, new.z) - vec3(last.x, last.y, last.z)) > 0.001 or math.abs(new.w - last.w) > 0.1 then
                last = new
                t.pedOffset = new
                SkyGym.placePedForTraining(t)
            end
            Wait(0)
        end
    end)

    local ok, result = pcall(function()
        return exports.object_gizmo:useGizmo(marker, { freezeEntity = true })
    end)
    active = false
    SkyGym.tuning = false
    if DoesEntityExist(marker) then DeleteObject(marker) end

    if SkyGym.training ~= t then return true end
    if not ok or type(result) ~= 'table' or result.cancelled then
        t.pedOffset = before
        SkyGym.placePedForTraining(t)
        notify('Tuning', 'Abgebrochen', 'info')
        return true
    end

    local p = t.pedOffset
    print(('[sky_gym] %s / %s'):format(st.data.type, t.ex.label))
    print(('    pedOffset = vec4(%s, %s, %s, %s),'):format(fmt(p.x), fmt(p.y), fmt(p.z), fmt(p.w)))
    notify('Tuning', 'Gespeichert für diese Sitzung – Werte stehen in F8', 'success')
    return true
end

RegisterCommand('gymtune', function(_, args)
    if tuning then
        tuning = false
        return
    end
    local t = SkyGym.training
    if not t then
        notify('Tuning', 'Starte zuerst eine Übung an einem Gerät', 'error')
        return
    end
    if not isAdmin() then
        notify('Gym', 'Keine Berechtigung', 'error')
        return
    end

    -- /gymtune       -> Spielerposition mit object_gizmo (falls vorhanden)
    -- /gymtune teile -> Tastatur-Modus (Spieler + Hanteln/Griffe)
    if args[1] ~= 'teile' and Config.UseGizmo ~= false and GetResourceState('object_gizmo') == 'started' then
        if tuneWithGizmo(t) then return end
    end

    tuning = true
    local st = t.st
    local targets = { { kind = 'ped' } }
    for i, part in ipairs(st.cfg.parts) do
        if part.mode == 'attach' then targets[#targets + 1] = { kind = 'part', index = i } end
    end
    local current = 1
    local o = t.pedOffset
    local ped = { x = o.x, y = o.y, z = o.z, h = o.w }

    local function printValues()
        print(('[sky_gym] %s / %s'):format(st.data.type, t.ex.label))
        print(('    pedOffset = vec4(%s, %s, %s, %s),'):format(fmt(ped.x), fmt(ped.y), fmt(ped.z), fmt(ped.h)))
        for _, tg in ipairs(targets) do
            if tg.kind == 'part' then
                local p = st.cfg.parts[tg.index]
                print(('    part %d: attachPos = vec3(%s, %s, %s), attachRot = vec3(%s, %s, %s),'):format(tg.index,
                    fmt(p.attachPos.x), fmt(p.attachPos.y), fmt(p.attachPos.z), fmt(p.attachRot.x), fmt(p.attachRot.y), fmt(p.attachRot.z)))
            end
        end
    end

    CreateThread(function()
        while tuning and SkyGym.training == t do
            for _, c in ipairs({ 10, 11, 20, 23, 26, 37, 44, 45, 172, 173, 174, 175 }) do DisableControlAction(0, c, true) end

            local step = IsControlPressed(0, 21) and 0.05 or 0.01
            local rotStep = IsControlPressed(0, 21) and 10.0 or 2.0
            local dx, dy, dz, rx, ry, rz = 0, 0, 0, 0, 0, 0
            if IsDisabledControlJustPressed(0, 172) then dy = step end      -- Pfeil hoch
            if IsDisabledControlJustPressed(0, 173) then dy = -step end     -- Pfeil runter
            if IsDisabledControlJustPressed(0, 174) then dx = -step end     -- Pfeil links
            if IsDisabledControlJustPressed(0, 175) then dx = step end      -- Pfeil rechts
            if IsDisabledControlJustPressed(0, 10) then dz = step end       -- Bild hoch
            if IsDisabledControlJustPressed(0, 11) then dz = -step end      -- Bild runter
            if IsDisabledControlJustPressed(0, 44) then rz = rotStep end    -- Q
            if IsDisabledControlJustPressed(0, 38) then rz = -rotStep end   -- E
            if IsDisabledControlJustPressed(0, 20) then rx = rotStep end    -- Z
            if IsDisabledControlJustPressed(0, 26) then rx = -rotStep end   -- C
            if IsDisabledControlJustPressed(0, 45) then ry = rotStep end    -- R
            if IsDisabledControlJustPressed(0, 23) then ry = -rotStep end   -- F
            if IsDisabledControlJustPressed(0, 37) then current = current % #targets + 1 end -- Tab

            local tg = targets[current]
            local changed = dx ~= 0 or dy ~= 0 or dz ~= 0 or rx ~= 0 or ry ~= 0 or rz ~= 0
            if changed then
                if tg.kind == 'ped' then
                    ped.x, ped.y, ped.z, ped.h = ped.x + dx, ped.y + dy, ped.z + dz, (ped.h + rz) % 360.0
                    t.pedOffset = vec4(ped.x, ped.y, ped.z, ped.h)
                    SkyGym.placePedForTraining(t)
                else
                    local p = st.cfg.parts[tg.index]
                    p.attachPos = p.attachPos + vec3(dx, dy, dz)
                    p.attachRot = p.attachRot + vec3(rx, ry, rz)
                    SkyGym.reattachParts(st)
                end
            end

            local label
            if tg.kind == 'ped' then
                label = ('Spieler: %s %s %s | H %s'):format(fmt(ped.x), fmt(ped.y), fmt(ped.z), fmt(ped.h))
            else
                local p = st.cfg.parts[tg.index]
                label = ('Teil %d: Pos %s %s %s | Rot %s %s %s'):format(tg.index,
                    fmt(p.attachPos.x), fmt(p.attachPos.y), fmt(p.attachPos.z), fmt(p.attachRot.x), fmt(p.attachRot.y), fmt(p.attachRot.z))
            end
            lib.showTextUI(('TUNING – %s  \n[Pfeile] X/Y  [Bild ↑↓] Z  [Q/E] Rot Z  [Z/C] Rot X  [R/F] Rot Y  \n[Shift] grob  [Tab] Ziel wechseln  [/gymtune] Ende'):format(label))
            Wait(0)
        end
        tuning = false
        lib.hideTextUI()
        printValues()
        notify('Tuning', 'Werte stehen in der F8-Konsole', 'success')
    end)
end, false)
