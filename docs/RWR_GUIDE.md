# Quick guide: radar warning receiver (RWR) (`v3.1.1`)

*A-29B Super Tucano – DCSBrasil. Simulation use only.*

> **To silence the RWR, click the `WARNING` light on the instrument panel. It is also a button, and it works even when the light is not flashing.** With a radar lock only, the tone sounds and the light stays off: click it anyway.

## 1. What you hear and see

| Threat | Sound | `WARNING` light | `EW` page |
|---|---|---|---|
| New radar | one short double beep | off | the name of the radar |
| Radar lock | lock tone, repeated | off | `LOCK` after the name |
| Radar guiding a missile | launch tone, repeated | **flashes** | `LAUNCH` after the name |

The light also flashes for the other warnings of the aircraft, such as fire.

## 2. Silence the tone
- Click the `WARNING` light. The tone stops at once, also while the radar is still locked on you. If the light was flashing for the launch, it stops too.
- The tone comes back if the threat gets worse (a lock becomes a launch), or if you are locked again after more than 3 seconds without a lock.
- If you do not click, the tone stops by itself 1 second after the `EW` page no longer shows the threat.

## 3. Good to know
- **A radar that is destroyed or turned off stays on the `EW` page for about 7 seconds.** Without a click, the tone goes on for about 8 seconds after that radar is gone.
- **New radar beep:** it is not played over the lock or launch tone. A radar that disappears and comes back within 30 seconds does not beep again.
- After you silence a lock, a second radar that locks on you does not start the lock tone again. If that radar is new, you hear the beep.
- The receiver does not tell friend from foe: a friendly radar beeps too.
- **Volume:** the `Volume` knob of the audio panel changes the RWR together with the voice and the other alarms, and never below 40%. The `Missile` knob is only for the AIM-9.
