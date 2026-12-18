# Velina

Switch one Samsung Odyssey G80HS between a Mac and a Windows PC with a Wooting UwU plugged into the Mac. The outer keys select a source and wake its display. The middle key toggles display sleep. Both computers stay awake.

[Setup](#setup) · [UwU checklist](#when-the-uwu-arrives) · [Commands](#terminal-and-login-agent) · [How it works](#how-a-keypress-reaches-the-display) · [States](#display-states) · [Edge cases](#edge-cases) · [Checks](#check-the-setup) · [Troubleshooting](#troubleshooting)

<p align="center">
  <img src="docs/uwu-layout.svg" width="528" alt="Wooting UwU with F16 for Windows on the left, F17 for display power in the middle and F18 for Mac on the right. F19–F21 are unused.">
</p>

| UwU key | Result | Mac Terminal equivalent |
| --- | --- | --- |
| Left · <kbd>F16</kbd> | Select Windows on HDMI 2 and wake the display | `./uwu-display.zsh pc` |
| Middle · <kbd>F17</kbd> | Sleep or wake the display on the selected input | `./uwu-display.zsh power` |
| Right · <kbd>F18</kbd> | Select Mac on HDMI 1 and wake the display | `./uwu-display.zsh mac` |

**Physical UwU testing is pending.** The key check is whether one <kbd>F17</kbd> press wakes the display and leaves it on while the Mac is locked. See [verification results](#verification-results) and the [arrival checklist](#when-the-uwu-arrives).

## Setup

Connect the Mac to HDMI 1 and the PC to HDMI 2. Make the Samsung the Mac’s main display and start with the screen awake. Keep both computers signed in and prevent **system sleep**. Display sleep is expected.

This checkout targets one specific setup. If yours differs, check the [input mapping](#how-a-keypress-reaches-the-display), Windows account in both scripts, SSH alias `diy` and checkout path before installing.

### 1. Prepare Windows

1. Enable OpenSSH Server and sign in as `REX-DIY-1\rex`.
2. Run [UwU-Display-Setup.cmd](UwU-Display-Setup.cmd) as administrator under that account. The single file registers `DisplaySleep` and `DisplayWake` in Task Scheduler.
3. Wait for `SUCCESS - Both display tasks are registered and ready.` Stay signed in so the tasks can run in the interactive desktop session.

### 2. Prepare the Mac

Install the Xcode Command Line Tools and BetterDisplay with `betterdisplaycli`. Make sure BetterDisplay can read and change the Samsung’s input over DDC.

Configure the SSH alias `diy` and key authentication for the signed-in Mac user. The login agent must be able to connect without an interactive prompt. Check that this command prints `rex-diy-1\rex`.

```zsh
ssh -o BatchMode=yes diy whoami
```

### 3. Test and install Velina

Run these commands from the Mac. The UwU can stay disconnected.

```zsh
cd ~/Projects/Velina
./uwu-display.zsh test
./uwu-display.zsh install
./uwu-display.zsh doctor
```

These commands leave the display unchanged. For keypad use, check for **both** lines in the `doctor` output.

```text
Login agent responsive. F16 Windows, F17 Power, F18 Mac registered.
PASS - prerequisites checked. No sleep or input switch sent.
```

For Terminal-only use, skip `install`. The display commands work independently and `doctor` can pass in Terminal mode. The native Swift agent registers F16–F18 globally for the signed-in user, so **any keyboard** sending those keys can trigger Velina.

## When the UwU arrives

Start on HDMI 1 with a regular keyboard or mouse nearby for [recovery](#troubleshooting). These checks switch inputs and blank the display. Except for the rapid taps, let each action finish before the next press.

- [ ] **Confirm the controller baseline.** Run `./uwu-display.zsh test` and `./uwu-display.zsh doctor`. When it is safe to interrupt the display, run the [live hardware test](#live-hardware-test) and confirm all 16 steps pass. This part can be done before delivery.
- [ ] **Map the keys.** Connect the UwU to the Mac. In Wootility, save plain <kbd>F16</kbd>, <kbd>F17</kbd> and <kbd>F18</kbd> from left to right on the active profile. Leave F19–F21 free. Run `./uwu-display.zsh doctor` and confirm all three registrations.
- [ ] **Check source selection.** Tap F16 twice, then F18 twice. The first tap of each pair switches inputs. The second leaves that source awake.
- [ ] **Check one-press Mac wake.** On HDMI 1, tap F17 to sleep the display. Keep the mouse and other keys idle. Once the screen is dark, tap F17 **once**. The display should wake and stay on.
- [ ] **Repeat while locked.** Lock the Mac and let its display sleep. Tap F17 once. The lock screen should appear and stay visible. Sign back in before continuing.
- [ ] **Check Windows power.** Select Windows with F16. Tap F17 to sleep the display, then tap it once to wake it. HDMI 2 should stay selected throughout.
- [ ] **Switch from each dark input.** Sleep Windows with F17, then press F18. Expect the Mac awake on HDMI 1. Sleep the Mac with F17, then press F16. Expect Windows awake on HDMI 2.
- [ ] **Wake with the matching source key.** Sleep the Windows output and tap F16. Then select the Mac, sleep its output and tap F18. Each press should wake the display on the same input.
- [ ] **Check held keys and rapid taps.** Hold F17 through one sleep request, then release it. Expect one action. Wake the display, tap F16 then F18 quickly and wait for Mac. Reverse the order and wait for Windows.
- [ ] **Check reconnection.** Unplug and reconnect the UwU with all keys released. Confirm the profile persists and all three keys still work without restarting the agent.
- [ ] **Record the outcome.** Update [Verification results](#verification-results) with the date, macOS version and any failed steps. Only mark physical delivery verified once the checks above pass.

If a press fails, note the starting input, power and lock state, key sequence and visible result. Recover the display and save the [agent log](#troubleshooting) before restarting. A physical key can wake the screen even if macOS never passes the key to the agent.

## Terminal and login agent

Run the [three display commands](#velina) from the checkout on the Mac. Terminal and the hotkeys share a queue so only one display action runs at a time.

| Command | Effect |
| --- | --- |
| `./uwu-display.zsh` or `./uwu-display.zsh help` | Show help without contacting either computer’s display. Also accepts `-h` and `--help`. |
| `./uwu-display.zsh state` | Show the selected source and power. A cached reading prints a warning and exits with code `2`. |
| `./uwu-display.zsh input` | Read the live HDMI input, `17` for Mac or `18` for Windows. |
| `./uwu-display.zsh status` | Query Windows display power over SSH regardless of input. Returns `on`, `off` or `dim`. |
| `./uwu-display.zsh test` | Run [all offline tests](#check-the-setup) without an SSH connection, live display or keypad. |
| `./uwu-display.zsh doctor` | Check the installed setup without changing inputs or display power. |
| `./uwu-display.zsh verify` | **Live test.** Switches inputs and blanks the screen repeatedly. [Read the instructions first.](#live-hardware-test) |
| `./uwu-display.zsh install` | Register the login agent and start it now. Safe to rerun. |
| `./uwu-display.zsh restart` | Reload the installed agent after an update or a stop. |
| `./uwu-display.zsh stop` | Stop hotkeys and the listener for this session. Terminal can start a standalone listener. |
| `./uwu-display.zsh uninstall` | Stop the agent and remove its login registration. |

### Updates and removal

The per-user job at `~/Library/LaunchAgents/local.velina.uwu-display.plist` points to this checkout. macOS starts it at login and relaunches it if it exits unexpectedly.

- **Update** — Run `./uwu-display.zsh test`. If the Windows tasks changed, rerun the installer. Then run `./uwu-display.zsh restart` if the agent is installed, followed by `./uwu-display.zsh doctor`.
- **Rerun the Windows installer** — Matching tasks stay in place. The installer updates recognized older versions and asks before replacing unfamiliar tasks. If setup stops partway through, correct the reported error and rerun the installer to check both tasks.
- **Move the checkout** — Run `./uwu-display.zsh uninstall` before moving it and `./uwu-display.zsh install` from the new location.
- **Remove Velina** — `uninstall` removes the Mac login agent only. Review `DisplaySleep` and `DisplayWake` in Windows Task Scheduler and remove them if they belong to Velina.

## How a keypress reaches the display

The Mac runs the controller even when the monitor shows Windows. Solid arrows show the control path. Dotted blue arrows show the HDMI video connections.

<p align="center">
  <img src="docs/architecture.svg" width="640" alt="The UwU sends F16–F18 to the Swift login agent. The agent and Terminal run the same Mac controller. It selects the Samsung input via BetterDisplay DDC and controls output power locally or over SSH via diy. The Mac uses HDMI 1 and Windows uses HDMI 2.">
</p>

1. **Receive the key.** At login, the Swift agent calls `RegisterEventHotKey` so macOS delivers press and release events for F16–F18 directly to it.
2. **Queue the command.** The agent records the arrival time, ignores repeats until release and runs [uwu-display.zsh](uwu-display.zsh) with `/bin/zsh -f`. It passes the session token, action, timestamp and whether the key was already waiting in Swift.
3. **Check the display.** The controller checks live input and power. Source keys wake their destination and switch only when necessary. F17 requires live HDMI confirmation before sending a Windows task.

| Destination | How the Mac controls it |
| --- | --- |
| Samsung monitor | `betterdisplaycli` reads the input over DDC (VCP `0x60`). HDMI 1 reads as `17` and uses BetterDisplay index `3`. HDMI 2 reads as `18` and uses index `4`. |
| Mac output | `pmset displaysleepnow` sleeps the display. `caffeinate -u -t 1` wakes it. The Swift listener tracks sleep and wake times so a key that already woke the Mac can count as one wake. |
| Windows output | Over `ssh diy`, the controller uses `schtasks /run` to start [an interactive task](#windows-display-control) in the Windows desktop session. |

### Windows display control

[UwU-Display-Setup.cmd](UwU-Display-Setup.cmd) registers two tasks. Each runs hidden PowerShell with a small C# helper that calls `user32.dll`.

- **Sleep** — `DisplaySleep` waits one second, then calls `SendMessage(HWND_BROADCAST, WM_SYSCOMMAND, SC_MONITORPOWER, 2)`. The [power value `2`](https://learn.microsoft.com/en-us/windows/win32/menurc/wm-syscommand) asks Windows to turn off the display while the PC stays awake.
- **Wake** — `DisplayWake` calls [`mouse_event`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-mouse_event) with `MOUSEEVENTF_MOVE`. It requests a relative movement of `(0, +1)`, waits 100 ms and requests `(0, -1)`. Neither event clicks a button.
- **Confirm** — The controller checks the result over SSH using `PowerSettingRegisterNotification` and [`GUID_CONSOLE_DISPLAY_STATE`](https://learn.microsoft.com/en-us/windows/win32/power/power-setting-guids). Windows reports off (`0`), on (`1`) or dimmed (`2`). Velina treats dimmed as on and checks up to three times without resending the task.

## Display states

`./uwu-display.zsh state` reports the selected source and its display power. For example, `pc:off` means HDMI 2 is selected and the Windows display output is asleep. The PC itself stays awake.

The dashed **Any state** label applies to all four starting states. Follow <kbd>F16</kbd> or <kbd>F18</kbd> to select a source, or follow <kbd>F17</kbd> vertically to change power on that source.

<p align="center">
  <img src="docs/display-states.svg" width="432" alt="F16 (PC) goes to pc:on and F18 (Mac) goes to mac:on from any state. F17 (Power) switches between pc:on and pc:off or between mac:on and mac:off.">
</p>

### Verification sequence

Start at `[mac:on]` in the upper left and follow the blue numbers **1–16** in order. Each arrow shows the command [`verify`](#live-hardware-test) runs. Steps that follow the same path share an arrow. The loops at steps 1 and 8 check that selecting the active source again leaves it awake.

<p align="center">
  <img src="docs/verify.svg" width="920" alt="Four-state verification diagram. Mac is on the left and Windows on the right. Awake states are above sleeping states. Steps 7 and 14 switch from a sleeping source to the other source awake. Steps 15 and 16 switch between awake sources.">
</p>

## Edge cases

| Situation | Expected behavior |
| --- | --- |
| Repeated or held keys | F16 and F18 leave their destination awake. The agent ignores repeat events until it receives a release. Separate taps run in order. |
| Display sleeps during a switch or HDMI check | The controller checks the destination again, even if it was already selected. It confirms the input before requesting another wake. |
| A key wakes the Mac before the script runs | The listener compares the wake cycle with the original key time. A matching wake counts as the press, so the display stays on. Detection depends on timing and macOS event delivery. |
| HDMI cannot be read | F17 may wake the Mac output to recover DDC. If the input remains unknown, it sends no Windows task, sleep command or input switch. An explicit F16 can wake Windows before confirming the input. |
| Manual input change or DisplayPort selected | F17 rechecks HDMI before sleeping the Mac or sending a Windows task. It cancels the action if the input changed. On DisplayPort, use F16 or F18 to select HDMI. |
| SSH unavailable or a task times out | If the initial Windows query fails, F16 leaves the input unchanged. A timed-out task may still run. Check live state before retrying. |
| A queued action fails | After a failed source selection, a waiting F17 requires the intended HDMI input. After an uncertain power request it is cancelled. Intervening diagnostic commands preserve these safeguards. |

## Check the setup

| Check | What it tests | Display impact |
| --- | --- | --- |
| `./uwu-display.zsh test` | Local code, simulated outputs, isolated hotkey events and Windows action hashes | None |
| `./uwu-display.zsh doctor` | Running listener, agent if installed, HDMI input, SSH account, Windows task definitions and display readback | None |
| `./uwu-display.zsh verify` | Live controller transitions and Mac listener notifications | **Switches inputs and blanks the screen** |
| [Physical UwU checklist](#when-the-uwu-arrives) | Key mapping, delivery, wake behavior and repeated presses | **Switches inputs and blanks the screen** |

### Offline tests

`test` runs each `tests/*.zsh` file in a separate shell, continues after failures and exits with code `1` if any suite fails or no suites are found. You can also run each suite individually.

- `zsh -f tests/controller.zsh` uses simulated displays and a temporary cache to check transitions, queue ordering and failure recovery.
- `zsh -f tests/hotkeys.zsh` compiles the Swift handler and sends local events to a mock controller. It sends no system keystrokes.
- `zsh -f tests/windows.zsh` compares the installer’s two action hashes with the values in `doctor`. It executes no PowerShell.

### Installed setup

`doctor` can build the helper and start a standalone listener. It checks the Windows tasks without running them. A passing result cannot establish that the Windows desktop session is active or that a physical key reaches the agent while macOS is locked.

To check automatic startup, run `./uwu-display.zsh doctor` after signing in to the Mac, **before** running `install` or `restart`. Look for the hotkey registration line in [setup](#setup).

### Live hardware test

**Start with the selected display awake.** Run `./uwu-display.zsh verify` and leave the mouse and keyboard idle. The screen will go dark several times. Velina calls the controller directly, exercises all 12 transitions and attempts to restore the original input awake. Physical key delivery is tested [separately](#when-the-uwu-arrives).

Each line shows the last confirmed state, expected state and command. Setup selects `[mac:on]` before the [16 numbered steps](#verification-sequence). Steps 2 and 3 also check that the Mac listener reports sleep and wake.

```text
Step  6 / 16   [mac:on] -> [mac:off]   (power)
Step  7 / 16   [mac:off] -> [pc:on]   (pc)
Step  8 / 16   [pc:on] -> [pc:on]   (pc)
```

### Verification results

- **Controller** — All three offline suites and `doctor` passed on this setup. A previous live run on the G80HS passed all 16 steps, covering the 12 state transitions and the Mac sleep/wake listener. That run predates the fixes for queued Power presses and repeated source selection.
- **Login agent** — After logout and sign-in, the agent started automatically, registered F16–F18 and passed `doctor`. Velina did not need Accessibility permission to register its hotkeys.
- **Synthetic keys** — Synthetic presses switched inputs, put both outputs to sleep and woke Windows. A synthetic F17 while the Mac was locked and the display asleep produced no controller action. `./uwu-display.zsh mac` woke the display.
- **Physical UwU** — Pending the [arrival checklist](#when-the-uwu-arrives).

## Troubleshooting

**If the screen stays dark**, try F18 to return to HDMI 1. If hotkeys are unresponsive, wake the Mac with its regular keyboard or mouse and select HDMI 1 on the monitor. Once the screen is awake, run `./uwu-display.zsh doctor`.

Inspect the current agent log **before restarting**. The agent starts a fresh log each time it launches.

```zsh
tail -n 50 "$HOME/Library/Caches/uwu-display-$UID/agent.log"
```

| Symptom | What to check |
| --- | --- |
| Terminal works but the keys do nothing | Check the active Wootility profile and other apps using F16–F18. If `doctor` shows Terminal mode, run `install`. If the agent is installed but unresponsive, run `restart`. |
| A key stops responding after a disconnect | A missing release can leave a key marked as held. Release all keys, reconnect the UwU and run `./uwu-display.zsh restart` if needed. |
| `state` reports a cached result | The result may be stale. Wake the display and run `./uwu-display.zsh input`. Expect `17` for Mac or `18` for Windows. If the read still fails, check BetterDisplay. |
| Windows fails to respond | Run `ssh -o BatchMode=yes diy whoami`. Confirm the expected user is signed in to the Windows desktop and `doctor` recognizes both scheduled tasks. |
| A queued Power press is cancelled | Let the previous action finish, then check `./uwu-display.zsh state` before pressing Power again. A controller process waiting behind the same action times out after five minutes. |
