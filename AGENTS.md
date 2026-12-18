# Velina

Read README.md for setup and key bindings. The Wooting UwU connects to the Mac. The native Swift login agent receives the keys assigned in Wootility and runs the local zsh controller. Terminal commands remain available with or without the agent. The Mac controls one Samsung Odyssey G80HS shared with Windows. Both computers stay awake.

## Milestone commits

After completing each major milestone in Velina, run the relevant checks and automatically commit the milestone's changes locally. Review the staged diff and leave unrelated work untouched. Push only when the user requests it.

## Behavior to preserve

There are four states, one per selected input and display on/off combination. Each row applies from all four states.

| Key | Command | Result |
| --- | --- | --- |
| Left F16 | `pc` | Windows on, HDMI 2 (DDC 18, BetterDisplay index 4) |
| Middle F17 | `power` | Toggle the selected display output and keep its input |
| Right F18 | `mac` | Mac on, HDMI 1 (DDC 17, BetterDisplay index 3) |

- Repeating a source key leaves that source on. Switching from either sleeping output wakes the destination. Leave F19–F21 free.
- F17 must call `power`. Running the script without arguments must show help without contacting either display or Windows.
- A physical key can wake macOS before the controller starts. Count that wake once. Preserve the embedded Swift listener, key arrival timestamps and serialized dispatch.
- DDC input reads can fail during display sleep. Reconcile live state before acting. Never route a Windows power action from cached input alone. Monitor power writes to VCP 0xD6 had no effect on this setup.

## Implementation and testing

- Keep `uwu-display.zsh` executable with LF endings. Keep `UwU-Display-Setup.cmd` a single rerunnable file with CRLF endings and a visible final result.
- Windows uses SSH alias `diy` and interactive scheduled tasks `DisplaySleep` and `DisplayWake`. If their actions change, update the LF-normalized action hashes in `doctor` and review installer upgrade detection.
- Start with `zsh -n uwu-display.zsh`. Run `./uwu-display.zsh test` for all offline suites. Keep every `tests/*.zsh` suite safe to run without hardware or network access.
- On the Mac, `./uwu-display.zsh doctor` can compile the helper, start the listener and check SSH and tasks without switching inputs or blanking the screen.
- Reserve `./uwu-display.zsh verify` for a live hardware test. It switches inputs and blanks the screen repeatedly, then attempts to restore the original input awake. Keep the mouse and keyboard idle.
- The owner reported a passing 16-step run covering all 12 transitions and listener checks. Physical UwU delivery through the native agent still needs separate testing, especially a single F17 wake, rapid presses, and switching from each dark input to the other source.
