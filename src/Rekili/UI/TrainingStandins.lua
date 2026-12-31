-- Local projections of the supplied models for summons and pending NPCs.
-- The live ModelScene always draws above this layer. No player lookalikes.
local _, ns = ...
local S = {}
ns.TrainingStandins = S
local min, max, sin, cos = math.min, math.max, math.sin, math.cos
local root = "Interface\\AddOns\\Rekili\\Media\\Raids\\"
local commanders = { "vaelorian", "basaltus", "astraea" }
local squads = { "archer", "sapling", "dryad" }
local forms = { "tlizard", "spider", "raven", "wildform" }
local partners = {
    [3489] = { "arrax" },
    [3485] = { "darlissa" },
    [3342] = { "aelandra", "sylandris" },
    [3347] = { "starsong", "sendariel", "baelin" },
}
local leads = { [3344] = "aod", [3340] = "syl", [3346] = "kathris", [3347] = "mave" }

local function create(a)
    local frame = ns.Facade.CreateFrame("Frame", nil, a.frame)
    frame:SetAllPoints(a.frame)
    frame:EnableMouse(false)
    local level = a.frame:GetFrameLevel()
    if type(level) == "number" then
        frame:SetFrameLevel(level + 2)
    end
    return { frame = frame, pool = {}, used = 0 }
end

local function trim(p)
    for i = p.used + 1, p.previous do
        p.pool[i].image:Hide()
    end
    p.previous = p.used
end

function S.Reset(a)
    local p = a.standins
    if p then
        p.used = 0
        trim(p)
        p.frame:Hide()
    end
end

-- Bounds are expressed as exclusive right/bottom pixels in a 256px source.
-- Allocate at most one region per visible actor and reuse across encounters.
local function put(p, model, x, y, h, limit, layer, id)
    id = id or p.id
    local entry = ns.TrainingTerrain[id]
    local rect = entry and entry.models[model]
    if not rect or not x or not y or not h then
        return false
    end
    local slot = p.pool[p.used + 1]
    if not slot then
        slot = { image = p.frame:CreateTexture(nil, "ARTWORK") }
        p.pool[p.used + 1] = slot
    end
    local image = slot.image
    if slot.rect ~= rect then
        if not image:SetTexture(root .. id .. "-" .. model .. ".tga") then
            image:Hide()
            slot.rect = nil
            return false
        end
        image:SetTexCoord(rect[1] / 256, rect[3] / 256, rect[2] / 256, rect[4] / 256)
        slot.rect, slot.aspect = rect, (rect[3] - rect[1]) / (rect[4] - rect[2])
    end
    layer = layer or 0
    if slot.layer ~= layer then
        image:SetDrawLayer("ARTWORK", layer)
        slot.layer = layer
    end
    h = min(h, 167, limit / slot.aspect)
    local w = h * slot.aspect
    x = max(4 + w / 2, min(712 - w / 2, x))
    y = max(24 + h, min(191, y))
    if slot.x ~= x or slot.y ~= y or slot.w ~= w or slot.h ~= h then
        ns.TrainingBoard.center(image, p.frame, x, y - h / 2, w, h)
        slot.x, slot.y, slot.w, slot.h = x, y, w, h
    end
    image:Show()
    p.used = p.used + 1
    return true
end

local function primary(p, page, reading, t)
    local id = p.id
    if id == 3339 then
        return commanders[(page - 1) % 3 + 1]
    elseif id == 3345 and page == (reading and 2 or 3) then
        return "kathris", p.entry.models.kathris and id or 3346
    elseif id == 3349 then
        if reading and page == 1 and t < 2.1 then
            return "valdrus"
        end
        return forms[not reading and page == 3 and 4 or page]
    elseif id == 1084 and page == 2 then
        return "onyfly"
    end
    return leads[id] or p.entry.slug
end

local function pair(p, model, dx, dy, size, width)
    put(p, model, p.x - dx, p.y + dy, size, width)
    put(p, model, p.x + dx, p.y + dy, size, width)
end

local function summons(p, page, reading, t)
    local id, x, y = p.id, p.x, p.y
    local progress = t / 9
    local bob = 3 * sin(2 * t)
    if id == 3486 then
        put(p, "firetotem", x - 86, y + 13, 49, 39)
        put(p, "earthtotem", x + 84, y + 13, 47, 39)
        put(p, "watertotem", x - 131, y - 25, 42, 37)
        put(p, "windtotem", x + 128, y - 25, 42, 37)
        if page > 1 then
            put(p, "rumbler", x - 199, y - 22, 75, 96)
        end
    elseif id == 3489 and not reading and page == 2 then
        put(p, "gallows", x - 134, y + 30, 45, 50)
    elseif id == 3483 then
        pair(p, "tear", 117 - 27 * progress, -14 + bob, 48, 65)
        put(p, "tear", x - 44, y + 30 + bob, 38, 57)
    elseif id == 3484 then
        put(p, "crystal", x + 111, y + 14, 65, 75)
        put(p, "crystal", x - 113, y - 25, 49, 64)
    elseif id == 3487 and (reading and t > 3.78 or not reading and page == 3) then
        local advance = reading and (t - 3.78) / 5.22 or progress
        for i = 1, 4 do
            put(p, "dellynar", x + (i - 3) * 66 - 75, y - 34 + advance * 60, 75 + advance * 22, 60)
        end
    elseif id == 3490 then
        if reading and page % 2 == 0 then
            pair(p, "spirit", 100, -12 + bob, 88, 85)
        elseif page == (reading and 7 or 3) then
            put(p, "effigy", x + 108, y - 5, 107, 92)
        end
    elseif id == 3488 then
        if reading and page == 5 then
            put(p, "infernal", x - 150, y - 5, 132, 145)
            put(p, "felguard", x + 113, y + 2, 78, 93)
            put(p, "felimp", x - 79, y + 30, 40, 56)
        elseif reading and page == 4 then
            pair(p, "felhunter", 118, 7, 54, 95)
        elseif reading and page == 3 then
            put(p, "felguard", x + 110, y, 92, 102)
        elseif page == (reading and 2 or 3) then
            pair(p, "felimp", 102, 4, 58, 76)
        end
    elseif id == 3337 then
        pair(p, "treant", 126 - 29 * progress, -8, 77, 97)
    elseif id == 3344 then
        pair(p, "fungus", 107, 12, 41, 66)
    elseif id == 3339 then
        pair(p, squads[(page - 1) % 3 + 1], 102, -7, 74, 84)
    elseif id == 3340 and page > 1 then
        put(p, "stormwraith", x - 132, y - 10 + bob, 99, 150)
    elseif id == 3346 and page > 1 then
        local count = page == 2 and 5 or page == 3 and 8 or 10
        local radius = 145 - 63 * progress
        for i = 1, count do
            local angle = i * 2 * math.pi / count
            put(p, "soul", x + cos(angle) * radius, y - 35 + sin(angle) * 49 + bob, 39, 38)
        end
    elseif id == 3342 and page > 1 then
        put(p, "claw", x - 113, y + 6, 53, 95)
        put(p, "sentinel", x + 102, y - 9, 79, 74)
        put(p, "owl", x + 78, y - 88 + bob, 33, 75)
    elseif id == 3343 then
        put(p, "wind", x + 96, y - 57 + bob, 54, 117)
    elseif id == 3347 and t > 4.95 then
        put(p, "treant2", x - 212, y - 5, 95, 116)
    elseif id == 3348 and page ~= 3 then
        pair(p, "thorn03", 125, 12, 50, 93)
    elseif id == 3349 then
        if not reading and page == 2 then
            put(p, "tomb", x + 110, y + 19, 52, 65)
        elseif page >= 3 then
            pair(p, "orb", 142 - 72 * progress, -30 + bob, 39, 39)
        end
    elseif id == 1084 and page == 2 then
        pair(p, "whelp", 159 - progress * 37, 46 + bob, 46, 83)
    end
end

function S.Draw(a, s, _, targetVisible)
    local id = s.encounterID
    local entry = ns.TrainingTerrain and ns.TrainingTerrain[id]
    if not entry then
        S.Reset(a)
        return false
    end
    local p = a.standins or create(a)
    a.standins = p
    p.id, p.entry, p.x, p.y = id, entry, a.tx, a.ty
    p.previous, p.used = p.used, 0
    local m = id ~= 1084 and a.mechanics
    local reading = m and m.stage
    local page = reading or m and m.part or s.phase
    local t = a.reduced and 5 or s.stageTime or a.clock % 9
    summons(p, page, reading, t)
    local keys = partners[id]
    if keys and m then
        for i = 1, m.count - 1 do
            local peer = m.peers[i]
            if not peer.drawVisible and put(p, keys[i], peer.drawX, peer.drawY, peer.drawH, 110, 1) then
                peer.tag:Hide()
            end
        end
    end
    local placed = false
    local model, source = primary(p, page, reading, t)
    if not targetVisible or (id == 3349 and model ~= "valdrus") then
        placed = put(p, model, a.tx, a.ty, a.th, id == 1084 and 310 or 240, 2, source)
    end
    trim(p)
    p.frame:SetShown(p.used > 0)
    return placed
end
