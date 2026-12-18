# Velina

Use a Wooting UwU connected to the Mac to switch a Samsung Odyssey G80HS between macOS and Windows. The middle key controls display sleep without putting either computer to sleep.

<p align="center">
  <img src="docs/uwu-layout.svg" width="528" alt="Wooting UwU with F16 for Windows on the left, F17 for display power in the middle, and F18 for Mac on the right. F19–F21 are unused.">
</p>

| Key | Action | macOS shortcut command |
| --- | --- | --- |
| Left · F16 | Select Windows (HDMI 2) and wake the display | `~/Projects/Velina/uwu-display.zsh pc` |
| Middle · F17 | Sleep or wake the display on the current input | `~/Projects/Velina/uwu-display.zsh power` |
| Right · F18 | Select Mac (HDMI 1) and wake the display | `~/Projects/Velina/uwu-display.zsh mac` |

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

1. **Windows** — Enable OpenSSH Server. Run [UwU-Display-Setup.cmd](UwU-Display-Setup.cmd) once as administrator to register `DisplaySleep` and `DisplayWake`. Stay signed in.
2. **Mac** — Install the Xcode Command Line Tools and BetterDisplay with `betterdisplaycli`. Configure SSH keys so `ssh -o BatchMode=yes diy whoami` returns `rex-diy-1\rex`.
3. **UwU** — Assign F16–F18 in Wootility. Velina leaves F19–F21 free. In macOS Shortcuts, bind each main key to a **Run Shell Script** action using its command above.

For a different setup, change `REX-DIY-1\rex` in both scripts and adjust the SSH alias and checkout path as needed.

## Check the setup

Run these commands from the repo on the Mac.

- `zsh -f tests/controller.zsh` runs the offline regression tests with simulated displays and a temporary cache. It needs no UwU, BetterDisplay or SSH connection.
- `./uwu-display.zsh doctor` checks the Mac helper, listener responsiveness, HDMI input, SSH and Windows task settings and actions without changing the display.
- `./uwu-display.zsh verify` tests all 12 transitions and restores the original input. The screen will go dark several times. Leave the keyboard and mouse idle until the test finishes.
- `./uwu-display.zsh stop` stops the background listener that starts on first use.

## When a command fails

Velina runs one command at a time. Each command at the front of the queue gets up to five minutes before waiting keys time out. After a failed read, a queued Power press checks live state again. After a failed source selection, it also requires confirmation of the intended HDMI input. If a power request may still be taking effect, Velina cancels the queued Power press. Use a source key to return to a known, awake display.
