local ESX = exports['es_extended']:getSharedObject()

-- Gemeinsame Daten für client/placement.lua (gleiche Resource = gleiche Umgebung)
SkyGym = {
    stations = {}, -- [id] = { data, cfg, main, parts = {}, user, exercise, phase, interaction, streamPoint }
    training = nil, -- { st, ex, exIndex, reps, phase, pedOffset }
    data = nil,     -- Skill-/Mitgliedschaftsdaten vom Server
}

local stations = SkyGym.stations
local myServerId = GetPlayerServerId(PlayerId())
local hintsShown = {}

-- [E]-Ring aus dem eigenen ox_lib (NoPixel-V-Build). Fallback: normales ox_lib mit TextUI
local hasInteract = pcall(function() return exports.ox_lib.addInteractionCoords end)

-- ============================================================
-- Hilfsfunktionen
-- ============================================================
function SkyGym.loadModel(name)
    local hash = type(name) == 'number' and name or joaat(name)
    if not IsModelInCdimage(hash) then
        print(('[sky_gym] Modell nicht gefunden: %s'):format(name))
        return nil
    end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return nil end
        Wait(0)
    end
    return hash
end

local function loadAnim(dict)
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > timeout then return false end
        Wait(0)
    end
    return true
end

-- Offset relativ zum Gerät -> Weltkoordinate
function SkyGym.toWorld(data, offset)
    local h = math.rad(data.heading)
    local c, s = math.cos(h), math.sin(h)
    return vec3(
        data.coords.x + offset.x * c - offset.y * s,
        data.coords.y + offset.x * s + offset.y * c,
        data.coords.z + offset.z
    )
end

local function rotateDir(heading, dir)
    local h = math.rad(heading)
    local c, s = math.cos(h), math.sin(h)
    return vec3(dir.x * c - dir.y * s, dir.x * s + dir.y * c, dir.z)
end

-- Gleiche Kurve wie in den Animationen: 0 -> 1 -> 0 über eine Wiederholung
local function ease(phase)
    return (1.0 - math.cos(phase * 2.0 * math.pi)) / 2.0
end

local function createProp(model, coords, heading, rot)
    local hash = SkyGym.loadModel(model)
    if not hash then return nil end
    local obj = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z, false, false, false)
    rot = rot or vec3(0.0, 0.0, 0.0)
    SetEntityRotation(obj, rot.x, rot.y, heading + rot.z, 2, false)
    FreezeEntityPosition(obj, true)
    SetModelAsNoLongerNeeded(hash)
    return obj
end

local function toast(title, text, kind, icon)
    SendNUIMessage({ action = 'toast', title = title, text = text, type = kind or 'info', icon = icon })
end
SkyGym.toast = toast

-- Energie-Anzeige: mit sky_hud als eigene Zeile im HUD-Status, sonst eigene Leiste oben links
local hudEnergy = { shown = false, hideAt = 0 }

local function useSkyHud()
    return Config.UseSkyHud ~= false and GetResourceState('sky_hud') == 'started'
end

local function sendEnergy()
    local d = SkyGym.data
    if not d then return end
    if useSkyHud() then
        hudEnergy.shown, hudEnergy.hideAt = true, GetGameTimer() + 4000
        pcall(function() exports.sky_hud:SetGymEnergy(d.energy / Config.Energy.max * 100, true) end)
        return
    end
    SendNUIMessage({ action = 'energy', value = d.energy, max = Config.Energy.max })
end

-- HUD-Zeile 4 s nach dem Training wieder ausblenden (wie die eigene Leiste)
CreateThread(function()
    while true do
        if hudEnergy.shown then
            if SkyGym.training then
                hudEnergy.hideAt = GetGameTimer() + 4000
            elseif GetGameTimer() > hudEnergy.hideAt then
                hudEnergy.shown = false
                local d = SkyGym.data
                pcall(function() exports.sky_hud:SetGymEnergy(d and d.energy / Config.Energy.max * 100 or 100, false) end)
            end
        end
        Wait(500)
    end
end)

-- Skills ingame anwenden
local function applySkills()
    local d = SkyGym.data
    if not d then return end
    StatSetInt(`MP0_STRENGTH`, math.floor(d.strength), true)
    StatSetInt(`MP0_STAMINA`, math.floor(d.stamina), true)
    SetPlayerMeleeWeaponDamageModifier(PlayerId(), 1.0 + (d.strength / Config.Skills.max) * Config.Effects.meleeDamageBonus)
end

local function refreshData()
    local d = lib.callback.await('sky_gym:getData', false)
    if d then
        SkyGym.data = d
        applySkills()
    end
end

-- ============================================================
-- Bewegliche Teile
-- ============================================================
local function partRest(st, part)
    -- Seilstücke haben keinen festen Offset, sie starten an der Rolle (part.from)
    return SkyGym.toWorld(st.data, part.offset or part.from or vec3(0.0, 0.0, 0.0))
end

-- Seilstück zwischen Rolle (part.from) und Griff (Teil part.toPart).
-- Drei Stücke pro Seil (at = 0 / 0.5 / 1) überlappen sich, so wirkt das Seil immer durchgehend.
local function updateCable(st, i)
    local part = st.cfg.parts[i]
    local obj, handle = st.parts[i], st.parts[part.toPart]
    if not obj or not handle or not DoesEntityExist(handle) then return end
    local a = SkyGym.toWorld(st.data, part.from)
    local b = GetEntityCoords(handle)
    local dir = b - a
    local dist = #dir
    if dist < 0.05 then return end
    local u = dir / dist
    local len = math.max(0.0, dist - 0.09 - part.length) -- endet kurz vor der Griffmitte (Öse)
    local start = a + u * (len * part.at)
    SetEntityCoordsNoOffset(obj, start.x, start.y, start.z, false, false, false)
    SetEntityRotation(obj, math.deg(math.asin(math.max(-1.0, math.min(1.0, u.z)))), 0.0, math.deg(math.atan(-u.x, u.y)), 2, false)
end

local function resetPart(st, i)
    local part = st.cfg.parts[i]
    local obj = st.parts[i]
    if part.mode == 'cable' then
        updateCable(st, i)
        return
    end
    if part.restHidden then
        if obj and DoesEntityExist(obj) then DeleteObject(obj) end
        st.parts[i] = nil
        return
    end
    if not obj or not DoesEntityExist(obj) then return end
    DetachEntity(obj, false, false)
    local pos = partRest(st, part)
    local rot = part.rot or vec3(0.0, 0.0, 0.0)
    SetEntityCoordsNoOffset(obj, pos.x, pos.y, pos.z, false, false, false)
    SetEntityRotation(obj, rot.x, rot.y, st.data.heading + rot.z, 2, false)
    FreezeEntityPosition(obj, true)
end

local function getUserPed(st)
    if not st.user then return nil end
    if st.user == myServerId then return PlayerPedId() end
    local player = GetPlayerFromServerId(st.user)
    if player == -1 then return nil end
    local ped = GetPlayerPed(player)
    return DoesEntityExist(ped) and ped or nil
end

local function attachPart(st, i, ped)
    local part = st.cfg.parts[i]
    local obj = st.parts[i]
    if not obj or not DoesEntityExist(obj) then
        obj = createProp(part.model, partRest(st, part), st.data.heading, part.rot)
        st.parts[i] = obj
    end
    if not obj then return end
    FreezeEntityPosition(obj, false)
    SetEntityCollision(obj, false, false)
    local p, r = part.attachPos, part.attachRot
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, part.bone), p.x, p.y, p.z, r.x, r.y, r.z, true, true, false, false, 2, true)
end

function SkyGym.reattachParts(st)
    local ped = getUserPed(st)
    if not ped then return end
    for i, part in ipairs(st.cfg.parts) do
        if part.mode == 'attach' then attachPart(st, i, ped) end
    end
end

local function applyUserState(st)
    if not st.spawned then return end
    for i, part in ipairs(st.cfg.parts) do
        if st.user and part.mode == 'attach' then
            local ped = getUserPed(st)
            if ped then attachPart(st, i, ped) end
        elseif not st.user then
            resetPart(st, i)
        end
    end
end

-- Phase (0..1) der aktuellen Wiederholung an einem belegten Gerät
local function stationPhase(st, ped)
    local ex = st.cfg.exercises[st.exercise]
    if not ex then return 0.0 end
    local t = SkyGym.training
    if t and t.st == st then return t.phase or 0.0 end
    if ex.mode == 'hold' then
        local state = Player(st.user).state.skyGymPhase
        return type(state) == 'number' and state or 0.0
    end
    if ped and IsEntityPlayingAnim(ped, ex.anim.dict, ex.anim.clip, 3) then
        return GetEntityAnimCurrentTime(ped, ex.anim.dict, ex.anim.clip)
    end
    return 0.0
end

-- Teile folgen der Phase; Hold-Animationen anderer Spieler werden lokal auf dieselbe Phase gestellt
CreateThread(function()
    while true do
        local active = false
        for _, st in pairs(stations) do
            if st.spawned and st.user then
                active = true
                local ex = st.cfg.exercises[st.exercise]
                local ped = getUserPed(st)
                local phase = stationPhase(st, ped)

                if ped and ex and ex.mode == 'hold' and st.user ~= myServerId and IsEntityPlayingAnim(ped, ex.anim.dict, ex.anim.clip, 3) then
                    SetEntityAnimSpeed(ped, ex.anim.dict, ex.anim.clip, 0.0)
                    SetEntityAnimCurrentTime(ped, ex.anim.dict, ex.anim.clip, phase)
                end

                for i, part in ipairs(st.cfg.parts) do
                    local obj = st.parts[i]
                    if part.mode == 'move' and obj then
                        local d = rotateDir(st.data.heading, part.dir) * (part.amount * ease(phase))
                        local pos = partRest(st, part) + d
                        SetEntityCoordsNoOffset(obj, pos.x, pos.y, pos.z, false, false, false)
                    elseif part.mode == 'spin' and obj then
                        SetEntityRotation(obj, (part.speed * phase) % 360.0, 0.0, st.data.heading, 2, false)
                    elseif part.mode == 'swing' and obj then
                        -- Hebel/Arm um die eigene X- oder Z-Achse schwenken
                        local f = part.wave == 'cos' and math.cos(phase * 2.0 * math.pi + (part.shift or 0.0)) or ease(phase)
                        local angle = part.amp * f
                        local r = part.rot or vec3(0.0, 0.0, 0.0)
                        if part.axis == 'z' then
                            SetEntityRotation(obj, r.x, r.y, st.data.heading + r.z + angle, 2, false)
                        else
                            SetEntityRotation(obj, r.x + angle, r.y, st.data.heading + r.z, 2, false)
                        end
                    elseif part.mode == 'cable' and obj then
                        updateCable(st, i)
                    elseif part.mode == 'orbit' and obj then
                        -- Pedal auf einer Ellipse (a = Richtung/Radius 1, b = Richtung/Radius 2)
                        local th = (part.speed or 1.0) * phase * 2.0 * math.pi + (part.shift or 0.0)
                        local pos = partRest(st, part) + rotateDir(st.data.heading, part.a) * math.cos(th) + rotateDir(st.data.heading, part.b) * math.sin(th)
                        SetEntityCoordsNoOffset(obj, pos.x, pos.y, pos.z, false, false, false)
                    elseif part.mode == 'attach' and ped and (not obj or not IsEntityAttached(obj)) then
                        attachPart(st, i, ped)
                    end
                end
            end
        end
        Wait(active and 0 or 500)
    end
end)

-- ============================================================
-- Geräte spawnen / entfernen
-- ============================================================
local function despawnStation(st)
    for i, obj in pairs(st.parts) do
        if obj and DoesEntityExist(obj) then DeleteObject(obj) end
        st.parts[i] = nil
    end
    if st.main and DoesEntityExist(st.main) then DeleteObject(st.main) end
    st.main, st.spawned = nil, false
end

local function spawnStation(st)
    if st.spawned then return end
    st.spawned = true
    -- Map-Punkte (config_map.lua) haben kein eigenes Modell, das Gerät steht schon auf der Map
    if st.cfg.model then
        st.main = createProp(st.cfg.model, st.data.coords, st.data.heading)
    end
    for i, part in ipairs(st.cfg.parts) do
        if not part.restHidden then
            st.parts[i] = createProp(part.model, partRest(st, part), st.data.heading, part.rot)
            if st.parts[i] then SetEntityCollision(st.parts[i], false, false) end
        end
    end
    applyUserState(st)
end

local function canUse()
    return not SkyGym.training and not SkyGym.placing
end

local function addInteraction(st)
    local cfg = st.cfg
    if #cfg.exercises == 0 or not (cfg.interact or st.data.interact) then return end
    local pos = st.data.interact or SkyGym.toWorld(st.data, cfg.interact)

    if hasInteract then
        local options = {}
        for i, ex in ipairs(cfg.exercises) do
            options[#options + 1] = {
                label = ex.label,
                icon = ex.icon or 'dumbbell',
                canInteract = function() return canUse() and not st.user end,
                onSelect = function() SkyGym.startTraining(st, i) end,
            }
        end
        -- Map-Punkte liegen schon auf Spielerhöhe, eigene Geräte am Boden
        st.interaction = lib.addInteractionCoords(st.data.interact and pos or pos + vec3(0.0, 0.0, 0.9), {
            distance = Config.InteractDistance,
            options = options,
        })
        return
    end

    -- Fallback für normales ox_lib
    st.interactPoint = lib.points.new({
        coords = pos,
        distance = Config.InteractDistance,
        onEnter = function() if canUse() then lib.showTextUI(('[E] %s'):format(cfg.label)) end end,
        onExit = function() lib.hideTextUI() end,
        nearby = function()
            if not canUse() or st.user then return end
            if IsControlJustReleased(0, 38) then
                lib.hideTextUI()
                if #cfg.exercises == 1 then
                    SkyGym.startTraining(st, 1)
                else
                    local options = {}
                    for i, ex in ipairs(cfg.exercises) do
                        options[#options + 1] = { title = ex.label, onSelect = function() SkyGym.startTraining(st, i) end }
                    end
                    lib.registerContext({ id = 'sky_gym_select', title = cfg.label, options = options })
                    lib.showContext('sky_gym_select')
                end
            end
        end,
    })
end

local function removeStationLocal(id)
    local st = stations[id]
    if not st then return end
    if SkyGym.training and SkyGym.training.st == st then SkyGym.stopTraining(true) end
    despawnStation(st)
    if st.streamPoint then st.streamPoint:remove() end
    if st.interactPoint then st.interactPoint:remove() end
    if st.interaction then lib.removeInteraction(st.interaction) end
    stations[id] = nil
end

local function addStationLocal(data, userInfo)
    local cfg = Config.Stations[data.type]
    if not cfg then return end
    if stations[data.id] then removeStationLocal(data.id) end

    local st = { data = data, cfg = cfg, parts = {} }
    if userInfo then st.user, st.exercise = userInfo.src, userInfo.exercise end
    stations[data.id] = st

    st.streamPoint = lib.points.new({
        coords = data.coords,
        distance = Config.StreamDistance,
        onEnter = function() spawnStation(st) end,
        onExit = function() despawnStation(st) end,
    })
    addInteraction(st)
end

local function loadAllStations(list, users)
    for id in pairs(stations) do removeStationLocal(id) end
    for _, data in pairs(list or {}) do
        addStationLocal(data, users and users[data.id])
    end
end

-- ============================================================
-- Training
-- ============================================================
local function trainingPedPos(t)
    local o = t.pedOffset
    return SkyGym.toWorld(t.st.data, vec3(o.x, o.y, o.z)), t.st.data.heading + o.w
end

-- Eigene Geräte: Ped wird an das Gerät gehängt (exakte Höhe, GTA schiebt ihn nicht auf Stehhöhe).
-- Map-Punkte ohne eigenes Modell: Position setzen + einfrieren.
local function placePedForTraining(t)
    local ped = PlayerPedId()
    local main = t.st.main
    if main and DoesEntityExist(main) then
        local o = t.pedOffset
        if IsEntityAttached(ped) then DetachEntity(ped, false, false) end
        FreezeEntityPosition(ped, false)
        AttachEntityToEntity(ped, main, -1, o.x, o.y, o.z, 0.0, 0.0, o.w, false, false, false, false, 2, true)
        t.attached = true
        return
    end
    local pos, heading = trainingPedPos(t)
    if t.st.data.interact then
        -- Map-Punkt (vms activityCoord): Höhe ist Boden/Füße -> SetEntityCoords stellt den Ped darauf
        SetEntityCoords(ped, pos.x, pos.y, pos.z, false, false, false, false)
    else
        SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false)
    end
    SetEntityHeading(ped, heading)
    FreezeEntityPosition(ped, true)
end
SkyGym.placePedForTraining = placePedForTraining

local function playTrainingAnim(t)
    local ped = PlayerPedId()
    TaskPlayAnim(ped, t.ex.anim.dict, t.ex.anim.clip, 8.0, -8.0, -1, 1, 0.0, false, false, false)
    local timeout = GetGameTimer() + 1000
    while not IsEntityPlayingAnim(ped, t.ex.anim.dict, t.ex.anim.clip, 3) and GetGameTimer() < timeout do Wait(0) end
    if t.ex.mode == 'hold' then
        SetEntityAnimSpeed(ped, t.ex.anim.dict, t.ex.anim.clip, 0.0)
        SetEntityAnimCurrentTime(ped, t.ex.anim.dict, t.ex.anim.clip, t.phase or 0.0)
    end
end

function SkyGym.openMembership()
    SendNUIMessage({
        action = 'membership:open',
        price = Config.Membership.price,
        days = Config.Membership.days,
        accounts = Config.Membership.accounts,
        data = SkyGym.data,
    })
    SetNuiFocus(true, true)
end

-- Anzeige unten rechts (Wiederholungen + Tasten)
local function prompts(t)
    local ex = t.ex
    local list = {}
    if ex.mode == 'cardio' then
        list[#list + 1] = { label = 'Takt', key = Config.Keys.beat.label }
    elseif ex.mode == 'hold' then
        list[#list + 1] = { label = ex.labels[(t.phase or 0) < 0.5 and 1 or 2], key = Config.Keys.lift.label }
    else
        list[#list + 1] = { label = ex.labels[1], key = Config.Keys.lift.label }
    end
    list[#list + 1] = { label = 'Aufstehen', key = Config.Keys.stop.label }
    return list
end

local function sendPanel(t)
    local rows
    if t.ex.mode == 'cardio' then
        rows = {
            { label = 'Score', value = ('%d / %d'):format(t.reps, t.ex.reps) },
            { label = 'Programm', value = ('%d%%'):format(math.floor(math.min(1.0, t.elapsed / Config.Cardio.program) * 100)) },
        }
    else
        rows = { { label = 'Wdh.', value = ('%d / %d'):format(t.reps, t.ex.reps) } }
    end
    SendNUIMessage({ action = 'panel', rows = rows, prompts = prompts(t) })
end

function SkyGym.stopTraining(silent, reason)
    local t = SkyGym.training
    if not t then return end
    SkyGym.training = nil
    LocalPlayer.state:set('skyGymPhase', nil, true)

    local ped = PlayerPedId()
    ClearPedTasks(ped)
    if IsEntityAttached(ped) then DetachEntity(ped, true, false) end
    FreezeEntityPosition(ped, false)
    if t.st.data.interact then
        local exit = t.st.data.interact
        SetEntityCoords(ped, exit.x, exit.y, exit.z - 1.0, false, false, false, false)
    elseif t.st.cfg.interact then
        local exit = SkyGym.toWorld(t.st.data, t.st.cfg.interact)
        SetEntityCoords(ped, exit.x, exit.y, exit.z, false, false, false, false)
    end

    TriggerServerEvent('sky_gym:stop')
    SendNUIMessage({ action = 'training:stop' })
    if reason == 'set' then
        toast(t.ex.mode == 'cardio' and 'Programm beendet' or 'Satz geschafft', ('%s · %d %s'):format(t.ex.label, t.reps, t.ex.mode == 'cardio' and 'Punkte' or 'Wdh.'), 'success', 'trophy')
    elseif reason == 'exhausted' then
        toast(t.ex.skill == 'stamina' and 'Ausdauertraining' or 'Krafttraining', 'Du brauchst Zeit, um dich zu erholen', 'warning', 'heart')
    elseif not silent and t.reps > 0 then
        toast(t.ex.label, ('%d Wiederholungen'):format(t.reps), 'info', 'dumbbell')
    end
end

-- Wiederholung beim Server melden (läuft parallel, blockiert die Steuerung nicht)
local function submitRep(t)
    CreateThread(function()
        local ok, data, extra = lib.callback.await('sky_gym:rep', false)
        if SkyGym.training ~= t then return end
        if ok then
            t.reps = t.reps + 1
            SkyGym.data = data
            applySkills()
            sendEnergy()
            SendNUIMessage({ action = 'rep', gained = data.gained, skill = Config.Skills.labels[data.skill] or data.skill })
            sendPanel(t)
            if t.reps >= t.ex.reps then
                Wait(600)
                if SkyGym.training == t then SkyGym.stopTraining(true, 'set') end
            end
        elseif data == 'exhausted' then
            if extra then SkyGym.data = extra; sendEnergy() end
            SkyGym.stopTraining(true, 'exhausted')
        elseif data == 'setdone' then
            SkyGym.stopTraining(true, 'set')
        elseif data ~= 'Zu schnell' then
            SkyGym.stopTraining(true)
            toast('Gym', data or 'Training beendet', 'error')
        end
    end)
end

local function showHint(mode)
    if hintsShown[mode] then return end
    hintsShown[mode] = true
    local text
    if mode == 'hold' then
        text = ('Halte [%s], um die Bewegung auszuführen. Loslassen pausiert, erneut halten für die Rückbewegung.'):format(Config.Keys.lift.label)
    elseif mode == 'loop' then
        text = ('Halte [%s], um zu trainieren. Loslassen pausiert die Übung.'):format(Config.Keys.lift.label)
    else
        text = ('Drücke [%s], wenn der Ring fast voll ist. Jeder Treffer zählt zum Score.'):format(Config.Keys.beat.label)
    end
    SendNUIMessage({ action = 'hint', text = text })
end

function SkyGym.startTraining(st, exIndex)
    if SkyGym.training then return end
    local ex = st.cfg.exercises[exIndex]
    if not ex then return end

    if Config.Membership.enabled and SkyGym.data and not SkyGym.data.membershipActive then
        SkyGym.openMembership()
        return
    end

    if not loadAnim(ex.anim.dict) then
        toast('Fehler', 'Animation konnte nicht geladen werden', 'error')
        return
    end

    local ok, res = lib.callback.await('sky_gym:start', false, st.data.id, exIndex)
    if not ok then
        if res == 'membership' then
            SkyGym.openMembership()
        elseif res and res:find('erschöpft') then
            toast(ex.skill == 'stamina' and 'Ausdauertraining' or 'Krafttraining', 'Du brauchst Zeit, um dich zu erholen', 'warning', 'heart')
        else
            toast('Gym', res or 'Training nicht möglich', 'error')
        end
        return
    end
    SkyGym.data = res

    local t = { st = st, ex = ex, exIndex = exIndex, reps = 0, phase = 0.0, elapsed = 0.0, pedOffset = ex.pedOffset }
    SkyGym.training = t

    placePedForTraining(t)
    playTrainingAnim(t)

    SendNUIMessage({ action = 'training:start', mode = ex.mode })
    sendEnergy()
    sendPanel(t)
    showHint(ex.mode)

    CreateThread(function()
        local ped = PlayerPedId()
        local lift, beat, stop = Config.Keys.lift.control, Config.Keys.beat.control, Config.Keys.stop.control
        local last = GetGameTimer()
        local active, lastHalf, needRelease = 0.0, 1, false
        local lastSync, lastSent = 0, -1.0
        -- Cardio
        local beatState, beatAt, nextBeat = 'wait', 0, GetGameTimer() + 1500

        while SkyGym.training == t do
            local now = GetGameTimer()
            local dt = (now - last) / 1000.0
            last = now

            for _, c in ipairs({ 21, 22, 24, 25, 37, 44, 140, 141, 142, 257, 263 }) do DisableControlAction(0, c, true) end

            if not SkyGym.tuning and (IsControlJustReleased(0, stop) or IsDisabledControlJustReleased(0, stop)) then
                SkyGym.stopTraining()
                break
            end
            if IsEntityDead(ped) then
                SkyGym.stopTraining(true)
                break
            end
            -- Animation höchstens einmal pro Sekunde neu starten (sonst Zittern, falls sie nicht läuft)
            if now > (t.animRetry or 0) and not IsEntityPlayingAnim(ped, ex.anim.dict, ex.anim.clip, 3) then
                t.animRetry = now + 1000
                playTrainingAnim(t)
            end

            if ex.mode == 'hold' then
                -- Halten führt die aktuelle Hälfte aus; oben angekommen muss neu gedrückt werden
                local pressed = IsDisabledControlPressed(0, lift)
                if not pressed then needRelease = false end
                local half = t.phase < 0.5 and 1 or 2
                if pressed and not needRelease then
                    local target = half == 1 and 0.5 or 1.0
                    t.phase = math.min(target, t.phase + dt / ex.repTime)
                    if t.phase >= 1.0 then
                        t.phase = 0.0
                        needRelease = true
                        submitRep(t)
                    elseif half == 1 and t.phase >= 0.5 then
                        needRelease = true
                    end
                elseif not pressed and half == 1 and t.phase > 0.0 then
                    -- unvollständige Bewegung: Gewicht zieht zurück
                    t.phase = math.max(0.0, t.phase - dt / ex.repTime * 0.6)
                end
                SetEntityAnimCurrentTime(ped, ex.anim.dict, ex.anim.clip, t.phase)

                local newHalf = t.phase < 0.5 and 1 or 2
                if newHalf ~= lastHalf then lastHalf = newHalf; sendPanel(t) end
                if now - lastSync > 100 and math.abs(t.phase - lastSent) > 0.01 then
                    LocalPlayer.state:set('skyGymPhase', t.phase, true)
                    lastSync, lastSent = now, t.phase
                end

            elseif ex.mode == 'loop' then
                local pressed = IsDisabledControlPressed(0, lift)
                SetEntityAnimSpeed(ped, ex.anim.dict, ex.anim.clip, pressed and 1.0 or 0.0)
                if pressed then
                    active = active + dt
                    if active >= ex.repTime then
                        active = active - ex.repTime
                        submitRep(t)
                    end
                end
                t.phase = active / ex.repTime

            else -- cardio
                t.phase = GetEntityAnimCurrentTime(ped, ex.anim.dict, ex.anim.clip)
                t.elapsed = t.elapsed + dt
                local cardio = Config.Cardio
                if beatState == 'wait' and now >= nextBeat then
                    beatState, beatAt = 'ring', now
                    SendNUIMessage({ action = 'beat', duration = cardio.beatTime, window = cardio.window })
                elseif beatState == 'ring' then
                    local k = (now - beatAt) / (cardio.beatTime * 1000)
                    local hit = IsDisabledControlJustPressed(0, beat)
                    if hit or k > 1.15 then
                        local good = hit and k >= (1.0 - cardio.window) and k <= 1.15
                        SendNUIMessage({ action = 'beat:result', good = good })
                        if good then submitRep(t) end
                        beatState = 'wait'
                        nextBeat = now + math.floor((cardio.pause[1] + math.random() * (cardio.pause[2] - cardio.pause[1])) * 1000)
                    end
                end
                if math.floor(t.elapsed) ~= math.floor(t.elapsed - dt) then sendPanel(t) end
                if t.elapsed >= cardio.program then
                    SkyGym.stopTraining(true, 'set')
                    break
                end
            end
            Wait(0)
        end
    end)
end

-- ============================================================
-- NUI-Callbacks
-- ============================================================
RegisterNUICallback('close', function(_, cb)
    SetNuiFocus(false, false)
    cb('ok')
end)

RegisterNUICallback('buyMembership', function(body, cb)
    local ok, res = lib.callback.await('sky_gym:buyMembership', false, body and body.account)
    if ok then
        SkyGym.data = res
        toast('Mitgliedschaft', ('Aktiv für %d Tage'):format(Config.Membership.days), 'success', 'id-card')
    else
        toast('Mitgliedschaft', res or 'Kauf fehlgeschlagen', 'error')
    end
    cb({ ok = ok, data = ok and res or nil })
end)

-- ============================================================
-- Befehle
-- ============================================================
RegisterCommand('gym', function()
    refreshData()
    SendNUIMessage({ action = 'stats:open', data = SkyGym.data, skills = Config.Skills, membership = Config.Membership })
    SetNuiFocus(true, true)
end, false)

-- ============================================================
-- Events
-- ============================================================
RegisterNetEvent('sky_gym:addStation', function(data) addStationLocal(data) end)
RegisterNetEvent('sky_gym:removeStation', function(id) removeStationLocal(id) end)
RegisterNetEvent('sky_gym:syncStations', function(list, users) loadAllStations(list, users) end)
RegisterNetEvent('sky_gym:forceStop', function() SkyGym.stopTraining() end)

RegisterNetEvent('sky_gym:stationState', function(id, src, exercise)
    local st = stations[id]
    if not st then return end
    st.user, st.exercise = src, exercise
    applyUserState(st)
end)

local function init()
    myServerId = GetPlayerServerId(PlayerId())
    local list, users = lib.callback.await('sky_gym:getStations', false)
    loadAllStations(list, users)
    refreshData()
end

RegisterNetEvent('esx:playerLoaded', function()
    init()
end)

AddEventHandler('onClientResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    if ESX.IsPlayerLoaded() then init() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if SkyGym.training then
        local ped = PlayerPedId()
        ClearPedTasks(ped)
        FreezeEntityPosition(ped, false)
    end
    LocalPlayer.state:set('skyGymPhase', nil, true)
    lib.hideTextUI()
    for _, st in pairs(stations) do
        despawnStation(st)
        if st.interaction then lib.removeInteraction(st.interaction) end
    end
end)

-- Skills regelmäßig neu setzen (werden z. B. nach dem Respawn zurückgesetzt)
CreateThread(function()
    while true do
        Wait(15000)
        applySkills()
    end
end)
