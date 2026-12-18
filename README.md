# Velina

Use a Wooting UwU connected to the Mac to switch a Samsung Odyssey G80HS between macOS and Windows. The middle key controls display sleep without putting either computer to sleep.

| Key | Action | macOS shortcut command |
| --- | --- | --- |
| Left · F16 | Select Windows (HDMI 2) and wake the display | `~/Projects/Velina/uwu-display.zsh pc` |
| Middle · F17 | Sleep or wake the display on the current input | `~/Projects/Velina/uwu-display.zsh power` |
| Right · F18 | Select Mac (HDMI 1) and wake the display | `~/Projects/Velina/uwu-display.zsh mac` |

## Display states

Two inputs (PC or Mac) × two display states (on or off) give four combinations. **Power** toggles the display on the selected input. **PC** and **Mac** select their input and turn the display on, even when the screen is dark.

```mermaid
stateDiagram-v2
    direction LR
    state "PC · Off" as PCOff
    state "PC · On" as PCOn
    state "Mac · On" as MacOn
    state "Mac · Off" as MacOff

    PCOff --> PCOn : Power or PC
    PCOn --> PCOff : Power
    PCOn --> PCOn : PC

    MacOff --> MacOn : Power or Mac
    MacOn --> MacOff : Power
    MacOn --> MacOn : Mac

    PCOn --> MacOn : Mac
    PCOff --> MacOn : Mac
    MacOn --> PCOn : PC
    MacOff --> PCOn : PC
```

For example, after putting the display to sleep on Windows, press **Power** to return to Windows or **Mac** to wake directly into macOS.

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
