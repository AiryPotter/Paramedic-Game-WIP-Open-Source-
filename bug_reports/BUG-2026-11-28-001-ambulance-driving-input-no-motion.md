# BUG-2026-11-28-001 — Ambulance Acceleration Produces No Vehicle Movement

**Status:** Fixed in the repo (Claude Code, 2026-11-28) — iPad verification pending  
**Severity:** High — blocks the ambulance-driving gameplay sequence  
**Reported:** 2026-11-28  
**Reporter environment:** iPad running Xogot; Godot project scene shown as `qa_runner`  
**Affected feature:** Ambulance driving with a patient/stretcher loaded  
**Evidence:** `evidence/IMG_0123.png` in `paramedic_bug_reports.zip` on branch `AiryPotter-bug-report-1` (not copied here: it also shows the iPad's sidebar)

---

## 1. Summary

When the patient and stretcher are loaded into the ambulance and the player enters/drives the vehicle, pressing or holding the **ACCELERATE** control does not move the ambulance forward. The player/camera does not travel forward with the vehicle, and the patient and stretcher remain stationary as well.

The visible driving HUD reports:

```
DRIVING · 0 km/h actual / 53 target
THR 0.0 · REV 0.0 · STR 0.0 · TrainingFloor
```

The screenshot shows the ambulance in the driving state, the **ACCELERATE** and **BRAKE / REVERSE** controls, a chase-view control, and a **STOP TO EXIT** button. The vehicle appears stationary. The HUD indicates a target speed of 53 while actual speed remains 0 km/h at the captured moment.

This report records the observed behaviour. It does not assert a confirmed root cause.

## 2. Preconditions

1. Start the game and reach the training area.
2. Complete the patient handling sequence.
3. Secure the patient on the stretcher.
4. Load the stretcher/patient into the ambulance.
5. Enter the ambulance's driving mode.
6. Confirm the driving HUD and vehicle controls are visible.

## 3. Steps to reproduce

1. Enter ambulance driving mode with the patient and stretcher loaded.
2. Ensure the game is not paused.
3. Press and hold **ACCELERATE**.
4. Observe the actual-speed HUD value.
5. Observe the ambulance's world position and orientation.
6. Observe the chase camera/player viewpoint.
7. Observe the loaded stretcher and patient relative to the ambulance.
8. Repeat after exiting and re-entering driving mode, if necessary.

## 4. Expected result

- Accelerator input should produce positive throttle.
- The ambulance should accelerate from rest and move forward through the training environment.
- The actual-speed HUD should increase toward the target speed.
- The chase camera should follow the moving ambulance while maintaining its intended relative position and orientation.
- The loaded stretcher and patient should remain secured inside the ambulance and travel with it without drifting, detaching, or remaining behind.
- Steering and braking should remain functional during movement.

## 5. Actual result

According to the reporter:

- The ambulance does not move when **ACCELERATE** is used.
- The camera/player viewpoint does not move forward with the vehicle.
- The patient and stretcher do not move with the ambulance.
- The driving sequence therefore cannot be completed.

The supplied screenshot shows the driving interface active and the HUD reading **0 km/h actual / 53 target**. It does not show the Output or Debugger panel, so no engine exception or script error has been established.

## 6. Systems to inspect

The following are investigation targets, not confirmed causes:

1. **Driving input capture**
   - Confirm the accelerate button updates the intended throttle/input state.
   - Confirm touch press, hold, and release events reach the vehicle controller.
   - Check whether the UI button overlays, input filters, or touch-index handling consume the input.

2. **Vehicle dynamics / physics**
   - Inspect the vehicle controller's physics update and throttle-to-force/velocity path.
   - Confirm engine force is applied to the correct body and in the intended forward direction.
   - Check brake state, handbrake state, gear state, engine-enabled state, and any movement lock.
   - Confirm physics processing is active and the vehicle body is not frozen or continuously reset to zero velocity.

3. **Driving-mode state transition**
   - Check entry into and exit from driving mode.
   - Confirm the controlled vehicle reference points to the ambulance instance, not another vehicle or a stale/freed node.
   - Check whether target speed is being set independently of the actual vehicle velocity.

4. **Camera/player following**
   - Confirm the chase camera follows the ambulance's global transform or a stable vehicle-mounted camera target.
   - Check whether camera position is being overwritten by the on-foot player controller while driving.
   - Check update order and whether camera mode is correctly switched when entering the vehicle.

5. **Loaded stretcher and patient attachment**
   - Confirm the stretcher remains parented to the ambulance after loading.
   - Confirm the patient remains parented to the stretcher's deck assembly.
   - Inspect global-transform preservation during reparenting and any scripts that continue to write world positions after loading.
   - Verify the vehicle and cargo are not being simulated as independent bodies after loading.

6. **HUD telemetry**
   - Trace the source of target speed (53) and actual speed (0 km/h).
   - Confirm throttle and steering telemetry correspond to current input and physics state, rather than stale or disconnected values.

## 7. Diagnostic information required

Capture the following during a reproduction attempt:

- Output tab immediately after pressing and holding ACCELERATE.
- Debugger errors and stack traces, if any.
- HUD values before, during, and after a 2–3 second accelerator hold:
  - target speed
  - actual speed
  - throttle
  - reverse
  - steering
  - gear / engine state, if available
- Whether the accelerator button visually changes state while pressed.
- Whether the ambulance's transform changes at all.
- Whether the vehicle can move before loading a stretcher/patient.
- Whether the vehicle can move with the stretcher loaded but without the patient, if that configuration is supported.

## 8. Acceptance criteria

The defect is resolved when all of the following pass on the target iPad/Xogot build:

- [ ] Pressing and holding ACCELERATE from rest produces positive throttle.
- [ ] Actual vehicle speed rises above 0 km/h.
- [ ] The ambulance visibly translates forward.
- [ ] Chase camera follows the ambulance smoothly and does not remain at the departure point.
- [ ] The loaded stretcher and patient remain correctly secured and move with the ambulance.
- [ ] Steering changes vehicle direction while moving.
- [ ] BRAKE / REVERSE reduces forward speed and enables reverse as designed.
- [ ] Releasing the accelerator stops adding drive force.
- [ ] Exiting driving mode returns the player to the expected position without breaking vehicle/cargo state.
- [ ] No new Output or Debugger errors occur during the test.

## 9. Regression tests recommended

- Driving with no stretcher loaded.
- Driving with an empty stretcher loaded.
- Driving with patient secured on the stretcher.
- Re-entering driving mode after exiting.
- Repeating accelerator, brake/reverse, and steering touch inputs using separate fingers.
- Testing at low and high frame rates supported by the project.

## 10. Resolution history

| Date | Change / test | Result |
|---|---|---|
| 2026-11-28 | Initial report created from user reproduction and screenshot | Open; root cause not yet diagnosed |
| 2026-11-28 | Claude Code: driving built into the repo from the earlier driving starter; two causes reproduced and fixed; 13 driving QA checks added (see Resolution) | Fixed in the repo; 71/71 QA checks pass in Godot 4.7.2 on a computer; iPad check pending |
| 2026-11-28 | The iPad's own driving code reached GitHub (`merged-edition`, 646fd24). Cause reproduced on it (see section 12) | iPad code's cause confirmed. `main` keeps the working driving; the iPad's town map was moved onto it; 75/75 QA checks pass |

---

**Instruction for investigating AI/developer:** Reproduce the issue before changing code. Trace the full path from the on-screen ACCELERATE control, through driving input state and vehicle physics, to the ambulance transform and chase-camera target. Then verify loaded cargo transform inheritance. Do not solve this by moving only the camera or by changing the HUD's displayed speed; actual vehicle movement and cargo attachment must work.

---

## 11. Resolution (Claude Code, 2026-11-28)

**What could and could not be inspected.** The driving code in the screenshot (ACCELERATE and BRAKE / REVERSE buttons, `VIEW: CHASE`, the `THR · REV · STR` HUD, the road with cones and walls) was written on the iPad and never reached GitHub. No branch contains it, so that exact code could not be reproduced or debugged. Instead, driving was built into the repo from the earlier driving starter (`claude_suggestions/2026-11-27-suggested-code/starters/ambulance_controller.gd`), with the developer's decisions: joystick only, real wheels and suspension, and a road to a hospital bay. Each acceptance criterion was then checked against that code.

**Confirmed causes, reproduced and fixed in the repo's code:**

1. **Loaded stretcher and mannequin stay behind (criterion 5).** Reproduced by the new QA check: after 2 s of driving, the stretcher was 6.2 m from where it should be inside the ambulance. Cause: the loaded stretcher is a *frozen* `RigidBody3D`. A frozen body writes its own world position back every physics step, so being a child of the moving ambulance does not carry it along. Fix: once loaded, the stretcher leaves the physics world (`process_mode = DISABLED`), together with the mannequin and any bags stuck to its pad, and moves exactly with the ambulance (`scripts/stretcher/stretcher_controller.gd`, `_on_ambulance_load_finished`). Measured after the fix: 0.000 m drift.
2. **Getting out jolted the ambulance (criterion 9).** Reproduced: the ambulance turned 0.15 rad in one frame when the player got out. Cause: collision layers change at once, but a moved body's new position reaches the physics engine only at the start of the next tick, so the player's body was still in the cab for one step. Fix: collisions return one tick later (`scripts/player/player_controller.gd`). Measured after the fix: 0.000 rad.

**Likely cause on the iPad (not confirmed: its code was not available).** The HUD showed `THR 0.0` while ACCELERATE was held, so the press never became throttle; the vehicle physics were not reached at all. In Godot, on-screen `Button`s on a touch screen only react to the *first* finger (touches are turned into mouse events, and there is only one mouse), and a button's `pressed` signal fires on *release*, not while held. If the driving code read ACCELERATE through either, holding it, or holding it while a thumb is on the steering stick, gives no throttle. The repo's driving avoids both: the movement joystick drives, and it tracks each finger by its touch index (`ui/mobile_controls.gd`).

**Acceptance criteria, checked on a computer (Godot 4.7.2, headless, iPad-sized view, 60 fps):**

| Criterion | Result | QA check |
|---|---|---|
| Joystick up from rest gives throttle | Pass | Joystick up drives the ambulance forward |
| Actual speed rises above 0 | Pass (22 km/h after 2 s) | same |
| Ambulance moves forward | Pass (6.2 m in 2 s) | same |
| Chase camera follows | Pass (11.3 m behind) | Chase camera follows the ambulance |
| Stretcher and mannequin ride along | Pass (0.000 m drift) | Loaded stretcher and mannequin ride with the ambulance |
| Steering turns it | Pass | Joystick right steers right |
| Brake, then reverse | Pass | Joystick back brakes to a stop; Holding back after stopping reverses |
| Letting go stops drive force | Pass | Releasing the joystick stops driving input |
| Getting out works, no cargo or vehicle disturbance | Pass | EXIT puts the player beside the driver's door; Getting out does not jolt the ambulance |
| No errors | Pass (no script errors in the run) | whole suite |

**Still to verify on the iPad:** the same checks with real fingers, especially steering and braking while a second finger rests on the LOOK pad, and the frame rate on the road.

## 12. The iPad's own code, confirmed (Claude Code, 2026-11-28, later)

The iPad's driving code later reached GitHub on `merged-edition` (commit 646fd24), and the bug was reproduced on it in Godot 4.7.2. In that version the ambulance is a scripted `CharacterBody3D`, not a wheeled vehicle. Holding the accelerator raised the target speed to 11.9 m/s after 2 s, but the ambulance did not move at all, and its last collision was `TrainingFloor`, exactly as in the screenshot.

**Cause (confirmed):** the ambulance's collision shapes sat at floor level. `VehicleBaseCollision`'s bottom was at y = 0.0, and `FrontBulkheadCollision`'s was 5 mm *into* the floor. The script also set the ambulance's height to the floor's height after every move. So every attempt to move forward started inside the floor, and Godot's character movement stopped it there. A test move of 5 cm forward reported "blocked by TrainingFloor, normal (0, 1, 0)".

**Resolution:** the developer chose to keep `main`'s wheeled driving, whose body sits 0.3 m up with only the wheels touching the ground, and to bring the iPad's town map over to it. `merged-edition` is left unchanged for reference.
