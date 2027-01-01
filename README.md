# Project Overide

Off-road festival racer built in Godot 4.6 (typed GDScript, Jolt Physics, fixed-step simulation). It runs in the browser on computers and phones.

- **World Tour:** seven events in six countries. A map shows where you are, and a plane flies the dotted red line to the next stop. Finish in the top three to move on.
- **Quick Race:** any of the seven tracks against five rivals at three skill levels.
- **Play Online:** up to six drivers in a room. Send friends the invite link or the four-letter code, or use Quick Match to race strangers. Bots fill empty seats.
- **Split Screen:** two players on one device, racing or in a stunt battle, on one keyboard or with gamepads.
- **Stunts:** three stunt parks against the clock, with bronze, silver and gold medals.
- **Nine vehicle classes:** bike, ATV, Baja bug, buggy, rally car, race truck, mudplugger, monster truck and big rig, each with its own weight, grip and springs. Heavy ones drive over light ones and flatten them, and every race mixes them.
- **Junk cars:** rows of rusty wrecks stand beside the racing line on all seven race tracks. Race trucks and heavier crush them, and each crunch cools the engine by 4 %. Lighter vehicles must go round until someone has flattened them.
- **Garage:** all nine vehicles, ten paints, plus any car model uploaded to `assets/vehicles/`. Prize money buys six upgrades with five levels each.
- **Tracks that change:** wheels dig ruts, storms move in, fords rise and shortcuts are blasted open during a race.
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

In split screen with one keyboard, player one uses W A S D as above. Player two uses the arrow keys, `.` to drift, `/` to boost, `L` to reset and `,` and `M` to roll.

Let go in the air and the car levels itself, so pull back about three quarters of the way round a flip and release.

Keys already held when you leave a ramp do not pitch the car. Release and press again to flip.

## Upload 3D models

Put a `.glb` into [`assets/vehicles/`](assets/vehicles/README.md) or [`assets/props/`](assets/props/README.md) with GitHub's **Add file > Upload files**. The "Build web version" action rebuilds `dist/` and commits it, and Cloudflare deploys that commit.

If the action cannot push, open **Settings > Actions > General > Workflow permissions** in the repository and choose **Read and write permissions**.

## Deploy on Cloudflare

The finished web build is committed in `dist/`, so Cloudflare only uploads files.

**Workers:** create an application, import this repository, choose the `main` branch, leave the build command empty and keep the deploy command `npx wrangler deploy`. The Worker must be named `motor-storm`, or change `name` in `wrangler.jsonc` to match.

The same deploy creates the storage for accounts and the online rooms (Durable Objects, included in the free plan).

**Pages:** import the repository, choose `main`, framework preset "None", no build command, output directory `dist`. Pages serves the game but not accounts or online play.

### Accounts

`server/worker.js` answers `/api/*`. The browser stretches the password with PBKDF2 (310,000 rounds) and sends only the result, which the server salts and hashes again. Sessions last 90 days, and wrong passwords and sign-ups are rate limited. There is no email address, so a forgotten password cannot be reset.

### Online rooms

`server/rooms.js` runs one Durable Object per room and one matchmaker. Each player's own device simulates their car and sends its position 15 times a second; the room passes it on. The host's device also drives the bots, and another player takes over if the host leaves. The server decides who may change settings, start and finish, but it does not simulate the race, so it cannot stop a determined cheater. There is no chat, and strangers in Quick Match see made-up names.

To play against a local server from the editor or a desktop build, set `OVERIDE_SERVER=ws://127.0.0.1:8787`.

After changing the game, rebuild and commit `dist/`:

```bash
tools/build_web.sh
```

Two choices follow from hosting there. Cloudflare rejects files over 25 MiB and Godot's engine file is 36 MiB, so the build ships it gzipped and `web/shell.html` unpacks it in the browser. Godot cannot export C# or the Forward+ renderer to the web, so the code is GDScript and browsers use the Compatibility renderer. Desktop runs still use Forward+.

## Tune

All handling numbers are data. Nothing below needs a code change.

| File | Controls |
| --- | --- |
| `data/vehicles/rally_buggy.tres` | The reference buggy: mass, suspension, tires, engine, steering, air control, landing, heat, damage |
| `data/vehicles/classes.json` | How each vehicle class differs from the reference: size, mass, wheels, grip, strength |
| `data/rivals/lineups.json` | Which rival drives which class on each track |
| `data/surfaces/surface_library.tres` | Grip, drag, sink, heat, particles and sound per surface |
| `data/game/junk_cars.tres` | Junk cars: who can crush them, size, paint, heat reward, when fresh ones arrive |
| `data/tracks/*.json` | Route, jumps, water, rocks, gates, shortcuts, boundaries, rows of old cars under `junk`, and under `evolution` the storm, flood and blasts |
| `data/biomes/*.tres` | Sky, sun, fog, weather, plants and ground colours per region |
| `data/rivals/*.tres` | Pace, habits and looks of each rival |
| `data/career/world_tour.json` | Tour stops, points, how good the rivals are |
| `data/career/upgrades.json` | Parts, prices and what each level changes |
| `data/career/economy.json` | Prize money |
| `data/career/stunts.json` | Trick scores, medal targets and stunt events |
| `data/vfx/vfx_library.tres` | Particle looks and pool sizes |
| `data/game/*.tres` | Camera, input curves, slow motion, audio mix |

Print acceleration, braking, cornering, jump and cooling figures after a change:

```bash
godot --headless --fixed-fps 60 --script tools/handling_report.gd
```

Compare the vehicle classes, or only the ones you name:

```bash
godot --headless --fixed-fps 60 --script tools/class_report.gd -- bike monster
```

## Test

```bash
godot --headless --import
```

```bash
godot --headless --fixed-fps 60 --script tests/run_tests.gd
```

```bash
godot --headless --fixed-fps 60 --script tests/app_tests.gd
```

The first suite drives the real scene through every driving mechanic; the second covers the tour, saves, upgrades, stunts, split screen, changing tracks, uploads, touch controls and every track. Add `-- lap gap` to run only tests whose names contain those words.

The online rooms have their own checks, against a running `npx wrangler dev`:

```bash
node tests/server/rooms.mjs ws://127.0.0.1:8787
```

## How it fits together

`InputProvider` → `VehicleController` → `SuspensionSolver` / `Powertrain` / `SteeringSystem` / `AirControl` → `HeatBoostSystem` → `DamageSystem`, with `TerrainSurfaceSampler` answering what is under each wheel.

- A lap counts once a car has driven through at least half of its checkpoints, in any order, so shortcuts are fine and circling the finish line is not.
- The simulation runs 60 times a second. Rivals far from every camera are calculated 30 times a second with the same forces; `full_rate_distance` in `data/game/quality_*.tres` sets how far.
- An exploding car damages others within `explosion_radius`; `blast_damage` in the vehicle file sets how much.
- A provider returns one `InputFrame` per tick. Player, rivals and tests share it, so rivals obey the same physics and heat. There is no rubber-banding.
- Camera, HUD, audio, particles and slow motion only listen to the vehicle's signals. The simulation never reads them.
- `src/game/race_game.gd` wires up one race; `src/app/app.gd` and `src/app/pages/` run the menus and tour around it.
- A new vehicle class is a new `VehicleConfig` file. Axles are a list, and an axle with one wheel name is a motorcycle axle.
- A new track is a new JSON file.
- A row of junk cars is one line under `junk` in the track file: `near` is a point on the road, `side` the metres to its right (negative is left), `count` the number of cars. Leave about 10 m of free road beside it.

Race a whole field without a player and see times and wrecks:

```bash
godot --headless --fixed-fps 60 --script tools/race_check.gd -- amazon_mudline
```

Custom 3D models: see [docs/ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md).
