# Vehicle model pipeline

For a quick upload, just follow [assets/vehicles/README.md](../assets/vehicles/README.md): size, direction and wheels are worked out automatically. This page is for full control. A model that contains a node called `ChassisMesh` is used exactly as built.

Name the nodes as below and a model drops in without code. `VehicleAssetAdapter` fills anything missing with fallback art or config values, so partial models work.

```text
VehicleRoot
├── ChassisMesh              required   body; child meshes are included
├── CollisionHull            optional   simple mesh, used as one convex shape
├── Wheel_FL  Wheel_FR       required   pivot at the wheel centre
├── Wheel_RL  Wheel_RR       required
├── Socket_Exhaust_L / _R    optional   boost flames
├── Socket_Engine_Heat       optional   steam, smoke, explosion origin
├── Socket_Camera_Chase      optional   camera anchor
├── Socket_Driver            optional   driver rig
└── Part_<Anything>          optional   panels that tear off, e.g. Part_Hood
```

## Model setup

- **Units:** metres, with scale applied.
- **Direction:** the nose points along Godot's -Z. In Blender that is +Y with the default glTF export. If the model faces the other way, set `model_yaw_offset_deg = 180`.
- **Origin:** centred between the wheels, at the height the vehicle's origin has when parked (0.69 m above the ground for the buggy).
- **Wheels:** separate objects whose axle runs along X. Do not put them under `ChassisMesh`.
- **Buggy dimensions:** wheelbase 2.80 m, track 1.88 m front and 1.92 m rear, wheel radius 0.47 m. For the other classes, use the `mount` and `wheel_radius` values in `data/vehicles/classes.json`. A bike has `Wheel_F` and `Wheel_R`; the big rig adds `Wheel_ML` and `Wheel_MR`.
- **Parts:** panels come off in the order they appear in the file.

## Install

1. Export a `.glb` and put it in `assets/vehicles/`.
2. Check it:

   ```bash
   godot --headless --import
   ```

   ```bash
   godot --headless --script tools/check_model.gd -- res://assets/vehicles/my_buggy.glb
   ```

3. The file name decides which car it is: a class id from `data/vehicles/classes.json`, such as `buggy` or `monster`, replaces that body, and any other name adds a car to the garage. `drives_like` in a `.json` of the same name picks how the new car drives.
4. To take wheel positions from the model, turn on **Use Model Wheel Pivots**. Wheel radius always comes from the axle data.
5. Run `tools/build_web.sh` and commit `dist/`. Pushing to `main` on GitHub does this for you. Packs over 24 MiB are split automatically for Cloudflare.

## Static props

Props need no adapter. Give the `StaticBody3D` a metadata entry `surface_type` with a surface id such as `rock` or `concrete` so tires, dust and sound respond correctly.

## Sounds

Replace any file in `assets/audio/` with a `.wav` of the same name. Loops must be seamless, and the engine loops should be recorded at the RPM values listed in `data/game/audio_library.tres`.
