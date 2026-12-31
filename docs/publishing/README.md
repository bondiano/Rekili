# Publishing Rekili

Rekili derives from Hekili Forever, based on the original work by Hekili (https://github.com/Hekili/hekili). Defzach published Hekili Forever with the original author's explicit permission. The GPL licence and the third-party notices ship in the core folder.

Pushes to `forever` on [bondiano/Rekili](https://github.com/bondiano/Rekili) run the checks and build the `Rekili` artifact. For a release, run `make check`, `make package-check` and `make test-wow-ui-sim`. Attach the tested `Rekili-*.zip` archive to a [GitHub release](https://github.com/bondiano/Rekili/releases) for that commit. The two source archives GitHub creates automatically contain the development tree.

The installable archive must contain the core, Shared, all nine classes and Jasnah Mage as sibling directories. Keep the saved-variable name `RekiliDB`, the class dependency names and the format version in sync with the shipped code.

Use a clean checkout of the tagged commit. On the development Mac, run `REKILI_CPU_SCALE=1.4 make check` with the [LuaJIT calibration](../../tests/Forever/helpers/pack_gate.lua#L2701). Run the [library checks](../../DEVELOPMENT.md#7-conventions-and-releases) and retain their output with the ZIP checksum. Run the package and simulator checks after the CPU tests finish.

The public trainer uses the game client's models and tactical markers. Keep local model exports, raid textures, depth maps and preview galleries out of both the release commit and the installable ZIP. The package check rejects local graphics and missing files referenced by addon manifests.

For CurseForge, upload the same tested ZIP on the [Files tab for project 1899591](https://authors.curseforge.com/#/projects/1899591/files). Select **WoW Forever** and **1.60.1** and include the release notes. The GitHub package workflow only builds the archive. The separate [upload script](../../tools/cf_upload.py) targets this project and reads `CF_API_KEY` from the environment.

The project icon is [icon-512.png](icon-512.png). The game textures are in [src/Rekili/Textures](../../src/Rekili/Textures).
