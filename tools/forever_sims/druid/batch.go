// Feed newline-delimited RaidSimRequest values to a single registered WoWSims
// engine. Each request is decoded afresh. An external worker pool provides
// parallelism without changing the seed stream inside each measurement.
package main

import (
	"bufio"
	"fmt"
	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"google.golang.org/protobuf/encoding/protojson"
	"os"
)

func main() {
	sim.RegisterAll()
	scanner := bufio.NewScanner(os.Stdin)
	scanner.Buffer(make([]byte, 128*1024), 32<<20)
	options := protojson.MarshalOptions{EmitUnpopulated: true}
	for scanner.Scan() {
		input := new(proto.RaidSimRequest)
		if err := protojson.Unmarshal(scanner.Bytes(), input); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		result := core.RunRaidSim(input)
		output, err := options.Marshal(result)
		if err != nil {
			panic(err)
		}
		if _, err = os.Stdout.Write(append(output, '\n')); err != nil {
			panic(err)
		}
	}
	if err := scanner.Err(); err != nil {
		panic(err)
	}
}
