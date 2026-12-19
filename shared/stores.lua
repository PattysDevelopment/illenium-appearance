-- Config.DisabledStoreTypes (shared/config.lua): drops those stores from Config.Stores before anything reads it, so their
-- zones, blips, target peds, radial entries and the server's store checks never see them.
if type(Config.DisabledStoreTypes) ~= "table" or not next(Config.DisabledStoreTypes) then return end

local enabledStores = {}
for i = 1, #Config.Stores do
    if not Config.DisabledStoreTypes[Config.Stores[i].type] then
        enabledStores[#enabledStores + 1] = Config.Stores[i]
    end
end
Config.Stores = enabledStores
