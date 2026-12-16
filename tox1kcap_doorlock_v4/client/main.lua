local ESX = exports['es_extended']:getSharedObject()
local Doors = {}
local Registered = {}
local adminOpen = false
local selectingDoor = false
local selectedDoor = nil
local promptVisible = false
local promptDoorId = nil
local promptLocked = nil
local promptName = nil
local lastInteract = 0

local function notify(message, kind)
    message = tostring(message or '')
    if adminOpen then
        SendNUIMessage({ action = 'toast', message = message, kind = kind or 'info' })
    else
        ESX.ShowNotification(message)
    end
end

local function doorHash(id)
    return GetHashKey(('tox1kcap_door_v4_%s'):format(id))
end

local function fingerprint(door)
    return ('%s|%.3f|%.3f|%.3f'):format(
        tostring(door.model), door.coords.x + 0.0, door.coords.y + 0.0, door.coords.z + 0.0
    )
end

local function removeDoorFromSystem(id)
    local hash = doorHash(id)
    if Registered[hash] then
        RemoveDoorFromSystem(hash)
        Registered[hash] = nil
    end
end

local function applyDoorState(id, door)
    local hash = doorHash(id)
    local fp = fingerprint(door)

    if Registered[hash] and Registered[hash] ~= fp then
        RemoveDoorFromSystem(hash)
        Registered[hash] = nil
    end

    if not Registered[hash] then
        AddDoorToSystem(hash, tonumber(door.model),
            door.coords.x + 0.0, door.coords.y + 0.0, door.coords.z + 0.0,
            false, false, false)
        Registered[hash] = fp
    end

    DoorSystemSetDoorState(hash, door.locked and 1 or 0, false, true)
end

local function syncDoors(newDoors)
    newDoors = type(newDoors) == 'table' and newDoors or {}

    for id in pairs(Doors) do
        if not newDoors[id] then
            removeDoorFromSystem(id)
        end
    end

    Doors = newDoors
    for id, door in pairs(Doors) do
        if type(door) == 'table' and type(door.coords) == 'table' then
            applyDoorState(id, door)
        end
    end

    if adminOpen then
        SendNUIMessage({ action = 'setDoors', doors = Doors })
    end
end

RegisterNetEvent('tox1kcap_doorlock_v4:sync', syncDoors)
RegisterNetEvent('tox1kcap_doorlock_v4:notify', notify)
RegisterNetEvent('tox1kcap_doorlock_v4:adminResult', function(message, kind)
    if adminOpen then
        SendNUIMessage({ action = 'toast', message = message, kind = kind or 'success' })
    else
        ESX.ShowNotification(message)
    end
end)

CreateThread(function()
    Wait(1800)
    TriggerServerEvent('tox1kcap_doorlock_v4:requestSync')
end)

local function hasAccess(door)
    if not door.jobs or #door.jobs == 0 then
        return Config.PublicWhenNoJobs == true
    end

    local playerData = ESX.GetPlayerData()
    local job = playerData and playerData.job
    if not job then return false end

    for _, rule in ipairs(door.jobs) do
        if rule.name == job.name and (tonumber(job.grade) or 0) >= (tonumber(rule.grade) or 0) then
            return true
        end
    end
    return false
end

local function hidePrompt()
    if promptVisible then
        promptVisible = false
        promptDoorId = nil
        promptLocked = nil
        promptName = nil
        SendNUIMessage({ action = 'prompt', show = false })
    end
end

local function updatePrompt(id, door)
    local locked = door.locked == true
    local name = door.name or 'Door'
    if not promptVisible then
        promptVisible = true
        promptDoorId, promptLocked, promptName = id, locked, name
        SendNUIMessage({ action = 'prompt', show = true, locked = locked, name = name })
    elseif promptDoorId ~= id or promptLocked ~= locked or promptName ~= name then
        promptDoorId, promptLocked, promptName = id, locked, name
        SendNUIMessage({ action = 'promptState', locked = locked, name = name })
    end
end

CreateThread(function()
    while true do
        local sleep = 650
        if not adminOpen and not selectingDoor and Config.PromptEnabled then
            local playerCoords = GetEntityCoords(PlayerPedId())
            local nearestId, nearestDoor, nearestDistance

            for id, door in pairs(Doors) do
                if type(door) == 'table' and type(door.coords) == 'table' then
                    local coords = vector3(door.coords.x, door.coords.y, door.coords.z)
                    local distance = #(playerCoords - coords)
                    local maxDistance = tonumber(door.distance) or Config.InteractDistance
                    if distance <= maxDistance and (not nearestDistance or distance < nearestDistance) then
                        nearestId, nearestDoor, nearestDistance = id, door, distance
                    end
                end
            end

            if nearestDoor and hasAccess(nearestDoor) then
                sleep = 0
                updatePrompt(nearestId, nearestDoor)

                if IsControlJustReleased(0, Config.InteractKey) then
                    local now = GetGameTimer()
                    if now - lastInteract > Config.ToggleCooldownMs then
                        lastInteract = now
                        TriggerServerEvent('tox1kcap_doorlock_v4:toggleDoor', nearestId)
                    end
                end
            else
                hidePrompt()
            end
        else
            hidePrompt()
        end
        Wait(sleep)
    end
end)

local function raycastDoor()
    local rotation = GetGameplayCamRot(2)
    local origin = GetGameplayCamCoord()
    local pitch = math.rad(rotation.x)
    local yaw = math.rad(rotation.z)
    local direction = vector3(
        -math.sin(yaw) * math.abs(math.cos(pitch)),
        math.cos(yaw) * math.abs(math.cos(pitch)),
        math.sin(pitch)
    )
    local destination = origin + direction * Config.SelectionDistance
    local ray = StartShapeTestLosProbe(
        origin.x, origin.y, origin.z,
        destination.x, destination.y, destination.z,
        16, PlayerPedId(), 0
    )

    local status, hit, _, _, entity = GetShapeTestResult(ray)
    local attempts = 0
    while status == 1 and attempts < 20 do
        Wait(0)
        status, hit, _, _, entity = GetShapeTestResult(ray)
        attempts = attempts + 1
    end

    if hit == 1 and entity and entity ~= 0 and DoesEntityExist(entity) and IsEntityAnObject(entity) then
        local model = GetEntityModel(entity)
        if not model or model == 0 then return nil end
        local coords = GetEntityCoords(entity)
        return {
            model = model,
            coords = { x = coords.x, y = coords.y, z = coords.z }
        }
    end
    return nil
end

local function showAdminAgain()
    adminOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', doors = Doors })
end

local function stopSelection(cancelled)
    selectingDoor = false
    SendNUIMessage({ action = 'selecting', active = false })
    if cancelled then
        selectedDoor = nil
        showAdminAgain()
        notify('Η επιλογή πόρτας ακυρώθηκε.', 'info')
    end
end

local function beginSelection()
    if selectingDoor then return end
    selectedDoor = nil
    adminOpen = false
    selectingDoor = true
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'selecting', active = true })

    CreateThread(function()
        while selectingDoor do
            Wait(0)
            ESX.ShowHelpNotification('Στόχευσε το αντικείμενο της πόρτας και πάτησε ~INPUT_CONTEXT~. BACKSPACE για ακύρωση.')

            if IsControlJustReleased(0, Config.InteractKey) then
                local result = raycastDoor()
                if result then
                    selectedDoor = result
                    selectingDoor = false
                    SendNUIMessage({ action = 'selecting', active = false })
                    adminOpen = true
                    SetNuiFocus(true, true)
                    SendNUIMessage({ action = 'doorSelected', door = result })
                else
                    notify('Δεν εντοπίστηκε αντικείμενο πόρτας. Στόχευσε πάνω στην πόρτα.', 'error')
                end
            elseif IsControlJustReleased(0, 177) or IsControlJustReleased(0, 200) then
                stopSelection(true)
            end
        end
    end)
end

RegisterCommand(Config.AdminCommand, function()
    TriggerServerEvent('tox1kcap_doorlock_v4:requestAdmin')
end, false)

RegisterNetEvent('tox1kcap_doorlock_v4:openAdmin', function(serverDoors)
    adminOpen = true
    syncDoors(serverDoors)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', doors = Doors })
end)

RegisterNUICallback('close', function(_, cb)
    adminOpen = false
    if selectingDoor then selectingDoor = false end
    selectedDoor = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'selecting', active = false })
    cb({ ok = true })
end)

RegisterNUICallback('startSelection', function(_, cb)
    adminOpen = false
    SetNuiFocus(false, false)
    beginSelection()
    cb({ ok = true })
end)

RegisterNUICallback('cancelSelection', function(_, cb)
    if selectingDoor then
        stopSelection(true)
    else
        showAdminAgain()
    end
    cb({ ok = true })
end)

RegisterNUICallback('createDoor', function(data, cb)
    if not selectedDoor then
        cb({ ok = false, error = 'Δεν έχει επιλεγεί πόρτα.' })
        return
    end
    data = type(data) == 'table' and data or {}
    data.model = selectedDoor.model
    data.coords = selectedDoor.coords
    selectedDoor = nil
    TriggerServerEvent('tox1kcap_doorlock_v4:createDoor', data)
    cb({ ok = true })
end)

RegisterNUICallback('updateDoor', function(data, cb)
    if type(data) ~= 'table' or not data.id then
        cb({ ok = false, error = 'Μη έγκυρα στοιχεία.' })
        return
    end
    TriggerServerEvent('tox1kcap_doorlock_v4:updateDoor', tostring(data.id), data)
    cb({ ok = true })
end)

RegisterNUICallback('deleteDoor', function(data, cb)
    TriggerServerEvent('tox1kcap_doorlock_v4:deleteDoor', tostring(data.id or ''))
    cb({ ok = true })
end)

RegisterNUICallback('adminToggleDoor', function(data, cb)
    TriggerServerEvent('tox1kcap_doorlock_v4:adminToggleDoor', tostring(data.id or ''), data.locked)
    cb({ ok = true })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    for hash in pairs(Registered) do
        RemoveDoorFromSystem(hash)
    end
end)
