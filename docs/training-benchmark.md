# Replay archive benchmark

From the repository root, after the normal LuaJIT bootstrap, run

```sh
.lj/bin/lua -joff tools/bench_training.lua
```

The benchmark uses a headless Arcane Fire mage and the regular archive and learning modules. It feeds an identical synthetic RK1 ring writer twice. The first run writes only the 24,000-slot ring. The second also calls the archive recorder, captures decisions and runs post-fight analysis. This isolates the incremental cost of archiving. The in-game log toggle disables both writers.

Each of three evenings contains one intentionally extreme 150-minute pull. Each pull has 30,002 events, including BEGIN and END. SHOW, SENT, START, SUCCESS and AURA repeat at 300 ms intervals with three rotating spell keys, a three-action queue, changing aura deadlines and a reused 75-byte trace. The script asserts the ring's capacity, three retained sessions, each pull's length and both endpoints. It then seeks 20,000 deterministic offsets in the oldest pull and checks that every lookup returns the preceding event within one step.

## Sample run

Darwin arm64, LuaJIT 2.1 rolling, JIT disabled. Times are process CPU time from one run. Garbage collection runs normally. MiB means 1,048,576 bytes.

| Measurement | Ring alone | Ring and archive |
| --- | ---: | ---: |
| CPU time, excluding deferred analysis | 0.081 s | 0.215 s |
| Mean CPU time per event outside END | 0.897 µs | 2.392 µs |
| CPU time for all three END boundaries | <0.001 s | <0.001 s |
| Retained Lua heap including ring after collection | 4.02 MiB | 19.54 MiB |

The archive added about 1.50 µs per synthetic write and 15.52 MiB of retained heap. Binary search and reconstruction of a selected point took 10.52 µs per lookup on average. A whitespace-free Lua literal with explicit table keys for the archive alone measured 10.25 MiB. The tool counts bytes recursively including quoted strings, key delimiters and commas. SavedVariables on a real client may have different overhead.

The initial synchronous implementation spent about 220 ms at the end of one extreme pull. The coach now processes at most 96 events per slice and suspends the work during combat. The harness explicitly drained 939 slices in 0.576 s, averaging 0.614 ms per slice. The UI schedules a slice on each out-of-combat update. A short attempt with fewer than 96 events completes immediately.

The benchmark excludes live API reads for building RK1, APL evaluation, trace construction, UI rendering, disk writes and client startup. The cadence and spell mix are synthetic. Saved size and heap usage depend on queue churn, distinct traces, class, number of fights and favorite clips. This run contains no favorites. It provides a reproducible comparison, not a frame-time guarantee or a fixed storage limit.
