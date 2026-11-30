# Plan — Milestone 21: Ambulance Patient-Compartment Access

**Status: planning only. Do not implement until the owner approves this plan and the open decisions below.**

## Repository checkpoint

- Claude's `main` has reached **Milestone 20**. The latest fetched commit before this planning change was `06ce806` (`Merge main (ChatGPT handoff notes) into m20-siren-traffic`).
- Milestones 18–20 are implemented; computer QA is reported as 117/117 in Claude's handoff. iPad validation remains outstanding.
- The current ambulance already has latched/swinging rear doors, three bag shelves, a raised cargo floor, a sloped visual-only rear ramp, and a 2.9 m wide body. It does **not** currently support a player walking through the cargo bay or sitting in the rear.
- The player can drive from the front cab; the existing project is single-player and has no partner or autonomous ambulance driver. Keep this constraint visible when planning an occupied rear seat.

## Goal

Let the player clearly understand and operate the rear doors, walk into and out of the parked patient compartment, access the stored bags, and sit in an “air chair” at the head of the stretcher—without the stretcher blocking the walking route. Keep all existing stretcher loading, cargo security, driving, siren, and touch controls working.

## Proposed work sequence

### 21.1 — Make the rear doors legible and easy to target

- In the parked/loading state, leave each door latched open but rotate it about **10 degrees away from lying flush against the ambulance side**. Confirm the chosen sign and angle against both left and right door transforms so the panels are visible from behind and still clear the stretcher's loading envelope.
- Extend the visible hinge along nearly the full door height and enlarge the door's aim `Area3D` to cover most of the rear opening vertically. Keep aim areas on the existing interaction layer; do not make the hinges or aim volumes block walking or stretcher loading.
- Keep the current door state rules: both doors latched open for loading, both closed and latched for safe transport, and unsecured cargo consequences unchanged.

### 21.2 — Make the rear bay physically walkable

- Add collision to the ramp and verify a continuous, walkable surface from ground to cargo floor. The current ramp is a mesh without collision, so visuals alone will not let `PlayerController` walk up it.
- Preserve adequate head clearance for the existing player collision capsule/avatar (target at least the capsule height plus a small clearance margin). Measure before changing roof height; the current body may already be tall enough.
- Keep a clear passage beside the loaded stretcher and shelves. Check doors, rear bumper, wheel/ground clearance, and collision layers from both first- and third-person views.

### 21.3 — Deploy and stow the ramp safely

- Add explicit deployed/stowed ramp states and a short, readable animation, with a contextual **STORE RAMP** / **DEPLOY RAMP** interaction.
- Auto-stow when the player enters the **driver's seat / starts driving**, not merely when they walk into the patient compartment. Never retract the ramp under a player standing on it or in its sweep area.
- Keep the ramp deployed for parked loading and cargo-bay entry. Driving remains blocked until the ramp is safely stowed.
- **Geometry checkpoint:** the cargo floor is about 0.3 m above the road. A perfectly horizontal board cannot meet both ground and floor without a step or a gap. During blockout, choose either a longer, low-gradient bridge or a level platform with a short, safe transition. Avoid leaving an unsupported edge or a sudden tall step.

### 21.4 — Reach and use the existing equipment shelves from inside

- Reuse the current `STOW` / `TAKE` and shelf-slot system. Adjust aim reach/occlusion only as needed so a player inside the bay can select bags reliably from the aisle or chair.
- Verify shelf access with the stretcher present, with both doors open, and from the proposed air-chair position. Do not duplicate the bags or introduce new inventory rules without need.

### 21.5 — Add the air chair and seated interaction

- Place a simple, non-branded seat at the forward/head end of the stretcher, keeping the stretcher transfer/load path and an exit aisle clear.
- Add clear **SIT IN AIR CHAIR** / **STAND UP** interactions, a stable seated pose/camera, and safe transition back to walking. Ensure seat occupancy prevents closing a door or stowing the ramp through the player's body.
- The chair is a player-positioning feature only. Do not add airway procedures, readings, treatment, or other clinical instructions without approved scenario content and qualified review.

### 21.6 — Integration and verification

- Add QA for initial door angle on each side, door aim coverage at low/middle/high points, walk-in/out collision, ramp deployment/stow interlocks, shelf access from the bay, chair sit/stand, and regressions for stretcher loading, cargo security, driver entry, and siren controls.
- Run the complete QA suite in Godot, then validate the whole route and touch interactions on the target iPad. Report these as separate checks.

## Acceptance criteria

- From behind the parked ambulance, both rear doors are visually distinct from the side panels and obviously closeable; the target angle is approximately 10 degrees off the side-latched pose without narrowing the stretcher opening.
- The door hinges read as full-height and the interaction target works across most of the door height without stealing aim from the stretcher, ramp, or shelves.
- The player can walk up into and back out of the parked cargo bay on a collision-supported ramp, with sufficient headroom and no snagging on the stretcher or shelves.
- The ramp can be stowed manually and automatically on driver entry; it never retracts under the player, and the ambulance cannot depart with it deployed.
- The player can take and stow the existing bags from inside the bay.
- The player can sit in and stand from the air chair without clipping or blocking the stretcher/exit; existing vehicle and mission controls remain functional.
- The patient remains a neutral training mannequin unless approved clinical scenario content is supplied.

## Decisions to confirm before implementation

1. **Air-chair travel:** The current single player is also the ambulance driver; there is no partner medic or AI driver. This plan supports entering and sitting in the chair while parked. If the player must ride in the rear while the ambulance moves, choose who drives before implementation (for example, add an approved driver/partner system or keep the rear seat stationary-only). Do not silently let one avatar occupy both seats.
2. **“Level” ramp:** choose the ground-to-floor transition (long shallow bridge vs. horizontal platform with a low transition) after a collision blockout. A horizontal plane alone would float above the ground.
3. **Door angle:** validate the approximate 10-degree visual offset from a rear camera; treat it as a target, not a final fixed value, if it collides with shelves, traffic, or the stretcher.
