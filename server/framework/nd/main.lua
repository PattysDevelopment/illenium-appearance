if not Framework.ND() then return end

-- ND Framework (ND_Core) used only for identity and character persistence, never as an economy:
-- every shop is free (HasMoney / RemoveMoney always succeed and nothing is ever charged or refunded),
-- so a player with $0 cash or bank is never turned away with "not enough cash".
--
-- Storage: the appearance lives in illenium-appearance's own `playerskins` table keyed by the ND character id
-- (nd_characters.charid), and every save is mirrored into the character's ND metadata (`metadata.clothing`) so ND
-- resources that read it see the same look. A character created before illenium-appearance ran is read from that
-- metadata the first time (migration), then saved to playerskins on its next save.

local ND = exports["ND_Core"]

-- The loaded ND character of a server id, or nil (no character selected yet)
local function getCharacter(src)
    local ok, character = pcall(ND.getPlayer, ND, tonumber(src))
    if ok and type(character) == "table" and character.id then
        return character
    end
end

-- The loaded ND character with this charid, or nil when it is not online
local function getOnlineCharacter(charId)
    local ok, characters = pcall(ND.getPlayers, ND, "id", tonumber(charId), true)
    if ok and type(characters) == "table" and type(characters[1]) == "table" then
        return characters[1]
    end
end

local function toGroup(name, info)
    if not name or type(info) ~= "table" then
        return
    end
    return {
        name = name,
        label = info.label or name,
        isboss = info.isBoss == true,
        grade = {
            level = tonumber(info.rank) or 0,
            name = info.rankName
        }
    }
end

-- The character's gender from ND_Characters ("Male" / "Female"), for Config.LockPedToGender
function Framework.GetPlayerGender(src)
    local character = getCharacter(src)
    local gender = character and character.gender
    if type(gender) == "string" and gender:lower():sub(1, 1) == "f" then
        return "Female"
    end
    return character and "Male" or nil
end

function Framework.GetPlayerID(src)
    local character = getCharacter(src)
    if character then
        -- citizenid columns are varchar; use the same type so SQL filters and Lua comparisons match
        return tostring(character.id)
    end
end

-- No economy: shops (barber, tattoo) are free and never read or change ND cash / bank
function Framework.HasMoney()
    return true
end

function Framework.RemoveMoney()
    return true
end

function Framework.AddMoney()
    return true
end

function Framework.GetJob(src)
    local character = getCharacter(src)
    if not character or type(character.getJob) ~= "function" then
        return
    end
    return toGroup(character.getJob())
end

-- ND_Core has no gangs
function Framework.GetGang()
end

function Framework.GetGroupMembership(src, groupName, groupType)
    if groupType == "gang" then
        return
    end
    local character = getCharacter(src)
    local info = character and type(character.groups) == "table" and character.groups[groupName]
    local group = toGroup(groupName, info)
    if group then
        return group, "Job"
    end
end

function Framework.IsBoss(src, type)
    if type == "Gang" then
        return false
    end
    local job = Framework.GetJob(src)
    return job ~= nil and job.isboss == true
end

-- Mirrors the stored look into ND's character metadata (metadata.clothing) when the character is online. ND writes
-- metadata on unload and every 10 minutes; it is saved here at once so a crash right after a haircut keeps it.
local function mirrorToCharacter(charId, appearance)
    local character = getOnlineCharacter(charId)
    if not character or type(character.setMetadata) ~= "function" then
        return
    end
    pcall(character.setMetadata, "clothing", appearance)
    if type(character.save) == "function" then
        pcall(character.save, "metadata")
    end
end

-- true when stored (a failed transaction returns false, a connection error throws)
function Framework.SaveAppearance(appearance, charId)
    local ok, committed = pcall(Database.PlayerSkins.SaveActive, charId, appearance.model, json.encode(appearance))
    if not (ok and committed == true) then
        return false
    end
    mirrorToCharacter(charId, appearance)
    return true
end

-- ND_Characters stored either the appearance itself or { model = ..., appearance = {...} } in metadata.clothing
local function fromCharacterMetadata(charId)
    local character = getOnlineCharacter(charId)
    local metadata = character and character.metadata
    if type(metadata) ~= "table" then
        local raw = MySQL.scalar.await("SELECT metadata FROM nd_characters WHERE charid = ?", { tonumber(charId) })
        metadata = raw and json.decode(raw)
    end
    local clothing = type(metadata) == "table" and metadata.clothing
    if type(clothing) ~= "table" then
        return
    end
    local appearance = type(clothing.appearance) == "table" and clothing.appearance or clothing
    if type(appearance.model) ~= "string" then
        appearance.model = type(clothing.model) == "string" and clothing.model or nil
    end
    if type(appearance.model) == "string" then
        return appearance
    end
end

function Framework.GetAppearance(charId, model)
    local result = Database.PlayerSkins.GetByCitizenID(charId, model)
    if result then
        return json.decode(result)
    end
    if model == nil then
        return fromCharacterMetadata(charId)
    end
end

-- Character switch (ND_Characters) or disconnect: forget the cached outfits of that character
AddEventHandler("ND:characterUnloaded", function(_, character)
    if type(character) == "table" and character.id then
        ResetOutfitCache(tostring(character.id))
    end
end)
