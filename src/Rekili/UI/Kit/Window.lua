-- Only Rekili-owned regions can receive a permanent skin. AceGUI controls
-- borrow the same colors and fonts until their owner returns them to the pool.
local addon, ns = ...
local K, create = ns.UIKit, ns.Facade.CreateFrame
local c = K.Theme.color
local T = { colors = c }
ns.RotationEditorTheme = T

local sizes = { hero = 20, title = 15, body = 13, label = 12, small = 11, number = 12 }
local ink = { hero = c.bronze, title = c.text, body = c.text, label = c.text, small = c.muted, number = c.bronze }
local russian = { hero = "SemiBold", title = "SemiBold", small = "Regular" }
local media = "Interface\\AddOns\\Rekili\\Media\\"
local locale = _G.GetLocale()
local useClientFont = locale == "zhCN" or locale == "zhTW" or locale == "koKR"
local missingFont = {}
local face, flags

-- A binding always describes the current state, including selections and
-- disabled labels. Updating an accent needs no window rebuild or OnUpdate.
local bindings = setmetatable({}, { __mode = "k" })
local function binding(region)
    local b = bindings[region]
    if not b then
        b = {}
        bindings[region] = b
    end
    return b
end

function T.Unbind(region)
    bindings[region] = nil
end

local function font(fs, role, size)
    if face then
        local ok, loaded = pcall(fs.SetFont, fs, face, size, flags or "")
        if ok and loaded then return end
    end
    if not useClientFont then
        local name = locale == "ruRU" and ("FiraSans-" .. (russian[role] or "Medium")) or "NotoSans-Regular"
        if not missingFont[name] then
            local ok, loaded = pcall(fs.SetFont, fs, media .. name .. ".ttf", size, "")
            if ok and loaded then return end
            missingFont[name] = true
        end
    end
    fs:SetFont(_G.GameFontHighlight:GetFont(), size, "")
end

function T.TextColor(fs, color)
    binding(fs).color = color
    fs:SetTextColor(unpack(color))
end

function T.Vertex(tex, color)
    binding(tex).vertex = color
    tex:SetVertexColor(unpack(color))
end

function T.Type(fs, role, size)
    local b = binding(fs)
    b.role, b.size = role, size or sizes[role]
    font(fs, role, b.size)
    T.TextColor(fs, ink[role])
    return fs
end

function T.Texture(tex, color, alpha)
    local b = binding(tex)
    b.texture, b.alpha = color, alpha
    tex:SetColorTexture(color[1], color[2], color[3], alpha or color.alpha or 1)
    return tex
end

function T.Paint(frame, fill, border)
    local surface = frame.RekiliEditorSurface
    if not fill then
        if surface then
            surface.fill:Hide()
            surface.border:Hide()
        end
        return
    end
    if not surface then
        surface = {
            border = frame:CreateTexture(nil, "BACKGROUND", nil, -2),
            fill = frame:CreateTexture(nil, "BACKGROUND", nil, -1),
        }
        frame.RekiliEditorSurface = surface
        surface.border:SetAllPoints()
        surface.fill:SetPoint("TOPLEFT", 1, -1)
        surface.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    T.Texture(surface.border, border)
    T.Texture(surface.fill, fill)
    surface.fill:Show()
    surface.border:Show()
end

function T.Panel(frame, role)
    T.Paint(frame, c[role], role == "selected" and c.teal or role == "base" and c.edge or c.soft)
end

-- EllesmereUI can enable a skin after the player has already opened a
-- window. Defer just the one-time primitives, never a rebuild of its data.
local pending = {}
local function apply(frame, kind)
    local skin = T.skin
    if not skin then
        pending[frame] = kind
    elseif kind == "Trim" then
        frame:SetColorTexture(0, 0, 0, 0.5)
    elseif kind == "Shell" then
        if skin.Shell then
            T.Panel(frame, nil)
            skin.Shell(frame, { noTopBar = true })
        end
    elseif kind == "Button" and skin.Button then
        -- The host keeps only named regions when refreshing button art.
        T.Panel(frame, nil)
        frame.RekiliSelection = frame:CreateTexture(nil, "BORDER")
        frame.RekiliSelection:SetAllPoints()
        T.Texture(frame.RekiliSelection, c.teal, 0.14)
        frame.RekiliSelection:SetShown(frame.rekiliSelected or false)
        skin.Button(frame, { "RekiliSelection", "RekiliIndicator" })
    elseif kind == "Previous" or kind == "Next" then
        if skin.PageButton then
            T.Panel(frame, nil)
            frame.RekiliPageArrow:Hide()
            skin.PageButton(frame, kind == "Next" and ">" or "<")
        end
    elseif kind == "Tab" then
        if skin.Tab and skin.SetTabSelection then
            T.Panel(frame, nil)
            skin.Tab(frame)
            skin.SetTabSelection(frame, frame.rekiliSelected or false)
        end
    elseif skin[kind] then
        skin[kind](frame)
    end
end
T.Widget = apply

function T.Shell(layer)
    T.Panel(layer, "base")
    apply(layer, "Shell")
end

function T.Window(frame)
    -- Shell fades all texture regions again on later window refreshes. Give
    -- it a private layer so it cannot erase portraits, charts or color chips.
    local layer = create("Frame", nil, frame)
    frame.RekiliShell = layer
    layer:SetAllPoints()
    layer:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
    T.Shell(layer)
end

function T.Trim(header)
    local trim = header:CreateTexture(nil, "BACKGROUND")
    trim:SetAllPoints()
    trim:SetTexture(media .. "WorkshopTrim.tga")
    trim:SetAlpha(0.72)
    apply(trim, "Trim")
end

function T.Close(parent, click)
    local b = create("Button", nil, parent)
    b:SetSize(28, 28)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAtlas("uitools-icon-close")
    icon:SetPoint("CENTER")
    icon:SetSize(14, 14)
    T.Vertex(icon, c.muted)
    local over = b:CreateTexture(nil, "HIGHLIGHT")
    over:SetAllPoints()
    T.Texture(over, c.teal, 0.14)
    b:SetScript("OnClick", click)
    apply(b, "CloseButton")
    return b
end

-- The two anchors follow the native thumb during drag, wheel and keyboard input.
function T.Slider(slider)
    local bar = slider.RekiliTrack
    if not bar then
        bar = slider:CreateTexture(nil, "BACKGROUND")
        bar:SetHeight(3)
        bar:SetPoint("LEFT")
        bar:SetPoint("RIGHT")
        T.Texture(bar, c.edge)
        local thumb = slider:CreateTexture(nil, "OVERLAY")
        thumb:SetSize(9, 13)
        T.Texture(thumb, c.teal)
        local fill = slider:CreateTexture(nil, "BORDER")
        fill:SetPoint("TOPLEFT", bar)
        fill:SetPoint("BOTTOMRIGHT", thumb, "CENTER", 0, -1.5)
        T.Texture(fill, c.teal, 0.8)
        slider.RekiliTrack, slider.RekiliFill, slider.RekiliThumb = bar, fill, thumb
    end
    slider:SetThumbTexture(slider.RekiliThumb)
    slider.RekiliThumb:Show()
    slider.RekiliFill:Show()
    bar:Show()
end

local function set(color, r, g, b)
    color[1], color[2], color[3] = r, g, b
end

local function refresh()
    local skin = T.skin
    local r, g, b = 0.047, 0.824, 0.616
    if skin.GetAccentColor then r, g, b = skin.GetAccentColor() end
    set(c.teal, r, g, b)
    set(c.bronze, r, g, b)
    set(c.focus, r, g, b)
    set(c.selected, 0.07 + r * 0.17, 0.07 + g * 0.17, 0.07 + b * 0.17)
    if skin.GetPanelColor then
        local pr, pg, pb, opacity = skin.GetPanelColor()
        set(c.control, pr, pg, pb)
        set(c.card, pr, pg, pb)
        c.control.alpha = opacity
    end
    set(c.base, 0.09, 0.09, 0.09)
    -- Keep the player's chosen window background visible under the work area.
    set(c.work, 0.018, 0.018, 0.018)
    c.work.alpha, c.soft.alpha, c.card.alpha = 0.46, 0.32, 0.80
    set(c.edge, 0.23, 0.23, 0.23)
    set(c.soft, 0.16, 0.16, 0.16)
    set(c.divider, 0.22, 0.22, 0.22)
    set(c.hover, 0.15, 0.15, 0.15)
    set(c.text, 0.97, 0.97, 0.97)
    set(c.muted, 0.72, 0.72, 0.72)
    local oldFace, oldFlags = face, flags
    if skin.GetFont then face, flags = skin.GetFont() end
    local fontsChanged = face ~= oldFace or flags ~= oldFlags
    for region, entry in pairs(bindings) do
        if fontsChanged and entry.role then font(region, entry.role, entry.size) end
        if entry.color then region:SetTextColor(unpack(entry.color)) end
        if entry.vertex then region:SetVertexColor(unpack(entry.vertex)) end
        if entry.texture then T.Texture(region, entry.texture, entry.alpha) end
    end
    if fontsChanged then K.RelayoutAll() end
end

local function activate(skin)
    if T.skin or type(skin) ~= "table" then return end
    T.skin = skin
    refresh()
    for frame, kind in pairs(pending) do apply(frame, kind) end
    pending = nil
    if skin.OnLooksChanged then skin.OnLooksChanged(refresh) end
end

-- This API has its own enable switch. A registered HUD plugin alone is
-- neither necessary nor sufficient permission to skin third-party windows.
local registered
function T.RegisterSkin(api)
    if registered or type(api) ~= "table" or type(api.RegisterSkin) ~= "function" then return end
    local ok, result = pcall(api.RegisterSkin, addon, activate)
    registered = ok and result ~= false
    if not ok then Rekili:Error("EllesmereUI: %s", tostring(result)) end
end
