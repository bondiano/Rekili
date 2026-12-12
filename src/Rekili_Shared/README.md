Rekili's Forever content, as separate addons beside the core (`src/Rekili/`): this one, `Rekili_Shared` (the shared
auras, consumables and items, and the race packs; always loaded after the core), and one load-on-demand class pack per
class, `src/Rekili_<Class>/` (the core's `Engine/Content.lua` loads the player's at login). Content reaches the
engine only through the public `Rekili` object: the registration API, `Rekili.State`, `Rekili.Class` and
`Rekili.Client` (the game client), plus the belief's `knownRank`, `stat`, `swingBase` and `healthMax` in its functions'
environments (`tests/boundary_spec.lua` checks it). See `docs/dev/layout.md`.
