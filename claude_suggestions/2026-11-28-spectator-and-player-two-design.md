# Design: instructor spectator view, built to become Player Two

**Date:** 2026-11-28 · **Author:** Claude Code · **Status:** proposal for the maintainer to approve. No game code has changed.
**Checked against:** `main` at `2c8da7d` (ambulance driving merged).

---

## 1. Goal and non-goals

**Goal.** An instructor can watch a running training scenario from their own camera, as a separate view next to the student's. The structure behind it is built so that later the instructor's seat can become a second playable character, "Player Two". We set the structure up now, while the game is small, so later features don't have to be torn apart to add a second person.

**First version (decided):**
- A **free-fly camera** for the instructor. It is invisible in the world and has no collisions: it can't block, bump or distract the student.
- How the instructor's view reaches a "separate console" is **not decided yet**. The framework must work for all three options in section 5.
- Who Player Two is stays **open**. Section 6 compares the options.

**Not in this work:**
- No instructor tools: no triggering events, no pausing the student, no replay. The design only avoids blocking them later.
- No second playable character yet.
- No networking code until a test on the iPad shows Xogot allows it (section 5).
- No clinical content.

**Words used in this document:**
- **Participant**: anyone in a session: the student, a spectator, or later Player Two.
- **Pawn**: the thing a participant moves around: the student's paramedic body, or the spectator's invisible flying camera.
- **View**: what a participant sees: a camera, plus the screen space and buttons that go with it.
- **Viewport**: Godot's name for "a picture the engine draws". The iPad screen is one. A **SubViewport** is an extra one, drawn into a picture that can be shown inside the screen, for example in a corner.
- **Host / client**: in networked play, the host runs the real simulation; clients send what their player wants to do and receive what happened.
- **Authority**: which device decides the truth about something, such as where the stretcher is.
- **Replication**: copying the host's state (positions, events) to the clients many times a second.

---

## 2. Where today's code assumes a single player

Several things that look single-player are actually fine. The patient, stretcher and ambulance really are one of each in this scenario, so finding them with `get_first_node_in_group(...)` can stay. The list below is only what breaks when a second person joins.

| # | File and function | Assumption today | Why it matters |
|---|---|---|---|
| 1 | `ui/mobile_controls.gd`, `_ready()` | Bound to one player and one interactor through `player_path` / `interactor_path` in `main.tscn` | A second participant needs its own controls bound to its own pawn |
| 2 | `ui/mobile_controls.gd`, `_input()`, `_handle_touch()` | Takes every touch on the whole screen; the left half is the joystick and the right half is LOOK | With two views on one screen, touches must go to the view they land in |
| 3 | `ui/mobile_controls.gd`, `_process()`, `_draw()` | One status panel and one set of pads, sized to the full screen | Each view needs its own, sized to its own area |
| 4 | `scripts/player/player_controller.gd`, `$Camera3D`, `exit_driving_mode()` → `player_camera.make_current()` | The camera is built into the player's body | Godot draws a viewport with the camera inside that viewport's part of the tree. A second participant's camera must live in **their** view, not inside a body in the shared world |
| 5 | `scripts/ambulance/ambulance_controller.gd`, `start_driving()` / `stop_driving()` with `ChaseCamera.make_current()` | The ambulance owns the chase camera and switches the screen to it | Whoever drives should get the chase view in **their** view. A spectator must not be switched to it |
| 6 | `scripts/interaction/pickup_interactor.gd`, `get_status_text()` | Mixes the shared mission state (patient secured, stretcher loaded, arrived) with this player's own state (holding, driving) | A spectator needs the mission state without the "you are holding..." parts |
| 7 | `scripts/stretcher/stretcher_controller.gd`, `grab()`, `release()` | Casts the operator to `PlayerController` and calls `enter_stretcher_mode()` on it | Fine while one kind of body exists. A partner or backup body would need the same calls, so make them an agreed set of methods rather than one class |
| 8 | Every `GameState.record_event(...)` call (patient, stretcher, ambulance, drive world) | Events don't say **who** did something | The debrief and scoring need "student secured the mannequin" versus "partner did" |
| 9 | `scripts/game/game_state.gd`, `set_paused()` | Pause freezes the whole game | A spectator would freeze too. Paused-but-watchable needs the spectator's camera to keep running |
| 10 | `scripts/game/game_state.gd`, settings | One look sensitivity and one set of joystick positions | Fine on separate devices. On one shared iPad, each participant needs their own |
| 11 | `scenes/main/main.tscn`, `Player` / `BodyMesh` | The student's body is a plain white capsule, never seen by the student | A spectator **will** see it. It needs at least a simple avatar, hidden only from the student's own camera |
| 12 | `scripts/interaction/pickup_interactor.gd`, `_refresh_aim_target()` | The aim ray ignores only the player's own body | With a second body in the world, rays will hit it. That's fine (people block each other), but it should be a choice |
| 13 | `tests/qa_runner.gd`, `_resolve_main_nodes()` | Finds `Player` by its node path | Tests should find the student through the session, like the game will |

What already helps:
- Touch input reaches gameplay only as plain values (joystick vectors, look deltas, button requests).
- `PickupInteractor` queues each tap as a request and carries it out on the next physics tick (`Request.INTERACT`, `PUSH`, and so on). That is exactly the shape a network needs: the client sends "I want to INTERACT", and the host carries it out.
- Shared objects already allow one user at a time: the stretcher has one `operator`, the ambulance one `driver`, and an item is held by one interactor.

---

## 3. The framework

### 3.1 The pieces

```
Session (new autoload)
│  who is in this session, their roles, and which device is in charge
│
├── Participant "student"   role STUDENT    pawn: PlayerController (the paramedic)
│     view: the iPad screen (main viewport), MobileControls bound to this pawn
│
├── Participant "instructor" role SPECTATOR  pawn: SpectatorPawn (invisible, free-fly)
│     view: a SubViewport in a corner, on an external screen, or on another device
│
└── (later) Participant "player_two" role PLAYER_TWO  pawn: a second body (section 6)

GameState (existing autoload): scenario, objectives, event log (+ who did it), settings
```

**New pieces and what each is responsible for:**

| Piece | Kind | Responsible for |
|---|---|---|
| `Session` | autoload (`scripts/game/session.gd`) | The list of participants; adding or removing one; roles; signals `participant_joined`, `participant_left`, `role_changed`. With one device it holds only local participants. Networking plugs in here later. |
| `Participant` | small Resource or RefCounted | An id, a display name such as "Student" or "Instructor", a role, its pawn and its view. Owns nothing in the world itself. |
| `SpectatorPawn` | Node3D (`scripts/spectator/spectator_pawn.gd`) | The free-fly position and facing (section 4). No collision object, no mesh, in no gameplay group, so nothing can hit it and no gameplay script finds it. Takes the same plain inputs as the player. |
| `ParticipantView` | Node (`scripts/views/participant_view.gd`) | One participant's picture: which viewport it draws into, its camera, and its own on-screen controls. For the student this is today's screen. For a local spectator it is a SubViewport that shares the game world. |
| `CameraRig` | Node3D (`scripts/views/camera_rig.gd`) | Moves one camera: first-person from a pawn's head, orbit around the stretcher operator, chase behind the ambulance, or free-fly. Today these are spread over `PlayerController` and `AmbulanceController`. The rig lives in the view; bodies and vehicles only provide anchor points. |
| `MissionStatus` | part of `GameState` or a small node | The shared, participant-free text: objective, patient secured, stretcher loaded, speed and arrival. Both views read it. Each participant's own prompts ("DROP ITEM", "EXIT AMBULANCE") stay with their interactor. |

### 3.2 How input reaches a pawn

```
fingers on a screen area ─► MobileControls (bound to ONE participant)
                               │  plain values: move vector, look delta, button requests
                               ▼
                         Input source ─► the participant's pawn (+ its interactor)
```

The **input source** is the swappable part:

| Input source | Where the values come from | Used for |
|---|---|---|
| Local touch | `MobileControls` on this screen, or this area of it | Student today; local spectator |
| Network | Values received from another device | Remote spectator or Player Two |
| Scripted | A test or autopilot | QA runner; the drive-route check already works this way |

The pawn never knows which source it has. This is how the game already works for one player, made explicit.

### 3.3 How each participant sees

- Every view has its **own camera, inside its own viewport**. In Godot, a camera draws only into the viewport whose part of the scene tree it sits in, and `make_current()` only switches cameras within that viewport.
- A local spectator view is a `SubViewport` with `world_3d` set to the main viewport's world, so it draws the **same** scene. Nothing is copied. Its camera sits under that SubViewport.
- The ambulance stops owning a camera. It offers **anchor points** (a chase point behind it, a driver's-eye point in the cab). Whoever drives switches **their** view's `CameraRig` to chase mode. A spectator who chooses "follow ambulance" uses the same anchor points.
- The student's body goes on its own render layer, which the student's camera excludes and everyone else's camera draws. The student never sees the inside of their own body, and the spectator sees a person. A simple avatar, perhaps from `art/concept/paramedic-player.png`, replaces the capsule later.

### 3.4 Who did what (event log)

`GameState.record_event(name, details)` gains an optional actor: `record_event(name, details, actor_id := "student")`. Existing calls keep working unchanged, every event says who did it, and scoring later counts only the student's actions (or the team's, by design).

### 3.5 Who is in charge of what (authority)

- **One device runs the real simulation**: the student's iPad, the **host**. Its physics, its event log and its objectives are the truth.
- A **spectator only receives**. It never changes the world, so it needs no authority at all. This is why the spectator is the safe first step towards Player Two.
- **Player Two** only **asks**: "INTERACT", "PUSH", "move this way". The host checks and carries out the request on its physics tick, exactly as `PickupInteractor` already does for the student.
- **Shared objects keep one user at a time.** The stretcher's `operator`, the ambulance's `driver` and a held item's holder become **participant ids**, so the host can answer "who has it?" and refuse a second claim with a clear prompt such as "STRETCHER IN USE".

---

## 4. The free-fly spectator camera

**Controls.** These reuse the student's joystick and LOOK pad pattern, so the instructor learns nothing new:

| Control | Does |
|---|---|
| Left joystick | Fly forward/back and sideways, relative to where the camera looks. Pushing forward while looking down also moves down, so one stick covers 3D. |
| Right LOOK pad | Turn and tilt the camera (same sensitivity setting as the student) |
| UP / DOWN (hold) | Rise or sink straight up or down |
| SPEED | Toggles 3 m/s (watching hands at the stretcher) and 15 m/s (keeping up on the road; the drive is about 180 m) |
| VIEW | Cycles FREE → FOLLOW STUDENT → FOLLOW STRETCHER → FOLLOW AMBULANCE → FREE |

**Limits:**
- Stays inside the drive world's grass area (currently x −60 to 140 m and z −160 to 40 m).
- Stays between 0.4 m and 60 m above the ground.
- Passes through walls and vehicles, because it has no collisions.
- Clamps its tilt so it never flips upside down.

**Follow modes:**
- **Follow** orbits the target, the same way the stretcher camera orbits today. The LOOK pad turns around the target; the joystick zooms in and out.
- For the ambulance, follow uses its chase anchor, so the instructor sees what the driving student sees.
- **Touching the joystick in a follow mode drops back to FREE**, starting from where the camera currently is, so the view never jumps.
- If the target is gone (for example, the stretcher is now cargo in the ambulance), follow switches to the next target that makes sense.

**On screen:**
- A small label showing the mode and target, such as "INSTRUCTOR · FOLLOW STRETCHER".
- The shared mission status (objective line only).
- No student buttons.

**Pause.** The spectator pawn and its view run while the game is paused (`process_mode = ALWAYS`), so the instructor can fly around a paused scene. Whether an instructor may pause the student is an instructor tool, and is not in scope yet.

**Cost.** Moving the camera is nearly free. The cost is drawing a second picture (section 5).

---

## 5. Display options

| | (c) Picture-in-picture or split screen, one iPad | (a) Second device over local Wi-Fi | (b) External screen from the same iPad |
|---|---|---|---|
| How | A `SubViewport` sharing the game world, shown in a corner or half the screen ([Godot viewports](https://docs.godotengine.org/en/stable/tutorials/rendering/viewports.html)) | The instructor runs the same project on their own iPad or computer and joins the student's session. Godot's high-level multiplayer (ENet, over UDP) carries positions and events ([Godot multiplayer docs](https://docs.godotengine.org/en/4.6/tutorials/networking/high_level_multiplayer.html)) | The student's iPad sends the instructor view to a TV or monitor |
| Works in Godot 4.7 on iPad? | Yes, it's standard Godot | Godot supports it on iOS, but **unverified inside Xogot** (see below) | **Not with plain Godot.** Godot's multi-window feature is desktop-only ([DisplayServer docs](https://docs.godotengine.org/en/stable/classes/class_displayserver.html)). iPadOS decides which windows go to an external screen ([Apple developer forums](https://developer.apple.com/forums/thread/837091)), so this would need native iOS code. That can't run in Xogot, which is GDScript only. A Godot forum user asked the same question with no solution ([Godot forum](https://forum.godotengine.org/t/external-monitor-support-on-ios-exports/93923)). Screen mirroring only copies the student's own screen. |
| GPU cost on the student's iPad | **About double**: each camera draws the whole scene, so a second view means drawing it twice. Can be reduced: smaller spectator picture (for example 640×480), no anti-aliasing in it, drawing it only every other frame, and skipping small props with camera layers | **None extra.** The instructor's device draws its own picture. The student's iPad only sends a few kilobytes a second of positions | About double, like (c) |
| Real "separate console" | No: same screen, the student sees the instructor view | **Yes** | Yes, but the same iPad drives both |
| Leads to Player Two | Only as same-screen co-op, which is cramped on an iPad | **Yes, directly**: a remote spectator plus input = Player Two | No |
| Effort | Small | Medium to large (replication, joining, disconnects) | Large, and impossible in Xogot today |

**Recommended order:**
1. **(c) Picture-in-picture first**, as a toggle: an INSTRUCTOR VIEW switch in the pause menu's settings. It proves the whole framework (participants, views, camera rigs, free-fly) on one device with no networking. It's also immediately useful for testing and screenshots. Frame rate with it on has to be measured on the iPad.
2. **(a) Second device next**, starting with a one-day **spike** (a quick throwaway test): can two copies of the project, both running in Xogot, find each other on the same Wi-Fi and exchange one moving position? If yes, build the networked spectator, then Player Two. If no, decide between asking Xogot's developers, testing with a computer as the instructor's device, or a proper iOS export later.
3. **(b) External screen: park it.** Only if a later iOS export (outside Xogot) adds a native plugin.

**What to check in Xogot first:**
- **Networking at all.** Xogot runs our game inside its own app. Whether iPadOS lets it use the local network depends on Xogot's own app permissions; the first attempt may show an iPad prompt asking to allow devices on the local network. Xogot publishes nothing about this.
- **A network switch in Xogot's run toolbar.** The bug-report screenshot shows a crossed-out Wi-Fi icon there. Its meaning is unverified and should be checked.
- **SubViewport cost.** Frame rate with picture-in-picture on and off, in the lot (the heaviest view: about 300 draw calls today) and on the road.
- **Two touch areas on one screen**, for the picture-in-picture view's own controls if the instructor uses the same iPad.

---

## 6. The path to Player Two

### 6.1 What changes when the spectator gets a body

The spectator becomes Player Two by swapping three parts. The framework stays.

| Part | Spectator | Player Two |
|---|---|---|
| Pawn | `SpectatorPawn` (invisible, free-fly) | A body: a second `PlayerController`, or a role-specific body |
| Interactor | none | Its own `PickupInteractor`, asking the host to act |
| Authority | none (watch only) | Claims shared objects through the host, one user at a time |
| Events | none | Recorded with its actor id |
| Camera rig | free-fly and follow | first-person, stretcher orbit, chase (same rigs as the student) |

**Two people, one stretcher.**
- Today a second grab is refused: the stretcher has an operator. With Player Two, the prompt says "STRETCHER IN USE".
- A real two-person carry, one at each end, is a later design: the stretcher's `operator` becomes a head end and a foot end, and the steering takes both joysticks into account. The framework doesn't block this. It is a stretcher-physics task.
- Tug-of-war (both reach the same free item in the same physics tick): the host takes the first request it processes and refuses the other with a short message.

**Networked physics, with Player Two on another device:**
- Only the host simulates the stretcher, mannequin, ambulance and bags. Clients show them **kinematic**, moved to the positions the host sends, smoothed between updates. The stretcher's custom steering is complex, and running it in two places would make the copies drift apart.
- Synced at 20 to 30 updates per second: each participant's body, the stretcher, the mannequin, the ambulance (including wheel steering for looks), loose bags, cones, and the event log and objective. Godot's `MultiplayerSynchronizer` and `MultiplayerSpawner` nodes do most of this.

### 6.2 Who could Player Two be? (open, for the maintainer)

| Option | What it needs | Fit with "the paramedic works alone" | Effort |
|---|---|---|---|
| **Second paramedic partner** | A second body like the student's; a two-person stretcher later; deciding who drives | Changes it: the training becomes teamwork. Scoring must decide whose actions count | Medium. Most like the student, so most code is reused |
| **Backup crew arriving** (Milestone 15: Advanced or Critical Care Paramedic) | A body that appears when the student radios for backup, with its own allowed actions from approved protocols | Keeps it: the student still works alone until backup is requested, which matches the roadmap | Medium. Arrival timing and clinical actions wait for protocols |
| **Instructor-played roles** (patient, bystander, police) | Bodies with a few actions each (move, speak lines, gestures); the patient's condition stays scenario data | Keeps it: the student is still the only paramedic. Makes scenes livelier and less predictable | Small per role. Each role is limited |

These are not either/or. The framework supports all three, because each one is a different pawn with a different set of allowed actions.

---

## 7. Small preparation steps worth doing now

These are cheap changes that make the framework easier later without changing how the game plays. Each one can be checked by the existing QA runner (71 checks) staying green.

| # | Change | Risk |
|---|---|---|
| P1 | `GameState.record_event()` gets an optional `actor_id` (default `"student"`), saved with each event | **Safe.** No call site has to change |
| P2 | `MobileControls` gets `bind(player, interactor)`. `_ready()` uses it with today's node paths, so the scene keeps working | **Safe** |
| P3 | New `Session` autoload holding exactly one participant, the student. The QA runner finds the player through it | **Safe.** Nothing reads it yet besides tests |
| P4 | The student's `BodyMesh` moves to render layer 2. The student's own first-person camera stops drawing layer 2; every other camera (stretcher orbit, chase, a future spectator) still draws it | **Safe.** Looks the same today, and is ready for a spectator |
| P5 | `StretcherController` calls `enter_stretcher_mode()` / `exit_stretcher_mode()` on any operator that has them, instead of casting to `PlayerController` | **Safe** |
| P6 | Split `PickupInteractor.get_status_text()` into shared mission status (`MissionStatus`) and personal prompts. The text on screen stays identical | **Low risk.** Covered by the status-text QA checks |
| P7 | Move the chase-camera code out of `AmbulanceController` into a `CameraRig` in the student's view. The ambulance keeps only anchor markers | **Moderate risk.** Touches driving. The 13 driving QA checks cover it, plus one iPad drive |
| P8 | The pause menu leaves nodes marked "spectator" running while paused | **Safe**, once a spectator exists |

**Not now:** networking code, a second body, or changing pause rules for the student. These are bigger decisions (section 9).

---

## 8. Milestone plan

**Status (2026-11-29):** steps 10b.1 (actor in events, Session, avatar render layer), 10b.3 and 10b.4 are built as **Milestone 19**; 10b.2 (camera rigs owned by the view) was not needed for the local picture-in-picture and is left for the second-device step; 10b.5 onward are still to do.

**Proposed placement: Milestone 10b, "Participants and spectator view"**, right after Milestone 10 (game structure), as you asked: before the obstacle course, dialogue and assessment add more single-player code. Each step is small and ends with checks.

| Step | Builds | Checked by |
|---|---|---|
| 10b.1 | Preparation P1–P6 | QA: the existing 71 checks pass unchanged; new checks: "events carry an actor", "controls bind to a given player", "Session lists the student". iPad: one normal playthrough |
| 10b.2 | P7: camera rigs (first-person, stretcher orbit, chase) owned by the view | QA: all driving and stretcher-camera checks; new check: "chase camera follows whoever drives". iPad: one drive to the hospital |
| 10b.3 | `SpectatorPawn` and free-fly controls in a **picture-in-picture view** (toggle in settings) | QA: "spectator moves with its joystick", "spectator has no collisions and isn't hit by aim rays", "student's view and controls unchanged with picture-in-picture on", "spectator stays inside world bounds". iPad: frame rate in the lot and on the road, with the view on and off |
| 10b.4 | Follow modes (student, stretcher, ambulance) and the mission-status line in the spectator view | QA: "follow switches target and drops to free on joystick", "follow ambulance uses the chase anchor". iPad: watch a full mission from the spectator view |
| 10b.5 | **Network spike** (throwaway): two Xogot copies on one Wi-Fi exchange one moving position | iPad + second device: go / no-go, written up in `claude_suggestions/` |
| 10b.6 | If go: networked spectator (host = student's iPad; spectator receives replicated state) | QA: a headless host and client on one computer (Godot can run two copies); "client sees the stretcher where the host has it, within 0.1 m". iPad pair test |
| later | Player Two (role chosen by the maintainer), claims, two-person stretcher | Designed once the role is chosen |

---

## 9. Risks and open questions

**Risks**
1. **Xogot and networking are unverified.** Everything for option (a) depends on step 10b.5. If Xogot can't use the local network, a true second console needs a computer as the instructor's device, or a real iOS export.
2. **Drawing twice on one iPad.** Picture-in-picture could cut the frame rate a lot in the lot (about 300 draw calls now). Mitigations are in section 5. Merging the many small boxes in the parked vehicles and people into fewer meshes would help both views.
3. **Networked physics is the hard part.** The stretcher's steering, the pad and the ambulance must run only on the host, or the copies drift apart.
4. **Camera refactor (P7)** touches driving, which was just fixed. The QA checks and one iPad drive keep it safe.
5. **Same-screen two-person touch** is cramped on an iPad. That is why (c) is a testing aid and a stepping stone, not the target.

**Open questions for the maintainer**
1. Should the picture-in-picture instructor view be available to students, or hidden behind an instructor setting?
2. When the instructor watches from another device and the student pauses, should the instructor's view keep flying (recommended) or freeze too?
3. Which Player Two role comes first: partner, backup crew, or instructor-played roles (section 6.2)? Backup crew fits the current "works alone" design best.
4. Should the event log ever be visible to the instructor live (a future instructor tool), or only in the debrief?
5. Privacy: if replay is added later, recordings of students' sessions need a rule on where they are kept and for how long. Nothing is recorded today.
6. Is a computer an acceptable instructor device if Xogot can't network on iPad?

---

## Illustrative snippets (not yet in the game)

How the event log could record who acted (P1):

```gdscript
# scripts/game/game_state.gd (sketch)
func record_event(event_name: String, details: Dictionary = {}, actor_id: String = "student") -> void:
	var entry := {
		"event": event_name,
		"actor": actor_id,
		"time_seconds": (Time.get_ticks_msec() - _session_started_at_msec) / 1000.0,
		"details": details.duplicate(true),
	}
	event_log.append(entry)
	_advance_objective(event_name)
	event_recorded.emit(entry)
```

How a local spectator view shares the game world (step 10b.3):

```gdscript
# scripts/views/participant_view.gd (sketch)
func make_local_picture_in_picture(game_viewport: Viewport, rect: Rect2) -> void:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.position = rect.position
	container.size = rect.size
	var picture := SubViewport.new()
	picture.world_3d = game_viewport.world_3d    # same scene, drawn a second time
	picture.msaa_3d = Viewport.MSAA_DISABLED      # cheaper on the iPad
	container.add_child(picture)
	picture.add_child(_camera)                    # this camera draws only into `picture`
	add_child(container)
```
