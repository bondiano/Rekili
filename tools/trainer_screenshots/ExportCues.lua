local ns = {
    CoachText = function(_, ru)
        return ru
    end,
}
for _, n in ipairs({ "RaidDrills", "RaidDrillsBarrow", "RaidDrillsHyjal" }) do
    assert(loadfile("src/Rekili/Integrations/" .. n .. ".lua"))("Rekili", ns)
end
for _, r in ipairs(ns.RaidDrills.raids) do
    for _, b in ipairs(r.list) do
        local line = { b.id, b.name, b.title }
        for _, c in ipairs(b.cues) do
            for _, k in ipairs({ "kind", "prompt", "correct", "wrong", "why" }) do
                table.insert(line, c[k])
            end
        end
        print(table.concat(line, "\t"))
    end
end
