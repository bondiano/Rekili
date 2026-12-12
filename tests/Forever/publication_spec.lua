-- tests/Forever/publication_spec.lua (publication plan, docs/superpowers/plans/2026-10-18-publication.md):
-- the offline publication rules: the GPLv3 LICENSE ships, no user-facing link to the old project survives,
-- the TOCs carry the fork's name/author/credit, .pkgmeta packs the seven src/ folders, and CHANGELOG.md exists.

local function read(path)
    local f = assert(io.open(path, "rb"), path)
    local s = f:read("*a")
    f:close()
    return s
end

local function tracked(...)
    local p = assert(io.popen("git ls-files -- " .. table.concat({ ... }, " ")))
    local out = {}
    for line in p:lines() do
        out[#out + 1] = line
    end
    p:close()
    return out
end

local TOCS = {
    "src/Rekili/Rekili.toc",
    "src/Rekili_Shared/Rekili_Shared.toc",
    "src/Rekili_Druid/Rekili_Druid.toc",
    "src/Rekili_Warrior/Rekili_Warrior.toc",
    "src/Rekili_Rogue/Rekili_Rogue.toc",
    "src/Rekili_Paladin/Rekili_Paladin.toc",
    "src/Rekili_Shaman/Rekili_Shaman.toc",
    "src/Rekili_Hunter/Rekili_Hunter.toc",
    "src/Rekili_Mage/Rekili_Mage.toc",
    "src/Rekili_Priest/Rekili_Priest.toc",
    "src/Rekili_Warlock/Rekili_Warlock.toc",
    "src/Rekili_JasnahMage/Rekili_JasnahMage.toc",
}

local function field(toc, key)
    key = key:gsub("%-", "%%-") -- keys like X-Website are matched literally
    return read(toc):match("\n## " .. key .. ": ([^\r\n]*)") or read(toc):match("^## " .. key .. ": ([^\r\n]*)")
end

describe("licence", function()
    it("ships the full GPLv3 text at the root and in src/Rekili, byte-identical", function()
        local root = read("LICENSE")
        assert.truthy(root:find("GNU GENERAL PUBLIC LICENSE", 1, true))
        assert.truthy(root:find("Version 3, 29 June 2007", 1, true))
        assert.truthy(root:find("END OF TERMS AND CONDITIONS", 1, true))
        assert.are.equal(root, read("src/Rekili/LICENSE"))
    end)

    it("ships wowsims/forever's MIT notice in src/Rekili for the translated (wowsims.com) priorities", function()
        local mit = read("src/Rekili/LICENSE-wowsims.txt")
        assert.truthy(mit:find("Copyright (c) 2022 wowsims team", 1, true))
        assert.truthy(mit:find("The above copyright notice and this permission notice shall be included", 1, true))
        local credits = read("src/Rekili/Libs/CREDITS.md")
        assert.truthy(credits:find("LICENSE-wowsims.txt", 1, true))
        assert.truthy(credits:find("https://github.com/wowsims/forever", 1, true))
    end)

    it("states the modification notice in the core's header", function()
        local head = read("src/Rekili/Rekili.lua"):sub(1, 1200)
        assert.truthy(head:find("based on the original work by Hekili", 1, true))
        assert.truthy(head:find("Modified for WoW Forever by defzach", 1, true))
        assert.truthy(head:find("GNU General Public License", 1, true))
    end)
end)

-- lowercase patterns; a hit is "path:line: text"
local FORBIDDEN = {
    "discord",
    "wowinterface",
    "patreon",
    "paypal",
    "ko%-fi",
    "curseforge%.com/wow/addons/hekili$",
    "curseforge%.com/wow/addons/hekili[^%-]",
    "hekili#0001",
}
local ALLOW = {
    ["src/Rekili/Engine/Sim/Targets.lua"] = "github%.com/hekili/hekili/issues/4845",
    ["README.md"] = "discord%.gg/jac6w4pkur", -- the fork's own server, not the old project's
    ["docs/publishing/README.md"] = "discord", -- the fork's own release channel and webhook (Cutting a release)
}

local function scan(files, upstream)
    local hits = {}
    for _, path in ipairs(files) do
        if not path:find("/Libs/", 1, true) then
            local n = 0
            for line in (read(path) .. "\n"):gmatch("([^\n]*)\n") do
                n = n + 1
                local l = line:lower()
                if ALLOW[path] and l:find(ALLOW[path]) then
                    l = ""
                end
                for _, pat in ipairs(FORBIDDEN) do
                    if l:find(pat) then
                        hits[#hits + 1] = path .. ":" .. n .. ": " .. line
                    end
                end
                if l:find(upstream) then
                    hits[#hits + 1] = path .. ":" .. n .. ": " .. line
                end
            end
        end
    end
    return hits
end

describe("upstream links", function()
    it("has none in shipped files (src/: no github.com/Hekili at all)", function()
        local files = tracked("'src/*.lua'", "'src/*.toc'", "'src/*.xml'")
        assert.is_true(#files > 50)
        assert.are.same({}, scan(files, "github%.com/hekili"))
    end)

    it("has only the bare upstream repo link in issue templates and the publishing record", function()
        local files = tracked("'.github/ISSUE_TEMPLATE/*'", "docs/publishing/README.md")
        assert.is_true(#files >= 4)
        assert.are.same({}, scan(files, "github%.com/hekili/hekili/"))
    end)

    it("credits and links the original in the publishing record", function()
        local s = read("docs/publishing/README.md")
        assert.truthy(s:lower():find("based on the original work by hekili", 1, true))
        assert.truthy(s:find("https://github.com/Hekili/hekili", 1, true))
        assert.truthy(s:find("explicit permission", 1, true))
    end)

    it("puts the fork notice on the General page", function()
        local s = read("src/Rekili/Options/Options.lua")
        assert.truthy(s:find("is a fork of |cFFFFD100Hekili Forever|r by defzach", 1, true))
        assert.truthy(s:find("Report problems to the Rekili project on GitHub.", 1, true))
        assert.truthy(s:find('name = "Rekili " .. Rekili.Version', 1, true))
        assert.falsy(s:find("ns.Patrons", 1, true))
    end)
end)

describe("readme", function()
    it("has no old-project link but the bare upstream repo", function()
        assert.are.same({}, scan({ "README.md" }, "github%.com/hekili/hekili/"))
        assert.falsy(read("README.md"):lower():find("wiki", 1, true))
    end)

    it("credits the original, links the fork's package and tracker, and states the licence", function()
        local s = read("README.md")
        for _, want in ipairs({
            "based on the original work by Hekili",
            "explicit permission",
            "https://github.com/Hekili/hekili",
            "https://github.com/bondiano/Rekili/issues",
            "https://github.com/bondiano/Rekili/actions/workflows/rekili-package.yml",
            "GNU General Public License version 3 or later",
            "Modified for WoW Forever by defzach",
            "Libs/CREDITS.md",
        }) do
            assert.truthy(s:find(want, 1, true), want)
        end
    end)
end)

describe("tocs", function()
    it("name the fork, its author and the original in every TOC", function()
        for i, toc in ipairs(TOCS) do
            local module = toc:match("^src/Rekili_(%a+)/")
            local companion = module == "JasnahMage"
            assert.are.equal(companion and "bondiano" or "bondiano, defzach", field(toc, "Author"), toc)
            if not companion then
                assert.truthy(field(toc, "Notes"):lower():find("based on the original work by hekili", 1, true), toc)
            end
            local texture = module or "Rekili"
            if module and module ~= "Shared" and not companion then
                texture = module:upper()
            end
            assert.are.equal("Interface\\AddOns\\Rekili\\Textures\\" .. texture, field(toc, "IconTexture"), toc)
            local header = read("src/Rekili/Textures/" .. texture .. ".tga")
            assert.are.equal(2, header:byte(3), texture)
            assert.are.equal(32, header:byte(17), texture)
            assert.is_nil(field(toc, "X-Curse-Project-ID"), toc)
            if i > 1 then
                assert.truthy(field(toc, "Title"):find("^Rekili"), toc)
                assert.are.equal("https://github.com/bondiano/Rekili", field(toc, "X-Website"), toc)
            end
        end
        assert.are.equal("Rekili", field(TOCS[1], "Title"))
        assert.are.equal("https://github.com/bondiano/Rekili", field(TOCS[1], "X-Website"))
        assert.are.equal("Rekili - Shared", field(TOCS[2], "Title"))
        assert.truthy(io.open("src/Rekili/Textures/Rekili.tga"))
    end)

    it("uses independent settings, module groups and dependencies", function()
        assert.are.equal("RekiliDB", field(TOCS[1], "SavedVariables"))
        for i = 2, 4 do
            assert.truthy(field(TOCS[i], "Dependencies"):find("^Rekili"), TOCS[i])
            assert.are.equal("Rekili", field(TOCS[i], "Group"), TOCS[i])
            assert.truthy(field(TOCS[i], "X-Rekili-ContentAPI"), TOCS[i])
        end
    end)
    it("stamp the core and class versions and preserve Jasnah Mage’s own version", function()
        for _, toc in ipairs(TOCS) do
            if toc:find("_JasnahMage/", 1, true) then
                assert.matches("^%d+%.%d+%.%d+$", field(toc, "Version"), toc)
            else
                assert.are.equal("@project-version@", field(toc, "Version"), toc)
            end
        end
    end)
end)

describe("pkgmeta", function()
    it("moves all twelve src/ folders to the zip root and ignores the dev tree", function()
        local s = read(".pkgmeta")
        assert.truthy(s:find("\npackage%-as: Rekili\n") or s:find("^package%-as: Rekili\n"))
        for _, a in ipairs({
            "Rekili",
            "Rekili_Shared",
            "Rekili_Druid",
            "Rekili_Warrior",
            "Rekili_Rogue",
            "Rekili_Paladin",
            "Rekili_Shaman",
            "Rekili_Hunter",
            "Rekili_Mage",
            "Rekili_Priest",
            "Rekili_Warlock",
            "Rekili_JasnahMage",
        }) do
            assert.truthy(s:find("\n    Rekili/src/" .. a .. ": " .. a .. "\n", 1, true), a)
        end
        for _, p in ipairs({
            "tests",
            "tools",
            "docs",
            "scripts",
            ".superpowers",
            ".github",
        }) do
            assert.truthy(s:find("\n    - " .. p .. "\n", 1, true), p)
        end
        assert.falsy(s:find("LICENSE", 1, true)) -- never ignored
        assert.falsy(s:find("externals", 1, true)) -- libraries are vendored
        -- a generated changelog would ship as Rekili/CHANGELOG.md; the tracked one is ignored for copying
        assert.truthy(s:find("\nmanual-changelog:\n    filename: CHANGELOG.md\n", 1, true))
    end)
end)

describe("changelog", function()
    it("is tracked and opens with the Unreleased heading", function()
        assert.are.same({ "CHANGELOG.md" }, tracked("CHANGELOG.md"))
        assert.truthy(read("CHANGELOG.md"):find("^# Rekili changelog\n\n## Unreleased\n"))
    end)
end)
