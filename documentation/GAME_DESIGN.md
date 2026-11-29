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
6. **Loading and transport:** load the stretcher into the ambulance, drive to the hospital bay, and stop inside the marked arrival area. A structured **MIST** verbal handover and scoring remain deferred until approved scenario content is available.
7. **Debrief:** show an explained score, what went well, what was missed, and a concise event timeline. Unneeded backup gets a debrief note but no point penalty.

## Design pillars

- **Readable touch controls:** large contextual buttons, no keyboard requirement, and no need for several simultaneous button presses.
- **Patient-first interaction:** the patient is a person to communicate with, not just a moving objective.
- **Consequences with coaching:** unsafe handling and missed steps should create understandable feedback and a chance to learn.
- **Physical handling matters:** bags, the KOLE defibrillator, and the stretcher should retain their existing physical feel across scenarios.
- **Clinically grounded content:** do not invent a protocol, diagnosis, vital-sign response, or treatment rule. Use the maintainer's service protocols and obtain qualified clinical review before presenting a scenario as training.
- **Small, testable increments:** preserve the working touch loop and test each physics or UI change on the target iPad when possible.

## Current prototype

The project has touch movement/look, equipment pickup and toss, two paramedic bags, KOLE, a 2.20 m stretcher with caster locks and a sticky pad, and low-speed ambulance driving through a small town route to a marked hospital bay. The training mannequin remains a non-graphic placeholder with no symptoms, vital signs, diagnosis, or treatment rules. It transfers to a lowered, stopped, aligned stretcher; patient pickup and tossing are unavailable. Stretcher maneuvering and sticky-bag overhang have been approved by the developer. The ambulance ride, loaded-cargo behavior, hospital arrival, and target-iPad performance still require runtime/device verification.

## Roadmap

### Milestone 9 — Core reliability and first patient interaction

Current prototype work: recover stale touch IDs, keep stuck equipment aligned with the stretcher, preserve impacts under caster constraints, add a deliberate PUSH action, and establish a patient interaction placeholder. Validate these behaviors on iPad before relying on them in later scenarios.

### Milestone 10 — Game structure (in progress)

Add a simple main menu, pause/restart flow, and settings. Introduce a small `GameState`/event log and a scenario resource that names the location, objectives, patient case, hazards, and scoring criteria. Keep the state machine and event flow custom and small until the demo needs more; do not add third-party code without explicit approval and license review.

### Milestone 11 — Stretcher obstacle course

Build one two-level house blockout with an upstairs room, stairs, living room, hallway, exit, and driveway. The paramedic works alone; use a tracked stair chair for the stair descent, then transfer to the stretcher at the bottom. Keep doors and corridors generous enough for the 1.0 m stretcher; create challenge with corners, clutter, rugs, thresholds, and furniture rather than unfairly narrow openings. Track hard stretcher impacts and time to exit.

### Milestone 12 — People and transfer

Add a patient character and any needed bystanders. There is no partner medic in the current design; backup arrives only when called. Build controlled floor-to-stair-chair and floor-to-stretcher transfers, plus a secured patient state that follows the carrying device. Test patient mass and balance separately before combining them with the main scene. Add navigation only for NPC behavior needed in the demo.

### Milestone 13 — Dialogue and history

Add patient and bystander dialogue driven by each scenario resource. The maintainer supplies approved questions and answers; each asked question is recorded for debrief. Use a short, touch-friendly conversation UI rather than a large dialogue framework unless the content grows enough to justify one.

### Milestone 14 — Assessment and patient state

Build assessment interactions, a compact findings display, and a scenario-driven patient-state model. Source all values and responses from the maintainer's service protocols and obtain qualified clinical review before student testing. The protocol documents are still needed. Do not make the prototype's placeholder interaction look like medical instruction.

### Milestone 15 — Backup and radio

Add an in-game radio request and clear arrival feedback. Scenario-defined backup can include ACP, CCP, police for violent scenes, and online medical control by radio/phone. Backup acts on its own after arrival; the doctor gives a time of death by phone/radio when the approved scenario requires it. Unneeded backup costs no points but is mentioned in the debrief. Exact timing, actions, and clinical logic come from approved scenario data.

### Milestone 16 — Ambulance loading and hospital handover (early work in progress)

Add an alignment-checked LOAD action, a short loading animation, and a low-speed ambulance drive to a marked hospital bay. The current prototype now includes loading, town driving, and a stop-in-bay arrival objective. Hospital handover, **MIST** reporting (Mechanism/Medical complaint, Injuries/Illness, Signs, Treatment), and scoring await approved scenario content and clinical review.

### Milestone 17 — Scenario, scoring, and debrief

Build one complete scenario from approved content. Score the event log for scene safety, assessment, appropriate actions and timing, backup requests, stretcher handling, and handover. Explain each score with a short reason and save results locally. Since students share the maintainer's iPad, ask for a student name or ID before each call and provide a results history for the instructor.

### Milestone 18 — Polish and demo build

Add licensed/CC0 audio and visuals, a short control tutorial, subtitles and adjustable text size, and performance testing on the target iPad. Complete third-party notices before adding borrowed assets or code. Playtest with a small number of students. The first demo runs on the maintainer's iPad in Xogot; make it launch cleanly to a main menu and hide debug tools. TestFlight distribution can come later.

## Dependency order

Core reliability precedes game structure; the obstacle course and assessment can develop in parallel after structure. People and dialogue/assessment enable backup, handover, and scoring. Do not author real clinical content until the maintainer supplies service protocols and a qualified reviewer checks them.
