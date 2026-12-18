# Velina

Use a Wooting UwU connected to the Mac to switch one Samsung Odyssey G80HS between macOS and Windows. The middle key controls display sleep. Both computers must stay awake.

**Before relying on the keypad** — Physical UwU wake from a locked Mac remains unverified. A synthetic F17 press failed to wake the display in that state. Keep a regular keyboard or mouse available for the [first physical test](#check-the-setup).

[Setup](#setup) · [Terminal commands](#terminal-and-login-agent) · [Edge cases](#edge-cases) · [Troubleshooting](#troubleshooting)

<p align="center">
  <img src="docs/uwu-layout.svg" width="528" alt="Wooting UwU with F16 for Windows on the left, F17 for display power in the middle, and F18 for Mac on the right. F19–F21 are unused.">
</p>

| Key | Action | Terminal command |
| --- | --- | --- |
| Left · F16 | Select Windows (HDMI 2) and wake the display | `./uwu-display.zsh pc` |
| Middle · F17 | Sleep or wake the display on the current input | `./uwu-display.zsh power` |
| Right · F18 | Select Mac (HDMI 1) and wake the display | `./uwu-display.zsh mac` |

The bindings are global for the signed-in Mac user. Any keyboard that sends F16–F18 can trigger them. Leave F19–F21 free. Remove any previous Shortcuts bindings for F16–F18 to avoid duplicate actions.

## How a keypress reaches the display

The Mac runs the controller even when the monitor shows Windows. Both computers stay awake. Solid arrows show commands and dotted arrows show video connections.

```mermaid
flowchart TB
    keypad["Wooting UwU"] -->|USB F16–F18| agent["Swift login agent"]
    agent --> controller["uwu-display.zsh on Mac"]
    terminal["Terminal"] --> controller
    controller -->|Local commands| mac["Mac display output"]
    controller -->|BetterDisplay DDC| monitor["Samsung G80HS"]
    controller -->|SSH via diy| win["Windows display output"]
    mac -.->|HDMI 1| monitor
    win -.->|HDMI 2| monitor
```

1. **The UwU sends a function key over USB.** Wootility configures the key assignments. At login, the Swift agent registers F16, F17 and F18 with macOS using `RegisterEventHotKey`. macOS delivers press and release events directly to the agent.
2. **The agent queues one command per press.** It records the arrival time, ignores repeats until release and starts `/bin/zsh -f` with [uwu-display.zsh](uwu-display.zsh). The internal `_key` command passes the agent session token, action (`pc`, `power` or `mac`), timestamp and whether the press was queued. Terminal commands enter the same controller queue.
3. **The controller checks the display and acts.** F16 and F18 wake the destination if needed and switch inputs only when necessary. F17 checks the selected input and toggles that computer’s display output. If HDMI cannot be confirmed, a cached input alone never triggers a Windows power command.

| Destination | How the Mac controls it |
| --- | --- |
| Samsung monitor | `betterdisplaycli` reads the selected input over DDC (VCP `0x60`). HDMI 1 reads as 17 and uses BetterDisplay index 3. HDMI 2 reads as 18 and uses index 4. |
| Mac output | `pmset displaysleepnow` sleeps the display. `caffeinate -u -t 1` wakes it. The Swift listener tracks sleep and wake times so a key that already woke the Mac can count as one wake. |
| Windows output | Over `ssh diy`, the controller uses `schtasks /run` to start [an interactive task](#windows-display-control). `DisplaySleep` broadcasts a display-off request with `SendMessage`. `DisplayWake` simulates mouse movement with `mouse_event`. |

### Windows display control

[UwU-Display-Setup.cmd](UwU-Display-Setup.cmd) registers both tasks to run in the signed-in Windows user's desktop session. Each task runs hidden PowerShell with a small C# helper that calls `user32.dll`. This is why the Windows user needs to stay signed in.

- **Sleep** — `DisplaySleep` waits one second, then calls `SendMessage(HWND_BROADCAST, WM_SYSCOMMAND, SC_MONITORPOWER, 2)`. The [power value `2`](https://learn.microsoft.com/en-us/windows/win32/menurc/wm-syscommand) asks Windows to turn off the display while the PC stays awake.
- **Wake** — `DisplayWake` calls [`mouse_event`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-mouse_event) with `MOUSEEVENTF_MOVE` to simulate a small downward movement, waits 100 ms, then sends the opposite movement. The relative offsets are `(0, +1)` and `(0, -1)`. Neither event clicks a button.
- **Verification** — After requesting a task, [uwu-display.zsh](uwu-display.zsh) checks the result over SSH. It uses `PowerSettingRegisterNotification` to read [`GUID_CONSOLE_DISPLAY_STATE`](https://learn.microsoft.com/en-us/windows/win32/power/power-setting-guids). Windows reports off (`0`), on (`1`) or dimmed (`2`). Velina treats dimmed as on and checks up to three times without resending the task.

## Display states

Two inputs × two display states give four combinations. Press **PC** or **Mac** to select that input and wake the display. Press **Power** to toggle the display without changing inputs.

```mermaid
flowchart TB
    Any["From any state"] -->|PC| PCOn(("PC On"))
    Any -->|Mac| MacOn(("Mac On"))
    PCOn <-->|Power| PCOff(("PC Off"))
    MacOn <-->|Power| MacOff(("Mac Off"))
    style Any fill:none,stroke:none
```

## Setup

Connect the Mac to HDMI 1 and Windows to HDMI 2. Start with the screen awake. The controller assumes the Samsung is the Mac’s main display. For other monitors or ports, check the DDC values and BetterDisplay input indices in [the controller](uwu-display.zsh) before using the keys.

1. **Windows** — Enable OpenSSH Server. Sign in as `REX-DIY-1\rex` and run [UwU-Display-Setup.cmd](UwU-Display-Setup.cmd) as administrator under that account. Wait for confirmation that both tasks are ready. Stay signed in.
2. **Mac** — Install the Xcode Command Line Tools and BetterDisplay with `betterdisplaycli`. Configure SSH keys so `ssh -o BatchMode=yes diy whoami` returns `rex-diy-1\rex`.
3. **Velina** — Run the following in Terminal. You can install and check the agent before the UwU arrives.

   ```zsh
   cd ~/Projects/Velina
   ./uwu-display.zsh install
   ./uwu-display.zsh doctor
   ```

   Look for confirmation that F16, F17 and F18 are registered and that the prerequisites passed. Neither command switches inputs or blanks the display.

4. **UwU** — Connect it to the Mac. In Wootility, assign F16 to the left key, F17 to the middle key and F18 to the right key. No macOS Shortcuts setup is needed.

For a different account, change `REX-DIY-1\rex` in both scripts before installation. Adjust the SSH alias and checkout path as needed.

## Terminal and login agent

Run commands from the repo on the Mac. **All Terminal controls work with or without the agent.** The [three commands above](#velina) and the hotkeys share one queue. Use `power` for the current input. The legacy `toggle` always targets Windows.

| Command | Effect |
| --- | --- |
| `./uwu-display.zsh state` | Show the selected input and its power state. A cached reading is explicitly marked. |
| `./uwu-display.zsh input` | Read the live HDMI input. |
| `./uwu-display.zsh status` | Check Windows display power over SSH. |
| `./uwu-display.zsh install` | Register the login agent and start it now. Safe to rerun. |
| `./uwu-display.zsh restart` | Reload the installed agent after an update or a stop. |
| `./uwu-display.zsh stop` | Stop hotkeys and the listener until restart or next login. Manual controls can start a standalone listener. |
| `./uwu-display.zsh uninstall` | Stop the agent and remove its login registration. |

The per-user job at `~/Library/LaunchAgents/local.velina.uwu-display.plist` points to this checkout. Uninstall before moving the repo, then install from the new location. macOS starts the job at login and relaunches it if it exits unexpectedly.

### Updates and removal

After updating the controller, run `./uwu-display.zsh restart` and `./uwu-display.zsh doctor`. If the Windows tasks changed, rerun the Windows installer first. It leaves matching tasks alone, updates recognized versions and asks before replacing unfamiliar tasks. If installation stops partway through, fix the reported error and rerun it to check both tasks.

`uninstall` removes the Mac login agent only. To retire Velina completely, also review `DisplaySleep` and `DisplayWake` in Windows Task Scheduler and remove them if they belong to Velina.

## Edge cases

| Situation | Expected behavior |
| --- | --- |
| Repeated or held keys | F16 and F18 leave their destination awake even if it was already selected. Holding a key triggers one action until release. Separate taps run in order. |
| Switching from a dark input | The controller checks and wakes the destination before switching. After an HDMI change it checks the destination again in case it fell asleep during the switch. |
| F17 wakes the Mac before the script runs | The listener compares the wake cycle with the original key time. A matching wake counts as the press, so the display stays on. Wake detection depends on timing and whether macOS delivers the key. |
| HDMI cannot be read | F17 may wake the Mac output to restore DDC. If the input remains unknown, it sends no Windows task, sleep command or input switch. An explicit F16 can wake Windows before the input is confirmed. |
| Manual input change or DisplayPort selected | F17 rechecks HDMI before sleeping the Mac or sending a Windows task. It cancels that action if the input changed. On DisplayPort, use F16 or F18 to select HDMI. |
| SSH unavailable or a task times out | If the initial Windows query fails, F16 leaves the input unchanged. A timed-out task may still run. Check live state before retrying. |
| A queued action fails | A waiting F17 checks live state again after a failed read. After a failed source selection, it requires the intended HDMI input. An uncertain power write cancels the queued toggle. |

## Check the setup

- `zsh -f tests/controller.zsh` runs the offline controller tests with simulated displays and a temporary cache.
- `zsh -f tests/hotkeys.zsh` tests key delivery inside a separate test process with a mock controller. It sends no system keystrokes and requires no UwU.
- `./uwu-display.zsh doctor` checks the listener, installed agent, HDMI input, SSH and Windows task definitions without running the tasks or changing the display. Without an installed agent, it can pass in Terminal mode. For keypad use, look for the line confirming all three hotkeys are registered.
- **Live hardware test** — `./uwu-display.zsh verify` switches inputs and blanks the screen several times. Start with the selected display awake and leave the mouse and keyboard idle. It tests all 12 transitions, then attempts to restore the original input awake.
- **Physical key test** — Select the Mac and press F17 to sleep the display. Once the Mac is locked, press F17 exactly once and check that the display wakes and stays on. Repeat on Windows. Then try F16 from a dark Mac, F18 from dark Windows and two quick source taps in opposite directions. The last source should be awake. These checks exercise the physical key delivery path that `verify` skips.

## Troubleshooting

If the screen is dark, try F18 to return to HDMI 1. If hotkeys are unresponsive, wake the Mac with its keyboard or mouse and select HDMI 1 on the monitor if needed. Once the screen is awake, run `./uwu-display.zsh doctor`.

| Symptom | What to check |
| --- | --- |
| Terminal commands work but the keys do nothing | Check the F16–F18 assignments in Wootility and remove conflicting shortcuts. If the installed agent is stopped, run `./uwu-display.zsh restart`. |
| `state` reports a cached result | A cached reading exits with code `2` and may be stale. Wake the display and run `./uwu-display.zsh input`. Expect `17` for Mac or `18` for Windows. If the read still fails, check BetterDisplay. |
| Windows fails to respond | Run `ssh -o BatchMode=yes diy whoami`. Confirm the expected Windows account is signed in and `doctor` recognizes both scheduled tasks. |
| A queued Power press is cancelled | Let the previous action finish, then check `./uwu-display.zsh state` before pressing Power again. Waiting controller processes time out after five minutes behind the same action. |

To inspect the current agent session, run `tail "$HOME/Library/Caches/uwu-display-$UID/agent.log"` **before restarting**. The agent starts a fresh log each time it launches.
