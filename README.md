# Project Overide

Off-road festival racer built in Godot 4.6 (typed GDScript, Jolt Physics, 120 Hz fixed step). Milestone 1 is one playable buggy on one open test track.

## Play

Open the folder in Godot 4.6.3 and press F5, or serve the browser build in `dist/`:

```bash
npx wrangler dev
```

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Throttle / brake, reverse | W / S or Up / Down | Right / left trigger |
| Steer, air yaw | A / D or Left / Right | Left stick |
| Air pitch | S = nose up, W = nose down | Left stick |
| Air roll | Q / E | Right stick |
| Handbrake | Space | A |
| Boost | Shift | RB |
| Respawn | R | Y |
| Telemetry overlay | T or F3 | Back |
| Mute | M | |
| Start / race again | Enter or click | Start |

Keys already held when you leave a ramp do not pitch the car. Release and press again to flip.

## Deploy on Cloudflare

The finished web build is committed in `dist/`, so Cloudflare only uploads files.

**Workers:** create an application, import this repository, choose the `main` branch, leave the build command empty and keep the deploy command `npx wrangler deploy`. The Worker must be named `motor-storm`, or change `name` in `wrangler.jsonc` to match.

**Pages:** import the repository, choose `main`, framework preset "None", no build command, output directory `dist`.

After changing the game, rebuild and commit `dist/`:

```bash
tools/build_web.sh
```

Two choices follow from hosting there. Cloudflare rejects files over 25 MiB and Godot's engine file is 36 MiB, so the build ships it gzipped and `web/shell.html` unpacks it in the browser. Godot cannot export C# or the Forward+ renderer to the web, so the code is GDScript and browsers use the Compatibility renderer. Desktop runs still use Forward+.

## Tune

All handling numbers are data. Nothing below needs a code change.

| File | Controls |
| --- | --- |
| `data/vehicles/rally_buggy.tres` | Mass, suspension, tires, engine, steering, air control, landing, heat, damage |
| `data/surfaces/surface_library.tres` | Grip, drag, sink, heat, particles and sound per surface |
| `data/tracks/milestone1.json` | Route, jump, river, mud, rocks, gates, boundaries |
| `data/vfx/vfx_library.tres` | Particle looks and pool sizes |
| `data/game/*.tres` | Camera, input curves, slow motion, audio mix |

Print acceleration, braking, cornering, jump and cooling figures after a change:

```bash
godot --headless --fixed-fps 120 --script tools/handling_report.gd
```

## Test

```bash
godot --headless --import
```

```bash
godot --headless --fixed-fps 120 --script tests/run_tests.gd
```

The suite drives the real scene through every Milestone 1 mechanic. Add `-- lap gap` to run only tests whose names contain those words.

## How it fits together

`InputProvider` → `VehicleController` → `SuspensionSolver` / `Powertrain` / `SteeringSystem` / `AirControl` → `HeatBoostSystem` → `DamageSystem`, with `TerrainSurfaceSampler` answering what is under each wheel.

- A provider returns one `InputFrame` per tick. Player, demo driver and tests already share it; AI and network peers will too.
- Camera, HUD, audio, particles and slow motion only listen to the vehicle's signals. The simulation never reads them.
- `src/game/milestone1_game.gd` is the only place where these parts are wired together.
- A new vehicle class is a new `VehicleConfig` file. Axles are a list, and an axle with one wheel name is a motorcycle axle.
- A new track is a new JSON file.

Custom 3D models: see [docs/ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md).
