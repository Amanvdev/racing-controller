# Wireless Racing Controller Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An Android (Flutter) app that steers by phone tilt and sends pedal/button input over the local network to a Windows receiver that presents a virtual Xbox 360 gamepad.

**Architecture:** Phone sends a 16-byte UDP state packet at 120 Hz plus a 1 Hz ping. A C# receiver validates packets (magic, version, token, LAN source, sequence), maps them to a ViGEm Xbox 360 pad, echoes pings, and releases all inputs after 250 ms of silence. Receiver logic (`ReceiverCore`) is pure and testable; sockets, ViGEm and WinForms are thin shells around it.

**Tech Stack:** Flutter (Dart) with a small Kotlin plugin; C# .NET 8 WinForms, `Nefarius.ViGEm.Client`, xUnit; ViGEmBus driver on the PC.

**Spec:** `docs/superpowers/specs/2026-12-16-wireless-racing-controller-design.md`

## Global Constraints

- Transport: UDP, local network only, default port `9876`. No internet, USB, Bluetooth.
- State packet: 16 bytes, little-endian: magic `0x52 0x43`, type `0x01`, version `1`, seq u16, token u32, steer i16, throttle u8, brake u8, buttons u16.
- Ping packet: 12 bytes, little-endian: magic `0x52 0x43`, type `0x02`, version `1`, token u32, timestamp u32 (ms). Receiver echoes it unchanged.
- Buttons bitmask: bit0 handbrake, bit1 shift up, bit2 shift down.
- Gamepad mapping: steer = left stick X, throttle = right trigger, brake = left trigger, handbrake = A, shift up = RB, shift down = LB.
- Send rate 120 Hz. Receiver watchdog 250 ms. Phone "connected" = ping echo seen within 1 s.
- Receiver accepts only RFC1918 (10/8, 172.16/12, 192.168/16) or link-local sources. Ignores wrong magic, version, token, length, and a state packet whose seq is older than the last accepted (wrap-aware).
- Steering settings and defaults: max angle 30-120 degrees (60), deadzone 0-10 percent (2), curve exponent 0.5-2.0 (1.0), smoothing 0-1 (0.3). Order: normalize, deadzone, curve, smooth. Persisted locally.
- Phone: landscape only (both directions), screen stays on, low-latency Wi-Fi lock while driving, manifest declares `HIGH_SAMPLING_RATE_SENSORS`.
- Windows firewall: Private profile, UDP 9876. Receiver shows a clear message if ViGEmBus is missing.
- Milestone 2 exit rule: no numeric jitter limit. Replace the phone app with Kotlin only if steering feels laggy or unreliable in a real game.

## Review Focus

- Pedal held when the app is backgrounded, call arrives, or a pointer is cancelled: inputs must release, never stick.
- Phone app restarts mid-session: sequence restarts at 0. Receiver must accept it after the watchdog fires, not reject everything as "old".
- Garbage or truncated UDP datagrams (random bytes, empty, oversized): receiver never throws, never moves the pad.
- Wi-Fi drops mid-drive: UDP send throws or silently fails. Phone keeps running, shows disconnected, recovers when Wi-Fi returns.
- Bad user input on the Connect screen (empty or malformed IP, port out of range, token not 8 hex digits) and corrupt saved settings: rejected or clamped, no crash.

---

## Layout

```
receiver/RacingReceiver.sln
receiver/src/RacingReceiver/   Protocol.cs, SeqFilter.cs, LanFilter.cs, PadMapper.cs,
                               ReceiverCore.cs, UdpHost.cs, ViGEmGamepad.cs, TokenStore.cs, MainForm.cs, Program.cs
receiver/tests/RacingReceiver.Tests/
phone/lib/                     protocol.dart, steering.dart, settings.dart, link.dart, udp_transport.dart,
                               sensor_source.dart, input_controller.dart, screens/{connect,drive,settings_sheet}.dart, main.dart
phone/android/app/src/main/kotlin/.../SensorPlugin.kt
phone/test/   phone/tool/fake_sender.dart
docs/protocol.md   docs/GAME-TIPS.md   README.md
```

---

### Task 1: Repo, protocol document, phone-side protocol, test sender

**Files:**
- Create: `docs/protocol.md`, `phone/lib/protocol.dart`, `phone/test/protocol_test.dart`, `phone/tool/fake_sender.dart`
- Create: Flutter project in `phone/` (`flutter create --platforms=android --org dev.racingcontroller phone`), `.gitignore`

**Interfaces:**
- Produces (Dart): `class Buttons { static const handbrake = 1, shiftUp = 2, shiftDown = 4; }`; `Uint8List encodeState({required int seq, required int token, required int steer, required int throttle, required int brake, required int buttons})`; `Uint8List encodePing({required int token, required int timestamp})`; `int? parsePingEcho(Uint8List data, int token)` returns the timestamp or null.

- [ ] **Step 1:** `git init` in the repo root. Create the Flutter project. Add `.gitignore` for Flutter and .NET (`bin/`, `obj/`).
- [ ] **Step 2:** Write `docs/protocol.md` with the layouts from Global Constraints and these golden vectors (hex, byte order as sent):
  - State, seq `0x0102`, token `0xAABBCCDD`, steer `-1000`, throttle `255`, brake `0`, buttons `0x0003`: `52 43 01 01 02 01 DD CC BB AA 18 FC FF 00 03 00`
  - Ping, token `0xAABBCCDD`, timestamp `0x01020304`: `52 43 02 01 DD CC BB AA 04 03 02 01`
- [ ] **Step 3: Write failing tests** in `protocol_test.dart`: `encodeState_matches_golden_vector`, `encodePing_matches_golden_vector`, `parsePingEcho_returns_timestamp_for_golden_ping`, `parsePingEcho_null_for_wrong_token`, `parsePingEcho_null_for_state_packet_and_short_data`, `encodeState_masks_seq_wrap` (seq `65536` encodes as `0`).
- [ ] **Step 4:** Run `cd phone && flutter test test/protocol_test.dart`. Expected: FAIL (file missing).
- [ ] **Step 5:** Implement `protocol.dart` with `ByteData`, `Endian.little`.
- [ ] **Step 6:** Run the test again. Expected: all PASS.
- [ ] **Step 7:** Write `phone/tool/fake_sender.dart` (`dart run tool/fake_sender.dart <ip> <token-hex> [port]`): sends 120 Hz state packets with a steer sine sweep, throttle ramp 0-255, brake 0, a handbrake pulse every 4 s, plus 1 Hz pings; prints echoed RTT.
- [ ] **Step 8:** Commit: `git add -A && git commit -m "protocol doc, dart protocol, fake sender"`.

---

### Task 2: Receiver solution and packet parser

**Files:**
- Create: `receiver/RacingReceiver.sln`, `receiver/src/RacingReceiver/RacingReceiver.csproj` (net8.0-windows, WinForms), `receiver/src/RacingReceiver/Protocol.cs`, `receiver/tests/RacingReceiver.Tests/PacketParserTests.cs` (xUnit)

**Interfaces:**
- Produces:
  - `readonly record struct StatePacket(ushort Seq, uint Token, short Steer, byte Throttle, byte Brake, ushort Buttons)`
  - `readonly record struct PingPacket(uint Token, uint Timestamp)`
  - `static class Buttons { const ushort Handbrake = 1, ShiftUp = 2, ShiftDown = 4; }`
  - `static class PacketParser { bool TryParseState(ReadOnlySpan<byte> data, uint expectedToken, out StatePacket p); bool TryParsePing(ReadOnlySpan<byte> data, uint expectedToken, out PingPacket p); }`

- [ ] **Step 1:** Create the solution, the WinForms project and an xUnit test project referencing it.
- [ ] **Step 2: Write failing tests:** `State_golden_vector_parses_to_expected_fields` (use the Task 1 hex; expect Seq 0x0102, Steer -1000, Throttle 255, Brake 0, Buttons 3); `Ping_golden_vector_parses`; `State_rejects_wrong_token`, `_wrong_magic`, `_wrong_version`, `_wrong_type`, `_length_15`, `_length_17`, `_empty`; `Ping_rejects_wrong_token_and_length_11`; `Random_bytes_never_throw` (1000 random buffers of length 0-64 against both parsers, assert no exception).
- [ ] **Step 3:** Run `dotnet test receiver/RacingReceiver.sln`. Expected: FAIL (compile error).
- [ ] **Step 4:** Implement `Protocol.cs` with `BinaryPrimitives` little-endian reads.
- [ ] **Step 5:** Run tests. Expected: all PASS.
- [ ] **Step 6:** Commit: `git add -A && git commit -m "receiver packet parser"`.

---

### Task 3: Sequence filter and LAN filter

**Files:**
- Create: `receiver/src/RacingReceiver/SeqFilter.cs`, `receiver/src/RacingReceiver/LanFilter.cs`, `receiver/tests/RacingReceiver.Tests/FilterTests.cs`

**Interfaces:**
- Produces: `sealed class SeqFilter { bool Accept(ushort seq); void Reset(); }`; `static class LanFilter { bool IsAllowed(IPAddress a); }`

- [ ] **Step 1: Write failing tests:** `Seq_first_packet_accepted`; `Seq_increasing_accepted`; `Seq_duplicate_rejected`; `Seq_older_rejected` (accept 100, reject 99); `Seq_wraps` (accept 65535 then 0 then 1); `Seq_after_Reset_accepts_any` (accept 5000, Reset, accept 0); `Lan_allows_10_0_0_5_172_16_0_1_172_31_255_255_192_168_1_9_169_254_1_1`; `Lan_rejects_8_8_8_8_172_32_0_1_172_15_0_1_127_0_0_1_and_IPv6_global`; `Lan_unwraps_IPv4_mapped_IPv6` (`::ffff:192.168.1.9` allowed).
- [ ] **Step 2:** Run tests. Expected: FAIL.
- [ ] **Step 3:** Implement `SeqFilter`: accept when `(ushort)(seq - last)` is in `1..32767`, or when nothing accepted yet. Implement `LanFilter` with `MapToIPv4()` for mapped addresses; also allow IPv6 link-local (`fe80::/10`).
- [ ] **Step 4:** Run tests. Expected: PASS.
- [ ] **Step 5:** Commit: `git add -A && git commit -m "seq and LAN filters"`.

---

### Task 4: Pad mapper and receiver core

**Files:**
- Create: `receiver/src/RacingReceiver/PadMapper.cs`, `receiver/src/RacingReceiver/ReceiverCore.cs`, `receiver/tests/RacingReceiver.Tests/ReceiverCoreTests.cs`

**Interfaces:**
- Consumes: Task 2 `PacketParser`, `StatePacket`, `Buttons`; Task 3 `SeqFilter`, `LanFilter`.
- Produces:
  - `readonly record struct PadState(short StickX, byte LeftTrigger, byte RightTrigger, bool A, bool RightShoulder, bool LeftShoulder)`
  - `interface IGamepad { void Apply(PadState s); void Release(); }`
  - `static class PadMapper { PadState Map(StatePacket p); }`
  - `sealed class ReceiverCore { ReceiverCore(IGamepad pad, uint token); byte[]? Handle(ReadOnlySpan<byte> data, IPAddress source, long nowMs); void Tick(long nowMs); bool IsActive(long nowMs); PadState LastState { get; } long PacketCount { get; } }`
  - `Handle` returns an echo copy for a valid ping from an allowed source, otherwise `null`.

- [ ] **Step 1: Write failing tests** with a `FakePad : IGamepad` recording calls:
  - `Mapper_steer_throttle_brake_buttons` (steer -1000 -> StickX -1000; throttle 255 -> RightTrigger 255; brake 7 -> LeftTrigger 7; Handbrake -> A; ShiftUp -> RightShoulder; ShiftDown -> LeftShoulder).
  - `Valid_state_applies_to_pad`; `Wrong_token_ignored`; `Public_source_ignored`; `Old_seq_ignored`; `Garbage_ignored_without_exception`.
  - `Valid_ping_returns_identical_bytes`; `Ping_from_public_source_returns_null`.
  - `Tick_releases_pad_once_after_250ms_silence` (no release at 249 ms, one `Release` at 251 ms, none again at 600 ms).
  - `After_watchdog_phone_restart_seq_zero_is_accepted` (accept seq 5000, Tick past 250 ms, then seq 0 applies).
  - `Pings_alone_do_not_keep_pad_active` (watchdog counts state packets only).
- [ ] **Step 2:** Run tests. Expected: FAIL.
- [ ] **Step 3:** Implement `PadMapper` and `ReceiverCore`. The watchdog fires `pad.Release()` and `seq.Reset()` once, and re-arms on the next accepted state packet. `Handle` catches nothing; the parser must already be exception-free.
- [ ] **Step 4:** Run tests. Expected: PASS.
- [ ] **Step 5:** Commit: `git add -A && git commit -m "receiver core and pad mapper"`.

---

### Task 5: Receiver shell: UDP host, ViGEm pad, window (Milestone 1)

**Files:**
- Create: `receiver/src/RacingReceiver/UdpHost.cs`, `ViGEmGamepad.cs`, `TokenStore.cs`, `MainForm.cs`, `Program.cs`
- Test: `receiver/tests/RacingReceiver.Tests/TokenStoreTests.cs`

**Interfaces:**
- Consumes: Task 4 `ReceiverCore`, `IGamepad`, `PadState`.
- Produces: `sealed class ViGEmGamepad : IGamepad` (Xbox 360 target; throws `DriverMissingException` when ViGEmBus is absent); `sealed class UdpHost : IDisposable { UdpHost(ReceiverCore core, int port); void Start(); }` (receive loop on a background thread, 20 ms `Tick` timer, sends echo bytes back to the sender); `static class TokenStore { uint LoadOrCreate(string path); }` (random uint, stored as 8 hex digits).

- [ ] **Step 1: Write failing tests:** `Token_created_when_missing_and_reloaded_same`; `Token_file_with_garbage_is_replaced`; `Token_formats_as_8_uppercase_hex_digits`.
- [ ] **Step 2:** Run tests. Expected: FAIL. Implement `TokenStore` (path `%APPDATA%\RacingReceiver\token.txt`). Run tests. Expected: PASS.
- [ ] **Step 3:** Implement `ViGEmGamepad` with `Nefarius.ViGEm.Client` (`CreateXbox360Controller`, `Connect`, set axis/trigger/button, `SubmitReport`).
- [ ] **Step 4:** Implement `UdpHost`. If the port is in use, `Start` throws `PortInUseException`.
- [ ] **Step 5:** Implement `MainForm`: shows local IPv4 addresses, port, token, status (waiting / receiving), packets per second, live bars for steer and both triggers (from `LastState`, 50 ms timer). On `DriverMissingException` show a message with the ViGEmBus install link and a Close button. On `PortInUseException` show "Port 9876 already in use. Close the other receiver." Show a firewall hint line: "Allow UDP 9876 on Private networks."
- [ ] **Step 6: Milestone 1 check (manual):** run the receiver; run `dart run tool/fake_sender.dart <pc-ip> <token>` from `phone/`. Expected: window bars move; a gamepad tester (or `joy.cpl`) shows left stick sweeping, right trigger ramping, A pulsing; stop the sender and the pad centers within 250 ms; the sender prints RTT values.
- [ ] **Step 7:** Commit: `git add -A && git commit -m "receiver shell, milestone 1"`.

---

### Task 6: Steering math

**Files:**
- Create: `phone/lib/steering.dart`, `phone/test/steering_test.dart`

**Interfaces:**
- Produces:
  - `double steerAngleDegrees(double ux, double uy, {required bool landscapeLeft})`: input is the world "up" direction in device coordinates. For landscape-left, upright is `(1, 0)` and the angle is `atan2(uy, ux)` in degrees, positive for a clockwise (right) turn as the driver sees it. For landscape-right negate `ux, uy` first.
  - `class SteeringConfig { double maxAngleDeg = 60, deadzone = 0.02, curve = 1.0, smoothing = 0.3; }`
  - `class SteeringProcessor { SteeringProcessor(SteeringConfig config); double zeroDeg; double process(double angleDeg); void calibrate(double angleDeg); }` output in -1..1.
  - `int steerToInt16(double v)`: `(v.clamp(-1,1) * 32767).round()`.

- [ ] **Step 1: Write failing tests:** `angle_upright_is_zero`; `angle_30deg_vector_gives_plus_30` (`ux=cos30, uy=sin30`, landscapeLeft); `angle_mirror_gives_minus_30`; `landscapeRight_with_negated_vector_equals_landscapeLeft`; `process_zero_input_is_zero`; `process_full_angle_is_one_and_clamps_beyond`; `process_negative_symmetry`; `deadzone_swallows_small_input_and_rescales` (deadzone 0.1, smoothing 0: normalized 0.05 -> 0, 0.55 -> 0.5); `curve_2_squares_half_to_quarter` (smoothing 0); `smoothing_blends_with_previous` (smoothing 0.5: first target 1.0 from 0 -> 0.5); `calibrate_sets_zero_so_current_angle_reads_zero`; `steerToInt16_maps_1_0_minus1_and_clamps` (1 -> 32767, -1 -> -32767, 2 -> 32767).
- [ ] **Step 2:** Run `flutter test test/steering_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. Smoothing: `out = smoothing * prev + (1 - smoothing) * target`. Deadzone rescale: `(|n| - dz) / (1 - dz)`.
- [ ] **Step 4:** Run tests. Expected: PASS.
- [ ] **Step 5:** Commit: `git add -A && git commit -m "steering math"`.

---

### Task 7: Settings store

**Files:**
- Create: `phone/lib/settings.dart`, `phone/test/settings_test.dart`; add `shared_preferences` to `pubspec.yaml`

**Interfaces:**
- Consumes: Task 6 `SteeringConfig`.
- Produces: `class AppSettings { SteeringConfig steering; String ip; int port; int? token; bool landscapeLeft; }`; `class SettingsStore { static Future<AppSettings> load(); static Future<void> save(AppSettings s); }`; `static AppSettings AppSettings.clamped(AppSettings s)`.

- [ ] **Step 1: Write failing tests** (use `SharedPreferences.setMockInitialValues`): `defaults_when_empty` (60, 0.02, 1.0, 0.3, port 9876, no ip, no token); `save_then_load_roundtrip`; `out_of_range_values_are_clamped_on_load` (maxAngle 500 -> 120, deadzone 0.9 -> 0.10, curve 0 -> 0.5, smoothing 5 -> 1, port 70000 -> 9876); `wrong_type_values_fall_back_to_defaults` (store a string where a double is expected).
- [ ] **Step 2:** Run tests. Expected: FAIL. Implement. Run tests. Expected: PASS.
- [ ] **Step 3:** Commit: `git add -A && git commit -m "settings store"`.

---

### Task 8: Controller link (120 Hz sender, ping, status)

**Files:**
- Create: `phone/lib/link.dart`, `phone/lib/udp_transport.dart`, `phone/test/link_test.dart`

**Interfaces:**
- Consumes: Task 1 `encodeState`, `encodePing`, `parsePingEcho`; Task 6 `steerToInt16`.
- Produces:
  - `class InputState { double steer = 0, throttle = 0, brake = 0; int buttons = 0; }` (throttle and brake 0..1)
  - `abstract class DatagramTransport { void send(Uint8List data); Stream<Uint8List> get incoming; void close(); }`
  - `class UdpTransport implements DatagramTransport` (`static Future<UdpTransport> open(String ip, int port)` using `RawDatagramSocket`)
  - `class LinkStatus { final bool connected; final int? rttMs; }`
  - `class ControllerLink { ControllerLink({required DatagramTransport transport, required int token, required InputState Function() readInput, required int Function() nowMs}); void start(); void stop(); ValueNotifier<LinkStatus> status; }`

- [ ] **Step 1: Write failing tests** with `fakeAsync` and a `FakeTransport` that records sends:
  - `sends_about_120_state_packets_per_second` (1 s -> 118..122 packets).
  - `seq_increments_and_wraps_at_65536`.
  - `state_packet_reflects_input` (steer 0.5, throttle 1.0, brake 0.5, handbrake -> expected bytes).
  - `ping_sent_every_second_and_echo_sets_rtt` (echo after 12 ms of fake clock -> rttMs 12, connected true).
  - `connected_false_after_1s_without_echo`.
  - `send_exception_is_swallowed_and_link_recovers` (transport throws for 2 s, then works; no uncaught error, connected false then true after an echo).
  - `stop_cancels_timers_and_sends_one_neutral_packet` (steer 0, pedals 0, buttons 0).
- [ ] **Step 2:** Run tests. Expected: FAIL.
- [ ] **Step 3:** Implement with `Timer.periodic(Duration(microseconds: 8333))` for state and 1 s for ping. Wrap each `send` in try/catch.
- [ ] **Step 4:** Run tests. Expected: PASS.
- [ ] **Step 5:** Implement `UdpTransport` (no unit test, covered by Task 5 check and Task 12).
- [ ] **Step 6:** Commit: `git add -A && git commit -m "controller link"`.

---

### Task 9: Native sensor stream and Wi-Fi lock (Milestone 3 part 1)

**Files:**
- Create: `phone/android/app/src/main/kotlin/dev/racingcontroller/phone/SensorPlugin.kt`, `phone/lib/sensor_source.dart`, `phone/test/sensor_source_test.dart`
- Modify: `MainActivity.kt` (register plugin), `AndroidManifest.xml`

**Interfaces:**
- Consumes: Task 6 `steerAngleDegrees`.
- Produces: `abstract class SensorSource { Stream<double> get angleDegrees; }`; `class DeviceSensorSource implements SensorSource` (takes `landscapeLeft` from the current display rotation); `class FakeSensorSource implements SensorSource` (for tests); `Future<void> setDrivingMode(bool on)` in `sensor_source.dart` (method channel `racing/driving`: takes a low-latency Wi-Fi lock).
- Kotlin: `EventChannel("racing/up_vector")` emits `[ux, uy, uz]` (world up in device coordinates, the third row of the matrix from `SensorManager.getRotationMatrixFromVector` using `TYPE_GAME_ROTATION_VECTOR`, sampling period `SENSOR_DELAY_FASTEST`). Wi-Fi lock mode `WIFI_MODE_FULL_LOW_LATENCY` on API 29+, `WIFI_MODE_FULL_HIGH_PERF` below.

- [ ] **Step 1:** Add manifest entries: `INTERNET`, `WAKE_LOCK`, `ACCESS_WIFI_STATE`, `HIGH_SAMPLING_RATE_SENSORS`; set the activity to `screenOrientation="sensorLandscape"`.
- [ ] **Step 2: Write failing test:** `DeviceSensorSource_converts_up_vectors_to_angles` using an injected `Stream<List<double>>` (constructor parameter `upVectors`): `[1,0,0]` -> 0, `[cos30, sin30, 0]` -> 30.
- [ ] **Step 3:** Run test. Expected: FAIL. Implement the Dart side. Run test. Expected: PASS.
- [ ] **Step 4:** Implement `SensorPlugin.kt`. Unregister the sensor listener and release the Wi-Fi lock on cancel and on activity destroy.
- [ ] **Step 5: Device check (manual, real phone):** temporary debug screen prints the angle. Expected: upright landscape reads about 0; turning like a wheel clockwise reads positive; both landscape orientations give the same sign for the same physical turn; reading is smooth with no drift over 60 s held still. If sign is wrong, fix the sign in `steerAngleDegrees` and its test (the test vector in Task 6 is the source of truth).
- [ ] **Step 6:** Commit: `git add -A && git commit -m "native sensor stream and wifi lock"`.

---

### Task 10: Connect screen

**Files:**
- Create: `phone/lib/screens/connect.dart`, `phone/lib/validation.dart`, `phone/test/validation_test.dart`, `phone/test/connect_screen_test.dart`
- Modify: `phone/lib/main.dart`

**Interfaces:**
- Consumes: Task 7 `SettingsStore`.
- Produces: `String? validateIp(String s)` (null when valid IPv4 dotted quad); `String? validatePort(String s)` (1024-65535); `int? parseToken(String s)` (exactly 8 hex digits, case-insensitive; else null). `ConnectScreen({required void Function(String ip, int port, int token) onConnect})`.

- [ ] **Step 1: Write failing tests:** `validateIp` accepts `192.168.1.20`, rejects `''`, `192.168.1`, `256.1.1.1`, `abc`, `1.2.3.4.5`, `192.168.1.20 ` (trailing space is trimmed first, so accepted); `validatePort` accepts `9876`, rejects `''`, `80`, `70000`, `abc`; `parseToken` accepts `aabbccdd` -> `0xAABBCCDD`, rejects `''`, `aabbccd`, `aabbccddee`, `gggggggg`. Widget test: `connect_button_disabled_until_all_fields_valid`; `saved_values_prefill_fields`; `tapping_connect_calls_onConnect_and_saves`; `help_text_mentions_same_wifi_and_client_isolation`.
- [ ] **Step 2:** Run tests. Expected: FAIL. Implement. Run tests. Expected: PASS.
- [ ] **Step 3:** Commit: `git add -A && git commit -m "connect screen"`.

---

### Task 11: Input controller and drive controls

**Files:**
- Create: `phone/lib/input_controller.dart`, `phone/lib/screens/drive_controls.dart`, `phone/test/drive_controls_test.dart`

**Interfaces:**
- Consumes: Task 8 `InputState`, Task 1 `Buttons`.
- Produces: `class InputController extends ChangeNotifier { InputState state; void setSteer(double v); void press(Control c, int pointer); void release(int pointer); void releaseAll(); }` with `enum Control { throttle, brake, handbrake, shiftUp, shiftDown }`; a pointer maps to exactly one control; `state.throttle` is 1.0 while any pointer holds throttle. Widgets: `PedalButton`, `ActionButton` (both built on `Listener`, reacting to `onPointerDown/Up/Cancel`), `DriveControls` (layout: brake bottom-left, accelerator bottom-right, handbrake/shift buttons right edge above accelerator).

- [ ] **Step 1: Write failing tests:** `throttle_pointer_down_sets_throttle_1_and_up_clears`; `throttle_and_brake_held_simultaneously_both_set` (two pointers via `tester.startGesture` twice); `pointer_cancel_releases` (`gesture.cancel()`); `releaseAll_clears_every_control_and_buttons`; `shift_and_handbrake_set_bitmask_bits`; `press_responds_on_pointer_down_without_waiting_for_tap_up`; `controller_notifies_only_on_change`.
- [ ] **Step 2:** Run tests. Expected: FAIL. Implement. Run tests. Expected: PASS.
- [ ] **Step 3:** Commit: `git add -A && git commit -m "input controller and drive controls"`.

---

### Task 12: Drive screen, settings sheet, calibration, lifecycle (Milestones 3-5)

**Files:**
- Create: `phone/lib/screens/drive.dart`, `phone/lib/screens/settings_sheet.dart`, `phone/test/drive_screen_test.dart`
- Modify: `phone/lib/main.dart` (route Connect -> Drive; force landscape; wake lock via `wakelock_plus`)

**Interfaces:**
- Consumes: Tasks 6-11 (`SteeringProcessor`, `AppSettings`, `ControllerLink`, `SensorSource`, `setDrivingMode`, `InputController`, `DriveControls`).
- Produces: `DriveScreen({required AppSettings settings, required SensorSource sensor, required DatagramTransport transport, required int token})`; `SettingsSheet` with sliders for the four steering values (ranges from Global Constraints), a "Calibrate" button, and a "Disconnect" button.

- [ ] **Step 1: Write failing tests** (use `FakeSensorSource` and `FakeTransport`): `sensor_angle_drives_steer_in_sent_packets`; `calibrate_button_zeroes_current_angle`; `changing_slider_updates_processor_and_saves_settings`; `app_paused_calls_releaseAll_and_sends_neutral_state` (via `didChangeAppLifecycleState(paused)`); `status_bar_shows_disconnected_then_latency_after_echo`; `leaving_screen_stops_link_and_turns_driving_mode_off`.
- [ ] **Step 2:** Run tests. Expected: FAIL. Implement: sensor stream -> `SteeringProcessor.process` -> `InputController.setSteer`; the link reads `InputController.state`. The status bar (centre top) shows a connected dot and RTT in ms.
- [ ] **Step 3:** Run tests. Expected: PASS.
- [ ] **Step 4: Milestone 2/3/5 device check (manual):** run receiver, install the app (`flutter run`), connect. Expected: tilting moves the receiver's steer bar smoothly; pedals move the trigger bars; hold accelerator + brake + tilt at once, all three register; shift and handbrake light A, RB, LB; latency indicator shows a number; turn Wi-Fi off for 3 s: phone shows disconnected, receiver releases the pad within 250 ms, both recover when Wi-Fi returns; press Home while holding the accelerator: receiver trigger returns to 0.
- [ ] **Step 5:** Commit: `git add -A && git commit -m "drive screen, settings, calibration"`.

---

### Task 13: Real game test, docs

**Files:**
- Create: `docs/GAME-TIPS.md`, `README.md`

- [ ] **Step 1:** Write `README.md`: install ViGEmBus, run the receiver, firewall rule (Private, UDP 9876), mark the network Private, same Wi-Fi, router client isolation warning, steps to connect, `flutter run` for the phone app.
- [ ] **Step 2:** Play one real racing game for 20 minutes on 5 GHz Wi-Fi. Record the best steering settings and in-game steering options in `docs/GAME-TIPS.md`. Start values (third-party, unverified): Assetto Corsa steering speed 1, gamma 1.8, filter 0.8, deadzone 0; Forza Horizon 4 deadzone inside 0, outside 100. Note which games work. Note that keyboard-only browser games ignore the pad.
- [ ] **Step 3:** Decide the milestone 2 exit rule: if steering felt laggy or unreliable, stop and write a Kotlin phone-app plan. Otherwise record "Flutter accepted" in the README.
- [ ] **Step 4:** Commit: `git add -A && git commit -m "docs and game tips"`.

---

## Self-review notes

- Spec coverage: connection (Tasks 2-5, 8, 10), tilt (6, 9), pedals and buttons (11), calibration and settings (6, 7, 12), latency indicator (8, 12), watchdogs (4, 8), firewall and driver message (5, README), HIGH_SAMPLING_RATE_SENSORS (9), GAME-TIPS (13), exit rule (13).
- One deliberate deviation from the spec: the receiver window shows packets per second, not latency. The receiver cannot measure round-trip time; the phone measures it and shows it.
- Not in this plan (spec non-goals): iOS, rumble, web client, keyboard mode, installer, signing, QR or discovery.
- Added beyond the spec: receiver resets its sequence filter when the watchdog fires, so a restarted phone is not locked out.
