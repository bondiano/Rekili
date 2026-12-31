-- The Forever simulator drops minApplications and cannot project secret
-- visibility on custom aura buttons. Model a player with no active auras
-- on affected builds only. Use real widgets and run all slot initializers.
local _, addon = ...
local probe =
    _G.C_AuraContainerUtil.ProcessCustomAuraButtonApplicationBarOptions({ minApplications = 2, maxApplications = 3 })
if probe.minApplications ~= nil then
    return
end

local function emptyContainer(create, parent)
    local owner = create("Frame", nil, parent)
    local slots = {}
    function owner:SetUnit(unit)
        self.unit = unit
    end
    function owner:SetEnabled(enabled)
        self.enabled = enabled
    end
    function owner:UpdateAllAuras() end
    function owner:AddAuraSlot(slot, kind, options)
        assert(not slots[slot] and (kind == "HELPFUL" or kind == "HARMFUL"), slot)
        local button = create("Button", nil, self)
        button:Hide()
        function button:SetApplicationBar(bar, limits)
            bar:SetMinMaxValues(limits.minApplications, limits.maxApplications)
            bar:SetValue(0)
            bar:Hide()
        end
        slots[slot] = button
        options.initializeFrame(button)
    end
    function owner:SetAuraSlotEnabled(slot, enabled)
        assert(slots[slot], slot).enabled = enabled
    end
    return owner
end

local start = addon.StartFrontier321
function addon.StartFrontier321(saved)
    local api = addon.FrontierAPI
    local create = api.CreateFrame
    function api.CreateFrame(kind, name, parent, template, ...)
        if kind == "AuraContainer" and template == "CustomAuraContainerTemplate" then
            return emptyContainer(create, parent)
        end
        return create(kind, name, parent, template, ...)
    end
    return start(saved)
end
