-- Testbefehle für die Gym-Props
-- /gymprops      -> spawnt alle Props in einer Reihe vor dir
-- /gympropsclear -> entfernt sie wieder

local PROPS = {
    -- statisch (mit Collision)
    'sky_gym_bench_press', 'sky_gym_squat_rack', 'sky_gym_lat_machine', 'sky_gym_leg_press',
    'sky_gym_dumbbell_rack', 'sky_gym_treadmill', 'sky_gym_bike', 'sky_gym_pullup_station',
    'sky_gym_plate_tree', 'sky_gym_mat', 'sky_gym_curl_rack', 'sky_gym_pec_deck',
    'sky_gym_leg_ext', 'sky_gym_calf_raise', 'sky_gym_elliptical', 'sky_gym_bench_incline', 'sky_gym_cable_tower',
    -- beweglich (ohne Collision, für Animationen)
    'sky_gym_barbell', 'sky_gym_dumbbell', 'sky_gym_weight_stack', 'sky_gym_lat_bar',
    'sky_gym_leg_press_sled', 'sky_gym_bike_pedals', 'sky_gym_ez_bar', 'sky_gym_pec_arm',
    'sky_gym_leg_ext_arm', 'sky_gym_calf_lever', 'sky_gym_ell_pedal', 'sky_gym_ell_handle', 'sky_gym_cable_handle', 'sky_gym_cable',
}

local spawned = {}

local function loadModel(name)
    local hash = joaat(name)
    if not IsModelInCdimage(hash) then
        print(('[sky_gym] Modell nicht gefunden: %s'):format(name))
        return nil
    end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then
            print(('[sky_gym] Timeout beim Laden: %s'):format(name))
            return nil
        end
        Wait(0)
    end
    return hash
end

local function clearProps()
    for _, obj in ipairs(spawned) do
        if DoesEntityExist(obj) then DeleteObject(obj) end
    end
    spawned = {}
end

RegisterCommand('gymprops', function()
    clearProps()
    local ped = PlayerPedId()
    local heading = GetEntityHeading(ped)
    for i, name in ipairs(PROPS) do
        local hash = loadModel(name)
        if hash then
            local row = (i - 1) // 4
            local col = (i - 1) % 4
            local pos = GetOffsetFromEntityInWorldCoords(ped, (col - 1.5) * 2.5, 3.0 + row * 3.0, 0.0)
            local _, groundZ = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 1.0, false)
            local obj = CreateObjectNoOffset(hash, pos.x, pos.y, groundZ, false, false, false)
            SetEntityHeading(obj, heading)
            FreezeEntityPosition(obj, true)
            spawned[#spawned + 1] = obj
            SetModelAsNoLongerNeeded(hash)
        end
    end
    print(('[sky_gym] %d Props gespawnt'):format(#spawned))
end, false)

RegisterCommand('gympropsclear', clearProps, false)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then clearProps() end
end)
