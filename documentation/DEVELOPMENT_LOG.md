# Development Log

## Milestone 1 — Basic environment and player movement

- Added `scenes/main/main.tscn` with a lit training floor, two collision-enabled block obstacles, a capsule player, and a first-person camera.
- Added `scripts/player/player_controller.gd` using `CharacterBody3D` for gravity and smoothed horizontal movement.
- Configured the project to launch the new main scene.

## Milestone 2 — Touch movement and look controls

- Added `ui/mobile_controls.gd` with a floating left-side joystick and right-side drag-to-look input.
- The controls track independent touch IDs, allowing movement and looking with two fingers.
- Updated `PlayerController` with relative movement and clamped vertical camera look; UI remains decoupled through movement/look methods.
- No keyboard controls, interaction buttons, or external dependencies were added.

**Validation note:** The developer confirmed on iPad that the joystick and camera look work well. Re-test simultaneous two-finger input and touch release as needed.

## Training-scene visibility and camera controls

- Added a muted warm-gray floor, high-contrast orange and teal obstacles, a dark blue-gray background, and soft ambient illumination.
- Increased the first-person camera FOV to 85 degrees.
- Added a visible right-side LOOK pad with a responsive thumb indicator while retaining drag-to-look input.
- Kept the original low-poly geometry and gameplay unchanged. The developer confirmed the scene looks good.

## Milestone 3 — Physical object interaction

- Added a reusable `HoldableObject` rigid-body component and a `PickupInteractor` that queues camera-ray pickup/release requests for physics ticks.
- Added a temporary yellow test pickup in `scenes/equipment/test_pickup.tscn`.
- Added a center reticle and an on-screen INTERACT button; the button is excluded from look-touch tracking.
- Held objects are frozen and moved to a camera-relative hold point; release restores collision and physics and inherits some player velocity.
- The developer confirmed pickup and release work in the running game.

## Milestone 4 — Paramedic bags

- Added primary and secondary low-poly physical bag scenes, each with collision and the reusable holdable script.
- Replaced the test pickup in the main scene with both bags, placed within the training area.
- Bags can be picked up, carried, and physically set down using the existing INTERACT control. A contextual TOSS button now provides a short, capped underhand toss. Stretcher-deck placement is deferred until it is integrated with the stretcher.
- The developer approved the bag models and requested the stretcher as the next milestone.

## Milestone 5 — Stretcher and grab mode

- Added a reusable low-poly stretcher scene with a deck, frame, four wheel meshes, and physics collision shapes.
- Added a grab/release path to the existing interaction button. The stretcher can be grabbed from its ends or either long side; the operator offset changes while the camera stays at the same third-person orientation.
- While grabbed, the vertical joystick axis drives the stretcher forward/back with rigid-body force, the horizontal axis provides basic yaw steering, and the player follows the nearest handle position.
- Added a smooth camera transition from first person to a fixed third-person view during stretcher mode; look rotation is disabled while pushing.
- Set separate reach limits: 5.5 m for the stretcher and 2.0 m for bags. Added a contextual TOSS control for held bags with a 2.8 m/s launch-speed cap and slight upward arc.
## Milestone 6 — Caster locks and touch reliability

- Added independent front and rear caster swivel locks with controls available during stretcher mode.
- Locking spreads the matching caster legs and animates its end lever; unlocking narrows the legs and returns the lever. These animations are separate from the grab/release camera tween.
- Both caster pairs free: the stretcher moves omnidirectionally. With one pair swivel-locked, it steers car-style from the other pair; with both locked it rolls straight. A swivel lock fixes caster direction only and is not a wheel brake.
- Added front/rear operating positions so the player can grab from either end or side while keeping a consistent third-person camera orientation.
- Added cancellation, focus-loss, pause, and scene-exit cleanup to reset touch input and release a stuck movement joystick.
- Touch recovery clears stale IDs on focus/resume, viewport resize, and stretcher-mode changes. If a new touch reuses an active finger index, it first releases the stale joystick/look state; a second finger still cannot steal an active joystick.
- Locking a caster pair now snaps its wheels straight immediately. While operating the stretcher, the left pad drives and the right LOOK pad orbits the camera around the character; dragging right moves the camera around to the left, and vice versa.
- Drive direction and operator facing are captured at grab time. With the front pair locked, the rear pair leads steering; with the rear pair locked, the front pair leads steering. Side operators can drive along the stretcher and steer the free end.
- Moved wheel collision shapes directly under the rigid body, set low rolling friction, and constrained lateral slip at swivel-locked axles while preserving forward roll. Bumping an unoccupied stretcher now imparts a speed-scaled impulse; grabbing stops its drift. Analog input has a dead zone and retains variable speed.
- Runtime validation is pending: verify wheel contact, bump/coast/grab behavior, each lock combination from both ends and sides, steering visuals, camera orbit, multitouch buttons, and touch recovery after Xogot interrupts input.

## Milestone 7 — KOLE defibrillator equipment

- Added a low-poly, pickupable KOLE-brand defibrillator to the training scene.
- A hard impact reveals a persistent cosmetic cracked-screen overlay. Tossing alone does not crack it; landing on the stretcher pad is cushioned.
- Runtime validation is pending: check soft and hard floor drops, toss impacts, and padded-deck landings.

## Milestone 8 — Longer stretcher and sticky equipment pad

- Extended the stretcher deck to 2.20 m and updated the rails, crossbars, casters, wheel colliders, wheelbase, and operator end positions. The stretcher now spawns at floor height.
- Expanded the pad sensor to the full deck; any holdable that touches it sticks immediately, with no footprint or overhang restriction. Objects flatten, preserve their yaw and landing position, and predict the stretcher's next physics pose to avoid one-tick trailing while moving.
- Picking up a secured object restores its collision mask and normal rigid-body behavior. Side/leg impacts do not trigger sticking.
- Increased caster swivel response, steering angle, turn acceleration, and turn-speed cap for quicker steering; broader turning-radius tuning remains deferred.
- KOLE cracks on hard impacts except for contacts with the padded stretcher top.
- Runtime validation is pending: test immediate sticking across the full pad, overhanging items, pickup after sticking, hard/soft KOLE impacts, quicker steering in both directions with the rear pair locked, deck travel, and wheel contact.

## Milestone 9 — Core reliability and first patient interaction

- Fixed one-tick sticky-pad trailing by predicting the stretcher's next physics pose. Reused touch indexes now clear stale joystick/look input before starting a new touch.
- Added a non-graphic low-poly training patient, contextual assessment interaction, and a compact touch-safe status panel. The patient interaction is a placeholder only: no symptoms, vitals, diagnosis, or treatment advice are invented before approved protocols and clinician review.
- Added a LOWER/RAISE stretcher control. The deck lowers 0.22 m only while stopped; the deck collision, pad sensor, and secured equipment follow the deck while the chassis rails and crossbars remain fixed. The chassis locks while lowered and unlocks on raise. After assessment, the mannequin is transferred by a short INTERACT animation only when the lowered stretcher is stopped, the mannequin center is within 4.0 m sideways and 1.0 m along the deck, and their long axes are aligned within 25°; patient pickup and tossing are intentionally unavailable.
- Prevented look input from fighting camera enter/exit tweens, preserved the original walk-camera pose across quick re-grabs, and normalized transition yaw to the shortest turn.
- Routed character-bump impulses through the rigid body's integration state before caster constraints are applied; the collision point supplies torque so a sideways hit can swing a free end. Locked-wheel bump behavior still needs device verification.
- On grab, player facing now aligns with the selected end/side operating spot, avoiding oblique input mixing. When both caster pairs are free, an end operator's sideways input swings that end and retains half the sideways slide; side operators still slide without yaw. Both are starting feel values and need device tuning.
- Added a contextual PUSH control while operating the stretcher. It releases the operator and applies a capped impulse in the direction they face; with casters locked, the push projects onto the stretcher's long axis and indicates when the operator should align first.
- Locked-caster constraints operate on `PhysicsDirectBodyState3D`; character bumps are queued and applied there before those constraints. Steering yaw uses actual forward speed; bump and push behavior still needs device verification.
- Added `documentation/GAME_DESIGN.md` with the iPad demo target, core loop, and staged roadmap. No clinical findings or treatment steps are presented in this milestone.
- Developer feedback confirms stretcher maneuvering and sticky bag overhang feel good. The controlled mannequin transfer is new and still needs runtime/device validation. Further checks remain pending: assess the patient, lower/raise the deck, confirm secured equipment follows both transitions, raise with the patient aboard, verify touch-safe UI and camera transition/orbit/re-grab behavior, grab from oblique angles at each end/side and confirm facing aligns, test PUSH in each caster-lock setup, bump the stretcher in all four lock states and confirm a sideways hit swings the free end with one axle pair locked, test swing-and-slide from both ends when both caster pairs are free, and retest touch recovery.

## Milestone 10 — Game structure (in progress)

- Added a touch-friendly main menu with a training-sandbox entry and look-sensitivity, master-volume, and draggable MOVE/LOOK control-position settings. Stick positions persist in `user://settings.cfg`, can be reset, and default to about one-third of the screen height above the bottom edge.
- Replaced the two colored-box obstacles with a simple blue car and red pickup truck built from Godot primitives, and added four low-poly bystanders around the training-area perimeter.
- Kept the touch-layout editor actions visible near the top of the screen and added a pause-menu **SAVE & RESUME** action so players can save control positions and immediately return to the active game.
- Added a pause overlay with resume, restart, settings, and return-to-menu controls.
- Added a lightweight `GameState` autoload with session event logging and persisted settings, plus a data-only scenario resource with neutral placeholder patient content, objectives, hazards, and scoring metadata.
- Connected the scenario launch, patient assessment and controlled stretcher transfer, stretcher lower/raise, and ambulance loading to the event log.
- Runtime validation is pending: verify launch from the menu, pause/resume, restart, return to menu, settings persistence, and event-log contents.

## Milestone 16 — Ambulance loading (early work in progress)

- Added a generic low-poly parked ambulance with an open rear bay, rear ramp, collision walls, and a stretcher cargo pose; driving and branded real-world details remain out of scope.
- Expanded the training sandbox into a neutral transport mission: assess the mannequin, secure it on the lowered stretcher, raise and wheel the stretcher to the ambulance, then align and load it.
- Added an alignment-checked rear LOAD action with clear guidance for missing patient, lowered deck, movement, and alignment requirements. The stretcher releases its operator, freezes safely, and animates into the cargo bay; completion is logged only after the animation.
- Runtime validation is pending: inspect the ambulance model in-game, confirm the loading zone and alignment feel generous on touch, verify the loading animation and patient follow-through, and check objective completion.

## Combined edition — merged-edition + approved fixes and readability cleanup (Claude Code, 2026-11-27)

- Combined the `merged-edition` branch (menus, GameState, ambulance, vehicles, bystanders, controlled transfer) with `xogot-project-upload` (approved fixes, readability cleanup, `ARCHITECTURE.md`). Where both changed the same behavior, `merged-edition` wins: it is newer and includes developer feedback.
- Re-applied the readability cleanup to the scripts both branches changed (stretcher, interactor, mannequin, touch UI): summaries, sections, named constants, typed references. No behavior change.
- Placed the ambulance in the training scene at (0, 0, -7), rear ramp facing the play area. Its scene existed but was not in `main.tscn`, so the last objective could not be completed. A physics check confirms the stretcher can be wheeled straight to the loading spot between the parked vehicles.
- Fixed `scripts/ui/main_menu.gd`, which did not load in Godot 4.7.2 (`PackedStringArray` has no `join()`; it is `"\n• ".join(list)`). The main menu is now the startup scene, so objectives show from the start.
- QA runner: fixed two parse errors that stopped it loading in Godot 4.7.2, and four tests that measured too early or assumed the old fixed joystick position.
- Updated `documentation/ARCHITECTURE.md` for the game flow, GameState, objectives and ambulance.
- Verified on a computer in Godot 4.7.2 (headless, 60 fps, iPad-sized view): 58/58 QA checks pass; every check that passed before the combine reports the same measured values. Menu → START → training scene runs without errors, and all 34 scripts, scenes and resources load.
- Runtime validation is pending on iPad: the main menu, settings and control editor, PAUSE and its buttons, then the full mission (assess, transfer, raise, wheel to the ambulance, LOAD) and the objective text at each step.

## Lighting and materials pass (Claude Code, 2026-11-28)

- Requested by the developer: the world looked too low-detail. Chosen approach: lighting and materials only, in a clean stylised look; shapes, sizes and collisions are unchanged.
- Training scene: procedural sky that lights and reflects on everything, warm sun with soft shadows, light fog, gentle glow, ACES tone mapping.
- Ground: new `shaders/training_ground.gdshader` draws asphalt, parking bays for the three vehicles, a yellow hatched loading box behind the ambulance, and a concrete kerb.
- Surfaces: new `scripts/visual/surface_materials.gd` (paint, glass, metal, rubber, plastic, fabric, skin, lamp). Vehicles and bystanders use it; the ambulance, stretcher, bags, KOLE and mannequin scenes use the same values. The stretcher deck is now a dark-blue mattress so the mannequin stands out. Head, tail and ambulance lights and the KOLE screen glow slightly.
- Smoother round parts: more segments on wheels, heads and limbs.
- Project settings: 4x MSAA anti-aliasing and soft shadow filtering on the Mobile renderer.
- Documented in `documentation/ARCHITECTURE.md`, section 9 "Look and lighting".
- Verified on a computer in Godot 4.7.2: 58/58 QA checks pass; the training scene renders without errors.
- Runtime validation is pending on iPad: overall look, frame rate (MSAA, shadows and glow are the main costs), and that the lot markings line up with the vehicles.

## Milestone 16 — Ambulance driving and the road to the hospital (Claude Code, 2026-11-28)

- Developer decisions: joystick-only driving; real wheels and suspension; a bigger world with a road to a hospital bay in early form, drawing only what is in view; street details as a later milestone (16b); include ChatGPT's loading fix.
- Merged ChatGPT's loading fix (branch `AiryPotter-patch-3`): LOAD as soon as the stretcher touches the zone behind the ramp and points at the rear; PUSH also loads. Applied to the current files, keeping their comments.
- The ambulance is now a `VehicleBody3D` with four wheels (front steer, rear drive), suspension, a chase camera, and a parking brake. Its visible body and collisions sit 0.3 m up; the ramp slopes to the ground and is stowed while driving.
- DRIVE AMBULANCE / STOP TO EXIT / EXIT AMBULANCE on INTERACT. The movement joystick drives: up, back to brake then reverse, sideways to steer. Status panel shows speed and the way to go.
- New `scripts/world/drive_world.gd`: grass and road in 40 m tiles, corner cones, HOSPITAL sign, hospital with canopy and yellow bay. Stopping there with the loaded stretcher completes the new last objective, "Drive the ambulance to the hospital bay".
- BUG-2026-11-28-001 (ACCELERATE gave no motion on iPad): the iPad's driving code was never uploaded, so it could not be inspected. Two causes found and fixed in the repo's version: loaded cargo stayed behind (frozen bodies write their own world position back; now taken out of physics once loaded), and getting out jolted the ambulance (collisions came back before the move reached the physics engine). Input runs through the proven joystick path. Details in `bug_reports/`.
- QA runner: 13 new driving checks, from a synthetic finger on the joystick to the wheels, steering, brake, reverse, cargo, exit and hospital arrival. Verified on a computer in Godot 4.7.2: 71/71 pass. An autopilot through the same input drove lot to hospital bay in 29 s with under 0.03 rad of body roll.
- Runtime validation is pending on iPad: driving feel and speed, joystick sensitivity while driving, chase camera comfort, frame rate on the road, and the full mission from the main menu.

## Drivable vehicles and the whole map (Claude Code, 2026-11-28)

- ChatGPT's iPad driving work arrived on `merged-edition` (commit 646fd24). It was built on an older copy of the game, not on `main`. Developer decisions: build on `main`, bring the iPad's town map over, add a road to the hospital, make all three vehicles drivable, keep joystick driving and add the iPad's camera views.
- The iPad ambulance's "won't move" bug (BUG-2026-11-28-001) is now reproduced on its own code: its collision box sat at floor level (one part 5 mm into the floor) and the script pinned it to floor height every frame, so every move forward hit the floor. Details in `bug_reports/`. `merged-edition` is left as it was.
- New `scripts/vehicles/drivable_vehicle.gd`: driving, cameras and getting in and out for any vehicle. The ambulance keeps only loading; the car and truck (`training_vehicle.gd`) now sit on real wheels and set their own weight, speed and seats.
- VIEW button while driving: CHASE, CAB (vehicle glass on a layer the cab camera skips) and OVERHEAD. The LOOK pad moves each view.
- Town loop from the iPad layout in `drive_world.gd`: four streets around the lot, the yard connector and cross street, junction squares, kerbed sidewalks with a gap for the hospital road, four shops, cones. The lot's kerb paint opens to the east.
- QA runner: 4 new checks (VIEW cycle, car and truck drivable through the touch path, town built on solid ground). Verified on a computer in Godot 4.7.2: 75/75 pass. An autopilot drove the ambulance round the whole town loop and on to the hospital bay in 68 s; the car and truck covered the connector, cross street, East Street, West Street and South Street. No vehicle got stuck, and body roll stayed under 0.06 rad.
- Runtime validation is pending on iPad: driving the car and truck, the three camera views, frame rate in town views, and kerbs and sidewalks underfoot and under wheels.

## Milestone 16b — Street details for the drive (2026-11-28)

- Added low kerbed sidewalks along both sides of the north road and east approach, leaving the town crossing open.
- Added emissive street-lamp meshes along the route and at the corner, plus two traffic signal assemblies and STOP, GIVE WAY, and 30 speed-limit signs. Lamp heads glow through the material/emission setup; no real-time light nodes were added.
- Added five generic wheelie bins near roadside sidewalks and the hospital entrance, plus two low, unbranded roadside buildings to break up the empty grass.
- Props are created once, use shared surface recipes, and are distance-limited; there are no per-frame scripts on them. Roadside buildings and sidewalks have simple collision; small dressing props remain non-blocking.
- Added QA coverage for the street-detail groups, counts, sidewalk collision sections, distance limits, and absence of real-time lights. Runtime execution and iPad visual/performance validation are pending because Xogot's test/check tools did not return results in this session.

## Milestone 16 finished — doors, shelves, hospital handover, avatar (Claude Code, 2026-11-28)

- Built from ChatGPT's `PLANNING_HOSPITAL_AMBULANCE_AND_AVATAR.md`, with the developer's decisions: unsecured doors drop the stretcher at once; the avatar is built in code; clinical text stays as labeled placeholders.
- Rear doors (closed and latched / latched open / swinging); LOAD needs them latched open; moving with the stretcher loaded and a door not closed and latched drops the stretcher at once, with a RETRY notice.
- Shelves with the two bags and KOLE at the start; STOW and TAKE.
- Wider body, dual rear tires, fictional MORD badge.
- Hospital: one-time arrival → fade → hospital interior → handover animation → MIST panel (placeholders) → RESTART or MAIN MENU. New last objective "Hand the patient over to hospital staff".
- Paramedic avatar from boxes, first/third-person VIEW while walking (over the shoulder); carrying and reach work in both.
- Bugs the new tests caught and fixed: getting out by a button tap could launch the ambulance; an exported property placed before `script =` in three scene files was silently dropped; the fall-out reparent ran inside the physics step.
- Verified on a computer in Godot 4.7.2: 89/89 QA checks pass; the real arrival → hospital scene change was run separately with screenshots.
- Runtime validation is pending on iPad: door taps and swinging, STOW/TAKE reach from behind, the fall-out and RETRY, the hospital fade, third-person comfort, and frame rate in the hospital.

## Milestone 17 — Debrief and scoring (Claude Code, 2026-11-29)

- Developer decisions: session only, no student names or IDs; score only non-clinical parts until approved protocols exist.
- New `scripts/game/debrief.gd`: five scored categories with reasons, four clinical categories marked "not scored yet", went well / to improve, and a timeline. Weights are tunable per scenario.
- New events: `kole_screen_cracked`, `stretcher_hard_impact`, `vehicle_collision`, `speeding_in_town`.
- The hospital's end screen is now the debrief, with RESTART TRAINING and MAIN MENU.
- Bug found by the new physics test: the stretcher scene had contact reporting off, so it could never see what it hit. Now on.
- Verified on a computer in Godot 4.7.2: 95/95 QA checks pass.
- Runtime validation is pending on iPad: reading the debrief on the iPad screen, and whether the impact and speeding thresholds feel fair.

## Milestone 18 — Polish (Claude Code, 2026-11-29)

- Developer decision: sounds are generated in code. New `AudioManager` autoload: click, latch, KOLE crack, thud, engine hum (follows speed), siren (used in Milestone 20).
- New settings in both settings screens, saved: TEXT SIZE (normal / large / extra large), TIPS, SOUND CAPTIONS.
- First-time tips (eight steps, each advancing when done; SKIP TIPS).
- Performance: code-built models and the ambulance body merged into one mesh per material; draw calls down 13 to 27% depending on the view.
- `THIRD_PARTY_NOTICES.md` added: no third-party assets or code.
- Verified on a computer in Godot 4.7.2: 100/100 QA checks pass.
- Runtime validation is pending on iPad: frame rate in the busiest views, the sounds through the iPad speaker, large text on the iPad screen, and a short playtest with students.

## Milestone 19 — Instructor spectator view (Claude Code, 2026-11-29)

- From the approved design: INSTRUCTOR VIEW setting → picture-in-picture spectator sharing the game world; invisible, no collisions, works while paused, stays in the world.
- Instructor controls on the view (look by dragging; MODE, FWD, BACK, UP, DOWN, FAST pads, each tracking its own finger); follow student, stretcher or ambulance. The student's joystick ignores touches over the view.
- Framework for later: `Session` autoload, events record an `actor`, player group `student_player`.
- Cost measured on a computer: 396 → 816 draw calls with the view on.
- Verified on a computer in Godot 4.7.2: 110/110 QA checks pass.
- Runtime validation is pending on iPad: frame rate with the view on, and two people using one screen.

## Milestone 20 — Siren, lights and traffic (Claude Code, 2026-11-29)

- SIREN button while driving the ambulance: flashing red and blue light bar (glowing meshes) and the generated siren; logged.
- Four kinematic traffic cars loop the town (two each way, 29 km/h, slower at corners), stop for anything ahead (car-wide box check), and pull to the kerb for the siren, then carry on.
- Bugs found by the new tests: traffic added to the world before being placed pushed the stretcher through the floor at start; a single-ray look-ahead missed the ambulance's open rear and drove into it.
- Verified on a computer in Godot 4.7.2: 116/116 QA checks pass; the ambulance still laps the town and reaches the hospital with traffic running.
- Known: an autopilot driving down the center line meets oncoming traffic that waits for it; students need to keep right or reverse.
- Runtime validation is pending on iPad: the siren sound and lights, traffic behavior and frame rate with traffic.

## Milestone 21 — Parked ambulance rear entry (in progress, 2026-12-01)

- Code audit found the loading ramp was visual-only, so the player had no collision-supported path up to the cargo floor; the rear-door panels also had no physical collision to match their open/closed state.
- Added a shallow collision-supported bridge ramp and player-only collision on both door panels. These surfaces use the player's layer-3 mask and remain outside the stretcher's collision path. Added a cargo-bay occupancy sensor so driving cannot start and rear doors cannot close while the player is inside.
- Raised the patient-compartment roof and walls by 0.3 m and added a touch-safe JUMP button (~0.7 m hop) so the player can clear the cargo-floor lip. The shallow ramp remains as a walkable path.
- The developer reported entry only worked after moving the ambulance and cycling the doors. Added a deferred initial physics-transform sync for the ramp and door colliders, plus a QA case that attempts entry immediately with the parked ambulance and default-open doors.
- The QA runner now adds seven rear-entry checks (jump height, direct unprepared entry, closed-door block, ramp entry, sensor occupancy, door-close and drive interlocks, and walk-out). No new QA pass is claimed.
- The manually stored/deployed ramp, in-bay shelf access, and air chair remain future M21 work. M22 must separately plan an optional AI driver before rear-seat travel is implemented.
