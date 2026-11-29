# Planning: Hospital Handover, Ambulance Security, and Paramedic Avatar

**Status:** Planning only. No gameplay code or scenes have been changed for these features.

This plan is based on the current `main` project: Godot 4.7.2, GDScript, Mobile renderer, touch-first iPad controls. The current loop ends when the loaded ambulance stops in the hospital bay. The stretcher is removed from physics after loading and rides as ambulance cargo; the ambulance currently has four wheels and a generic body; the player uses a first-person camera and a simple body mesh.

## Refined implementation prompt

> You are an expert Godot 4.7.2 and GDScript developer working in the existing Paramedic Simulator project on `main`. Plan and implement the following as small, testable increments, preserving the current touch controls, vehicle/stretcher loading flow, `GameState` event logging, and iPad performance. Use built-in Godot features and plain GDScript only; add no plugins, external dependencies, or C#. Read the relevant project documentation and scenes before editing. Do not commit or push unless asked.
>
> 1. **Hospital mission ending:** When the ambulance reaches the hospital bay with the patient loaded, complete the mission once, fade to black, transition directly to a new, simple hospital interior, then play a clear, non-graphic patient handover animation. Provide a reliable way to restart or return to the menu. Do not invent clinical findings, diagnosis, treatment, or protocol content; use only approved scenario material, and keep the mannequin placeholder neutral until qualified review.
> 2. **Ambulance rear doors and cargo security:** Make the rear doors individually interactable. Each door can be closed and latched for transport, or opened and latched fully against the ambulance sides for loading. A door that is open but not latched swings back and forth with a damped, readable motion. Driving with the rear doors unsecured must give clear feedback; the stretcher becomes unsecured and the mannequin can fall out as a non-graphic gameplay consequence. Secured doors keep the stretcher and patient safely in the cargo bay. Record relevant door/cargo events for the mission log.
> 3. **Ambulance body, shelves, and equipment:** Widen the ambulance body enough for the stretcher and practical storage, while preserving clearance and stable handling. Add simple open or see-through shelves inside the patient compartment and visibly store the existing bags there. Keep shelves and bags visible from the relevant player/camera views, avoid blocking stretcher loading, and use shared, low-cost materials and geometry.
> 4. **Vehicle details:** Give the ambulance a dual-wheel rear axle (two tires on each side at the rear) and a clearly readable fictional `MORD` badge on the front. Preserve the existing Godot vehicle controls and tune suspension/traction to suit any body or wheel changes.
> 5. **Paramedic avatar and camera:** Add a suitable paramedic character/avatar skin for third-person play. Provide a third-person view in which the avatar is visible and a first-person view in which the avatar mesh is hidden to prevent camera clipping. Keep the existing touch look/move controls, sensible camera transitions, and driving/stretcher camera modes working.
>
> Implement only after the plan, unresolved design choices, and project dependencies have been reviewed. For every phase, add or update QA coverage, run script/scene checks, and distinguish editor checks from actual iPad playtesting. Keep changes focused and document any remaining device-only validation.

## Proposed implementation phases

### 0. Confirm design and inventory

- Inspect existing player, ambulance, `GameState`, mission-end, camera, bag, and QA structures before implementation.
- Confirm the hospital interior's minimum scope: ambulance-bay entrance, one patient bed, and enough room for a short handover animation; defer detailed clinical dialogue and medical treatment.
- Find whether a suitable avatar model/skin is already in project assets. If not, agree on the visual target before adding or generating an asset.
- Decide the exact unsafe-driving trigger for unsecured doors/cargo and the recovery flow after the non-graphic fall. Do not invent a clinical penalty.

### 1. Hospital transition and handover vertical slice

- Make hospital arrival a one-shot mission-completion transition, protected against repeated physics ticks or duplicate events.
- Add a reusable touch-friendly fade overlay and a new lightweight hospital-interior scene.
- Transition from the bay to the interior after the fade, stage the mannequin/stretcher, and play a short, readable handover animation.
- Preserve the objective/event log and make restart/menu navigation work from the completed state.
- Keep clinical report content as placeholders until approved scenario data is available.

### 2. Ambulance dimensions, shelves, and MORD styling

- Widen the visual body and matching collision geometry together; validate the cab, load zone, ramp, cargo pose, parking bay, and door clearance.
- Add low-cost open/slatted or transparent-faced shelves and attach the existing bags as visible cargo rather than duplicating them.
- Add the `MORD` front badge as simple geometry/text, clearly fictional and legible at normal gameplay distance.
- Verify player, stretcher, and vehicle collisions, loading alignment, and visibility through relevant views.

### 3. Dual rear wheels and vehicle tuning

- Add one additional tire per side at the rear axle, updating wheel visuals and wheel configuration while keeping the axle and body collision clear.
- Tune rear wheel spacing, suspension, traction, center of mass, and steering only as needed; avoid changing the proven joystick input model.
- Regression-test acceleration, steering, braking, reverse, stopping in the hospital bay, and loaded-cargo following. Check for wheel/body clipping and unstable bounce.

### 4. Door interaction, latches, and secured cargo

- Implement explicit per-door states: **closed and latched**, **open and latched to the side**, and **open/unlatched and swinging**. Use clear contextual touch prompts and feedback.
- Use a stable, damped swing animation for unlatched doors; avoid uncontrolled rigid-body jitter on iPad.
- Make the parked loading state usable with doors latched open; require the doors to be closed and latched for secure transport.
- Connect door/cargo state to the existing loaded stretcher and mannequin without relying on disabled physics bodies to move. Define the unsecured-cargo motion and fall/recovery as a deliberate, non-graphic sequence and record it once in `GameState`.
- Test doors independently, including one closed/one open, both open, both latched to the sides, and both closed and latched.

### 5. Third-person avatar and first-person visibility

- Add/prepare the avatar visual separately from the player collision body so appearance changes do not alter movement physics.
- Add an explicit first/third-person view toggle or contextual camera control; retain the current first-person default unless the project owner chooses otherwise.
- In third person, use a comfortable follow camera and show the avatar. In first person, hide the avatar render mesh (not its collision body), prevent head/mesh clipping, and keep the held-item view usable.
- Preserve stretcher camera and vehicle camera handoffs; test enter/exit driving and camera transitions in both walking modes.

### 6. Integration, QA, and iPad validation

- Add focused QA checks for one-shot arrival, scene transition/restart, door-state logic, cargo security, wheel count/configuration, and camera/avatar visibility.
- Run the existing QA suite and Godot script/scene checks after each phase.
- On iPad/Xogot, validate touch interaction size and reach, door animation stability, readability, third-person comfort, frame rate, and the full mission from menu through handover. Computer/editor results do not substitute for this device pass.

## Acceptance criteria

- Arrival triggers a single mission completion, fades to black, opens the hospital interior, and reaches a handover animation without a black-screen stall; restart and return-to-menu remain available.
- The patient handover is visual and non-graphic; no unapproved clinical claims or treatment instructions are introduced.
- Each rear door can be operated independently, latched open against the side, or closed and latched. Unlatched doors visibly swing with damping; latched doors remain in position.
- Closed-and-latched doors secure the stretcher and mannequin during the complete route. Driving with unsecured doors produces the agreed warning and consequence, with a recoverable, non-graphic patient fall and a logged event.
- Both bags are stored visibly on internal shelves; they do not obstruct the stretcher, door operation, or loading/unloading.
- The ambulance is visibly wider without clipping the road/garage/parking environment; the rear has dual tires on both sides and the front badge reads `MORD`.
- Third-person shows the avatar; first-person hides its visual mesh without disabling collisions. Switching views does not break movement, stretcher operation, driving, or camera transitions.
- Existing QA remains green, and iPad validation is recorded separately.

## Risks and decisions to settle before coding

1. **Unsecured cargo consequence:** choose the speed/time/turn threshold that releases the stretcher, and whether the player can recover at the roadside or must restart the mission. Recommended: warn immediately, then use a clear, forgiving threshold rather than causing an instant fall at the first movement.
2. **Avatar art:** determine whether a project asset is available and whether a stylized paramedic model is acceptable. Keep the player collision capsule independent of the visual rig.
3. **Hospital handover content:** animation can be built with the neutral mannequin now; any MIST dialogue, assessment, treatment, or scoring content requires approved scenario material and qualified review.
4. **See-through storage:** prefer open/slatted shelves for Mobile-renderer simplicity. Confirm whether "from the inside" means visible from the ambulance cargo bay, cab camera, or both before final placement.
5. **Vehicle width:** validate clearance against the current town, road, hospital canopy, garage/parking area, and stretcher load zone before locking dimensions.
