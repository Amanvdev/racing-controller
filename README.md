# Wireless Racing Controller

Turns an Android phone into a wireless steering wheel for Windows racing games. Tilt to steer, touch pedals and buttons. A small Windows receiver presents a virtual Xbox 360 gamepad to games. Connection is UDP over your local network only.

Design: `docs/superpowers/specs/2026-12-16-wireless-racing-controller-design.md`. Wire format: `docs/protocol.md`. In-game settings: `docs/GAME-TIPS.md`.

## Status

- Phone app (Flutter) and receiver (C# .NET 8) are written, unit tested, and verified together on real hardware: the phone connects over Wi-Fi, tilt direction is correct, and https://gamepad-tester.com shows the virtual Xbox 360 pad responding with no noticeable lag.
- Decision (2026-12-17): the Flutter phone app is accepted. Replace it with a native Kotlin app only if steering feels laggy or unreliable in a real game.
- Not yet verified: a long session in a real racing game. Add results to `docs/GAME-TIPS.md`.

## Setup (PC)

1. Install the **ViGEmBus** driver (once, needs admin): https://github.com/nefarius/ViGEmBus/releases. The project is archived but still works on Windows 10/11.
2. Build once: `dotnet build receiver/RacingReceiver.sln -c Release`. Then start the receiver with `receiver\run-receiver.cmd` (double-click). Do not double-click the .exe directly if .NET 8 is installed only per user in `%USERPROFILE%\.dotnet`: it will fail with "could not find any compatible framework". The script sets `DOTNET_ROOT` for it.
3. Windows Firewall: allow **UDP 9876** on the **Private** profile. Mark your Wi-Fi network as Private if it is Public.
4. The window shows the PC address, port and a 4-digit code.

## Setup (phone)

1. Phone and PC on the same Wi-Fi. Router "client isolation" or a guest network blocks the connection. A phone hotspot that the PC joins also works.
2. Build and install: `cd phone && flutter run` (needs the Flutter SDK, Android SDK 36, USB debugging on the phone).
3. Enter the PC address, port and code, tap Connect. Hold the phone level in landscape and tap the gear, then Calibrate.

## Controls

Tilt = left stick X. Right pedal = right trigger. Left pedal = left trigger. HAND = A. UP = right bumper. DOWN = left bumper. Remap in the game if needed.

The instrument cluster in the middle (speed, rpm, gear, fuel) is simulated from your pedals and gear buttons (the small turbo gauge follows the accelerator). The game sends nothing back, so it is for looks only and will not match the game.

The buttons, pedals and gauges are pictures in `phone/assets/skin/`. Each has its live parts (needle, digits, lit LEDs) removed so the app can draw them over the picture. To change the look, replace the pictures, keeping their size and layout.

Pedals are analog: the higher your finger on the pedal, the more trigger (bottom = none), and you can slide while holding. The tread pad at the top of each pedal is the full zone: touch anywhere in it for 100%. In the gear menu, "Gas sens." and "Brake sens." (0.5 to 2.0, default 1.0) bend the response: above 1 gives more trigger for the same finger height, below 1 gives less.

## First run checklist (steps 1-4 verified)

1. Receiver starts, shows a code, no driver warning.
2. `cd phone && dart run tool/fake_sender.dart <pc-ip> <code>`: the window bars move and a gamepad tester shows stick, trigger and A input. Stop the sender: the pad centres within 250 ms. (The PC's own loopback address is rejected by design; use the PC's LAN address.)
3. On a real phone: tilt clockwise gives steering right. If it is reversed, flip the sign in `steerAngleDegrees` (`phone/lib/steering.dart`) and its test vector.
4. Slide a finger up the gas pedal: the receiver's accelerator bar rises with it. Hold gas, brake and tilt together. Press Home while holding gas: the receiver's trigger bar returns to 0.
5. Play a game for 20 minutes. Note what works in `docs/GAME-TIPS.md`. If steering feels laggy or unreliable, replace only the phone app with a native Kotlin one; receiver and protocol stay.

## Tests

```
cd phone && flutter test
dotnet test receiver/RacingReceiver.sln
```

## Not included

iOS, force feedback / rumble, web client, keyboard mode, installer or signing, QR or auto-discovery.

## Windows build notes

- If the user folder name contains spaces, Gradle fails with "Unable to establish loopback connection" (Java's internal pipe cannot use the default temp folder). Create `C:\tmp` and build with `JAVA_TOOL_OPTIONS=-Djava.io.tmpdir=C:\tmp -Djdk.net.unixdomain.tmpdir=C:\tmp`.
- Needs JDK 17+, `ANDROID_HOME` pointing at an SDK with platform 36, and `kotlin.incremental=false` (already set in `phone/android/gradle.properties`) when the project and the Flutter package cache are on different drives.

## Website and downloads

`site/` is a static page for GitHub Pages (plain HTML and CSS, no build step). `dist/` (not committed) holds the two downloads: `RacingController.apk` (release build, from `phone`) and `RacingReceiver-win-x64.zip` (self-contained, from `dotnet publish -c Release -r win-x64 --self-contained -p:PublishSingleFile=true -p:EnableCompressionInSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true`), plus `SHA256SUMS.txt`. Upload them to a GitHub release, the site links already point at `Amanvdev/racing-controller`. The live site is the `gh-pages` branch, which holds a copy of `site/`: after changing `site/`, copy it onto that branch and push.
