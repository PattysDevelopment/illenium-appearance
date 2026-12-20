Framework = {}

local SUPPORTED = { qbx = true, qb = true, esx = true, ox = true, nd = true }

local function isRunning(resource)
    local state = GetResourceState(resource)
    return state == "started" or state == "starting"
end

-- Resolved once so exactly one framework layer loads. qbx_core `provide`s qb-core, so it is checked first.
local function detectFramework()
    local override = GetConvar("illenium:framework", "")
    if override ~= "" then
        if SUPPORTED[override] then
            return override
        end
        print(("^1[illenium-appearance] Ignoring invalid convar illenium:framework '%s' (expected qbx, qb, esx, ox or nd).^0"):format(override))
    end
    if isRunning("qbx_core") then return "qbx" end
    if isRunning("ox_core") then return "ox" end
    if isRunning("es_extended") then return "esx" end
    if isRunning("qb-core") then return "qb" end
    -- ND_Core last: its compatibility layer can `provide` es_extended / qb-core, and a real framework wins then
    if isRunning("ND_Core") then return "nd" end
end

Framework.Name = detectFramework()

function Framework.QBX()
    return Framework.Name == "qbx"
end

function Framework.QBCore()
    return Framework.Name == "qb"
end

-- qb-core and Qbox share the qb-clothing / qb-clothes compatibility events and database tables
function Framework.QBLike()
    return Framework.Name == "qb" or Framework.Name == "qbx"
end

function Framework.ESX()
    return Framework.Name == "esx"
end

function Framework.Ox()
    return Framework.Name == "ox"
end

-- ND Framework (ND_Core): characters and persistence only. Shops never charge (no economy), see server/framework/nd
function Framework.ND()
    return Framework.Name == "nd"
end

if not Framework.Name then
    print("^1[illenium-appearance] No supported framework is started (qbx_core, ox_core, es_extended, qb-core or ND_Core). Make sure your framework starts before illenium-appearance.^0")
end

-- Config.LockPedToGender: does a ped model fit a character gender ("m" / "f", or "Male" / "Female")?
-- Human peds carry the gender in their name (mp_m_freemode_01, a_f_y_beach_01); animals (a_c_*) never fit.
-- Add-on peds without a gender token fit either, since their gender can't be told from the name.
function Framework.PedMatchesGender(model, gender)
    if type(model) ~= "string" or type(gender) ~= "string" or gender == "" then
        return true
    end
    gender = gender:lower():sub(1, 1) == "f" and "f" or "m"
    local name = model:lower()
    if name:find("^a_c_") then
        return false
    end
    local token = name:match("^%a+_([mf])_")
    if not token then
        return true
    end
    return token == gender
end
