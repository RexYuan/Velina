# Velina

Use a Wooting UwU connected to the Mac to switch a Samsung Odyssey G80HS between macOS and Windows. The middle key controls display sleep without putting either computer to sleep.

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
3. **UwU** — Assign F16–F18 in Wootility. In macOS Shortcuts, bind each key to a **Run Shell Script** action using the command above.

For a different setup, change `REX-DIY-1\rex` in both scripts and adjust the SSH alias and checkout path as needed.

## Check the setup

Run these commands from the repo on the Mac.

- `./uwu-display.zsh doctor` checks prerequisites without changing the display.
- `./uwu-display.zsh verify` tests all 12 transitions and restores the original input. The screen will go dark several times. Leave the keyboard and mouse idle until the test finishes.
- `./uwu-display.zsh stop` stops the background listener that starts on first use.
