# Wireless Racing Controller: Design

Date: 2026-12-16. Status: awaiting approval.

## Intent and why

Turn an Android phone into a wireless steering wheel for Windows racing games. Tilt the phone to steer. On-screen pedals and buttons do the rest. A small Windows app receives the input over Wi-Fi and presents it to games as a virtual Xbox 360 gamepad. Purpose (my reading, not confirmed): get a sim-racing feel without buying a wheel.

## Goals

- Steer by tilting the phone (landscape).
- Multitouch accelerator, brake, handbrake, gear up, gear down.
- Adjustable sensitivity and calibration (zero point, max angle, deadzone, response curve, smoothing).
- Real-time connection state and round-trip latency shown on the phone.
- Works in any Windows game that accepts an Xbox gamepad.
- Phone app in Flutter so an iPhone build is possible later.

## Connection: local network only (user decision)

Phone and PC talk directly over the local Wi-Fi/LAN with UDP. No internet, no cloud relay, no account, no USB, no Bluetooth.

- Both devices must be on the same subnet. A phone mobile hotspot that the PC joins also works.
- Router "AP/client isolation" or a guest network blocks phone-to-PC traffic. The Connect screen's failure message must name this.
- Receiver listens only on private-range addresses. It drops packets whose source is not RFC1918 (10/8, 172.16/12, 192.168/16) or link-local.
- Windows firewall rule is for the Private profile only, UDP port 9876. A Public-profile network blocks the app until the user marks it Private.

## Non-goals (v1)

- Internet play, relay server, USB, Bluetooth.
- Browser/web-app phone client. Decided against for v1: sensors need HTTPS, about 60 Hz cap, no raw UDP (WebSocket/TCP stalls on packet loss), tab must stay visible. Possible later "no-install mode".

- iOS release. Code stays portable. Nothing iOS-specific is built or tested.
- Force feedback / vibration from the game.
- Installer, code signing, auto-update, Play Store release.
- Auto-discovery, QR pairing, multiple phones, Bluetooth transport.
- Custom button layouts. Layout is fixed.

## Anti-goals

- Input lag the player can feel. Lag beats every other feature.
- A stuck accelerator or stuck steering when Wi-Fi drops.
- Anyone else on the LAN injecting inputs.

## Constraints

- Windows has no built-in virtual Xbox pad. The receiver depends on the ViGEmBus driver, installed once by the user. Its author archived it in 2023. It still works on Win10/11. Fallback is vJoy (weaker game support).
- Wi-Fi power save adds latency. Phone must request a low-latency Wi-Fi lock (Android 10+).
- Flutter's sensor package exposes raw accelerometer and gyroscope only. The fused game rotation vector needs a small native channel.
- Assumption: single user, home Wi-Fi, 5 GHz, PC on same router (wired is best).

## Approaches considered

1. Native Kotlin phone app + C# receiver. Best sensor and touch control. Two languages, no iPhone path.
2. **Flutter phone app + C# receiver. Chosen by user.** One phone codebase that can later reach iPhone. Risks: sensor and multitouch lag.
3. React Native phone app + C# receiver. Rejected: needs a third-party native library for UDP, JavaScript bridge adds jitter.
4. Phone as Bluetooth HID gamepad. Rejected: not Wi-Fi, flaky across phone brands, no latency readout.

Flutter over React Native (my call): UDP is in the Dart standard library (`RawDatagramSocket`), the `Listener` widget gives raw per-finger touch events with no gesture delay, and there is no bridge.

How the two Flutter risks are handled:
- Sensor: small Kotlin `EventChannel` streams `TYPE_GAME_ROTATION_VECTOR` (about 30 lines). Dart does the rest.
- Multitouch: use `Listener` with pointer events, not buttons with tap gestures. Pedals respond on pointer-down. Test that accelerator, brake and a steer-tilt work at the same time.
- Jitter: send from a fixed timer at 120 Hz. Measure real send interval during milestone 2. If jitter is bad, move sending to a separate isolate.
- Sensor rate: declare `HIGH_SAMPLING_RATE_SENSORS` in the Android manifest and request the fastest sensor rate. Without it Android 12+ caps sensor rate (NexPad needs it for 200 Hz gyro).
- Exit rule (milestone 2 gate): every comparable open-source app found (DriveLink, NexPad) is native Kotlin. No Flutter example found. User decision: latency is not a top concern, so there is no numeric jitter limit. If steering feels laggy or unreliable in a real game, replace only the phone app with Kotlin. Receiver and packet format stay unchanged.

## Architecture

```
Phone (Flutter)                                PC (C#, .NET 8, WinForms)
 rotation vector -> steer angle -> calibrate     UDP listen
 Listener: pedals/buttons          UDP ->        check magic+token, drop old seq
 120 Hz timer builds state packet                -> ViGEm Xbox 360 pad -> game
 ping every 1 s  <----- echo ------------------  echo ping packets
 watchdog: no echo 1 s = "disconnected"          watchdog: no packet 250 ms = release all
```

### Packet (UDP, little-endian, port 9876 by default)

State, 16 bytes: magic `0x52 0x43`, type `0x01`, version, seq u16, token u32, steer i16 (-32768..32767), throttle u8, brake u8, buttons u16 (bitmask: handbrake, shift up, shift down, 13 spare).

Ping, 12 bytes: magic, type `0x02`, version, token u32, phone timestamp u32 (ms). Receiver echoes it unchanged. Phone computes round trip. One-way estimate shown as RTT/2 and labeled as an estimate.

Rules: receiver ignores wrong magic, wrong token, wrong length, and a state packet whose seq is older than the last accepted one (wrap-aware). Token is a random 32-bit value shown in the receiver window, typed once on the phone.

### Gamepad mapping

| Phone | Xbox 360 |
|---|---|
| Tilt | Left stick X |
| Accelerator | Right trigger |
| Brake | Left trigger |
| Handbrake | A |
| Shift up / down | RB / LB |

The user can remap in the game. In-app remap is out of scope.

### Phone app

Screens: Connect (IP, port, token, Connect button, remembered), Drive (full-screen landscape), Settings (sheet over Drive).

Drive layout (landscape): left side brake pedal (large, bottom), right side accelerator pedal (large, bottom), centre top status bar (connected dot, latency ms), handbrake and shift buttons on the right edge above the accelerator. Screen stays on. Orientation locked to landscape, both directions handled (steer sign flips).

Steering: derive the steer angle from the gravity direction implied by the rotation vector, about the axis perpendicular to the screen. Then: subtract the calibrated zero, apply deadzone, divide by max angle, clamp to -1..1, apply curve `sign(x)*|x|^k`, low-pass smooth. Settings: max angle 30-120 degrees (default 60), deadzone 0-10 percent (default 2), curve exponent 0.5-2.0 (default 1.0), smoothing 0-1 (default 0.3). "Calibrate" sets zero to the current angle. Settings persist locally.

Connection: UDP is connectionless, so "connected" = a ping echo seen in the last 1 s. Low-latency Wi-Fi lock is taken on Drive entry and released on exit.

### Windows receiver

One small WinForms window: shows PC IP address(es), port, token, status (waiting / connected), last latency, and live bars for steer and pedals (also serves as the test tool). Uses the `Nefarius.ViGEm.Client` NuGet package. On startup it checks the driver is installed and shows a clear message with the install link if not. Watchdog: no valid state packet for 250 ms sets stick centre, triggers 0, buttons up. Windows firewall: the app tells the user to allow private-network access on first run.

## Milestones (each ends with something that runs)

1. Receiver alone: a Dart or Python script sends test packets, receiver moves the virtual pad, confirmed in a gamepad tester and the Windows "Set up USB game controllers" panel.
2. Flutter app sends fixed fake values at 120 Hz. Measure real send interval and RTT.
3. Real tilt with calibration and settings.
4. Touch controls with simultaneous multitouch.
5. Connect screen, persistence, ping/latency indicator, disconnect handling.
6. Play a real racing game for 20 minutes. Tune defaults.

## Testing

- Receiver: unit tests for packet parse (good, bad magic, bad token, short, old seq, seq wrap) and for the state-to-gamepad mapping, using a fake pad interface.
- Phone: unit tests for packet encode (byte-exact against the same sample bytes the receiver tests use) and for the steering math (zero, deadzone, clamp, curve, sign flip).
- Manual: gamepad tester, then a real game. Pull the Wi-Fi mid-drive: pad must release within 250 ms.

## Ship with the app

- `GAME-TIPS.md`: in-game steering settings. Games add their own steering smoothing, which feels like lag. Start values from AndroidSteering for Assetto Corsa: steering speed 1, gamma 1.8, filter 0.8, deadzone 0. Forza Horizon 4: deadzone inside 0, outside 100. Verify on real games, these are third-party values.

## v2 notes

- Web client (user decision: planned for v2, Flutter first). Same receiver gains an HTTPS + WebSocket endpoint and a self-signed certificate. Keep the packet format and the receiver's input-handling code shared, so only the transport differs. Known costs: certificate warning on each phone, sensors need HTTPS, about 60 Hz sensor cap, tab must stay visible, WebSocket stalls on packet loss.

- Rumble return: ViGEm reports game rumble. Send an 8-byte packet back so the phone vibrates (NexPad does this).

## Left to the builder

- Exact sign and axis conventions of the rotation vector in each landscape direction.
- Final send-timer approach if Dart jitter is too high.
- Visual style of the Drive screen.
- Whether to add a tray icon.

## My calls to check

- Personal-use scope: no installer, no signing. (User has not yet answered whether it is shared.)
- Plain IP + token entry for v1 instead of QR/discovery.
- Token is a pairing guard, not encryption. Fine for a home LAN.
- 120 Hz send rate, 250 ms receiver watchdog, 1 s phone watchdog.
- C# / .NET 8 WinForms for the receiver.
