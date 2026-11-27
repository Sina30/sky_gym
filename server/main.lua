local ESX = exports['es_extended']:getSharedObject()

local stations = {}   -- [id] = { id, type, coords = vec3, heading }
local stationUser = {} -- [stationId] = { src, exercise, startedAt }
local players = {}    -- [src] = { identifier, strength, stamina, totalReps, membershipUntil, energy, energyTs, lastRep, station, exercise, unsaved }

-- ============================================================
-- Datenbank
-- ============================================================
local function createTables()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `sky_gym_stations` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `type` VARCHAR(50) NOT NULL,
            `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,
            `heading` FLOAT NOT NULL DEFAULT 0,
            `created_by` VARCHAR(80) NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `sky_gym_players` (
            `identifier` VARCHAR(80) NOT NULL,
            `strength` FLOAT NOT NULL DEFAULT 0,
            `stamina` FLOAT NOT NULL DEFAULT 0,
            `total_reps` INT UNSIGNED NOT NULL DEFAULT 0,
            `membership_until` INT UNSIGNED NOT NULL DEFAULT 0,
            PRIMARY KEY (`identifier`)
        )
    ]])
end

local function loadStations()
    local rows = MySQL.query.await('SELECT id, type, x, y, z, heading FROM sky_gym_stations') or {}
    for _, r in ipairs(rows) do
        if Config.Stations[r.type] then
            stations[r.id] = { id = r.id, type = r.type, coords = vec3(r.x, r.y, r.z), heading = r.heading + 0.0 }
        end
    end
    -- Feste Punkte an Map-Geräten (config_map.lua), nicht in der DB
    local mapCount = 0
    for i, mp in ipairs(Config.MapPoints or {}) do
        if Config.Stations[mp.type] then
            local id = 'map:' .. i
            stations[id] = { id = id, type = mp.type, coords = vec3(mp.coords.x, mp.coords.y, mp.coords.z), heading = mp.coords.w + 0.0, interact = mp.interact }
            mapCount = mapCount + 1
        end
    end
    print(('[sky_gym] %d Geräte + %d Map-Punkte geladen'):format(#rows, mapCount))
end

local function savePlayer(src)
    local p = players[src]
    if not p or not p.unsaved then return end
    MySQL.update('UPDATE sky_gym_players SET strength = ?, stamina = ?, total_reps = ? WHERE identifier = ?',
        { p.strength, p.stamina, p.totalReps, p.identifier })
    p.unsaved = false
end

-- ============================================================
-- Hilfsfunktionen
-- ============================================================
local function isAdmin(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return false end
    local group = xPlayer.getGroup()
    for _, g in ipairs(Config.AdminGroups) do
        if g == group then return true end
    end
    return false
end

local function getPlayer(src)
    if players[src] then return players[src] end
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return nil end

    local identifier = xPlayer.identifier
    local row = MySQL.single.await('SELECT strength, stamina, total_reps, membership_until FROM sky_gym_players WHERE identifier = ?', { identifier })
    if not row then
        MySQL.insert.await('INSERT INTO sky_gym_players (identifier) VALUES (?)', { identifier })
        row = { strength = 0, stamina = 0, total_reps = 0, membership_until = 0 }
    end

    players[src] = {
        identifier = identifier,
        strength = row.strength + 0.0,
        stamina = row.stamina + 0.0,
        totalReps = row.total_reps,
        membershipUntil = row.membership_until,
        energy = Config.Energy.max,
        energyTs = os.time(),
        lastRep = 0,
    }
    return players[src]
end

-- Ausdauer anhand der vergangenen Zeit auffüllen
local function updateEnergy(p)
    local now = os.time()
    p.energy = math.min(Config.Energy.max, p.energy + (now - p.energyTs) * Config.Energy.regenPerSecond)
    p.energyTs = now
end

local function hasMembership(p)
    if not Config.Membership.enabled then return true end
    return p.membershipUntil > os.time()
end

local function publicData(p)
    updateEnergy(p)
    return {
        strength = p.strength,
        stamina = p.stamina,
        totalReps = p.totalReps,
        membershipUntil = p.membershipUntil,
        membershipActive = hasMembership(p),
        now = os.time(),
        energy = p.energy,
    }
end

local function setStationUser(stationId, data)
    stationUser[stationId] = data
    TriggerClientEvent('sky_gym:stationState', -1, stationId, data and data.src or nil, data and data.exercise or nil)
end

local function stopTraining(src)
    local p = players[src]
    if not p or not p.station then return end
    local id = p.station
    if stationUser[id] and stationUser[id].src == src then
        setStationUser(id, nil)
    end
    p.station, p.exercise = nil, nil
    savePlayer(src)
end

-- ============================================================
-- Callbacks
-- ============================================================
lib.callback.register('sky_gym:getStations', function()
    return stations, stationUser
end)

lib.callback.register('sky_gym:getData', function(src)
    local p = getPlayer(src)
    return p and publicData(p) or nil
end)

lib.callback.register('sky_gym:buyMembership', function(src, account)
    if not Config.Membership.enabled then return false, 'Mitgliedschaft ist deaktiviert' end
    if type(account) ~= 'string' or not Config.Membership.accounts[account] then return false, 'Ungültiges Konto' end

    local xPlayer = ESX.GetPlayerFromId(src)
    local p = getPlayer(src)
    if not xPlayer or not p then return false, 'Spieler nicht gefunden' end

    local acc = xPlayer.getAccount(account)
    if not acc or acc.money < Config.Membership.price then
        return false, 'Nicht genug Geld'
    end

    xPlayer.removeAccountMoney(account, Config.Membership.price, 'Gym-Mitgliedschaft')
    local base = math.max(os.time(), p.membershipUntil)
    p.membershipUntil = base + Config.Membership.days * 86400
    MySQL.update.await('UPDATE sky_gym_players SET membership_until = ? WHERE identifier = ?', { p.membershipUntil, p.identifier })
    return true, publicData(p)
end)

lib.callback.register('sky_gym:start', function(src, stationId, exerciseIndex)
    local p = getPlayer(src)
    local st = stations[stationId]
    if not p or not st then return false, 'Gerät nicht gefunden' end

    local cfg = Config.Stations[st.type]
    local ex = cfg and cfg.exercises[exerciseIndex]
    if not ex then return false, 'Übung nicht gefunden' end

    if not hasMembership(p) then return false, 'membership' end
    if stationUser[stationId] then return false, 'Das Gerät ist gerade belegt' end
    if p.station then stopTraining(src) end

    local ped = GetPlayerPed(src)
    if #(GetEntityCoords(ped) - st.coords) > 5.0 then return false, 'Zu weit entfernt' end

    updateEnergy(p)
    if p.energy < ex.energy then return false, 'Du bist zu erschöpft – kurz ausruhen' end

    p.station, p.exercise, p.lastRep, p.setReps = stationId, exerciseIndex, (GetGameTimer() / 1000), 0
    setStationUser(stationId, { src = src, exercise = exerciseIndex, startedAt = os.time() })
    return true, publicData(p)
end)

lib.callback.register('sky_gym:rep', function(src)
    local p = players[src]
    if not p or not p.station then return false, 'Kein Training aktiv' end

    local st = stations[p.station]
    local ex = st and Config.Stations[st.type].exercises[p.exercise]
    if not ex then return false, 'Kein Training aktiv' end

    -- Anti-Spam: Wiederholungen nicht schneller als erlaubt, nicht mehr als ein Satz
    local now = (GetGameTimer() / 1000)
    if now - p.lastRep < ex.repTime * 0.8 then return false, 'Zu schnell' end
    if (p.setReps or 0) >= ex.reps then return false, 'setdone' end

    local ped = GetPlayerPed(src)
    if #(GetEntityCoords(ped) - st.coords) > 5.0 then
        stopTraining(src)
        return false, 'Zu weit entfernt'
    end
    if not hasMembership(p) then
        stopTraining(src)
        return false, 'Deine Mitgliedschaft ist abgelaufen'
    end

    updateEnergy(p)
    if p.energy < ex.energy then
        stopTraining(src)
        return false, 'exhausted', publicData(p)
    end

    p.lastRep = now
    p.setReps = (p.setReps or 0) + 1
    p.energy = p.energy - ex.energy

    local current = p[ex.skill] or 0.0
    -- Zuwachs wird kleiner, je höher der Skill ist (mind. 20%)
    local gained = ex.gain * math.max(0.2, 1.0 - current / Config.Skills.max)
    p[ex.skill] = math.min(Config.Skills.max, current + gained)
    p.totalReps = p.totalReps + 1
    p.unsaved = true

    if p.totalReps % Config.SaveEveryReps == 0 then savePlayer(src) end

    local data = publicData(p)
    data.gained = gained
    data.skill = ex.skill
    return true, data
end)

RegisterNetEvent('sky_gym:stop', function()
    stopTraining(source)
end)

-- ============================================================
-- Admin: Geräte platzieren / entfernen
-- ============================================================
lib.callback.register('sky_gym:isAdmin', function(src)
    return isAdmin(src)
end)

lib.callback.register('sky_gym:placeStation', function(src, stationType, coords, heading)
    if not isAdmin(src) then return false, 'Keine Berechtigung' end
    if type(stationType) ~= 'string' or not Config.Stations[stationType] or Config.Stations[stationType].mapOnly then return false, 'Ungültiger Gerätetyp' end
    if type(coords) ~= 'vector3' or type(heading) ~= 'number' then return false, 'Ungültige Position' end

    local xPlayer = ESX.GetPlayerFromId(src)
    local id = MySQL.insert.await('INSERT INTO sky_gym_stations (type, x, y, z, heading, created_by) VALUES (?, ?, ?, ?, ?, ?)',
        { stationType, coords.x, coords.y, coords.z, heading, xPlayer and xPlayer.identifier or nil })
    if not id then return false, 'Datenbankfehler' end

    stations[id] = { id = id, type = stationType, coords = coords, heading = heading }
    TriggerClientEvent('sky_gym:addStation', -1, stations[id])
    return true, id
end)

lib.callback.register('sky_gym:removeStation', function(src, stationId)
    if not isAdmin(src) then return false, 'Keine Berechtigung' end
    if not stations[stationId] then return false, 'Gerät nicht gefunden' end
    if type(stationId) ~= 'number' then return false, 'Fester Map-Punkt (in config_map.lua ändern)' end

    local user = stationUser[stationId]
    if user then
        TriggerClientEvent('sky_gym:forceStop', user.src)
        if players[user.src] then players[user.src].station = nil end
        setStationUser(stationId, nil)
    end

    MySQL.update.await('DELETE FROM sky_gym_stations WHERE id = ?', { stationId })
    stations[stationId] = nil
    TriggerClientEvent('sky_gym:removeStation', -1, stationId)
    return true
end)

-- ============================================================
-- Lebenszyklus
-- ============================================================
AddEventHandler('playerDropped', function()
    local src = source
    stopTraining(src)
    savePlayer(src)
    players[src] = nil
end)

AddEventHandler('esx:playerLogout', function(src)
    stopTraining(src)
    savePlayer(src)
    players[src] = nil
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(players) do savePlayer(src) end
end)

MySQL.ready(function()
    createTables()
    loadStations()
    -- Clients, die schon verbunden sind (z. B. nach Resource-Neustart), bekommen die Geräte nachgereicht
    TriggerClientEvent('sky_gym:syncStations', -1, stations, stationUser)
end)
