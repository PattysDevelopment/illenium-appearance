-- Config.PersistExternalClothing: clothes put on by another resource (vMenu outfits, props) are saved to the stored
-- appearance once they have stayed the same for `settleMs`. Only clothes are taken from the ped: the model, head, hair,
-- makeup, face and tattoos sent are the stored ones, so the server's free-save rules (clothes only outside creation)
-- accept it without correcting the ped, and a vMenu hat that hides the hair never changes the saved haircut.
local client = client
local settings = Config.PersistExternalClothing
if type(settings) ~= "table" or not settings.enabled then return end

local SETTLE_MS = tonumber(settings.settleMs) or 5000
local POLL_MS = 1000
local CLOTHING_COMPONENTS = { 1, 3, 4, 5, 6, 7, 8, 9, 10, 11 } -- every component but 0 (head) and 2 (hair)
local PROPS = { 0, 1, 2, 6, 7 }

local baseline -- signature of the clothes the stored appearance has (or that were last saved)
local pending, pendingSince

local function clothingSignature(ped)
    local parts = { GetEntityModel(ped) }
    for i = 1, #CLOTHING_COMPONENTS do
        local id = CLOTHING_COMPONENTS[i]
        parts[#parts + 1] = GetPedDrawableVariation(ped, id) .. ":" .. GetPedTextureVariation(ped, id)
    end
    for i = 1, #PROPS do
        local id = PROPS[i]
        parts[#parts + 1] = GetPedPropIndex(ped, id) .. ":" .. GetPedPropTextureIndex(ped, id)
    end
    return table.concat(parts, "|")
end

local function resetBaseline()
    baseline = clothingSignature(cache.ped)
    pending, pendingSince = nil, nil
end

-- Whatever this resource puts on (load, shops, outfits, /reloadskin) is already stored or deliberately not
AddEventHandler("illenium-appearance:client:appearanceApplied", resetBaseline)
AddEventHandler("illenium-appearance:client:customizationEnded", resetBaseline)

local function isHairOrHead(slot)
    local id = tonumber(slot.component_id)
    return id == 0 or id == 2
end

local function saveClothes(signature)
    local stored = lib.callback.await("illenium-appearance:server:getAppearance", false)
    local ped = cache.ped
    -- Another ped (staff spawning a ped in vMenu) or no stored look yet: nothing of the character's to save
    if type(stored) ~= "table" or stored.model ~= client.getPedModel(ped) or clothingSignature(ped) ~= signature then
        return false
    end
    local current = client.getPedAppearance(ped)
    local components = {}
    for _, slot in ipairs(stored.components or {}) do
        if isHairOrHead(slot) then
            components[#components + 1] = slot
        end
    end
    for _, slot in ipairs(current.components or {}) do
        if not isHairOrHead(slot) then
            components[#components + 1] = slot
        end
    end
    local submitted = {}
    for key, value in pairs(stored) do
        submitted[key] = value
    end
    submitted.components = components
    submitted.props = current.props
    TriggerServerEvent("illenium-appearance:server:saveAppearance", submitted)
    return true
end

CreateThread(function()
    while true do
        Wait(POLL_MS)
        local ped = cache.ped
        if not client.citizenid or client.isPlayerCustomizing() or client.isAppearanceRequired()
            or IsEntityDead(ped) or not client.isPedFreemodeModel(ped) then
            pending, pendingSince = nil, nil
        else
            local signature = clothingSignature(ped)
            if not baseline then
                baseline = signature
            elseif signature == baseline then
                pending, pendingSince = nil, nil
            elseif signature ~= pending then
                pending, pendingSince = signature, GetGameTimer()
            elseif GetGameTimer() - pendingSince >= SETTLE_MS then
                pending, pendingSince = nil, nil
                if saveClothes(signature) then
                    baseline = signature
                end
            end
        end
    end
end)
