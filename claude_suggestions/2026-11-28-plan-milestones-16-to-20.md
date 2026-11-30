# Plan: finish Milestone 16, then Milestones 17 to 20

**Date:** 2026-11-28 · **Author:** Claude Code · **Builds on:** `main` at `b5742d1` (ChatGPT's Milestone 16b, verified: 76/76 QA checks pass and the whole-map drive still works).
**Who builds it:** Claude Code. ChatGPT (Luna) moves to bug reporting for now.

## Decisions (maintainer, 2026-11-28)

| Topic | Decision |
|---|---|
| Milestone 19 | Instructor spectator view (from `2026-11-28-spectator-and-player-two-design.md`) |
| Milestone 20 | Siren, emergency lights, and simple traffic that pulls over |
| Clinical content | Frameworks with clearly labeled placeholders. Score only non-clinical things (handling, loading, driving, timing). |
| Unsecured rear doors | The stretcher falls out **at once** if the ambulance moves with the stretcher loaded and either rear door not closed and latched. |
| Paramedic avatar | Built in code from shapes (like the bystanders, more detailed), based on `art/concept/paramedic-player.png` |
| Students | No names or IDs; the debrief is for the current session only, nothing saved |
| Audio | Generated in code at runtime (no downloads, no licences) |
| Delivery | Each milestone on its own branch with passing tests; ask before merging into `main` |

## Milestone 16 — finish: hospital handover and the ambulance (ChatGPT's plan, phases 1 to 5)

| Step | What | Checked by |
|---|---|---|
| 16.1 Rear doors | Two doors, each **closed and latched**, **open and latched** against the side, or **open and swinging** (damped, nudged by the ambulance's motion). Aim at a door: OPEN DOOR → LATCH DOOR OPEN → CLOSE DOOR. Doors start latched open. LOAD needs both latched open. Driving with the stretcher loaded and a door not closed and latched: the stretcher slides out the back and the mannequin ends up on the road (non-graphic). The game pauses with RETRY FROM THE AMBULANCE. Logged as `cargo_fell_out`. | QA: each door's three states; LOAD blocked with a closed door; moving with an open door drops the cargo once and logs it; closed doors keep cargo through a drive |
| 16.2 Ambulance body | Body and cab a little wider (cargo walls ±1.35 m); open shelves on the right wall; the three equipment items start on the shelves. Holding an item and aiming at a shelf offers STOW, so it rides safely. | QA: items start stowed; take one; stow it again; stretcher LOAD still works; stowed items ride with the ambulance |
| 16.3 Wheels and badge | Dual rear tires (a second tire on each rear wheel: same physics, more realistic look) and a fictional **MORD** badge on the front | QA: 6 tire meshes; badge present; all driving checks still pass |
| 16.4 Hospital | Arrival (once only) → fade to black → new `hospital_interior.tscn`: a simple bay with a bed and a staff figure. The mannequin moves from the stretcher to the bed. Then the **MIST handover panel**: four rows, each marked "Awaiting approved scenario content", then CONTINUE to the debrief (Milestone 17). | QA: arrival triggers once; the hospital scene loads; handover finishes; RESTART and MAIN MENU work |
| 16.5 Avatar and views | Paramedic avatar built in code. While walking, VIEW toggles 1ST / 3RD person. In first person the avatar is hidden from the player's own camera only (render layer); everyone else sees it. In third person: orbit camera, held items carried in front of the avatar, reach measured from the avatar. | QA: avatar hidden in 1ST and shown in 3RD; interaction still works in 3RD; stretcher and driving cameras unchanged |

## Milestone 17 — Scenario, scoring and debrief (session only)

- New `scripts/game/debrief.gd` turns the event log into scored categories, each with a short reason:
  - **Equipment handling:** KOLE cracked? Hard drops?
  - **Stretcher handling:** hard impacts (new `stretcher_hard_impact` events).
  - **Loading and security:** doors closed and latched before moving; cargo fell out.
  - **Driving:** collisions (new `vehicle_collision` events), harsh braking, time over 30 km/h in town.
  - **Timing:** time to each objective.
- Clinical categories (scene safety, assessment, backup, handover accuracy) are listed as **"Not scored yet: awaiting approved protocol content"**, so nothing looks like medical instruction.
- Debrief screen after the handover: total, per-category score and reasons, "went well" and "to improve" lists, and the event timeline. Buttons: RESTART, MAIN MENU. Nothing saved.
- Scoring weights live in the scenario resource (`scoring_criteria`), so the maintainer can tune them without code.
- QA: a scripted clean run scores full marks on non-clinical categories; a run with a cargo fall and a hard impact loses the right points with the right reasons.

## Milestone 18 — Polish and demo build

- **Sound, generated in code** (`AudioManager` autoload): engine hum that follows speed, door latch, button click, KOLE crack, and the siren (used in 20). Master volume already exists.
- **Control tutorial:** short first-time tips (walk, look, interact, stretcher, drive), skippable, with a "show tips again" switch in settings.
- **Text size setting** (normal / large / extra large) for the status panel and buttons, plus captions for sound cues ("[siren]") for students who play muted.
- **Performance:** merge the many small boxes of each code-built car, truck and bystander into one mesh per material (the biggest draw-call cost measured so far), and report before/after numbers.
- **Clean demo:** launches to the main menu; no debug text in normal play; `THIRD_PARTY_NOTICES.md` stating that no third-party assets or code are used.
- QA: settings persist; text size applies; draw calls in the lot view drop; audio nodes exist and are silent at volume 0.

## Milestone 19 — Instructor spectator view

From the approved design, steps 10b.1 to 10b.4 (local only; the networking test 10b.5 comes later):
- Preparation: events record an actor; controls bind to a given player; a `Session` with the student; the student's body on its own render layer; the stretcher accepts any operator with the right methods.
- Free-fly spectator: invisible and without collisions, with its own joystick and LOOK pad, UP/DOWN and SPEED, and follow modes (student, stretcher, ambulance).
- Shown as **picture-in-picture**, switched on in settings ("Instructor view"). Measured cost reported.
- QA: spectator moves; has no collisions and isn't hit by aim rays; the student's view and controls are unchanged with it on; follow modes; it stays inside the world.

## Milestone 20 — Siren, emergency lights, traffic

- SIREN button while driving the ambulance: roof light bar flashes (glowing meshes, no real lights), and the generated siren sound plays.
- 4 to 6 simple traffic cars loop the town streets on fixed lanes. They are kinematic (cheap; no physics fights) and stop for anything in front.
- With the siren on and the ambulance close behind or approaching, they pull to the kerb and wait, then carry on. Logged for the debrief (siren use).
- QA: siren toggles lights and sound; traffic moves on its lanes; a car pulls over when the siren is on nearby and resumes afterwards; traffic never blocks the hospital bay.

## Order and checks

16.1 → 16.5, then 17, 18, 19 and 20, each on its own branch built on the previous one. After every step: the full QA suite, a whole-map drive (autopilot), and screenshots. Everything is computer-verified only, so each milestone also lists what to check on the iPad.

## Status (2026-11-29)

All five built by Claude Code, each on its own branch with passing tests: `m16-finish`, `m17-debrief` (both merged into `main`), `m18-polish`, `m19-instructor`, `m20-siren-traffic` (each built on the one before). Final suite: 116/116 QA checks in Godot 4.7.2. Every milestone still needs its iPad check (listed in `documentation/DEVELOPMENT_LOG.md`).
