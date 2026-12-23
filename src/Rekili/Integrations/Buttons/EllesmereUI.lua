local _, ns = ...
local F = ns.Facade
local frames = {}
for i = 1, 180 do
    frames[i] = "EABButton" .. i
end

-- EllesmereUI keeps the frame name and binding command fixed when paging.
-- The secure action attribute is the slot the button will actually cast.
local loaded
Rekili:RegisterButtonProvider("EllesmereUI", {
    api = 1,
    Scan = function(add)
        loaded = F.C_AddOns.IsAddOnLoaded("EllesmereUIActionBars")
        if not loaded then
            return
        end
        for i = 1, #frames do
            local button = rawget(_G, frames[i])
            local visible = button and button:IsVisible()
            if not F.issecretvalue(visible) and visible then
                local slot = button:GetAttribute("action")
                if not F.issecretvalue(slot) and type(slot) == "number" and slot > 0 then
                    -- This includes the custom commands for bars 9 and 10. Page 0
                    -- takes precedence over a binding from an inactive form.
                    local command = button.commandName
                    add(button, "action", slot, command and F.GetBindingKey(command))
                end
            end
        end
    end,
})

-- The Blizzard provider already requests a shared scan on stock bar changes.
-- EUI can also switch pages by modifier or target and hide bars outside combat.
local function changed()
    if loaded then
        Rekili:ButtonsChanged()
    end
end
for _, event in ipairs({
    "MODIFIER_STATE_CHANGED",
    "PLAYER_TARGET_CHANGED",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
}) do
    ns.RegisterEvent(event, changed)
end
