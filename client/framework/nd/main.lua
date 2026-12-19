if not Framework.ND() then return end

local client = client

-- ND Framework (ND_Core): the character comes from ND:characterLoaded (selected in ND_Characters). Jobs are not used
-- for outfits (clothing is handled by vMenu), so job / gang keep the empty shape the rest of the resource expects.
local character

local function emptyGroup()
    return { grade = { level = 0 }, onduty = false }
end

client.job = emptyGroup()
client.gang = emptyGroup()

local function setClientParams(data)
    character = type(data) == "table" and data or character
    client.job = emptyGroup()
    client.gang = emptyGroup()
    client.citizenid = character and character.id and tostring(character.id) or nil
end

local function resetClientParams()
    character = nil
    client.job = emptyGroup()
    client.gang = emptyGroup()
    client.citizenid = nil
end

-- A character without a saved appearance gets the creation editor once: heritage, face, hair, makeup, tattoos and a
-- first outfit (Config.NewCharacterSections). After that only the barber and tattoo shops change hair and tattoos.
RegisterNetEvent("ND:characterLoaded", function(data)
    if source == "" then return end
    setClientParams(data)
    lib.callback("illenium-appearance:server:getAppearance", false, function(appearance)
        if type(appearance) == "table" and appearance.model then
            return InitAppearance()
        end
        InitializeCharacter(Framework.GetGender(true))
    end)
end)

RegisterNetEvent("ND:updateCharacter", function(data)
    if source == "" or not character then return end
    if type(data) == "table" and data.id == character.id then
        character = data
    end
end)

RegisterNetEvent("ND:characterUnloaded", function()
    if source == "" then return end
    resetClientParams()
    client.setPedTattoos(cache.ped, {})
    ClearPedDecorations(cache.ped)
    ResetBlips()
end)

function Framework.GetPlayerGender()
    local gender = character and character.gender
    if type(gender) == "string" and gender:lower():sub(1, 1) == "f" then
        return "Female"
    end
    return "Male"
end

function Framework.UpdatePlayerData()
    if not character and GetResourceState("ND_Core") == "started" then
        local ok, data = pcall(function() return exports["ND_Core"]:getPlayer() end)
        if ok and type(data) == "table" and data.id then
            return setClientParams(data)
        end
    end
    if character then
        setClientParams(character)
    else
        resetClientParams()
    end
end

function Framework.HasTracker() return false end

function Framework.CheckPlayerMeta()
    return LocalPlayer.state.isDead or IsPedCuffed(cache.ped)
end

function Framework.IsPlayerAllowed(charId)
    return character ~= nil and tostring(charId) == tostring(character.id)
end

function Framework.GetRankInputValues()
    return {}
end

function Framework.GetJobGrade()
    return client.job.grade.level
end

function Framework.GetGangGrade()
    return client.gang.grade.level
end

function Framework.CachePed() end

function Framework.RestorePlayerArmour() end
