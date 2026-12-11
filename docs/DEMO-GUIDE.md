# Invasion demo guide

## Launch

- **Windows source build:** Install/open Godot 4.7, then open this project folder (`project.godot`) and press **F6** (current scene) or **F5** (main project). From PowerShell, the installed local editor can also run it with `& "$HOME\Downloads\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64.exe" --path "$PWD"`. This workspace has no Windows export template installed, so a standalone Windows executable has not been prepared.
- **Android:** Install `builds/validation/Invasion-20261211-STEP204-FINAL.apk` (`adb install -r <apk>`). Package: `com.example.invasion`. The APK installed and launched on the connected Huawei MGA-LX9; Godot's launcher activity was foregrounded afterward.

## Controls and progression

- Keyboard: **WASD** to move; use the on-screen/context action and menu buttons for interactions and commands. **Esc** opens/closes the pause menu.
- Touch: move with the left virtual joystick; use the right context action (for example **INFECT** or **JOIN ATTACK**) and **FOLLOW / CAPTURE / DEFEND** squad command buttons. HUD, health, objectives, and minimap are shown in play.
- Progression order: **Nasal Passage → Pharynx → Larynx → Trachea → Lungs**. Complete the level objective and use the marked exit/transition to proceed.

## LAN multiplayer setup

1. Connect Windows and Android devices to the same Wi-Fi/LAN. On Windows, allow inbound **UDP 24567** through Windows Firewall on the private network.
2. In the game, choose Multiplayer and host on the Windows machine. Find its LAN IPv4 address with `ipconfig`.
3. On Android, choose Join and enter that IPv4 address. Keep both clients in the lobby until connected, then start/select the arena as host.
4. For the release check, play three matches; after each, leave and reconnect the phone without restarting either app. Confirm both players, movement, attacks, hit/death animations, objective state, and return to lobby each time.

## Verified state and limitations

- Regression suite: **31 passed, 0 failed** (`builds/validation/Invasion-20261211-final-regression.log`). Android APK export, install, and launch succeeded. Windows project source opened in the local Godot 4.7 editor; standalone export is blocked by the missing Windows export template.
- Existing Android performance evidence is workload-specific: Level 4 cached-tissue BASE was 39.3–41.0 FPS with 26 immune cells and no minions/particles; Level 3 later BASE was about 59–60 FPS with 24 particles and no minions. Earlier intensive Level 3 combat was 8.6 FPS at 72 particles. There is no comparable post-optimization, 5–8-minion / 72–120-particle combat result for all levels; sustained 30 FPS under intensive combat is not established.
- LAN reconnection, three physical matches, all five complete objective/exit sequences, and touch controls have not been physically verified in this pass. The automated multiplayer readiness and visual replication checks pass, but they do not prove device-to-device sessions. Keep performance and multiplayer claims limited to this evidence.


**Step 206 LAN update:** The user reports successful LAN reconnects, consecutive matches, three-player connectivity, and three-player gameplay. Noticeable laptop lag remains under three-player play; it is a known limitation and has not been optimized further. Regression: 31/31 passed. No three-player performance claim beyond that user report is made.
