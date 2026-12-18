# Velina

Control one Samsung Odyssey G80HS from a Wooting UwU connected to the Mac. The Mac controls the display even when Windows is on screen. Both computers stay awake.

[Setup](#setup) · [Verification results](#verification-results) · [UwU checklist](#when-the-uwu-arrives) · [Commands](#terminal-and-login-agent) · [Architecture](#how-a-keypress-reaches-the-display) · [States](#display-states) · [Tests](#check-the-setup) · [Troubleshooting](#troubleshooting)

<p align="center">
  <img src="docs/uwu-layout.svg" width="528" alt="Wooting UwU with F16 for Windows on the left, F17 for display power in the middle and F18 for Mac on the right. F19–F21 are unused.">
</p>

| UwU key | Result | Mac Terminal equivalent |
| --- | --- | --- |
| Left · <kbd>F16</kbd> | Select Windows on HDMI 2 and wake the display | `./uwu-display.zsh pc` |
| Middle · <kbd>F17</kbd> | Sleep or wake the display on the selected input | `./uwu-display.zsh power` |
| Right · <kbd>F18</kbd> | Select Mac on HDMI 1 and wake the display | `./uwu-display.zsh mac` |

## Setup

**Normal operation assumes both computers are awake, signed in and unlocked.** Only the display outputs should sleep. macOS can lock automatically when the display sleeps. Hotkey delivery while locked is best effort. Keep your usual lock and authentication settings.

Use the HDMI ports above, make the Samsung the Mac’s main display and start with it awake. This setup assumes the [DDC mapping](#how-a-keypress-reaches-the-display), SSH alias and Windows account below. Change the account in both scripts if needed.

1. **Windows** — Enable OpenSSH Server. Sign in as `REX-DIY-1\rex` and run [UwU-Display-Setup.cmd](UwU-Display-Setup.cmd) as administrator under that account. Wait for `SUCCESS - Both display tasks are registered and ready.` The tasks require an interactive desktop session.
2. **Mac** — Install Xcode Command Line Tools and BetterDisplay with `betterdisplaycli`. Enable DDC input control. Configure SSH alias `diy` and key authentication for the signed-in Mac user. `ssh -o BatchMode=yes diy whoami` should print `rex-diy-1\rex` without prompting.
3. **Controller** — Run the following on the Mac. The UwU can stay disconnected. Skip `install` for Terminal-only use.

```zsh
cd ~/Projects/Velina
./uwu-display.zsh test
./uwu-display.zsh install
./uwu-display.zsh doctor
```

For keypad use, look for **both** lines below. `doctor` can also pass in Terminal mode. To check automatic startup, run it just after signing in, before `install` or `restart`.

```text
Login agent responsive. F16 Windows, F17 Power, F18 Mac registered.
PASS - prerequisites checked. No sleep or input switch sent.
```

## Verification results

| Check | Evidence |
| --- | --- |
| Baseline | 2026-12-19 · macOS 27.2.1 · checkout `844fff6` (controller `d131067`). Shell syntax, all three offline suites and `doctor` passed. |
| Live controller | All 16 steps passed on the G80HS, covering all 12 transitions. The listener confirmed sleep and wake by notification. Restoration to `mac:on` was confirmed with `state`. |
| Login | After sign-out and sign-in the agent started automatically and passed `doctor`. Hotkey registration worked without Accessibility permission. |
| Synthetic keys, unlocked | With the default macOS function-key flags, F16 → F17 → F17 → F18 selected Windows, slept and woke its display, then returned to Mac. Each press ran once. F17 also put the Mac display to sleep. |
| Synthetic F17, locked and dark | **Neither of two presses woke the display or reached the controller queue within 8 seconds.** One trial followed F17 sleep, the other Terminal sleep. The agent answered health checks while locked and handled F17 again after `./uwu-display.zsh mac` restored the screen. |
| Physical UwU | **Unverified.** A key can wake macOS without reaching the controller. Check the screen and the [agent log](#troubleshooting) separately. |

## When the UwU arrives

These checks switch inputs and blank the screen. Keep a regular keyboard or mouse nearby. Start on HDMI 1 and let each action finish unless testing rapid taps.

- [ ] Connect the UwU to the Mac. In Wootility, save plain F16, F17 and F18 from left to right on the active profile. Leave F19–F21 free. Check `doctor`.
- [ ] Tap F16 twice, then F18 twice. Each pair should switch inputs once and leave the destination awake.
- [ ] **Required one-press wake** — Start on HDMI 1 with the Mac unlocked. Sleep the display with F17. Once dark, tap F17 **once**. The screen must wake and stay lit without switching inputs. If macOS locked automatically, a lock screen that stays visible counts as a successful wake.
- [ ] On HDMI 2, use separate F17 taps to sleep and wake the Windows display. Confirm the input stays on HDMI 2.
- [ ] From each sleeping output, test both source keys separately. The matching key should wake that output. The other should switch to its destination awake.
- [ ] Hold F17 through sleep and release. Expect one action. Wake the screen, tap F16 then F18 rapidly and expect Mac. Reverse the order and expect Windows.
- [ ] Reconnect the UwU with all keys released. Confirm the profile and all three bindings persist without restarting the agent.
- [ ] Update [verification results](#verification-results) with the revision, date, macOS version and outcome. For failures, record starting input, power, lock state, key sequence, visible result and log **before restarting**.

**Optional locked-screen check** — Deliberately lock the Mac, let the display sleep and tap F17 once. Record whether the lock screen stays visible. After signing in, check the [agent log](#troubleshooting) separately for a controller action. This check does not block acceptance.

## Terminal and login agent

The [display commands](#velina) work with or without the login agent. See [checks](#check-the-setup) for `test`, `doctor` and `verify`.

| Command | Effect |
| --- | --- |
| `./uwu-display.zsh` or `./uwu-display.zsh help` | Show help without contacting devices. Also accepts `-h` and `--help`. |
| `./uwu-display.zsh state` | Show selected input and power. A cached result prints a warning and exits `2`. |
| `./uwu-display.zsh input` | Read the live HDMI value, `17` for Mac or `18` for Windows. |
| `./uwu-display.zsh status` | Query Windows over SSH regardless of input. Returns `on`, `off` or `dim`. |
| `./uwu-display.zsh install` | Start the per-user agent now and at login. Safe to rerun. |
| `./uwu-display.zsh restart` | Reload the installed agent after an update or stop. |
| `./uwu-display.zsh stop` | Stop hotkeys and the listener until restart or login. Terminal can start its own listener. |
| `./uwu-display.zsh uninstall` | Stop and remove the Mac login agent. Windows tasks remain. |

`~/Library/LaunchAgents/local.velina.uwu-display.plist` points to this checkout. Uninstall before moving it and install from the new path. After code updates, run `test`, restart the installed agent and run `doctor`.

If Windows tasks change, rerun the installer before `doctor`. It keeps matching tasks, upgrades recognized versions and asks before replacing unfamiliar ones. For removal, review `DisplaySleep` and `DisplayWake` in Task Scheduler and delete only Velina’s tasks.

## How a keypress reaches the display

<p align="center">
  <img src="docs/architecture.svg" width="640" alt="The UwU sends F16–F18 to the Swift login agent. The agent and Terminal run the same Mac controller. It selects the Samsung input via BetterDisplay DDC and controls output power locally or over SSH via diy. The Mac uses HDMI 1 and Windows uses HDMI 2.">
</p>

The native Swift agent uses `RegisterEventHotKey` to receive unmodified F16–F18 from **any keyboard**. It timestamps presses, ignores repeats until release and runs [uwu-display.zsh](uwu-display.zsh) via `/bin/zsh -f`. Hotkey and Terminal actions share a queue.

- **Input** — `betterdisplaycli` reads DDC VCP `0x60`. HDMI 1 reads `17` and uses BetterDisplay index `3`. HDMI 2 reads `18` and uses index `4`. Monitor power writes to `0xD6` had no effect on this setup, so Velina controls each computer’s output.
- **Mac display** — `pmset displaysleepnow` sleeps the display. `caffeinate -u -t 1` wakes it. The controller compares the Swift listener’s sleep and wake times with key arrival so a key-induced wake counts once. This depends on timing and macOS delivering the key.

### Windows display control

The Mac runs `schtasks /run` over `ssh diy`. Each task runs hidden PowerShell in the signed-in Windows session and calls `user32.dll` through a C# helper.

- `DisplaySleep` waits one second, then calls `SendMessage(HWND_BROADCAST, WM_SYSCOMMAND, SC_MONITORPOWER, 2)` to [turn off the display](https://learn.microsoft.com/en-us/windows/win32/menurc/wm-syscommand).
- `DisplayWake` calls [`mouse_event`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-mouse_event) with `MOUSEEVENTF_MOVE` for relative movements `(0, +1)` and `(0, -1)` 100 ms apart, without clicking.
- The Mac checks the result up to three times without resending the task. `PowerSettingRegisterNotification` reports [`GUID_CONSOLE_DISPLAY_STATE`](https://learn.microsoft.com/en-us/windows/win32/power/power-setting-guids) as off (`0`), on (`1`) or dim (`2`). Dim counts as on.

## Display states

Each state combines the selected input and its output power. For example, `pc:off` means HDMI 2 is selected and the Windows display is asleep. **Any state** covers all four starting points.

<p align="center">
  <img src="docs/display-states.svg" width="432" alt="F16 (PC) goes to pc:on and F18 (Mac) goes to mac:on from any state. F17 (Power) switches between pc:on and pc:off or between mac:on and mac:off.">
</p>

## Check the setup

### Offline tests

`./uwu-display.zsh test` runs every `tests/*.zsh` in a separate shell, continues after failures and exits `1` if any fail or none exist.

- [controller.zsh](tests/controller.zsh) simulates 24 routes across all 12 transitions, queue failures, wake timing and restoration after verification.
- [hotkeys.zsh](tests/hotkeys.zsh) compiles the Swift handler and dispatches local events to a mock controller without posting global keystrokes.
- [windows.zsh](tests/windows.zsh) compares installer action hashes with `doctor` without executing PowerShell.

### Installed setup

`./uwu-display.zsh doctor` can compile the helper and start a listener. It checks the agent if installed, both display outputs, live HDMI, SSH identity and Windows task definitions without switching inputs or running the tasks. It cannot confirm an interactive Windows session or physical key delivery.

### Live hardware test

**`./uwu-display.zsh verify` switches inputs and blanks the display repeatedly.** Start with the selected output awake and leave the keyboard and mouse idle. It runs `doctor`, selects `[mac:on]`, exercises all 12 transitions directly through the controller and attempts to restore the original input awake. It bypasses the keypad.

### Verification sequence

Follow steps **1–16** from the upper left. Shared arrows carry multiple step numbers. Loops 1 and 8 repeat the active source. Steps 2 and 3 also check the Mac sleep and wake listener. Output shows the last confirmed state, target and command.

```text
Step  7 / 16   [mac:off] -> [pc:on]   (pc)
```

<p align="center">
  <img src="docs/verify.svg" width="920" alt="Four-state verification diagram. Mac is on the left and Windows on the right. Awake states are above sleeping states. Steps 7 and 14 switch from a sleeping source to the other source awake. Steps 15 and 16 switch between awake sources.">
</p>

## Edge cases

| Situation | Behavior |
| --- | --- |
| Repeated selection | The controller rechecks input and destination power even when no switch is needed. |
| Missing DDC during sleep | F17 may wake the Mac display to recover DDC. If HDMI stays unknown, it sends no sleep, switch or Windows task. `power` exits `2` if it woke the display but could not confirm HDMI. F16 can wake the Windows display before confirming HDMI. |
| Manual input change | F17 rechecks HDMI before sleeping the Mac display or sending a Windows task. If the input changed, it cancels. On DisplayPort, use F16 or F18 to select HDMI. |
| SSH failure | If the initial Windows query fails, F16 leaves the input unchanged. A timed-out task may still run. Check live state before retrying. |
| Queued Power | After a failed selection, a waiting F17 requires the intended HDMI input. After an uncertain power request, it cancels. Diagnostics preserve both safeguards. Waiting behind the same action times out after five minutes. |

## Troubleshooting

**Dark screen** — Try F18. If needed, wake the Mac with its regular keyboard or mouse and select HDMI 1 on the monitor. Run `doctor` once awake.

**Missing key action** — Compare the log before and after a press. Each agent launch starts a fresh log.

```zsh
tail -n 50 "$HOME/Library/Caches/uwu-display-$UID/agent.log"
```

- Check the active Wootility profile, hotkey conflicts and the registration line in `doctor`. In Terminal mode, run `install`. A lost release after disconnect can leave a key marked held. Release all keys, reconnect and run `restart` if needed.
- For cached state, wake the screen and run `input`. Check BetterDisplay if the live read fails.
- For Windows failures, repeat the [SSH check](#setup), confirm the desktop user is signed in and check both tasks with `doctor`.
