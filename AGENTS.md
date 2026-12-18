# Velina development guide

Start with the [README](README.md) for setup and controls. Check [verification results](README.md#verification-results) and resume at the first unchecked [hardware check](README.md#when-the-uwu-arrives). Record new evidence there with the tested revision. Preserve the [four-state behavior](README.md#display-states) and [failure handling](README.md#edge-cases).

## Implementation map

- [uwu-display.zsh](uwu-display.zsh) is the executable Mac controller. Keep LF endings. `main` routes public commands and the private `_agent` and `_key` entry points. No arguments must show help. Help and offline tests bypass the display queue.
- Edit Swift in `helper_source`. `prepare_helper` builds `uwu-screen` under `~/Library/Caches/uwu-display-$UID/`. The cached `display.swift` and binary are generated. `manage_agent` owns the per-user LaunchAgent. Terminal must also work without it via `start_observer`.
- `HotKeys` serializes presses and ignores repeats until release. Preserve the agent token, original arrival time and queued flag through `dispatch_hotkey`. `DisplayListener` combines notifications and polling. `wake_consumed_press` must count a key-induced wake exactly once.
- `dispatch` uses locked tickets shared with Terminal. `inherit_power_guard` carries the intended HDMI input across diagnostics after a failed selection. An uncertain power request must still cancel a queued Power press. A key may already be waiting in Swift before it gets a ticket.
- `next_state` defines the transitions. `select_input` rechecks power and HDMI even on repeat selections. `power_key` must never target Windows from cached input alone. Keep external calls bounded and avoid retrying ambiguous writes.
- Keep [UwU-Display-Setup.cmd](UwU-Display-Setup.cmd) a single rerunnable CRLF file with a visible final result. When changing task actions, update the LF-normalized SHA-256 values in `doctor` and review `Get-DisplayTaskStatus` and `$previous` for upgrades.

## Working agreement

1. Check `git status` and run `zsh -n uwu-display.zsh`. Use `./uwu-display.zsh test` for regressions. Every `tests/*.zsh` file runs automatically and must remain offline. See [test coverage](README.md#check-the-setup).
2. Use `./uwu-display.zsh doctor` for non-disruptive integration checks on the configured Mac. Reserve [`verify`](README.md#live-hardware-test) for an explicitly planned live run. Never infer physical delivery from simulated events or registration.
3. Keep `show_help`, README and the [SVGs](docs/) aligned with behavior. Match `docs/verify.svg` to `verify_display`’s `walk`. Preserve both state diagrams, the square verification layout, circular loops and adaptive colors.
4. After each major milestone, run relevant checks, review the staged diff and automatically commit only the milestone’s changes locally. Leave unrelated work untouched. Push only on request.
