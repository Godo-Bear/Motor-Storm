# Project Overide

Off-road festival racer built in Godot 4.6 (typed GDScript, Jolt Physics, fixed-step simulation). It runs in the browser on computers and phones.

- **World Tour:** seven events in six countries. A map shows where you are, and a plane flies the dotted red line to the next stop. Finish in the top three to move on.
- **Quick Race:** any of the seven tracks against five rivals at three skill levels.
- **Garage:** four bodies, ten paints, plus any car model uploaded to `assets/vehicles/`.
- **Driving School:** a two-minute tutorial.
- **Accounts:** username and password, so progress follows the player between devices.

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
| Pause | Esc or P | Start |

On a phone, steer with the left thumb and use the pedals on the right. In the air, push the stick up or down to pitch.

Keys already held when you leave a ramp do not pitch the car. Release and press again to flip.

## Upload 3D models

Put a `.glb` into [`assets/vehicles/`](assets/vehicles/README.md) or [`assets/props/`](assets/props/README.md) with GitHub's **Add file > Upload files**. The "Build web version" action rebuilds `dist/` and commits it, and Cloudflare deploys that commit.

If the action cannot push, open **Settings > Actions > General > Workflow permissions** in the repository and choose **Read and write permissions**.

## Deploy on Cloudflare

The finished web build is committed in `dist/`, so Cloudflare only uploads files.

**Workers:** create an application, import this repository, choose the `main` branch, leave the build command empty and keep the deploy command `npx wrangler deploy`. The Worker must be named `motor-storm`, or change `name` in `wrangler.jsonc` to match.

The same deploy creates the account storage (a Durable Object, included in the free plan).

**Pages:** import the repository, choose `main`, framework preset "None", no build command, output directory `dist`. Pages serves the game but not the accounts, so progress then stays on each device.

### Accounts

`server/worker.js` answers `/api/*`. The browser stretches the password with PBKDF2 (310,000 rounds) and sends only the result, which the server salts and hashes again. Sessions last 90 days, and wrong passwords and sign-ups are rate limited. There is no email address, so a forgotten password cannot be reset.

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
| `data/tracks/*.json` | Route, jumps, water, rocks, gates, shortcuts, boundaries |
| `data/biomes/*.tres` | Sky, sun, fog, weather, plants and ground colours per region |
| `data/rivals/*.tres` | Pace, habits and looks of each rival |
| `data/career/world_tour.json` | Tour stops, points, how good the rivals are |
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

```bash
godot --headless --fixed-fps 120 --script tests/app_tests.gd
```

The first suite drives the real scene through every driving mechanic; the second covers the tour, saves, uploads, touch controls and every track. Add `-- lap gap` to run only tests whose names contain those words.

## How it fits together

`InputProvider` → `VehicleController` → `SuspensionSolver` / `Powertrain` / `SteeringSystem` / `AirControl` → `HeatBoostSystem` → `DamageSystem`, with `TerrainSurfaceSampler` answering what is under each wheel.

- A provider returns one `InputFrame` per tick. Player, rivals and tests share it, so rivals obey the same physics and heat. There is no rubber-banding.
- Camera, HUD, audio, particles and slow motion only listen to the vehicle's signals. The simulation never reads them.
- `src/game/race_game.gd` wires up one race; `src/app/app.gd` runs the menus and tour around it.
- A new vehicle class is a new `VehicleConfig` file. Axles are a list, and an axle with one wheel name is a motorcycle axle.
- A new track is a new JSON file.

Race a whole field without a player and see times and wrecks:

```bash
godot --headless --fixed-fps 120 --script tools/race_check.gd -- amazon_mudline
```

Custom 3D models: see [docs/ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md).
