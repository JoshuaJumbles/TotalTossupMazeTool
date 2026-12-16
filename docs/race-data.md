# Race data

Export → Data writes `<maze name>-data.json`: everything needed to draw each team's progress over the maze PNG. The walls are not in it; they are in the PNG.

Shortened to a few entries of each list:

```json
{
  "version": 1,
  "name": "Wizard race",
  "grid": { "width": 18, "height": 22 },
  "image": { "width": 1752, "height": 2136, "cellSize": 96, "inset": 12 },
  "stepsPerPoint": 4,
  "rooms": [{ "id": "blue-start", "x": 0, "y": 19, "width": 5, "height": 3 }],
  "routes": {
    "blue": {
      "points": 11,
      "steps": 43,
      "stops": [
        { "step": 0, "room": "blue-start", "exit": { "x": 4, "y": 21 } },
        { "step": 1, "corner": { "x": 11, "y": 21 } },
        { "step": 7, "room": "blue-room-1", "enter": { "x": 16, "y": 12 }, "exit": { "x": 16, "y": 11 } },
        { "step": 43, "room": "end", "enter": { "x": 10, "y": 9 } }
      ],
      "crossings": [{ "x": 6, "y": 8, "horizontal": true, "onTop": false }]
    }
  }
}
```

- **Positions** are grid cells, counted from 0 at the top left. The centre of a cell in the PNG is `inset + (x + 0.5) * cellSize` pixels across, and the same down with `y`.
- **Stops** run from step 0 at the Start to the last step at the End, one per step. A stop is either a `corner` or a `room`. Between stops the path is a straight line, from one corner or room `exit` to the next corner or room `enter`.
- **Points**: point `n` ends at step `n * stepsPerPoint`, or at the End if that comes first. The last point can be short.
- **Room ids** are numbered in the order the team reaches them: `blue-room-1`, `blue-room-2`. A shared End is `end`; separate ones are `blue-end` and `red-end`. Rooms that aren't on a finished path are left out.
- **Crossings** are straight passes through a crossover. `onTop` is false when the path goes under the bridge and should be hidden there.
- **Unfinished paths** are left out of `routes`, so a one-team maze has one route.
