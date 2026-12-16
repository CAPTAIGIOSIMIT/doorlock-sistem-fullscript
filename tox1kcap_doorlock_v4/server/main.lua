local ESX = exports['es_extended']:getSharedObject()
local RESOURCE = GetCurrentResourceName()
local doors = {}
local toggleCooldowns = {}
local adminCooldowns = {}

local function debugPrint(message)
    if Config.Debug then
        print(('[%s] %s'):format(RESOURCE, message))
    end
end

local function notify(src, message, kind)
    TriggerClientEvent('tox1kcap_doorlock_v4:notify', src, tostring(message or ''), kind or 'info')
end

local function isFiniteNumber(value)
    local n = tonumber(value)
    return n ~= nil and n == n and n ~= math.huge and n ~= -math.huge
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function isAdmin(src)
    if src == 0 then return true end
    if Config.AdminAce and Config.AdminAce ~= '' and IsPlayerAceAllowed(src, Config.AdminAce) then
        return true
    end

    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return false end

    local group = (xPlayer.getGroup and xPlayer.getGroup()) or 'user'
    for _, allowedGroup in ipairs(Config.AdminGroups or {}) do
        if group == allowedGroup then return true end
    end
    return false
end

local function cleanName(value)
    local name = tostring(value or ''):gsub('[\r\n\t]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if name == '' then name = 'Unnamed Door' end
    return name:sub(1, 60)
end

local function sanitizeJobs(input)
    local result, seen = {}, {}
    if type(input) ~= 'table' then return result end

    for _, rule in ipairs(input) do
        if #result >= 20 then break end
        if type(rule) == 'table' and type(rule.name) == 'string' then
            local name = rule.name:lower():gsub('[^%w_%-]', ''):sub(1, 32)
            if name ~= '' and not seen[name] then
                seen[name] = true
                local grade = math.floor(tonumber(rule.grade) or 0)
                result[#result + 1] = { name = name, grade = clamp(grade, 0, 100) }
            end
        end
    end
    return result
end

local function normalizeDoor(door)
    if type(door) ~= 'table' or type(door.coords) ~= 'table' then return nil end
    if not isFiniteNumber(door.model) or tonumber(door.model) == 0 then return nil end
    if not isFiniteNumber(door.coords.x) or not isFiniteNumber(door.coords.y) or not isFiniteNumber(door.coords.z) then return nil end

    return {
        name = cleanName(door.name),
        model = math.floor(tonumber(door.model)),
        coords = {
            x = tonumber(door.coords.x) + 0.0,
            y = tonumber(door.coords.y) + 0.0,
            z = tonumber(door.coords.z) + 0.0
        },
        locked = door.locked ~= false,
        distance = clamp(tonumber(door.distance) or Config.DefaultDoorDistance, Config.MinDoorDistance, Config.MaxDoorDistance),
        jobs = sanitizeJobs(door.jobs)
    }
end

local function saveDoors()
    local encoded = json.encode(doors, { indent = true })
    if not encoded then
        print(('[%s] ERROR: Could not encode doors.json. Changes were not saved.'):format(RESOURCE))
        return false
    end
    SaveResourceFile(RESOURCE, 'doors.json', encoded, -1)
    return true
end

local function syncAll(target)
    if target then
        TriggerClientEvent('tox1kcap_doorlock_v4:sync', target, doors)
    else
        TriggerClientEvent('tox1kcap_doorlock_v4:sync', -1, doors)
    end
end

local function sendAdminResult(src, message, kind)
    TriggerClientEvent('tox1kcap_doorlock_v4:adminResult', src, tostring(message or ''), kind or 'success')
end

local function canUseDoor(xPlayer, door)
    if type(door.jobs) ~= 'table' or #door.jobs == 0 then
        return Config.PublicWhenNoJobs == true
    end

    local job = xPlayer and xPlayer.job
    if not job then return false end

    for _, rule in ipairs(door.jobs) do
        if job.name == rule.name and (tonumber(job.grade) or 0) >= (tonumber(rule.grade) or 0) then
            return true
        end
    end
    return false
end

local function makeDoorId()
    local id
    repeat
        id = ('%s%s'):format(os.time(), math.random(10000, 99999))
    until not doors[id]
    return id
end

local function loadDoorData(raw)
    local ok, decoded = pcall(json.decode, raw or '')
    if not ok or type(decoded) ~= 'table' then return false end

    local loaded, count = {}, 0
    for id, door in pairs(decoded) do
        if count >= Config.MaxDoors then break end
        local normalized = normalizeDoor(door)
        if normalized then
            loaded[tostring(id)] = normalized
            count = count + 1
        end
    end
    doors = loaded
    return true
end

CreateThread(function()
    Wait(250)
    local raw = LoadResourceFile(RESOURCE, 'doors.json')
    local hasCurrentData = raw and raw:gsub('%s+', '') ~= '' and raw:gsub('%s+', '') ~= '{}'

    if hasCurrentData then
        loadDoorData(raw)
    else
        local migrated = false
        for _, legacyResource in ipairs(Config.LegacyResourceNames or {}) do
            if GetResourceState(legacyResource) ~= 'missing' then
                local legacyRaw = LoadResourceFile(legacyResource, 'doors.json')
                if legacyRaw and loadDoorData(legacyRaw) and next(doors) then
                    saveDoors()
                    local importedCount = 0
                    for _ in pairs(doors) do importedCount = importedCount + 1 end
                    print(('[%s] Imported %s door(s) from %s.'):format(RESOURCE, importedCount, legacyResource))
                    migrated = true
                    break
                end
            end
        end
        if not migrated then doors = {} end
    end

    Wait(500)
    syncAll()
    debugPrint(('Loaded %d doors.'):format((function() local n=0 for _ in pairs(doors) do n=n+1 end return n end)()))
end)

RegisterNetEvent('tox1kcap_doorlock_v4:requestSync', function()
    syncAll(source)
end)

RegisterNetEvent('tox1kcap_doorlock_v4:requestAdmin', function()
    local src = source
    if not isAdmin(src) then
        notify(src, 'Δεν έχεις δικαίωμα πρόσβασης στο Door Admin.', 'error')
        return
    end
    syncAll(src)
    TriggerClientEvent('tox1kcap_doorlock_v4:openAdmin', src, doors)
end)

RegisterNetEvent('tox1kcap_doorlock_v4:createDoor', function(data)
    local src = source
    if not isAdmin(src) then return end
    if type(data) ~= 'table' or type(data.coords) ~= 'table' then
        sendAdminResult(src, 'Μη έγκυρα στοιχεία πόρτας.', 'error')
        return
    end
    if not isFiniteNumber(data.model) or tonumber(data.model) == 0
        or not isFiniteNumber(data.coords.x) or not isFiniteNumber(data.coords.y) or not isFiniteNumber(data.coords.z) then
        sendAdminResult(src, 'Δεν βρέθηκε έγκυρη πόρτα. Δοκίμασε ξανά τη στόχευση.', 'error')
        return
    end

    local count = 0
    for _ in pairs(doors) do count = count + 1 end
    if count >= Config.MaxDoors then
        sendAdminResult(src, ('Έφτασες το όριο των %d πορτών.'):format(Config.MaxDoors), 'error')
        return
    end

    local distance = clamp(tonumber(data.distance) or Config.DefaultDoorDistance, Config.MinDoorDistance, Config.MaxDoorDistance)
    local id = makeDoorId()
    doors[id] = {
        name = cleanName(data.name),
        model = math.floor(tonumber(data.model)),
        coords = {
            x = tonumber(data.coords.x) + 0.0,
            y = tonumber(data.coords.y) + 0.0,
            z = tonumber(data.coords.z) + 0.0
        },
        locked = true,
        distance = distance,
        jobs = sanitizeJobs(data.jobs)
    }

    if not saveDoors() then
        doors[id] = nil
        sendAdminResult(src, 'Αποτυχία αποθήκευσης. Έλεγξε το doors.json.', 'error')
        return
    end
    syncAll()
    sendAdminResult(src, 'Η πόρτα προστέθηκε και αποθηκεύτηκε ως κλειδωμένη.', 'success')
end)

RegisterNetEvent('tox1kcap_doorlock_v4:updateDoor', function(id, data)
    local src = source
    if not isAdmin(src) then return end
    id = tostring(id or '')
    local door = doors[id]
    if not door or type(data) ~= 'table' then
        sendAdminResult(src, 'Η πόρτα δεν βρέθηκε.', 'error')
        return
    end

    door.name = cleanName(data.name)
    door.jobs = sanitizeJobs(data.jobs)
    door.distance = clamp(tonumber(data.distance) or door.distance, Config.MinDoorDistance, Config.MaxDoorDistance)
    if not saveDoors() then
        sendAdminResult(src, 'Αποτυχία αποθήκευσης αλλαγών.', 'error')
        return
    end
    syncAll()
    sendAdminResult(src, 'Οι ρυθμίσεις της πόρτας ενημερώθηκαν.', 'success')
end)

RegisterNetEvent('tox1kcap_doorlock_v4:deleteDoor', function(id)
    local src = source
    if not isAdmin(src) then return end
    id = tostring(id or '')
    if not doors[id] then
        sendAdminResult(src, 'Η πόρτα δεν βρέθηκε.', 'error')
        return
    end
    doors[id] = nil
    if not saveDoors() then
        sendAdminResult(src, 'Αποτυχία αποθήκευσης διαγραφής.', 'error')
        return
    end
    syncAll()
    sendAdminResult(src, 'Η πόρτα διαγράφηκε.', 'success')
end)

RegisterNetEvent('tox1kcap_doorlock_v4:adminToggleDoor', function(id, desiredLocked)
    local src = source
    if not isAdmin(src) then return end
    id = tostring(id or '')
    local door = doors[id]
    if not door then
        sendAdminResult(src, 'Η πόρτα δεν βρέθηκε.', 'error')
        return
    end

    local now = GetGameTimer()
    if adminCooldowns[src] and now - adminCooldowns[src] < Config.AdminActionCooldownMs then return end
    adminCooldowns[src] = now

    if type(desiredLocked) ~= 'boolean' then
        door.locked = not door.locked
    else
        door.locked = desiredLocked
    end

    if not saveDoors() then
        sendAdminResult(src, 'Αποτυχία αποθήκευσης κατάστασης.', 'error')
        return
    end
    syncAll()
    sendAdminResult(src, door.locked and 'Η πόρτα κλειδώθηκε από το Admin.' or 'Η πόρτα ξεκλειδώθηκε από το Admin.', 'success')
end)

RegisterNetEvent('tox1kcap_doorlock_v4:toggleDoor', function(id)
    local src = source
    id = tostring(id or '')
    local door = doors[id]
    if not door then return end

    local now = GetGameTimer()
    if toggleCooldowns[src] and now - toggleCooldowns[src] < Config.ToggleCooldownMs then return end
    toggleCooldowns[src] = now

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local playerCoords = GetEntityCoords(ped)
    local doorCoords = vector3(door.coords.x, door.coords.y, door.coords.z)
    local allowedDistance = math.min(Config.ServerInteractDistance, (tonumber(door.distance) or Config.DefaultDoorDistance) + 0.75)
    if #(playerCoords - doorCoords) > allowedDistance then
        notify(src, 'Πλησίασε περισσότερο στην πόρτα.', 'error')
        return
    end

    local xPlayer = ESX.GetPlayerFromId(src)
    local allowed = canUseDoor(xPlayer, door)
    if not allowed and Config.AdminBypassDoorAccess and isAdmin(src) then
        allowed = true
    end
    if not allowed then
        notify(src, 'Δεν έχεις πρόσβαση σε αυτή την πόρτα.', 'error')
        return
    end

    door.locked = not door.locked
    if not saveDoors() then
        notify(src, 'Αποτυχία αποθήκευσης κατάστασης πόρτας.', 'error')
        return
    end
    syncAll()
    notify(src, door.locked and 'Η πόρτα κλειδώθηκε.' or 'Η πόρτα ξεκλειδώθηκε.', 'success')
end)

AddEventHandler('playerDropped', function()
    toggleCooldowns[source] = nil
    adminCooldowns[source] = nil
end)
