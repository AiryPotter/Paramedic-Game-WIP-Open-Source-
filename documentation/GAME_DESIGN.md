# Paramedic Simulator — Game Design

## Vision

A touch-first, single-player paramedic training demo for iPad. The player completes one fictional response from dispatch through hospital handover, learning to communicate, assess, coordinate help, handle equipment, and move a patient safely. The tone is calm and supportive; mistakes should produce clear feedback rather than an arbitrary fail state.

## Target demo

A complete, replayable call should include:

1. **Dispatch and arrival:** a short brief, a clear objective, and an explorable scene.
2. **Scene safety:** recognize hazards and decide whether it is safe to approach.
3. **Patient encounter:** communicate and gather findings through explicit interactions.
4. **Care and backup:** use only scenario steps that come from the maintainer's service protocols and have been checked by a qualified paramedic or instructor. Backup acts on its own after arriving.
5. **Extrication:** move the patient with a stair chair on stairs, then the 1.0 m stretcher through a compact, readable obstacle course. Build doors and halls to fit the stretcher.
6. **Loading and handover:** load the stretcher into a parked ambulance, transition to a hospital bay, and give a structured **MIST** verbal report. Driving is outside the first demo's scope.
7. **Debrief:** show an explained score, what went well, what was missed, and a concise event timeline. Unneeded backup gets a debrief note but no point penalty.

## Design pillars

- **Readable touch controls:** large contextual buttons, no keyboard requirement, and no need for several simultaneous button presses.
- **Patient-first interaction:** the patient is a person to communicate with, not just a moving objective.
- **Consequences with coaching:** unsafe handling and missed steps should create understandable feedback and a chance to learn.
- **Physical handling matters:** bags, the KOLE defibrillator, and the stretcher should retain their existing physical feel across scenarios.
- **Clinically grounded content:** do not invent a protocol, diagnosis, vital-sign response, or treatment rule. Use the maintainer's service protocols and obtain qualified clinical review before presenting a scenario as training.
- **Small, testable increments:** preserve the working touch loop and test each physics or UI change on the target iPad when possible.

## Current prototype

The project already has touch movement/look, pickup and toss interactions for equipment, two paramedic bags, KOLE, and a 2.20 m stretcher with caster locks and a sticky pad. The training mannequin is a non-graphic placeholder with no symptoms, vital signs, diagnosis, or treatment rules. After assessment, it transfers to a lowered, stopped, aligned stretcher through a short interaction animation; patient pickup and tossing are intentionally unavailable. The developer confirms stretcher maneuvering and sticky bag overhang feel good. A neutral equipment-transport mission and parked ambulance loading are in progress and still need runtime and device testing.

## Roadmap

### Milestone 9 — Core reliability and first patient interaction

Current prototype work: recover stale touch IDs, keep stuck equipment aligned with the stretcher, preserve impacts under caster constraints, add a deliberate PUSH action, and establish a patient interaction placeholder. Validate these behaviors on iPad before relying on them in later scenarios.

### Milestone 10 — Game structure (in progress)

Add a simple main menu, pause/restart flow, and settings. Introduce a small `GameState`/event log and a scenario resource that names the location, objectives, patient case, hazards, and scoring criteria. Keep the state machine and event flow custom and small until the demo needs more; do not add third-party code without explicit approval and license review.

### Milestone 11 — Stretcher obstacle course

Build one two-level house blockout with an upstairs room, stairs, living room, hallway, exit, and driveway. The paramedic works alone (maintainer decision), so stairs use a tracked stair chair that one person guides down; then transfer to the stretcher at the bottom. Keep doors and corridors generous enough for the 1.0 m stretcher; create challenge with corners, clutter, rugs, thresholds, and furniture rather than unfairly narrow openings. Track hard stretcher impacts and time to exit.

### Milestone 12 — People and transfer

Add a patient character and any needed bystanders. There is no partner medic: the paramedic works alone on every call, and backup arrives only when called (maintainer decision). Build controlled floor-to-stair-chair and floor-to-stretcher transfers, plus a secured patient state that follows the carrying device. Test patient mass and balance separately before combining them with the main scene. Add navigation only for NPC behavior needed in the demo.

### Milestone 13 — Dialogue and history

Add patient and bystander dialogue driven by each scenario resource. The maintainer supplies approved questions and answers; each asked question is recorded for debrief. Use a short, touch-friendly conversation UI rather than a large dialogue framework unless the content grows enough to justify one.

### Milestone 14 — Assessment and patient state

Build assessment interactions, a compact findings display, and a scenario-driven patient-state model. Source all values and responses from the maintainer's service protocols and obtain qualified clinical review before student testing. The protocol documents are still needed. Do not make the prototype's placeholder interaction look like medical instruction.

### Milestone 15 — Backup and radio

Add an in-game radio request and clear arrival feedback. Scenario-defined backup can include ACP, CCP, police for violent scenes, and online medical control by radio/phone. Backup acts on its own after arrival; the doctor gives a time of death by phone/radio when the approved scenario requires it. Unneeded backup costs no points but is mentioned in the debrief. Exact timing, actions, and clinical logic come from approved scenario data.

### Milestone 16 — Ambulance loading and hospital handover (implemented; iPad validation pending)

Add a parked ambulance, an alignment-checked LOAD action, and a short loading animation. Fade to a simple hospital bay and let the player wheel the patient to a bed. Use **MIST** for the touch-friendly verbal handover: Mechanism/Medical complaint, Injuries/Illness, Signs, Treatment. Score accuracy against the scenario and event log. Done so far: the parked ambulance, forgiving LOAD, joystick driving with real vehicle physics, and an early road to a hospital bay; stopping in the bay ends the training mission. Finished 2026-11-28 (Claude Code, from ChatGPT's plan): rear doors that must be closed and latched before moving (otherwise the stretcher falls out at once, with a RETRY), shelves with the equipment, a wider ambulance with dual rear tires and a fictional MORD badge, a fade into a hospital interior with the handover animation and a MIST panel (placeholders until approved content), and a paramedic avatar with first- and third-person views.

### Milestone 16b — Street details for the drive (implemented; iPad validation pending)

The road and hospital (`scripts/world/drive_world.gd`) now have the first low-cost street-details pass: roadside sidewalks, emissive street lamps, traffic signals and signs, bins, and generic roadside buildings. Props use shared materials and distance limits; there are no real-time lights or per-frame scripts on props. Validate appearance and performance on the target iPad.

- Street lights along the road and at the corner, with lamp heads that glow (no real lights, to keep rendering cheap).
- Traffic poles: traffic lights at the corner, stop and give-way signs, speed-limit signs.
- Garbage cans and bins near the hospital entrance and along a sidewalk.
- Sidewalks and kerbs along the road; a few low buildings or fences along the way so the roadside is not empty grass.
- Optional later: parked cars along the road, trees, a second route.
- Keep the generic, unbranded look; no real hospital or service names.

### Milestone 17 — Scenario, scoring, and debrief (debrief implemented; scenario content pending)

Build one complete scenario from approved content. Score the event log for scene safety, assessment, appropriate actions and timing, backup requests, stretcher handling, and handover. Explain each score with a short reason. Maintainer decision (2026-11-28): no student names or IDs and nothing saved; the debrief is for the current session only. Until protocols are approved, score only non-clinical parts (handling, loading, driving, timing) and label clinical categories as not yet scored.

### Milestone 18 — Polish and demo build (implemented; iPad performance testing and student playtests pending)

Add licensed/CC0 audio and visuals, a short control tutorial, subtitles and adjustable text size, and performance testing on the target iPad. Complete third-party notices before adding borrowed assets or code. Playtest with a small number of students. The first demo runs on the maintainer's iPad in Xogot; make it launch cleanly to a main menu and hide debug tools. TestFlight distribution can come later.

### Milestone 19 — Instructor spectator view (picture-in-picture implemented; second-device view pending an iPad network test)

An instructor watches the running scenario from their own free-fly camera, invisible and without collisions, first as a picture-in-picture view on the same iPad. Built as the framework from `claude_suggestions/2026-11-28-spectator-and-player-two-design.md`, so the view can later move to a second device and become a playable Player Two.

### Milestone 20 — Siren, emergency lights, and traffic (implemented; iPad validation pending)

A SIREN control while driving the ambulance: flashing roof lights (glowing meshes, no real-time lights) and a generated siren sound. A few simple traffic cars loop the town streets and pull over for the ambulance when its siren is on, then carry on. Siren use is logged for the debrief.

### Milestone 21 — Ambulance patient-compartment access (approved; in progress)

Implement the parked, solo rear-entry workflow first: more legible/openable rear doors, a collision-supported shallow bridge, and a touch-safe jump to clear the raised cargo floor. The cargo compartment is 0.3 m taller for headroom. Door/drive interlocks keep the entrance safe. No clinical functions are included without approved scenario content and review. QA checks are in the project, but the full suite, actual gameplay, and iPad validation are still pending. Manual ramp controls, inside-bay shelf access, and the air chair remain future M21 work. See [`claude_handoff/2026-11-29-m21-ambulance-access-plan.md`](../claude_handoff/2026-11-29-m21-ambulance-access-plan.md) for phases and acceptance criteria.

### Milestone 22 — Ride-along transport (planning required)

Plan an optional AI driver so the single player can ride in the rear patient compartment during transport. Keep this as a separate design and implementation decision after M21: define how the player enters/exits the seat, starts/stops the driver, handles route and traffic behavior, and safely takes control if needed. Do not implement until the M22 plan is reviewed and approved. No clinical functions are implied.

## Dependency order

Core reliability precedes game structure; the obstacle course and assessment can develop in parallel after structure. People and dialogue/assessment enable backup, handover, and scoring. Do not author real clinical content until the maintainer supplies service protocols and a qualified reviewer checks them.
