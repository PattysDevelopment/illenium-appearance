-- luacheck: ignore
-- ND Framework layer (server/framework/nd/main.lua, client/framework/nd/main.lua) and the shipped shop config: free
-- barber and tattoo shops that never touch ND cash / bank, saves mirrored into the ND character's metadata, characters
-- made before illenium-appearance read from that metadata, clothing and surgeon stores switched off
local Cfx = require("support.cfx")

after_each(function()
    assert.are.same({}, Cfx.takeErrors())
end)

local PURCHASE = "illenium-appearance:server:purchaseAppearance"
local SAVE = "illenium-appearance:server:saveAppearance"
local CORRECTION = "illenium-appearance:client:setPlayerAppearance"

local function storeIndex(H, shopType)
    for i, store in ipairs(H.env.Config.Stores) do
        if store.type == shopType then
            return i, Cfx.vector3(store.coords.x, store.coords.y, store.coords.z)
        end
    end
end

-- Player 1, ND character 42 with $0, standing in the first store of `shopType`; prices as shipped unless `config` edits
local function new(shopType, opts)
    opts = opts or {}
    local H = Cfx.new({
        framework = "nd",
        config = function(Config)
            Config.ClothingCost, Config.BarberCost, Config.TattooCost, Config.SurgeonCost = 0, 0, 0, 0
            Config.ChargePerTattoo = false
            if opts.config then opts.config(Config) end
        end,
    })
    local index, coords = storeIndex(H, shopType)
    H.store = index
    H.addPlayer(1, { charId = 42, cash = 0, bank = 0, coords = coords, metadata = opts.metadata, gender = opts.gender })
    if opts.stored ~= false then
        H.setAppearance("42", opts.stored or Cfx.appearance({ components = { [11] = 5 } }))
    end
    return H
end

describe("ND framework layer", function()
    it("only lets a character save peds of its own gender (Config.LockPedToGender)", function()
        local H = new("barber", { gender = "Female", stored = false })
        local save = function(model, stored)
            return H.run(H.env.Validation.ResolveFreeSave, 1, "42", Cfx.appearance({ model = model }), { stored = stored })
        end
        assert.are.same({ nil, "model_not_allowed" }, { save("mp_m_freemode_01") })
        assert.are.same({ nil, "model_not_allowed" }, { save("a_c_chop") })
        assert.are.equal("mp_f_freemode_01", save("mp_f_freemode_01").model)
        -- A look saved before the lock keeps its model
        assert.are.equal("mp_m_freemode_01", save("mp_m_freemode_01", Cfx.appearance({ model = "mp_m_freemode_01" })).model)
        assert.are.equal("Female", H.run(function() return H.env.Framework.GetPlayerGender(1) end))
    end)

    it("matches ped names to a gender", function()
        local H = new("barber")
        local fits = function(model, gender)
            return H.run(function() return H.env.Framework.PedMatchesGender(model, gender) end)
        end
        assert.is_true(fits("mp_f_freemode_01", "Female"))
        assert.is_false(fits("mp_m_freemode_01", "f"))
        assert.is_true(fits("s_m_y_cop_01", "Male"))
        assert.is_false(fits("a_f_y_beach_01", "Male"))
        assert.is_false(fits("a_c_chop", "Male"))
        assert.is_true(fits("my_addon_ped", "Female"))
    end)

    it("uses the ND charid as the character key", function()
        local H = new("barber")
        assert.are.equal("42", H.run(function() return H.env.Framework.GetPlayerID(1) end))
    end)

    it("saves a haircut at a barber for a player with no money and never touches cash or bank", function()
        local H = new("barber")
        local cut = Cfx.with(H.getAppearance("42"), "component", 2, 7)
        cut.hair.style = 7
        assert.is_true(H.callback(PURCHASE, 1, cut, "barber", H.store))
        assert.are.equal(7, H.getAppearance("42").hair.style)
        assert.are.equal(0, H.cash(1))
        assert.are.equal(0, H.players[1].bank)
        assert.are.same({}, H.clientEventsFor(1, CORRECTION))
    end)

    it("keeps the haircut but not the clothes of a barber visit", function()
        local H = new("barber")
        local visit = Cfx.with(H.getAppearance("42"), "component", 2, 7)
        visit.hair.style = 7
        visit = Cfx.with(visit, "component", 11, 30) -- vMenu top worn into the shop
        assert.is_true(H.callback(PURCHASE, 1, visit, "barber", H.store))
        assert.are.equal(5, Cfx.slot(H.getAppearance("42"), "component", 11).drawable)
        -- the shop's own sections matched, so the client (still wearing the vMenu top) is not reset
        assert.are.same({}, H.clientEventsFor(1, CORRECTION))
    end)

    it("saves tattoos at a tattoo shop for free", function()
        local H = new("tattoo")
        local inked = H.getAppearance("42")
        inked.tattoos = Cfx.tattoos(H, { "TAT_AR_000" })
        assert.is_true(H.callback(PURCHASE, 1, inked, "tattoo", H.store))
        local zone = next(H.getAppearance("42").tattoos)
        assert.are.equal("TAT_AR_000", H.getAppearance("42").tattoos[zone][1].name)
        assert.are.equal(0, H.cash(1))
    end)

    it("mirrors every save into the ND character's metadata.clothing and saves it", function()
        local H = new("barber")
        local cut = Cfx.with(H.getAppearance("42"), "component", 2, 9)
        cut.hair.style = 9
        assert.is_true(H.callback(PURCHASE, 1, cut, "barber", H.store))
        assert.are.equal(9, H.players[1].metadata.clothing.hair.style)
        assert.are.same({ charId = 42, key = "metadata" }, H.ndSaves[#H.ndSaves])
    end)

    it("reads a character saved by ND_Characters ({ model, appearance } in metadata) when playerskins has none", function()
        local old = Cfx.appearance({ components = { [11] = 3 } })
        local H = new("barber", { stored = false, metadata = { clothing = { model = old.model, appearance = old } } })
        local loaded = H.getAppearance("42")
        assert.are.equal("mp_m_freemode_01", loaded.model)
        assert.are.equal(3, Cfx.slot(loaded, "component", 11).drawable)
    end)

    it("only changes clothes on a free save outside creation (vMenu clothing persisted, hair kept)", function()
        local H = new("barber")
        local submitted = Cfx.with(H.getAppearance("42"), "component", 11, 40)
        submitted = Cfx.with(submitted, "component", 2, 12)
        submitted.hair.style = 12
        H.emitNet(SAVE, 1, submitted)
        local stored = H.getAppearance("42")
        assert.are.equal(40, Cfx.slot(stored, "component", 11).drawable)
        assert.are.equal(1, stored.hair.style)
    end)
end)

describe("shipped shop config", function()
    local function loadConfig()
        local env = setmetatable({}, { __index = _G })
        env.vector3 = Cfx.vector3
        env.vector4 = function(x, y, z, w) return { x = x, y = y, z = z, w = w } end
        env.GetConvar = function(_, default) return default end
        env.GetConvarInt = function(_, default) return default end
        Cfx.loadGameFile("shared/config.lua", env)
        Cfx.loadGameFile("shared/stores.lua", env)
        return env.Config
    end

    it("makes every shop free", function()
        local Config = loadConfig()
        assert.are.same({ 0, 0, 0, 0, false }, { Config.ClothingCost, Config.BarberCost, Config.TattooCost, Config.SurgeonCost, Config.ChargePerTattoo })
    end)

    it("keeps only barber and tattoo stores and no clothing rooms", function()
        local Config = loadConfig()
        local types = {}
        for _, store in ipairs(Config.Stores) do
            types[store.type] = true
        end
        assert.are.same({ barber = true, tattoo = true }, types)
        assert.are.same({}, Config.ClothingRooms)
    end)
end)

describe("ND client character load", function()
    local function load(saved)
        local handlers, calls = {}, {}
        local env = {
            type = type,
            tostring = tostring,
            client = {},
            cache = { ped = 1 },
            source = 1,
            Framework = {
                ND = function() return true end,
                GetGender = function() return "Female" end,
            },
            RegisterNetEvent = function(name, fn) handlers[name] = fn end,
            AddEventHandler = function(name, fn) handlers[name] = fn end,
            lib = {
                callback = function(name, _, cb)
                    calls[#calls + 1] = name
                    cb(saved)
                end,
            },
            InitializeCharacter = function(gender) calls[#calls + 1] = "InitializeCharacter:" .. gender end,
            InitAppearance = function() calls[#calls + 1] = "InitAppearance" end,
        }
        Cfx.loadGameFile("client/framework/nd/main.lua", env)
        handlers["ND:characterLoaded"]({ id = 42, gender = "female" })
        return calls, env
    end

    it("loads the saved appearance of an existing character", function()
        assert.are.same({ "illenium-appearance:server:getAppearance", "InitAppearance" }, (load({ model = "mp_f_freemode_01" })))
    end)

    it("opens the one-time creation editor for a character without a saved appearance", function()
        assert.are.same({ "illenium-appearance:server:getAppearance", "InitializeCharacter:Female" }, (load(nil)))
    end)

    it("takes the gender and charid from the ND character", function()
        local _, env = load(nil)
        assert.are.equal("Female", env.Framework.GetPlayerGender())
        assert.are.equal("42", env.client.citizenid)
    end)
end)
