local _, addon = ...
local Rekili = _G.Rekili
if not Rekili or not Rekili.IsForever or not Rekili.IsForever() then
    return
end

local client = Rekili.Client
local _, class = client.UnitClass("player")
if class ~= "MAGE" then
    return
end

local SHARE_FORMAT = "Rekili:1"
local VERSION = 20261211002
local registered = false

local function mutePackBanners()
    local notify = Rekili.Notify
    local packNames = {}
    for _, pack in ipairs(addon.packs) do
        packNames[pack.name] = true
    end

    function Rekili:Notify(message, duration)
        -- Rekili highlights priority names in its six-second update and talent-selection banners.
        if duration == 6 and type(message) == "string" then
            local hasJasnahPack = false
            for name in message:gmatch("|cFFFFD100(.-)|r") do
                if not packNames[name] then
                    return notify(self, message, duration)
                end
                hasJasnahPack = true
            end
            if hasJasnahPack then
                return
            end
        end
        return notify(self, message, duration)
    end
end

local function registerPacks()
    if registered then
        return true
    end

    local kit = Rekili.Class and Rekili.Class.kit
    if not kit or kit.token ~= "MAGE" then
        return false
    end
    local contentAPI = client.C_AddOns.GetAddOnMetadata("Rekili_Mage", "X-Rekili-ContentAPI")
    if contentAPI ~= "16" and contentAPI ~= "18" then
        return false
    end

    local serializer = LibStub:GetLibrary("AceSerializer-3.0")
    local deflate = LibStub:GetLibrary("LibDeflate")
    local packIDs = {}

    for index, pack in ipairs(addon.packs) do
        local serialized = serializer:Serialize({
            format = SHARE_FORMAT,
            type = "package",
            name = pack.name,
            date = VERSION,
            payload = {
                author = "Jasnah Mage",
                desc = pack.description,
                spec = "MAGE:" .. pack.spec,
                lists = pack.lists,
            },
        })
        local compressed = deflate:CompressDeflate(serialized, { level = 5 })
        local import = SHARE_FORMAT .. ":" .. deflate:EncodeForPrint(compressed)
        kit:RegisterPack(pack.name, VERSION, import)
        packIDs[pack.name] = pack.id
        if pack.matches then
            kit:RegisterSelector("jasnah_mage_" .. index, { spec = pack.spec, pack = pack.name }, pack.matches)
        end
    end
    if kit.RegisterPackIDs then
        kit:RegisterPackIDs(packIDs)
    end
    mutePackBanners()
    registered = true
    return true
end

-- Rekili loads Rekili_Mage on demand during its initialization.
if not registerPacks() then
    local frame = client.CreateFrame("Frame")
    frame:RegisterEvent("ADDON_LOADED")
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:SetScript("OnEvent", function(self, event, name)
        if event == "ADDON_LOADED" and name ~= "Rekili_Mage" then
            return
        end
        if registerPacks() or event == "PLAYER_LOGIN" then
            self:UnregisterAllEvents()
        end
        if not registered and event == "PLAYER_LOGIN" then
            print("|cff33ccffJasnah Mage|r: Rekili and its Mage module (content API 16 or 18) are required.")
        end
    end)
end
