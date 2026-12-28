// Run from the pinned WoWSims Forever checkout with -tags=with_db.
package main

import (
	"encoding/json"
	"fmt"
	"os"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"google.golang.org/protobuf/encoding/protojson"
)

func main() {
	sim.RegisterAll()
	type actions struct{ Spells, Items []int32 }
	books := make(map[string]actions)
	for _, file := range os.Args[1:] {
		input, err := os.ReadFile(file)
		if err != nil {
			panic(err)
		}
		req := new(proto.RaidSimRequest)
		if err := protojson.Unmarshal(input, req); err != nil {
			panic(err)
		}
		stats := core.ComputeStats(&proto.ComputeStatsRequest{Raid: req.Raid, Encounter: req.Encounter})
		if stats.ErrorResult != "" {
			panic(fmt.Sprintf("%s: %s", file, stats.ErrorResult))
		}
		player := stats.RaidStats.Parties[0].Players[0]
		name := req.Raid.Parties[0].Players[0].Name
		var book actions
		for _, spell := range player.Metadata.Spells {
			if id := spell.Id.GetSpellId(); spell.IsCastable && id != 0 {
				book.Spells = append(book.Spells, id)
			} else if item := spell.Id.GetItemId(); spell.IsCastable && item != 0 {
				book.Items = append(book.Items, item)
			}
		}
		books[name] = book
	}
	if err := json.NewEncoder(os.Stdout).Encode(books); err != nil {
		panic(err)
	}
}
