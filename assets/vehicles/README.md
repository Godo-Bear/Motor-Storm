# Drop car models here

Upload a `.glb` file to this folder on GitHub (**Add file > Upload files**, then **Commit changes**).
The game rebuilds itself and the car is on the live site a few minutes later.

| File name | What happens |
| --- | --- |
| `bike.glb`, `atv.glb`, `baja.glb`, `buggy.glb`, `rally.glb`, `truck.glb`, `mudplugger.glb`, `monster.glb`, `bigrig.glb` | Replaces that built-in vehicle, for you and for the rivals |
| Anything else, such as `sand_shark.glb` | Adds a new car to the garage |

Size, position and direction are worked out for you. Three things make a model fit better:

- Name the wheels with "wheel" plus front/rear, such as `wheel_front_left` (`wheel_front` on a bike). They then spin and
  steer. Without separate wheels the car still works, but its wheels stay still.
- Call the paint material something with "paint" in it, and the garage colours will apply to it.
- Keep it under 25 MB (GitHub's limit for browser uploads) and ideally under 60,000 triangles.

If the car faces the wrong way or is the wrong size, add a small text file with the same name:

`sand_shark.json`
```json
{ "title": "Sand Shark", "drives_like": "monster", "turn_deg": 180, "size": 1.1, "lift": 0.05 }
```

`drives_like` picks how a new car drives, how heavy it is and how big its wheels are: any of the names
in the table. Without it the car drives like the buggy.

Only upload models you made or have a licence to use. Full control over every node is described in
[docs/ASSET_PIPELINE.md](../../docs/ASSET_PIPELINE.md).
