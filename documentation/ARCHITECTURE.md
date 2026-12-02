# How the Code Works

A guide to the Paramedic Simulator prototype for someone who can program but has not seen this project. Read this first, then the script you want to change. Every gameplay script also starts with a short summary of its own.

**Engine:** Godot 4.7, Mobile renderer, GDScript only (Xogot on iPad cannot run C# or compiled add-ons).
**State described:** after the 2026-11-27 combine of `merged-edition` (menus, ambulance, vehicles, bystanders) with the approved fixes and readability cleanup, plus the 2026-11-28 lighting and materials pass, ambulance driving with the road to the hospital, and drivable car and truck with the town loop (2026-11-28).

---

## 1. The big picture

The app opens on a **main menu** (`scenes/ui/main_menu.tscn`). START TRAINING begins the training scenario and loads `scenes/main/main.tscn`: a training floor with the player, a stretcher, two bags, the KOLE defibrillator, a training mannequin, a parked ambulance, two parked vehicles and four bystanders.

The mission: **assess the mannequin → transfer it onto the lowered stretcher → raise and wheel it to the ambulance → load it.**

| Script | Class | Job in one line |
|---|---|---|
| `scripts/game/game_state.gd` | autoload `GameState` | Saved settings, the current scenario, its objectives, and a log of what happened. |
| `scripts/game/scenario_definition.gd` | `ScenarioDefinition` | Data only: a scenario's title, briefing, objectives and the events that complete them. |
| `ui/mobile_controls.gd` | (none) | Turns touches into joystick values and button presses, and draws the on-screen controls. |
| `scripts/player/player_controller.gd` | `PlayerController` | Walks and looks. While operating the stretcher, stands at its handle and passes the joystick on. |
| `scripts/interaction/pickup_interactor.gd` | `PickupInteractor` | Knows what the player is aiming at, and carries out button presses on the next physics tick. |
| `scripts/interaction/holdable_object.gd` | `HoldableObject` | Base for anything carryable: loose, held in hand, or stuck to the stretcher pad. |
| `scripts/equipment/defibrillator.gd` | `Defibrillator` | KOLE: a holdable whose screen cracks on a hard impact, except on the pad. |
| `scripts/stretcher/stretcher_controller.gd` | `StretcherController` | The stretcher: driving, caster locks, sticky pad, LOWER/RAISE, PUSH, bumps, LOAD animation. |
| `scripts/patient/training_patient.gd` | `TrainingPatient` | The mannequin: ASSESS, then TRANSFER onto a lowered, lined-up stretcher. |
| `scripts/ambulance/ambulance_controller.gd` | `AmbulanceController` | Parked ambulance: checks the stretcher is lined up at the rear ramp, then starts LOAD. |
| `scripts/ui/main_menu.gd`, `pause_menu.gd`, `control_layout_editor.gd` | | Menu, pause overlay, and the editor for dragging the two joysticks. |
| `scripts/props/training_vehicle.gd`, `training_bystander.gd` | | Scenery built from simple shapes in code (they also draw in the editor). |

**The one rule that keeps it simple:** input flows one way.

```mermaid
flowchart LR
    T[Touch screen] --> MC[mobile_controls.gd]
    MC -- joystick and look --> P[PlayerController]
    MC -- button taps --> I[PickupInteractor]
    I -- labels and enabled state --> MC
    P -- joystick while operating --> S[StretcherController]
    I -- grab, release, push, height, locks --> S
    I -- pick up, drop, toss --> H[HoldableObject: bags, KOLE]
    I -- assess, transfer --> TP[TrainingPatient]
    I -- load --> A[AmbulanceController]
    A -- begin_ambulance_load --> S
    S -- sticks items to the pad --> H
    TP -- rides on --> S
    TP & S -- record_event --> G[GameState]
    G -- current objective --> MC
```

- The UI never moves anything itself. It only calls methods on the player and the interactor.
- The player and the interactor never read touches. They get plain numbers and requests.
- So the touch UI can be replaced (for example by the Virtual Joystick add-on) without touching gameplay.
- Gameplay scripts report what happened to `GameState.record_event()`; they never touch objectives directly.

---

## 2. Game flow, objectives and settings

```mermaid
flowchart LR
    M[Main menu] -- START TRAINING --> G[GameState.start_scenario]
    G --> W[Training scene]
    W -- PAUSE --> PM[Pause menu]
    PM -- RESUME --> W
    PM -- RESTART --> G
    PM -- MAIN MENU --> M
    M & PM -- SETTINGS / edit controls --> E[Control layout editor]
```

- **Objectives advance by event name.** `resources/scenarios/training_sandbox.tres` lists four objectives and four event names (`patient_assessed`, `patient_secured_to_stretcher`, `stretcher_raised`, `stretcher_loaded_into_ambulance`). When the event for the *current* objective is recorded, the next objective shows at the top of the status panel. Events out of order are logged but do not skip ahead.
- **Settings** (look sensitivity, volume, where the MOVE and LOOK pads sit) are saved to `user://settings.cfg`. Pad positions are stored as a share of the screen size, so they fit any iPad. `GameState.settings_changed` tells the UI to refresh.
- **Pause** uses Godot's `get_tree().paused`. The pause menu is set to keep working while paused.
- Starting `main.tscn` directly (as the QA runner does) works, but no scenario is active, so no objective shows.

---

## 3. The scene tree

```
Main (Node3D)
├── WorldEnvironment, DirectionalLight3D
├── TrainingFloor (StaticBody3D, 24 x 24 m, top at y = 0)
├── DriveWorld (Node3D, DriveWorld)                     grass, town loop, road, cones, sign, hospital; built in code
├── PickupTruck, TrainingCar (VehicleBody3D,            drivable; body and wheels built in code
│   TrainingVehicleProp → DrivableVehicle)
├── Ambulance (VehicleBody3D, AmbulanceController      at (0, 0, -7), cab facing north (-Z),
│   → DrivableVehicle,
│   group "ambulance")                                  rear ramp facing the player
│   ├── collision shapes (direct children), Body (the visible boxes, 0.3 m up)
│   ├── WheelLeftFront ... WheelRightRear (VehicleWheel3D, each with its Tire mesh)
│   ├── LoadZone (Area3D behind the ramp), CargoPose (Marker3D)
│   └── DriveCamera (Camera3D, top_level: CHASE / CAB / OVERHEAD while driving)
├── Bystander x4 (TrainingBystander)                    around the edge
├── Player (CharacterBody3D, PlayerController)          starts at (0, 0, 5)
│   ├── BodyCollision (capsule, radius 0.35, height 1.8)
│   ├── Camera3D (head height 1.55)
│   │   └── HoldPoint (Marker3D: where held items go)
│   └── Interactor (Node, PickupInteractor)
├── PrimaryBag, SecondaryBag (HoldableObject)
├── KOLEDefibrillator (Defibrillator)
├── Stretcher (RigidBody3D, StretcherController)        see section 6
├── TrainingPatient (TrainingPatient)
└── MobileControlsLayer (CanvasLayer)
    └── MobileControls (Control, mobile_controls.gd)     builds its buttons and the pause menu in code
```

Groups used to find things: `grabbable_stretcher`, `training_patient`, `ambulance`, `pickupable` (all carryable items).

---

## 3b. The paramedic avatar and the walking views

- `ParamedicAvatar` (`scripts/player/paramedic_avatar.gd`) builds the player's paramedic from boxes, in the blocky style of `art/concept/paramedic-player.png`. It is visual only (the Player's capsule does the physics) and on **render layer 2**.
- **VIEW** (top right, under PAUSE) switches the walking camera between **1ST** and **3RD** person. The player's own camera skips layer 2 in first person, so the avatar never fills the view. Third person, the stretcher view and every other camera draw it.
- Third person is an over-the-shoulder orbit: 3.6 m behind and 0.55 m right, so the crosshair stays clear. The LOOK pad turns the body and tilts the orbit.
- `PlayerController.get_hold_transform()` carries items in front of the camera (first person) or in front of the avatar's chest (third person). The interactor's aim ray starts at the camera, but reach is measured from the head, so both views reach the same distance.
- While driving, VIEW switches the vehicle cameras instead (section 8).

## 4. A frame, step by step

Godot runs two loops. `_process` runs once per drawn frame. `_physics_process` runs at a fixed 60 Hz, **before** the physics engine moves bodies. After the physics step, `_integrate_forces` runs for bodies that define it.

```mermaid
sequenceDiagram
    participant Touch
    participant UI as mobile_controls
    participant Player as PlayerController
    participant Int as PickupInteractor
    participant Str as StretcherController
    participant Phys as Physics engine
    Touch->>UI: finger down / drag / up
    UI->>Player: set_movement_input(stick) or apply_look(drag)
    UI->>Int: request_interaction() etc. (button tap)
    Note over Int: request waits for the physics tick
    Int->>Int: _physics_process: aim ray, then carry out the request
    Player->>Str: _physics_process: set_operator_input(stick) while operating
    Str->>Str: _physics_process: joystick to target velocity
    Phys->>Str: physics step moves the body
    Str->>Str: _integrate_forces: apply bumps, then wheel rules
    UI->>UI: _process: refresh button text, visibility and objective from Int and GameState
```

Why requests wait for the physics tick: a tap can arrive at any time. Doing the work inside `_physics_process` means it never fights the physics engine halfway through a step.

**What INTERACT does** depends on the moment, checked in this order: drop the held item → (operating the stretcher) LOAD it if the ambulance says it is lined up, otherwise let go → act on what is aimed at (assess or transfer the mannequin, pick up an item, grab the stretcher). The button's label always says which.

---

## 5. Carrying things: HoldableObject

Every carryable item is always in exactly one state:

```mermaid
stateDiagram-v2
    [*] --> Loose
    Loose --> Held: pick_up()
    Held --> Loose: release() (drop or toss)
    Loose --> Stuck: touches the stretcher pad
    Stuck --> Held: pick_up() (unsticks first)
```

| State | Physics | Collisions | Who moves it |
|---|---|---|---|
| Loose | normal rigid body | on | the physics engine |
| Held | frozen (kinematic) | off (layer and mask 0) | `PickupInteractor` puts it at `HoldPoint` every tick |
| Stuck | frozen (kinematic) | mask off, layer kept (so it can still be aimed at) | the item follows the stretcher every tick |

**Stuck items predict.** `_physics_process` runs before the stretcher moves. If a stuck item just copied the stretcher's position, it would be drawn a step behind (about 4 cm at full speed). So it copies where the stretcher **will** be after this step, using the stretcher's velocity.

**KOLE** adds one check in `_integrate_forces`: while touching something, if velocity changed by 3 m/s or more since the last step, it was a hard hit, so the screen cracks. Contacts on top of the stretcher pad are ignored (the pad cushions it).

The mannequin is **not** a HoldableObject. It cannot be picked up or tossed.

---

## 6. The stretcher

### Its parts

```
Stretcher (RigidBody3D, 26 kg)
├── DeckAssembly (Node3D)          moves down 0.22 m on LOWER
│   ├── Deck                       mesh only
│   └── PadArea (Area3D)           thin sensor on the pad top: things touching it stick
├── SideRail x2, Crossbar x2       chassis meshes; stay put when the deck lowers
├── CollisionDeck                  deck collider, a DIRECT child (see section 11); follows the deck
├── CollisionFloorSupport          low box under the frame
├── WheelCollision x4              wheel colliders, direct children
├── Caster x4 (Node3D)             wheel visuals that turn and widen
└── FrontLockLever, RearLockLever  animated levers
```

Sizes: deck 1.0 m wide and 2.2 m long, pad top at 0.82 m (0.60 m lowered), casters 1.6 m apart.

### How it drives

Each end has a pair of casters. A pair is **locked** (wheels held straight, still rolling) or **free** (wheels turn to follow the motion). A lock is not a brake.

| Front | Rear | How it moves |
|---|---|---|
| Free | Free | Any direction. From an end, sideways input also swings that end. |
| Locked | Free | Front axle cannot slide sideways; the rear steers, forklift style. |
| Free | Locked | Rear axle cannot slide sideways; the front steers. |
| Locked | Locked | Straight along its length only. |

The joystick is read **relative to the handle the player grabbed**: up means "toward the stretcher's center from where I stand". There are four handles: both ends and both sides.

**Two steps every physics tick:**

1. `_physics_process`: turn the joystick into a target velocity and turn rate, and ease toward them.
   - All free: `_drive_all_free()`.
   - Any locked: `_drive_with_locks()`. It drives only along the length, and with one pair locked it steers with the bicycle formula: turn rate = forward speed × tan(steer angle) ÷ 1.6 m. At the 0.6 rad maximum, the tightest turn is about 2.3 m across.
2. `_integrate_forces`: runs inside the physics step on the real velocities. It first applies any queued bump, then enforces the wheel rules:
   - Both locked: no sideways sliding and no turning.
   - One locked: sideways speed is set so the locked axle does not slide.

Because the rules are applied in step 2, they hold for everything: driving, coasting after a PUSH, and bumps from the walking player.

### Other features

| Feature | How it works | Where |
|---|---|---|
| Sticky pad | Each tick, any loose item touching `PadArea` becomes stuck, flat on the pad, keeping its landing spot and turn. Paused while the deck moves. | `_stick_holdables_to_pad()` |
| LOWER / RAISE | A 0.55 s tween moves `DeckAssembly` and `CollisionDeck` by 0.22 m. Stuck items and the mannequin move with it. Only while held and nearly stopped. **The body is frozen during the move and stays frozen while lowered**, so it cannot roll away during a transfer; PUSH shows "RAISE TO MOVE". | `toggle_height()` |
| PUSH | Lets go and adds an impulse toward 2.2 m/s in the facing direction, along the length if any pair is locked. It then coasts about 1 m. | `push_from_operator()` |
| Bumps | The walking player calls `apply_character_bump()` on contact. The impulse is queued and applied at the contact point in `_integrate_forces()`, so a hit near an end swings it. | `apply_character_bump()` |
| LOAD | Releases the operator, turns off collisions, becomes a child of the ambulance and slides to its `CargoPose` over 1.1 s. After that it cannot be grabbed. | `begin_ambulance_load()` |

---

## 7. The mannequin

```mermaid
flowchart LR
    A[On the floor] -- INTERACT: ASSESS --> B[Assessed]
    B -- stretcher lowered, stopped, lined up; INTERACT: TRANSFER --> C[Transferring, 0.45 s]
    C --> D[Secured on the stretcher]
```

- `get_transfer_hint()` returns the next step as a button label: `ASSESS PATIENT`, `BRING STRETCHER`, `LOWER STRETCHER`, `STOP STRETCHER`, `LINE UP STRETCHER`, `ALIGN STRETCHER`, or `TRANSFER PATIENT` when ready. The INTERACT button shows it; the status panel shows a longer sentence for each.
- Lined up means: mannequin within 4.0 m sideways and 1.0 m along the stretcher from its center, long axes within 25 degrees of parallel (head-first or feet-first).
- TRANSFER freezes the mannequin, makes it a child of `DeckAssembly` (so it rides along and rises with RAISE), slides it on, and adds its 18 kg to the stretcher.
- **No clinical content yet.** It will come from the maintainer's service protocols, reviewed by a qualified paramedic or instructor.

---

## 8. Vehicles and the ambulance

All three vehicles (ambulance, car, pickup truck) are `DrivableVehicle`s (`scripts/vehicles/drivable_vehicle.gd`): Godot's own `VehicleBody3D` with real wheels and suspension. The front pair steers and the rear pair drives. The ambulance (`scripts/ambulance/ambulance_controller.gd`) adds stretcher loading. The car and truck (`scripts/props/training_vehicle.gd`) build their boxes and wheels in code, and set their own weight, speed and seat positions.

The ambulance is generic and unbranded, built from boxes in `scenes/ambulance/ambulance.tscn`.

**Loading** (ChatGPT's 2026-11-28 loading fix, merged by Claude Code):
- `get_loading_hint()` speaks up as soon as any part of the stretcher's body touches `LoadZone`, the box behind the ramp. It explains what is missing: stop the ambulance, secure the mannequin, raise the deck, stop the stretcher, or turn it toward the rear.
- Ready to LOAD: in the zone, pointing at the rear within 0.35 rad (about 20 degrees) either way round, raised, stopped, mannequin secured, ambulance parked.
- When ready, both INTERACT and PUSH read **LOAD STRETCHER**.
- The stretcher animates to `CargoPose`, then **leaves the physics world** (`process_mode = DISABLED`) together with the mannequin and any bags stuck to its pad. It is then plain scenery inside the ambulance and moves exactly with it. (A frozen physics body keeps writing its own world position back every step, so it stayed behind when the ambulance drove off: BUG-2026-11-28-001.)

**Rear doors, shelves and cargo security** (Milestone 16):
- Two `AmbulanceRearDoor` hinges (`scripts/ambulance/ambulance_rear_door.gd`). Each door is **closed and latched**, **latched open** about 10° proud of the side so it is visible from behind, or **swinging** (damped, and pushed by the ambulance's braking and turning). Aim at a door and tap INTERACT: OPEN → LATCH OPEN → CLOSE. Doors start latched open; LOAD needs both latched open. Their collision panels use layer 3, which blocks the walking player but not the stretcher.
- **Cargo security (maintainer decision):** if the ambulance moves faster than 0.3 m/s with the stretcher loaded and either door not closed and latched, the stretcher slides out of the back at once and the mannequin ends up on the road (non-graphic). The ambulance is held still (`_integrate_forces`), the game pauses, and the touch UI shows **RETRY FROM THE AMBULANCE**, which puts everything back and stands the player at the rear doors. Logged as `cargo_fell_out` and `cargo_retry`.
- **Shelves** on the right wall with three slots. Items with `starts_stowed` (the two bags and KOLE in `main.tscn`) begin there. Aim at the shelves from up to 4.5 m: **TAKE <item>** empty-handed, **STOW <item>** while holding one. Stowed items are children of the ambulance and out of physics, so they ride along exactly.
- The body is 0.2 m wider (cargo walls at ±1.35 m), each rear wheel carries a second (outer) tire, and the front has a fictional **MORD** badge.

**Driving (any vehicle):**
- Get in: aim at a vehicle within 4 m and tap **DRIVE AMBULANCE / CAR / TRUCK**. The player sits in the cab (hidden, collisions off) and the vehicle's `DriveCamera` takes over.
- The **same joystick** that walks drives: up accelerates; pulled back brakes, and held back once stopped (0.35 s) reverses; sideways steers. Steering narrows from 0.55 rad when slow to 0.14 rad at top speed, so the tall body stays stable.
- `PlayerController._physics_process` passes the joystick to `DrivableVehicle.set_drive_input()` every physics tick; the vehicle turns it into `engine_force`, `brake` and `steering`. No on-screen pedals, so nothing depends on buttons that only react to the first finger or only on release.
- **VIEW** (where TOSS sits; nobody holds an item while driving) cycles **CHASE** (behind, smoothed, level), **CAB** (the driver's eye, fixed to the body) and **OVERHEAD** (high above, for finding the way). The LOOK pad orbits the chase camera, turns the driver's head in the cab, and turns the overhead view.
- Windows are opaque (cheap on the iPad), so all vehicle glass is on render layer 11, which the CAB camera skips: from inside, the windows are open.
- The status panel shows the speed, REVERSE, the vehicle, and where to go (`get_drive_hint()`).
- Get out: **STOP TO EXIT** becomes **EXIT <NAME>** below 0.8 m/s. The player appears beside the driver's door, and the parking brake holds the vehicle.
- **Forward is -Z for every vehicle** (the cab is at -Z), but Godot's vehicle engine force pushes along +Z, so forward driving uses a negative `engine_force`.
- Engine, brake and parking-brake strength scale with each vehicle's weight, so all three feel alike; the car is quickest.
- The ambulance's cargo roof and walls are 0.3 m taller to give a jumping player headroom. The player has a touch-safe JUMP button (about 0.7 m of lift) to clear the raised cargo-floor lip; the shallow ramp remains as a walkable path. Ramp collision is on layer 3, so it supports the player without snagging stretcher cargo. A rear-bay/ramp sensor prevents starting to drive or closing a rear door while the player is inside or standing on the bridge.

## 8c. The hospital handover (Milestone 16)

- Stopping in the hospital bay with the loaded stretcher records `ambulance_arrived_at_hospital` once. After 2 s ("Mission complete"), `GameState.go_to_hospital()` fades to black (the `ScreenFade` autoload, `scripts/ui/screen_fade.gd`) into `scenes/hospital/hospital_interior.tscn`. Inside the QA runner the scene doesn't change; `DriveWorld.hospital_transition_requests` counts the request instead.
- `scripts/hospital/hospital_interior.gd` builds a simple treatment bay in code, rolls a staged stretcher (physics off) in beside the bed, and moves the mannequin across (non-graphic).
- Then the **MIST handover panel**. Each row (Mechanism / medical complaint, Injuries / illness, Signs, Treatment) comes from the scenario's `handover_mist` data. Until approved content exists, every row says "Awaiting approved scenario content." CONTINUE records `handover_completed` (the scenario's last objective), then RESTART TRAINING or MAIN MENU.
- `GameState.restart_scenario()` now always loads the training lot, so RESTART works from the hospital too.

## 8h. Optional autoloads go through `Services`

`project.godot` lists four autoloads: GameState, ScreenFade, AudioManager, Session. On the iPad an older `project.godot` was once restored and lost an entry, so every script naming it failed to load (`claude_handoff/2026-11-29.md`). Now only `GameState` is named directly. Everything else goes through `scripts/game/services.gd` (`Services.play_sound()`, `Services.fade_to_scene()`, `Services.join_session()`…), which looks the autoload up safely: a missing one means no sound or no fade, not a broken game. The first QA check names any missing autoload.

## 8g. Siren, lights and traffic (Milestone 20)

- **SIREN** (top right, under VIEW) while driving the ambulance: `AmbulanceController.toggle_siren()` flashes the roof light bar red and blue (two glowing meshes with their own materials; no real-time lights) and plays the generated siren. It switches off when the driver gets out. Logged as `siren_on` and `siren_off`.
- **Traffic** (`scripts/traffic/traffic_car.gd`, spawned by `DriveWorld._build_traffic()`): four kinematic cars loop the town streets, two each way, on the right 1.75 m from the center line, at 8 m/s (29 km/h), slowing for corners.
  - They check a car-wide box ahead every physics tick and stop for anything in it: other cars, the player, a vehicle, including the ambulance's open rear. A single ray missed that, because it passed over the low cargo floor.
  - With the ambulance's siren on within 30 m, they pull to the kerb (2.8 m) and wait; when the siren is off or the ambulance is 40 m away, they carry on. Logged as `traffic_pulled_over`.
  - Kinematic means they never get pushed; a vehicle that hits one stops as against a wall (logged as a collision).
  - **They are placed on their lane before entering the world.** Added first, a car's body sat at the origin for one physics step, on top of the stretcher, and pushed the stretcher down through the floor.
- The debrief timeline shows siren use and cars pulling over.

## 8f. Instructor view (Milestone 19)

Built from `claude_suggestions/2026-11-28-spectator-and-player-two-design.md` (steps 10b.1 to 10b.4, local only):
- **INSTRUCTOR VIEW** setting (main menu and pause settings; applies at once). When on, `ui/mobile_controls.gd` adds an `InstructorView` (`scripts/spectator/instructor_view.gd`): a picture-in-picture at the top left whose `SubViewport` shares the game world and draws it a second time from a `SpectatorPawn` (`scripts/spectator/spectator_pawn.gd`).
- The spectator is invisible, has no collision and is in no gameplay group, so nothing can hit, aim at or find it. It runs while the game is paused, and stays inside the world.
- The instructor's controls are on the view: drag in the picture to look, and pads for MODE (FREE / FOLLOW STUDENT / FOLLOW STRETCHER / FOLLOW AMBULANCE), FWD, BACK, UP, DOWN and FAST (3 or 15 m/s). Each pad tracks its own finger (copied mouse events are ignored), and the student's joystick ignores touches over the view (group `touch_blocker`). The picture shrinks if needed so it never covers the student's left joystick.
- **Framework pieces for Player Two later:** `Session` autoload (`scripts/game/session.gd`) lists participants (the student; the instructor while the view is on). `GameState.record_event()` now stores an `actor` (default `"student"`). The player is in group `student_player`.
- **Cost:** the scene is drawn twice. Measured on a computer: 396 draw calls without the view, 816 with it. Keep it off for students; check the frame rate on the iPad.
- Not yet: the view on a second device over Wi-Fi (design step 10b.5, which needs an iPad network test in Xogot first), and Player Two.

## 8e. Sound, tips, accessibility and performance (Milestone 18)

- **`AudioManager` autoload** (`scripts/game/audio_manager.gd`) generates every sound at startup (no audio files): click, latch, crack, thud, a looping engine hum and a looping siren. `play(name, caption)`, `set_engine(on, speed_share)`, `set_siren(on)`. Volume follows the Master volume setting.
- **Captions:** with SOUND CAPTIONS on, sound cues show a short line under the status panel ("[door latch]", "[crash]").
- **Text size** (NORMAL / LARGE / EXTRA LARGE) scales the whole UI with the root window's `content_scale_factor` (1.0 / 1.15 / 1.3), so layouts keep their proportions; the 3D view is unaffected.
- **First-time tips** (`scripts/ui/tutorial_tips.gd`): eight steps, each advancing when the student does it. SKIP TIPS, or finishing them, turns the TIPS setting off; turn it back on to see them again.
- All three settings are in both settings screens (main menu and pause) and saved with the others in `user://settings.cfg`.
- **Mesh merging** (`scripts/visual/mesh_merger.gd`): the car, truck, bystanders, avatar and the ambulance's fixed body and shelves are combined into one mesh per material when they are built. Moving parts (wheels, doors), named parts other code uses (ambulance ramp and roof) and distance-limited props are left alone. Measured on a computer, draw calls fell 13 to 27% depending on the view (the busiest view, looking across the lot along the connector, from 632 to 461).
- `THIRD_PARTY_NOTICES.md`: no third-party assets or code are used.

## 8d. Debrief and scoring (Milestone 17)

- After the handover, `scripts/game/debrief.gd` (`Debrief.build(event_log, scenario)`) turns the session's event log into a score with reasons. The hospital screen shows it with "went well", "to improve" and a timeline. Nothing is saved (maintainer decision: session only, no names).
- **Scored, non-clinical only**, 20 points each: Equipment care (`kole_screen_cracked`), Stretcher handling (`stretcher_hard_impact`), Loading and security (`cargo_fell_out`), Driving (`vehicle_collision`, `speeding_in_town`), and Time (full marks within 12 minutes, none at 24).
- **Not scored yet** (listed as awaiting approved protocol content): Scene safety, Patient assessment, Backup requests, Handover accuracy.
- Penalties and the target time can be tuned per scenario with `scoring_criteria` keys (`kole_crack_penalty`, `stretcher_impact_penalty`, `cargo_fall_penalty`, `vehicle_collision_penalty`, `speeding_penalty`, `target_minutes`, `category_max`).
- Where the events come from: the KOLE's crack check; the stretcher's `_check_hard_impact()` (a sudden speed loss while touching something beside it; the stretcher scene has contact reporting on for this); `DrivableVehicle._check_collision()` (over 2 m/s lost in one physics tick; braking loses about 0.15); `DriveWorld._check_town_speeding()` (over 32 km/h in the town for 2 s, matching the "30" sign).

## 8b. The drive world: town, road and hospital

`scripts/world/drive_world.gd` builds everything outside the lot when the scene starts (also in the editor). The layout numbers are at the top of the script.

- **Town loop** (the layout ChatGPT designed on the iPad): four 7 m streets around the lot (North z = -28, South z = 28, West x = -36, East x = 36), a 6 m yard connector along the lot's east side (x = 14), a cross street (z = 0) from it to East Street, low kerbed sidewalks around the outside, four shops in the blocks, and cones beside the connector.
- **Junctions** are plain asphalt squares, so painted lines stop where roads meet.
- **North road** to the hospital: from the lot through North Street, north to a coned corner, then east past a HOSPITAL sign to a hospital with a canopy over a yellow ambulance bay.
- The lot's kerb paint is open on its north and east sides, where the roads leave.

- **Mission end:** stopping with the loaded stretcher while the ambulance's middle is inside the bay records `ambulance_arrived_at_hospital`, the scenario's last objective.
- **Only what you look at is drawn:** Godot skips anything outside the camera's view, but per object. So grass and road are 40 m tiles, small props stop drawing beyond 90 to 140 m, and cameras see 320 m (fog hides the edge). Measured on a computer before the town was added: about 300 draw calls looking up the road from the lot, about 150 looking the other way, and 55 to 90 out on the road. With the town: about 210 to 350 in town views, and up to about 450 looking across the lot along the connector. Most of the cost is the many small boxes in the lot's vehicles and people, not the town (merging them is a good later optimization).
- **Milestone 16b street details** are generated once by `DriveWorld._build_street_details()`: raised roadside sidewalks along the hospital route, emissive street-lamp meshes, two traffic signal assemblies, STOP/GIVE WAY/30 signs, five bins, and two generic roadside buildings. Small props are distance-limited and share `SurfaceMaterials`; lamp heads are emissive meshes only (no real-time `Light3D` nodes), and props have no per-frame scripts. The roadside buildings and sidewalk strips have simple collision; small dressing props stay non-blocking.
- Cones are light rigid bodies, so the ambulance knocks them over instead of stopping dead. Invisible walls stop anyone leaving the 200 x 200 m grass.

---

## 9. Look and lighting

The shapes are still simple boxes, cylinders and capsules. What makes them read as a real place is the lighting and the surfaces:

- **Sky and sun** (`WorldEnvironment` and `DirectionalLight3D` in `scenes/main/main.tscn`): a procedural sky that also lights and reflects on everything, a warm sun with soft shadows out to 40 m, light fog, gentle glow for lamps and screens, and ACES tone mapping.
- **Ground** (`shaders/training_ground.gdshader`): asphalt with grain and faint stains, white parking bays for the truck, ambulance and car, a yellow hatched loading box behind the ambulance ramp, and a concrete kerb at the edge. All drawn by the shader, no texture files. Its line positions are in world metres, so **if you move a vehicle in `main.tscn`, move its bay lines in the shader too.**
- **Surfaces** (`scripts/visual/surface_materials.gd`, class `SurfaceMaterials`): one recipe per kind of surface. Code-built props call these, and each material is built once and shared. Scenes saved as `.tscn` files keep their own materials set to the same numbers:

| Recipe | Roughness | Metallic | Extra | Used for |
|---|---|---|---|---|
| `paint` | 0.32 | 0 | clear coat 0.6 | vehicle and ambulance bodies |
| `glass` | 0.06 | 0.6 | | windows (opaque, so no transparency cost) |
| `metal` | 0.3 | 0.85 | | wheel hubs, stretcher frame |
| `rubber` | 0.82 | 0 | | tyres, bumpers, trim |
| `plastic` | 0.45 | 0 | | KOLE case, shoes, test pickup |
| `fabric` | 0.92 | 0 | rim 0.25 | clothing, bags |
| `skin` | 0.58 | 0 | rim 0.3 | bystanders, mannequin |
| `lamp` | 0.25 | 0 | emission | head and tail lights, KOLE screen |

- **Project settings** (`project.godot`): 4x MSAA anti-aliasing (smooth edges; cheap on iPad GPUs) and soft shadow filtering on the Mobile renderer.
- Only Mobile-renderer features are used. SSAO, SSR, SDFGI, volumetric fog and subsurface scattering are not available there, so don't add them.

---

## 10. Collision layers

| Layer | Used by |
|---|---|
| 1 | General physical world and objects: floor, vehicles, ambulance, bystanders, player, items, stretcher, mannequin body |
| 2 | Interaction areas: mannequin and rear-door aim targets |
| 3 | Player-only physical surfaces: rear-door panels and the loading ramp. The player includes this layer in its collision mask; stretcher cargo does not. |

The aim ray checks layers 1–3 and includes areas. The pad sensor has no layer of its own, and watches layer 1. The rear-bay/ramp sensor watches layer 1 to detect the player.

---

## 11. Things that will bite you

1. **A `CollisionShape3D` only works as a direct child of a physics body or `Area3D`.** Put it under a plain `Node3D` and Godot silently ignores it. This happened to the deck in November 2026. The QA test "Stretcher collision shapes are direct children of collision bodies" now catches it.
2. **Change a rigid body's velocity inside `_integrate_forces` when the physics engine must see it this step.** Changes in `_physics_process` can be overwritten by the engine's own state, which is why bumps once disappeared.
3. **`_physics_process` runs before bodies move.** Anything that follows a moving body must predict, as stuck items do.
4. **Frozen bodies move only when code moves them.** Held and stuck items, the secured mannequin, and the lowered or loaded stretcher are frozen.
5. **Reparent outside the physics step.** The mannequin's TRANSFER and the stretcher's LOAD use `call_deferred` before `reparent()`.
   - And a frozen body that is a child of a moving body does **not** follow it: it writes its own world position back every step. Take it out of physics (`process_mode = DISABLED`) as the loaded stretcher does.
6. **GDScript in Godot 4.7 is stricter than older examples online.** `:=` fails when the right side has no known type (for example `.get()` or `==` on an untyped value): write the type, `var x: bool = ...`. Lists of text join as `", ".join(list)`, not `list.join(", ")`. Both of these stopped scripts loading in November 2026.
7. **GDScript only.** No C#, no GDExtension. Borrowed add-ons must be pure GDScript with a permissive license (see `claude_suggestions/2026-11-25-open-source-borrowing.md`).
8. **`claude_suggestions/2026-11-27-suggested-code/` has a `.gdignore`** so Godot does not load the suggestion scripts. Keep it.
9. **A moved body's new position reaches the physics engine only at the start of the next physics tick**, but collision layer changes apply at once. Getting out of the ambulance therefore switches the player's collisions back on one tick later; otherwise, for one step, the player's body is still in the cab and shoves the ambulance sideways.
10. **In a `.tscn` file, a script's exported property must come after the node's `script = ...` line.** Godot drops properties set before the script exists. The equipment's `display_name` was silently lost this way.
11. **Getting out of a vehicle:** collisions come back two physics ticks after the player is moved out of the cab. Sooner, and the physics engine can still see the player in the cab and launch the vehicle; it happened when getting out by a button tap (RETRY).
12. **A new `class_name` is only known after Godot rescans the project.** Until then other scripts using it fail with "Identifier not declared". Opening the project in the editor (or Xogot) does the rescan; headless runs on a computer need `--import` first.

---

## 12. Key numbers

| What | Value | Where |
|---|---|---|
| Walking speed | 4.0 m/s | `PlayerController.move_speed` |
| Jump height | about 0.7 m | `PlayerController.jump_velocity`, `gravity` |
| Stretcher top speed | 2.2 m/s | `StretcherController.maximum_speed` |
| Stretcher steer angle | 0.6 rad | `maximum_steer_angle` |
| Stretcher turn speed cap | 1.2 rad/s | `maximum_turn_speed` |
| Reach: stretcher | 5.5 m (maintainer decision) | `PickupInteractor.stretcher_interaction_distance` |
| Reach: items and mannequin | 2.8 m | `bag_interaction_distance` |
| Toss speed | 2.8 m/s | `maximum_toss_speed` |
| KOLE crack threshold | 3.0 m/s change | `Defibrillator.crack_speed_change` |
| Joystick dead zone | 12% | `PlayerController.MOVEMENT_DEADZONE` |
| Camera transition | 0.65 s | `CAMERA_TRANSITION_TIME` |
| Default pad positions | MOVE (9%, 67%), LOOK (91%, 67%) of the screen | `GameState.DEFAULT_*_JOYSTICK_POSITION` |
| Vehicle mass | ambulance 3200 kg, truck 1900 kg, car 1400 kg | `ambulance.tscn`, `TrainingVehicleProp._set_driving_values()` |
| Car / truck top speed | 19.4 m/s (70 km/h) / 18 m/s (65 km/h) | same |
| Ambulance top speed | 16.7 m/s (60 km/h); reverse 4 m/s | `AmbulanceController.top_speed`, `reverse_top_speed` |
| Ambulance pull-away | about 6 s to 60 km/h; full brake from 60 km/h in about 2.5 s | `engine_force_max`, `brake_max` |
| Ambulance steering | 0.55 rad slow, 0.14 rad at top speed | `steer_angle_low_speed`, `steer_angle_high_speed` |
| Get out of a vehicle | below 0.8 m/s | `DrivableVehicle.EXIT_SPEED` |
| Reach: get into a vehicle | 4.0 m | `PickupInteractor.vehicle_interaction_distance` |

---

## 13. Testing

**On the iPad (Xogot):** open `tests/qa_runner.tscn` and run it. The previous Milestone 20 baseline was 117 checks (the first confirms the four autoloads are registered). The current runner adds seven rear-entry checks: jump height, direct entry without moving the parked ambulance or cycling the doors, closed-door blocking, ramp entry, cargo-bay sensing, door-close and drive interlocks, and walk-out. Run the complete suite to verify these and regressions; the new checks have not yet been executed. Results are shown and saved to `user://qa_runner_latest.txt`. Real multitouch, app switching, the menus and the feel of the controls still need hands-on testing.

**On a computer, without a window** (used for the November 2026 merges):

```
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . --script res://tests/run_qa_headless.gd --quit-after 40000
```

`tests/run_qa_headless.gd` explains why it needs an iPad-sized view and a fixed 60 fps.

---

## 14. Where to go next

- `documentation/GAME_DESIGN.md`: what the game should become.
- `documentation/DEVELOPMENT_LOG.md`: what each milestone changed.
- `claude_suggestions/2026-11-25-milestone-plan.md`: the roadmap and the maintainer's decisions.
- `claude_suggestions/2026-11-27-suggested-code/CHERRY_PICK.md`: open fixes and starter scripts not yet applied.
