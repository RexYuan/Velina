#!/bin/zsh -f
# UwU for Mac Studio + Windows via ssh diy + one Samsung G80HS.
# Bind the three keys to pc, power, mac. Only display power is changed.
# test runs offline suites. doctor checks prerequisites. verify exercises hardware.
# install enables the optional per-user hotkey agent. Terminal works independently.
emulate -R zsh
setopt PIPE_FAIL
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:$PATH"
umask 077
zmodload zsh/datetime && zmodload zsh/system && zmodload zsh/zselect || exit 1
integer key_ms=$(( EPOCHREALTIME * 1000 ))
# Terminal and the login agent must share a lock even if TMPDIR differs.
controller=${0:A}
agent_label=local.velina.uwu-display
agent_plist="$HOME/Library/LaunchAgents/$agent_label.plist"
agent_service="gui/$UID/$agent_label"
state_dir="$HOME/Library/Caches/uwu-display-$UID"
helper="$state_dir/uwu-screen"
event_file='' event_kind='' event_ms=0 cycle_ms=0 restarted=0

# A responsive SSH server can still have a stuck remote command. Bound each
# invocation separately. A timed-out write is never blindly sent a second time.
bounded() {
    local seconds=$1 child timer rc=0
    shift
    "$@" </dev/null &
    child=$!
    (
        zselect -t $(( seconds * 100 )) || :
        kill -TERM "$child" 2>/dev/null || exit 0
        zselect -t 30 || :
        kill -KILL "$child" 2>/dev/null
    ) </dev/null >/dev/null 2>&1 &
    timer=$!
    {
        wait "$child" || rc=$?
    } always {
        kill -KILL "$timer" 2>/dev/null || :
        wait "$timer" 2>/dev/null || :
    }
    if (( rc == 143 || rc == 137 )); then
        print -u2 -r -- "$1 stopped or timed out after $seconds seconds."
        return 124
    fi
    return "$rc"
}

run_pc() {
    bounded 12 ssh -n -T -o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=4 \
        -o ServerAliveCountMax=2 diy "$1"
}

query_pc() {
    local encoded result
    encoded=$(iconv -f UTF-8 -t UTF-16LE <<'PS' | base64 | tr -d '\r\n'
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Threading;
using System.Runtime.InteropServices;

public static class ConsoleDisplay {
    delegate uint Callback(IntPtr context, uint type, IntPtr data);
    [StructLayout(LayoutKind.Sequential)]
    struct Subscription { public IntPtr callback, context; }
    [DllImport("powrprof.dll")]
    static extern uint PowerSettingRegisterNotification(ref Guid setting, uint flags,
        ref Subscription recipient, out IntPtr handle);
    [DllImport("powrprof.dll")]
    static extern uint PowerSettingUnregisterNotification(IntPtr handle);
    static readonly Guid display = new Guid("6FE69556-704A-47A0-8F24-C28D936FDA47");
    static readonly ManualResetEvent ready = new ManualResetEvent(false);
    static readonly Callback handler = Receive;
    static volatile int value = -1;

    static uint Receive(IntPtr ctx, uint type, IntPtr data) {
        // POWERBROADCAST_SETTING contains a GUID, byte count, then the DWORD value.
        if (type == 0x8013 && data != IntPtr.Zero &&
            (Guid)Marshal.PtrToStructure(data, typeof(Guid)) == display &&
            Marshal.ReadInt32(data,16) == 4) {
            value = Marshal.ReadInt32(data,20);
            ready.Set();
        }
        return 0;
    }

    public static int Read() {
        Guid id = display;
        Subscription sub = new Subscription();
        sub.callback = Marshal.GetFunctionPointerForDelegate(handler);
        IntPtr handle;
        uint err = PowerSettingRegisterNotification(ref id, 2, ref sub, out handle);
        if (err != 0) throw new Win32Exception((int)err);
        try {
            if (!ready.WaitOne(3000)) throw new TimeoutException("No display-state notification from Windows.");
            Thread.Sleep(100);
            return value;
        } finally {
            PowerSettingUnregisterNotification(handle);
        }
    }
}
'@
[ConsoleDisplay]::Read()
PS
    ) || return 1
    result=$(run_pc "powershell.exe -NoLogo -NoProfile -NonInteractive -OutputFormat Text -EncodedCommand $encoded") || return 1
    result=${result//$'\r'/}
    case "$result" in
        0) print -r -- off ;;
        1) print -r -- on ;;
        2) print -r -- dim ;;
        *) print -u2 -r -- "Unknown Windows state: $result"; return 1 ;;
    esac
}

request_task() {
    run_pc "schtasks /run /tn $1"
}

# These are the only four logical states. An outer key sets its own target
# regardless of the previous state, so even an unknown source is recoverable.
next_state() {
    case "$1" in
        mac|pc) print -r -- "${1}:on" ;;
        power)
            case "$2" in
                mac:on)  print mac:off ;;
                mac:off) print mac:on ;;
                pc:on)   print pc:off ;;
                pc:off)  print pc:on ;;
                *) return 1 ;;
            esac ;;
        *) return 1 ;;
    esac
}

# All readers and writers use the same dispatch lock. Treat the file as data.
remember_state() {
    case "$1" in
        mac:on|mac:off|pc:on|pc:off) ;;
        *) return 1 ;;
    esac
    print -r -- "$1" > "$state_dir/state.tmp" &&
        mv -f "$state_dir/state.tmp" "$state_dir/state"
}

last_state() {
    local saved
    [[ -r "$state_dir/state" ]] || return 1
    saved=$(<"$state_dir/state")
    case "$saved" in
        mac:on|mac:off|pc:on|pc:off) print -r -- "$saved" ;;
        *) return 1 ;;
    esac
}

observe_state() {
    local observed
    case "$1" in
        17)
            observed=$(mac_state) || return 1
            [[ $observed == on || $observed == off ]] || return 1
            print -r -- "mac:$observed" ;;
        18)
            observed=$(query_pc) || {
                print -u2 'Windows state unavailable. No command sent.'
                return 1
            }
            case "$observed" in
                on|dim) print pc:on ;;
                off) print pc:off ;;
                *) return 1 ;;
            esac ;;
        *) return 1 ;;
    esac
}

# This diagnostic never wakes the display. Mark a cached result explicitly.
show_state() {
    local input observed saved
    input=$(read_input source) || input=''
    if [[ $input == 15 ]]; then
        print -u2 'DisplayPort is selected. No active HDMI source.'
        return 1
    fi
    if [[ -n $input ]]; then
        observed=$(observe_state "$input") || return 1
        print -r -- "$observed"
        return 0
    fi
    saved=$(last_state) || { print -u2 'HDMI unavailable and no saved state.'; return 1; }
    print -u2 'HDMI unavailable. Showing the last saved state.'
    print -r -- "$saved"
    return 2
}

# Only the power action can request sleep.
set_pc_display() {
    local target=$1 task attempt observed report
    case $target in
        on) task=DisplayWake ;;
        off) task=DisplaySleep ;;
        *) return 1 ;;
    esac
    # dispatch must not release another queued toggle after an ambiguous write.
    unconfirmed_power=1
    report=$(request_task "$task") || {
        print -u2 -r -- "Windows task request failed: $task. $report"
        return 1
    }
    if [[ $target == off ]]; then sleep 1.5; else sleep 0.5; fi
    for attempt in 1 2 3; do
        observed=$(query_pc) || {
            print -u2 "Requested $task, but Windows state could not be verified."
            return 1
        }
        if [[ $observed == "$target" || ( $target == on && $observed == dim ) ]]; then
            unconfirmed_power=0
            print -r -- "Windows display: $observed."
            return 0
        fi
        (( attempt < 3 )) && sleep 0.75
    done
    print -u2 "Requested $task, but Windows still reports $observed."
    return 1
}

# The helper is compiled once per source revision. It observes screen
# notifications and elapsed event times. No key codes or pointer data are saved.
helper_source() {
    cat <<'SWIFT'
import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import Darwin
import Dispatch

func displayPower() -> String {
    let id = CGMainDisplayID()
    guard id != 0 && CGDisplayIsOnline(id) != 0 else { return "unknown" }
    return CGDisplayIsAsleep(id) != 0 ? "off" : "on"
}

func milliseconds() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

func eventAge(_ type: CGEventType) -> Double {
    return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: type)
}

func wakeSource() -> String {
    let pointer = [CGEventType.mouseMoved, .leftMouseDown, .rightMouseDown,
                   .otherMouseDown, .scrollWheel].map(eventAge).min() ?? .infinity
    let key = eventAge(.keyDown)
    return pointer < 1.0 && pointer < key ? "mouse" : "wake"
}

// Carbon only sends the three registered combinations. Keep key transitions
// on the main thread and wait for controller processes on a separate FIFO.
final class HotKeys {
    private let script: String
    private let token: String
    private let signature: OSType = 0x564C4E41 // VLNA
    private let bindings = [(kVK_F16, "pc"), (kVK_F17, "power"), (kVK_F18, "mac")]
    private var held = Set<UInt32>()
    private var pending = 0
    private let worker = DispatchQueue(label: "local.velina.actions")

    init(script: String, token: String) {
        self.script = script
        self.token = token
    }

    private func receive(_ event: EventRef) -> OSStatus {
        var key = EventHotKeyID()
        let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
        guard result == noErr, key.signature == signature, key.id < bindings.count else {
            return OSStatus(eventNotHandledErr)
        }
        if GetEventKind(event) == kEventHotKeyReleased {
            held.remove(key.id)
        } else if held.insert(key.id).inserted {
            enqueue(bindings[Int(key.id)].1, at: milliseconds())
        }
        return noErr
    }

    private func enqueue(_ command: String, at arrival: Int64) {
        let queued = pending > 0
        pending += 1
        worker.async {
            defer { DispatchQueue.main.async { self.pending -= 1 } }
            let child = Process()
            child.executableURL = URL(fileURLWithPath: "/bin/zsh")
            child.arguments = ["-f", self.script, "_key", self.token, command,
                               String(arrival), queued ? "1" : "0"]
            child.standardInput = FileHandle.nullDevice
            do {
                try child.run()
                child.waitUntilExit()
                if child.terminationStatus != 0 {
                    fputs("Velina action failed (exit \(child.terminationStatus)).\n", stderr)
                }
            } catch { fputs("Cannot run Velina: \(error)\n", stderr) }
        }
    }

    func installHandler() {
        let target = GetApplicationEventTarget()
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let status = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            return Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue().receive(event)
        }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), nil)
        guard status == noErr else { fputs("Hotkey handler failed: \(status)\n", stderr); exit(1) }
    }

    func register() {
        installHandler()
        let target = GetApplicationEventTarget()
        for (index, binding) in bindings.enumerated() {
            let id = EventHotKeyID(signature: signature, id: UInt32(index))
            var ref: EventHotKeyRef?
            let code = RegisterEventHotKey(UInt32(binding.0), 0, id, target,
                                           OptionBits(kEventHotKeyExclusive), &ref)
            guard code == noErr else {
                fputs("Cannot register F\(16 + index) (\(code)). Check other key bindings.\n", stderr)
                exit(1) // Exiting releases any partial registrations.
            }
        }
    }
}

// All writes to the current power state, cycle timestamp and event file
// happen on the main actor. Callback closures only enqueue work there.
@MainActor
final class DisplayListener {
    private let tokenURL: URL
    private let token: String
    private let reportURL: URL
    private var lastSleep: Int64 = 0
    private var lastPower = "unknown"

    init(tokenURL: URL, token: String) {
        self.tokenURL = tokenURL
        self.token = token
        self.reportURL = tokenURL.appendingPathExtension(token)
    }

    private func checkToken() {
        let active = try? String(contentsOf: tokenURL, encoding: .utf8)
        if active != token + "\n" { exit(0) }
    }

    private func report(_ event: String, via: String) {
        checkToken()
        let now = milliseconds()
        if event == "off" { lastSleep = now }
        let record = "\(getpid()) \(event) \(now) \(lastSleep) \(via)"
        do { try record.write(to: reportURL, atomically: true, encoding: .utf8) }
        catch {
            FileHandle.standardError.write(Data("Cannot record display event: \(error)\n".utf8))
            exit(1)
        }
    }
    private func sample(_ via: String) {
        let current = displayPower()
        guard current != "unknown", current != lastPower else { return }
        let previous = lastPower
        lastPower = current
        if current == "off" {
            report("off", via: via)
        } else {
            report(previous == "off" ? wakeSource() : "ready", via: via)
        }
    }

    // A per-token challenge proves this listener's main queue is responsive.
    // Keep health checks separate from the sleep/wake record and its timestamps.
    private func watchProbes() -> DispatchSourceFileSystemObject {
        let probe = reportURL.appendingPathExtension("ping")
        let reply = reportURL.appendingPathExtension("pong")
        let fd = open(probe.path, O_RDONLY | O_CREAT, 0o600)
        guard fd >= 0 else { perror("listener probe"); exit(1) }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler {
            self.checkToken()
            guard let request = try? Data(contentsOf: probe), !request.isEmpty else { return }
            do { try request.write(to: reply, options: .atomic) }
            catch { exit(1) }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }

    func run(hotKeys: HotKeys? = nil) {
        if let hotKeys {
            NSApplication.shared.setActivationPolicy(.prohibited)
            hotKeys.register()
        }
        let probes = watchProbes()
        let center = NSWorkspace.shared.notificationCenter
        let sleepObserver = center.addObserver(forName: NSWorkspace.screensDidSleepNotification,
                                               object: nil, queue: .main) { _ in
            DispatchQueue.main.async { self.sample("notification") }
        }
        let wakeObserver = center.addObserver(forName: NSWorkspace.screensDidWakeNotification,
                                              object: nil, queue: .main) { _ in
            DispatchQueue.main.async { self.sample("notification") }
        }
        let logoutObserver = center.addObserver(forName: NSWorkspace.willPowerOffNotification,
                                                object: nil, queue: .main) { _ in exit(0) }
        let tokenTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            DispatchQueue.main.async { self.checkToken() }
        }
        tokenTimer.tolerance = 1
        let sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            DispatchQueue.main.async { self.sample("timer") }
        }
        sampleTimer.tolerance = 0.1
        defer {
            probes.cancel()
            sampleTimer.invalidate()
            tokenTimer.invalidate()
            center.removeObserver(sleepObserver)
            center.removeObserver(wakeObserver)
            center.removeObserver(logoutObserver)
        }
        sample("initial")
        if let hotKeys {
            withExtendedLifetime(hotKeys) { NSApplication.shared.run() }
        } else {
            RunLoop.main.run()
        }
    }
}

@main
struct DisplayHelper {
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        if args.count == 2 && args[1] == "state" {
            let current = displayPower()
            guard current != "unknown" else { exit(2) }
            print(current)
            return
        }
        if args.count == 5 && args[1] == "agent" {
            let keys = HotKeys(script: args[4], token: args[3])
            DisplayListener(tokenURL: URL(fileURLWithPath: args[2]), token: args[3]).run(hotKeys: keys)
            return
        }
        guard args.count == 4 && args[1] == "watch" else { exit(64) }
        DisplayListener(tokenURL: URL(fileURLWithPath: args[2]), token: args[3]).run()
    }
}
SWIFT
}

prepare_helper() {
    # launchd can restart the agent during a Terminal command.
    local build_fd
    : >> "$state_dir/build.lock" || return 1
    zsystem flock -t 70 -f build_fd "$state_dir/build.lock" || return 1
    {
        build_helper
    } always {
        zsystem flock -u "$build_fd"
    }
}

build_helper() {
    local src="$state_dir/display.swift" tmp="$state_dir/build-$$"
    if [[ -x $helper && -f $src ]] && helper_source | cmp -s - "$src"; then
        return 0
    fi
    helper_source > "$tmp.swift" || return 1
    print -u2 'Building the local macOS display helper...'
    if ! bounded 60 swiftc -parse-as-library -swift-version 5 "$tmp.swift" -o "$tmp"; then
        rm -f "$tmp" "$tmp.swift"
        print -u2 'Cannot build display helper. Check the Xcode Command Line Tools.'
        return 1
    fi
    stop_observer || return 1
    mv -f "$tmp" "$helper" && mv -f "$tmp.swift" "$src"
}

mac_state() {
    bounded 3 "$helper" state
}

# File names are scoped to a single observer. An old process can never publish
# an event into the next observer's file. The ready report follows registration.
observer_event() {
    local -a record
    [[ -n $event_file && -f $event_file ]] || return 1
    record=( $(<"$event_file") )
    [[ ( $#record == 4 || $#record == 5 ) && $record[1] == <1-> && $record[3] == <-> && $record[4] == <-> ]] || return 1
    kill -0 "$record[1]" 2>/dev/null || return 1
    event_kind=$record[2]
    event_ms=$record[3]
    cycle_ms=$record[4]
    event_via=${record[5]:-unspecified}
    [[ $event_kind == (ready|off|wake|mouse) ]]
}

observer_responsive() {
    local nonce="$$-$RANDOM-$RANDOM" attempt
    observer_event && [[ -f $event_file.ping ]] || return 1
    print -r -- "$nonce" > "$event_file.ping" || return 1
    for attempt in {1..100}; do
        if [[ -f $event_file.pong && $(<"$event_file.pong") == "$nonce" ]]; then
            observer_event
            return $?
        fi
        zselect -t 2 || :
    done
    return 1
}

stop_observer() {
    local old base="$state_dir/${1:-listener}"
    [[ -f $base ]] || return 0
    old=$(<"$base")
    rm -f "$base" || return 1
    if [[ $old == <->-<->-<-> ]]; then
        rm -f "$base.$old"{,.ping,.pong} || return 1
    fi
    return 0
}

agent_responsive() {
    local token
    [[ -f "$state_dir/agent" ]] || return 1
    token=$(<"$state_dir/agent")
    [[ $token == <->-<->-<-> ]] || return 1
    event_file="$state_dir/agent.$token"
    observer_responsive
}

start_observer() {
    local token attempt
    # A stopped or uninstalled login agent must never disable manual commands.
    if agent_responsive; then
        using_agent=1
        return 0
    fi
    if [[ -n $key_token ]]; then
        print -u2 'Hotkey listener lost. Key cancelled.'
        return 1
    fi
    if [[ -f "$state_dir/listener" ]]; then
        token=$(<"$state_dir/listener")
        if [[ $token == <->-<->-<-> ]]; then
            event_file="$state_dir/listener.$token"
            observer_responsive && return 0
        fi
        restarted=1
        stop_observer || return 1
    fi
    token="$EPOCHSECONDS-$$-$RANDOM"
    event_file="$state_dir/listener.$token"
    print -r -- "$token" > "$state_dir/listener" || return 1
    "$helper" watch "$state_dir/listener" "$token" </dev/null >"$state_dir/listener.log" 2>&1 &!
    for attempt in {1..100}; do
        if observer_event; then
            observer_responsive && return 0
            break
        fi
        zselect -t 4 || :
    done
    print -u2 "Mac display listener did not start. See $state_dir/listener.log."
    return 1
}

# Record which wake was already handled. Use the original key arrival time,
# so probing DDC or queuing behind another key cannot age out a wake.
accept_mac_on() {
    integer stamp=$(( EPOCHREALTIME * 1000 ))
    print -r -- "$stamp" > "$state_dir/accepted" || return 1
    remember_state mac:on
}

wake_consumed_press() {
    local accepted=0 prior
    prior=$(last_state) || prior=''
    if [[ -f "$state_dir/accepted" ]]; then
        accepted=$(<"$state_dir/accepted")
        [[ $accepted == <-> ]] || accepted=0
    fi
    # A Mac selection completed while this key was already waiting.
    if (( accepted >= key_ms )) && [[ $prior == mac:on ]]; then return 1; fi
    if ! observer_event; then
        [[ $prior == mac:off ]]
        return $?
    fi
    if [[ $event_kind == off ]]; then
        # CoreGraphics can notice a wake before AppKit delivers the event.
        zselect -t 65 || :
        observer_event || return 0
    fi
    case "$event_kind" in
        mouse) return 1 ;;
        ready) [[ $prior == mac:off || ( $prior == mac:on && $restarted == 1 ) ]] ;;
        off) [[ $prior == mac:off ]] || (( event_ms > accepted )) ;;
        wake)
            # A late wake report for a cycle already consumed by the last
            # key must not suppress a second, intentional Power press.
            (( cycle_ms > 0 && cycle_ms <= accepted )) && return 1
            (( event_ms > accepted && key_ms - event_ms < 4000 )) ;;
    esac
}

read_input() {
    local raw
    # The CLI writes a bare "Failed." to stderr when the HDMI link is asleep.
    # Suppress only that expected diagnostic during probes. Keep other errors.
    raw=$(bounded 3 betterdisplaycli get -ddc -vcp=0x60 2> >(while IFS= read -r line || [[ -n $line ]]; do
        if [[ ( $1 != probe && $1 != source ) || ${line%$'\r'} != 'Failed.' ]]; then
            print -u2 -r -- "$line"
        fi
    done)) || return 1
    case "$raw" in
        17|18) print -r -- "$raw" ;;
        15) [[ $1 == source ]] || return 1; print -r -- "$raw" ;;
        *) return 1 ;;
    esac
}

wake_mac() {
    local observed attempt
    unconfirmed_power=1
    bounded 4 caffeinate -u -t 1 || { print -u2 'Mac wake command failed.'; return 1; }
    # Verify the local display signal independently of BetterDisplay/DDC.
    for attempt in 1 2 3 4 5; do
        observed=$(mac_state) || return 1
        if [[ $observed == on ]]; then
            unconfirmed_power=0
            print 'Mac display awake.'
            return 0
        fi
        (( attempt < 5 )) && sleep 0.5
    done
    print -u2 'Wake requested, but macOS did not confirm the display was awake.'
    return 1
}

sleep_mac_display() {
    local power attempt
    # Reading the Mac state may also take time when Swift starts cold.
    observer_responsive || { print -u2 'Display listener unavailable. Sleep cancelled.'; return 1; }
    if [[ $(read_input probe) != 17 ]]; then
        print -u2 'HDMI 1 no longer confirmed. No Mac sleep command sent.'
        return 1
    fi
    rm -f "$state_dir/accepted" || return 1
    unconfirmed_power=1
    bounded 5 pmset displaysleepnow || return 1
    # A source key may already be waiting. Let the Mac output settle first.
    for attempt in {1..11}; do
        power=$(mac_state) || return 1
        if [[ $power == off ]]; then
            unconfirmed_power=0
            print 'Mac display asleep.'
            return 0
        fi
        (( attempt < 11 )) && sleep 0.3
    done
    print -u2 'Sleep requested, but macOS did not confirm display sleep.'
    return 1
}

# Reconcile physical changes before computing the next state. If macOS woke
# from the keypress itself, that wake already fulfilled the off -> on action.
power_key() {
    local input current target local_power woke=0
    input=$(read_input source) || input=''
    # After a failed source key, never toggle the source we tried to leave.
    if [[ -n $required_input && $input != "$required_input" ]]; then
        print -u2 'Previous selection unconfirmed. Queued Power cancelled.'
        return 1
    fi
    if [[ -z $input ]]; then
        local_power=$(mac_state) || return 1
        if [[ $local_power == off ]]; then
            wake_mac || return 1
            woke=1
        fi
        input=$(wait_input) || input=''
        if [[ -z $input ]]; then
            # Waking the Mac output can restore DDC. It cannot prove which
            # source is selected. Never route Windows tasks from the cache.
            if (( woke )); then
                print -u2 'Mac output awake. HDMI still unconfirmed. No Windows task or input switch sent.'
                return 2
            fi
            print -u2 'Cannot confirm HDMI input. No sleep, Windows task or switch sent.'
            return 1
        fi
    fi
    case "$input" in
        17|18) ;;
        *) print -u2 'Cannot confirm HDMI input. No sleep or input switch sent.'; return 1 ;;
    esac
    if [[ $input == 17 ]] && (( woke )); then
        accept_mac_on
        return $?
    fi
    current=$(observe_state "$input") || return 1
    if [[ $current == mac:on ]] && wake_consumed_press; then
        print 'Mac display just woke. Leaving it on.'
        accept_mac_on
        return $?
    fi
    target=$(next_state power "$current") || return 1
    case "$target" in
        mac:off) sleep_mac_display || return 1 ;;
        mac:on) wake_mac || return 1; accept_mac_on; return $? ;;
        pc:on|pc:off)
            # SSH may be slow. Check for a manual switch before dispatch.
            if [[ $(read_input probe) != 18 ]]; then
                print -u2 'HDMI 2 no longer confirmed. No Windows task sent.'
                return 1
            fi
            set_pc_display "${target#*:}" || return 1 ;;
        *) return 1 ;;
    esac
    remember_state "$target"
}

# Poll only while handling a key. Accept a confirmed DP reading for recovery
# from the unused port, but never use it to route a power toggle.
wait_input() {
    local wanted="${1:-}" actual attempt deadline=$(( EPOCHSECONDS + 9 ))
    for attempt in {1..16}; do
        actual=$(read_input source) || actual=''
        if [[ -n $actual && ( -z $wanted || $actual == "$wanted" ) ]]; then
            print -r -- "$actual"
            return 0
        fi
        (( EPOCHSECONDS >= deadline )) && break
        (( attempt < 16 )) && sleep 0.4
    done
    return 1
}

ensure_pc_awake() {
    local power
    power=$(query_pc) || {
        print -u2 'Cannot check Windows through ssh diy. HDMI selection left unchanged.'
        return 1
    }
    case "$power" in
        on|dim) return 0 ;;
        off) set_pc_display on ;;
        *) return 1 ;;
    esac
}

ensure_mac_awake() {
    local power
    power=$(mac_state) || return 1
    case "$power" in
        on) return 0 ;;
        off) wake_mac ;;
        *) print -u2 'Unknown Mac display state.'; return 1 ;;
    esac
}

select_input() {
    local id wanted label input observed
    case "$1" in
        mac) id=3; wanted=17; label='Mac (HDMI 1)' ;;
        pc)  id=4; wanted=18; label='Windows (HDMI 2)' ;;
        *) return 1 ;;
    esac

    # Check Windows first so a failed SSH request won't wake a dark Mac
    # display. Restore the Mac's output only if needed to regain DDC.
    if [[ $1 == pc ]]; then
        ensure_pc_awake || return 1
        input=$(read_input source) || input=''
        if [[ -z $input ]]; then
            ensure_mac_awake || return 1
        fi
    else
        ensure_mac_awake || return 1
    fi

    # Re-read after any SSH or wake delay. An already-selected, awake source
    # needs no HDMI write. Do not issue a blind toggle or a speculative switch.
    input=$(wait_input) || {
        print -u2 "DDC did not recover. No input switch sent for $label."
        return 1
    }
    if [[ $input != "$wanted" ]]; then
        bounded 7 betterdisplaycli perform "-changeInputSource=$id" || {
            print -u2 "BetterDisplay could not select $label."
            return 1
        }
        wait_input "$wanted" >/dev/null || {
            print -u2 "Requested $label but could not confirm the HDMI input."
            return 1
        }
    fi
    # Even without an HDMI write, the output can sleep while DDC recovers.
    # Wake again only on a positive off reading and fresh input confirmation.
    observed=$(observe_state "$wanted") || return 1
    if [[ $observed == "$1:off" ]]; then
        [[ $(read_input probe) == "$wanted" ]] || {
            print -u2 "Lost $label before wake. No wake sent."
            return 1
        }
        if [[ $1 == pc ]]; then
            set_pc_display on || return 1
        else
            wake_mac || return 1
        fi
    fi
    [[ $(read_input probe) == "$wanted" ]] || {
        print -u2 "Lost $label during power confirmation."
        return 1
    }
    print -r -- "$label selected."
}

source_key() {
    local target
    target=$(next_state "$1") || return 1
    select_input "${target%:*}" || return 1
    if [[ $target == mac:on ]]; then
        accept_mac_on
    else
        remember_state "$target"
    fi
}

# Each waiting process holds a kernel lock on its own numbered ticket. If
# interrupted, the next process can reclaim the abandoned ticket. No dead PID
# cleanup or waiting on timestamps. A short lock protects ticket assignment.
take_ticket() {
    local guard counter=0
    : >> "$state_dir/queue.lock" || return 1
    zsystem flock -t 3 -f guard "$state_dir/queue.lock" || return 1
    {
        if [[ -f "$state_dir/counter" ]]; then
            counter=$(<"$state_dir/counter")
            [[ $counter == <-> ]] || { print -u2 'Invalid queue counter.'; return 1; }
        fi
        serial=$((counter + 1))
        ticket="$state_dir/pending.$serial"
        print -r -- "$serial" > "$state_dir/counter.tmp" &&
            mv -f "$state_dir/counter.tmp" "$state_dir/counter" || return 1
        : > "$ticket" || return 1
        zsystem flock -t 0 -f ticketfd "$ticket" || return 1
        local -a entries=( "$state_dir"/pending.<->(Nn) )
        [[ $entries[1] == "$ticket" ]] || queued=1
    } always {
        zsystem flock -u "$guard"
    }
    return 0
}

# The previous ticket either completed, failed to select an intended HDMI
# input, or left no matching record because its outcome is unknown.
inherit_power_guard() {
    local prev=''
    [[ -f "$state_dir/completed" ]] && prev=$(<"$state_dir/completed")
    case "$prev" in
        "$(( serial - 1 ))") return 0 ;;
        "$(( serial - 1 )) 17"|"$(( serial - 1 )) 18") required_input=${prev##* } ;;
        *) return 1 ;;
    esac
}

wait_turn() {
    local first stale_fd head='' until_time
    local -a entries
    while true; do
        entries=( "$state_dir"/pending.<->(Nn) )
        first=$entries[1]
        [[ $first == "$ticket" ]] && break
        [[ -n $first ]] || { print -u2 'Queue entry disappeared.'; return 1; }
        # Allow a cold build, DDC recovery and multiple bounded SSH calls
        # per action. A long burst should not share a single deadline.
        if [[ $first != "$head" ]]; then
            head=$first
            until_time=$(( EPOCHSECONDS + 300 ))
        fi
        # If its owner exited without cleanup, this lock will be available.
        if zsystem flock -t 0 -f stale_fd "$first" 2>/dev/null; then
            rm -f "$first" || { zsystem flock -u "$stale_fd"; return 1; }
            zsystem flock -u "$stale_fd"
            continue
        fi
        if (( EPOCHSECONDS >= until_time )); then
            print -u2 'Timed out waiting for another display action. Key cancelled.'
            return 1
        fi
        zselect -t 4 || :
    done
    if [[ $1 == power ]] && (( queued )); then
        inherit_power_guard || {
            print -u2 'Previous action has an uncertain outcome. Power cancelled.'
            return 1
        }
    fi
    return 0
}

prepare_state_dir() {
    mkdir -p "$state_dir" || return 1
    [[ -d $state_dir && -O $state_dir && ! -L $state_dir ]] || {
        print -u2 'Invalid controller cache directory.'
        return 1
    }
    chmod 700 "$state_dir"
}

dispatch() {
    local serial ticket ticketfd queued=${2:-0} rc=0 key_token=${3:-}
    local required_input='' unconfirmed_power=0 using_agent=0
    prepare_state_dir || return 1
    take_ticket || return 1
    {
        wait_turn "$1" || return 1
        if [[ -n $key_token && ( ! -f "$state_dir/agent" || $(<"$state_dir/agent") != "$key_token" ) ]]; then
            print -u2 'Hotkey agent changed while waiting. Key cancelled.'
            return 1
        fi
        run_action "$1" || rc=$?
        # A queued Power can reconcile a failed read. Preserve a failed
        # selection's intended HDMI, and never retry an uncertain toggle.
        if [[ $1 == (input|status|state|doctor) ]]; then
            # A diagnostic can run while Power is still waiting in Swift.
            # Carry the guard forward, leaving an uncertain result unmarked.
            (( serial == 1 )) || inherit_power_guard || return "$rc"
        elif (( rc != 0 )); then
            (( unconfirmed_power )) && return "$rc"
            case "$1" in
                pc) required_input=18 ;;
                mac) required_input=17 ;;
                power) ;;
                *) return "$rc" ;;
            esac
        else
            required_input=''
        fi
        print -r -- "$serial${required_input:+ $required_input}" > "$state_dir/completed" || rc=1
    } always {
        rm -f "$ticket"
        zsystem flock -u "$ticketfd"
    }
    return "$rc"
}

# A key can already be queued in Swift before its shell process starts.
# Keep its original arrival time and apply the same predecessor checks.
dispatch_hotkey() {
    [[ $# == 4 && $1 == <->-<->-<-> && $2 == (pc|power|mac) &&
       $3 == <1-> && $4 == [01] ]] || return 2
    local -i key_ms=$3
    dispatch "$2" "$4" "$1"
}

# launchd supervises the foreground Swift process. Rebuild on login if the
# user cache was cleared. Only this process creates the agent's listener token.
run_agent() {
    local token="$EPOCHSECONDS-$$-$RANDOM"
    prepare_state_dir || return 1
    exec >"$state_dir/agent.log" 2>&1
    prepare_helper && stop_observer agent || return 1
    print -r -- "$token" > "$state_dir/agent" || return 1
    exec "$helper" agent "$state_dir/agent" "$token" "$controller"
}

write_agent_plist() {
    local tmp="$agent_plist.tmp.$$"
    mkdir -p "${agent_plist:h}" || return 1
    {
        plutil -create xml1 "$tmp" &&
        plutil -insert Label -string "$agent_label" "$tmp" &&
        plutil -insert ProgramArguments -json '["/bin/zsh","-f"]' "$tmp" &&
        plutil -insert ProgramArguments.2 -string "$controller" "$tmp" &&
        plutil -insert ProgramArguments.3 -string _agent "$tmp" &&
        plutil -insert LimitLoadToSessionType -string Aqua "$tmp" &&
        plutil -insert KeepAlive -bool YES "$tmp" &&
        plutil -insert ThrottleInterval -integer 10 "$tmp" &&
        plutil -lint -s "$tmp" && mv -f "$tmp" "$agent_plist"
    } always {
        rm -f "$tmp"
    }
}

agent_loaded() {
    launchctl print "$agent_service" >/dev/null 2>&1
}

own_agent_plist() {
    [[ -f $agent_plist && -O $agent_plist && ! -L $agent_plist &&
       $(plutil -extract Label raw "$agent_plist") == "$agent_label" &&
       $(plutil -extract ProgramArguments.2 raw "$agent_plist") == "$controller" &&
       $(plutil -extract ProgramArguments.3 raw "$agent_plist") == _agent ]]
}

unload_agent() {
    if agent_loaded; then
        bounded 15 launchctl bootout --wait "$agent_service" || return 1
    fi
    stop_observer agent
}

manage_agent() {
    local action=$1 attempt installed=0
    if [[ -e $agent_plist || -L $agent_plist ]]; then
        own_agent_plist || {
            print -u2 "Unrecognized agent or different checkout. Check $agent_plist."
            return 1
        }
        installed=1
    elif agent_loaded; then
        print -u2 "Another job already owns $agent_service."
        return 1
    fi
    case $action in
        stop|uninstall)
            unload_agent && stop_observer || return 1
            if [[ $action == uninstall ]]; then
                if (( installed )); then rm -f "$agent_plist" || return 1; fi
                print 'Velina login agent removed. Terminal commands remain available.'
            else
                print 'Velina stopped for this session. Terminal commands remain available.'
            fi
            return 0 ;;
        restart)
            (( installed )) || { print -u2 'Run install first.'; return 1; } ;;
    esac
    prepare_helper || return 1
    unload_agent && stop_observer || return 1
    if (( ! installed )); then write_agent_plist || return 1; fi
    if launchctl bootstrap "gui/$UID" "$agent_plist"; then
        for attempt in {1..100}; do
            if agent_responsive; then
                print 'Velina ready at login. F16 Windows, F17 Power, F18 Mac.'
                return 0
            fi
            zselect -t 10 || :
        done
    fi
    print -u2 "Velina did not become ready. Check $state_dir/agent.log."
    [[ -s $state_dir/agent.log ]] && tail -n 4 "$state_dir/agent.log" >&2
    unload_agent || return 1
    (( installed )) || rm -f "$agent_plist"
    return 1
}

# Read-only checks of both systems. Running this once also primes the local
# helper and confirms its notification subscription, without sleeping a screen.
doctor() {
    local name observed encoded report errors=0
    if [[ -e $agent_plist ]] || (( using_agent )); then
        if (( using_agent )) && own_agent_plist && agent_loaded; then
            print 'Login agent responsive. F16 Windows, F17 Power, F18 Mac registered.'
        else
            print -u2 'Login agent unavailable or mismatched. Check restart and agent.log.'
            errors=1
        fi
    else
        print 'Terminal mode. Run install to enable global F16–F18.'
    fi
    for name in betterdisplaycli ssh swiftc caffeinate pmset; do
        if ! whence "$name" >/dev/null; then
            print -u2 "Missing $name."
            errors=1
        fi
    done
    if observer_event && observed=$(mac_state); then
        print -r -- "Mac output $observed. Display listener ready."
    else
        print -u2 'Cannot read Mac display state or listener.'
        errors=1
    fi
    observed=$(read_input source) || observed=''
    case "$observed" in
        17) print 'HDMI 1 (Mac) confirmed.' ;;
        18) print 'HDMI 2 (Windows) confirmed.' ;;
        *) print -u2 'No live HDMI reading. Wake the monitor and check BetterDisplay.'; errors=1 ;;
    esac
    encoded=$(iconv -f UTF-8 -t UTF-16LE <<'PS' | base64 | tr -d '\r\n'
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Stop'
$me = [Security.Principal.WindowsIdentity]::GetCurrent()
if ($me.Name -ne 'REX-DIY-1\rex') { throw 'Unexpected Windows SSH account.' }
# SHA-256 of the two decoded, LF-normalized actions from UwU-Display-Setup.cmd.
$expected = @{
    DisplaySleep = 'F139A1E93C9587520C27AFDD3478094558C0934524EDB533088C28A71A114BD1'
    DisplayWake = 'D4DA68A3139F64C601765C600C96081B63B1D3B051F2E53EEFE2A1A66C264C1D'
}
foreach ($name in 'DisplaySleep','DisplayWake') {
    $task = Get-ScheduledTask -TaskPath '\' -TaskName $name
    if ($task.State -ne 'Ready' -or $task.Actions.Count -ne 1 -or $task.Triggers.Count -gt 0 -or
        $task.Principal.UserId -notin @($me.Name, $me.User.Value, $env:USERNAME) -or
        [string]$task.Principal.LogonType -notin @('Interactive','3') -or
        [string]$task.Principal.RunLevel -notin @('Limited','0') -or
        [string]$task.Settings.MultipleInstances -notin @('IgnoreNew','2') -or
        $task.Settings.ExecutionTimeLimit -notin @('PT1M','PT60S','PT1M0S') -or
        -not $task.Settings.Enabled -or
        -not $task.Settings.AllowDemandStart -or $task.Description -ne "UwU display control: $name") {
        throw "$name is busy, disabled, or different from the expected setup."
    }
    $action = $task.Actions[0]
    $encodedArg = [regex]::Match([string]$action.Arguments, '(?i)^-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand ([a-z0-9+/=]+)$')
    if ($action.Execute -ne "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -or
        -not [string]::IsNullOrEmpty($action.WorkingDirectory) -or -not $encodedArg.Success) {
        throw "Unexpected $name program or arguments."
    }
    $text = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($encodedArg.Groups[1].Value))
    $payload = [Text.Encoding]::UTF8.GetBytes($text.Trim().Replace("`r",''))
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($payload)).Replace('-','') }
    finally { $sha.Dispose() }
    if ($hash -ne $expected[$name]) { throw "Unexpected $name contents." }
}
'OK'
PS
    ) || return 1
    if report=$(run_pc "powershell.exe -NoLogo -NoProfile -NonInteractive -OutputFormat Text -EncodedCommand $encoded") &&
        [[ ${report//$'\r'/} == OK ]] && observed=$(query_pc); then
        print "Windows output $observed. SSH and both task registrations checked."
    else
        print -u2 'Check ssh diy and the two Windows display tasks.'
        errors=1
    fi
    (( errors == 0 )) && print 'PASS - prerequisites checked. No sleep or input switch sent.'
    return "$errors"
}

# Verify the independently observed transition and pair a wake with the
# exact preceding sleep. Never manufacture an event from the expected state.
wait_for_listener() {
    local expected=$1 since=$2 cycle=$3 attempt detail=''
    for attempt in {1..41}; do
        if observer_event; then
            detail="last=$event_kind via=$event_via event_ms=$event_ms sleep_ms=$cycle_ms"
            if (( event_ms >= since )); then
                if [[ $expected == off && $event_kind == off ]] &&
                   (( cycle_ms == event_ms )); then
                    print "Mac listener confirmed sleep ($event_via)."
                    return 0
                fi
                if [[ $expected == on && $event_kind == (wake|mouse) ]] &&
                   (( cycle > 0 && cycle_ms == cycle )); then
                    print "Mac listener confirmed wake ($event_via)."
                    return 0
                fi
            fi
        else
            detail="no live listener record at $event_file"
        fi
        (( attempt == 41 )) || zselect -t 10 || :
    done
    print -u2 "Mac listener did not confirm $expected. $detail since_ms=$since expected_cycle=$cycle."
    local current
    current=$(mac_state) || current=unknown
    print -u2 "Current Mac output is $current."
    if [[ -s "$state_dir/listener.log" ]]; then
        tail -n 3 "$state_dir/listener.log" >&2
    fi
    return 1
}

# Optional live exercise. Use the same implementations as the physical buttons.
# OFF is verified by the selected OS. DDC can disappear during display sleep.
verify_display() {
    local original start expected verb pair actual saved input wanted n=0 rc=0 sleep_event=0
    local -a walk=(
        mac=mac:on power=mac:off power=mac:on power=mac:off mac=mac:on
        power=mac:off pc=pc:on pc=pc:on power=pc:off power=pc:on
        power=pc:off pc=pc:on power=pc:off mac=mac:on
        pc=pc:on mac=mac:on
    )
    doctor || return 1
    original=$(read_input source) || return 1
    start=$(observe_state "$original") || return 1
    [[ $start == (mac:on|pc:on) ]] || {
        print -u2 'Start verification with the selected display awake.'
        return 1
    }
    print 'Testing both displays. Leave the mouse and keyboard idle until completion.'
    {
        print -r -- "Setup          [$start] -> [mac:on]   (mac)"
        source_key mac || return 1
        actual=mac:on
        sleep 3
        for pair in "$walk[@]"; do
            (( ++n ))
            integer key_ms=$(( EPOCHREALTIME * 1000 ))
            verb=${pair%%=*}
            expected=${pair#*=}
            printf 'Step %2d / %d   [%s] -> [%s]   (%s)\n' "$n" "$#walk" "$actual" "$expected" "$verb"
            if [[ $verb == power ]]; then
                power_key || { rc=1; break; }
            else
                source_key "$verb" || { rc=1; break; }
            fi
            sleep 3
            # The foreground command and session listener must agree.
            if (( n == 2 )); then
                wait_for_listener off "$key_ms" 0 || { rc=1; break; }
                sleep_event=$event_ms
            elif (( n == 3 )); then
                wait_for_listener on "$key_ms" "$sleep_event" || { rc=1; break; }
            fi
            input=$(read_input source) || input=''
            if [[ $expected == mac:* ]]; then wanted=17; else wanted=18; fi
            if [[ -n $input && $input != "$wanted" ]] ||
               [[ -z $input && $expected == *:on ]]; then
                print -u2 'Unexpected or unreadable HDMI input.'
                rc=1
                break
            fi
            actual=$(observe_state "$wanted") || { rc=1; break; }
            saved=$(last_state) || saved=unknown
            if [[ $actual != "$expected" || $saved != "$expected" ]]; then
                print -u2 "Expected [$expected]. Observed [$actual]. Cached [$saved]."
                rc=1
                break
            fi
        done
    } always {
        print -r -- "Restoring [$start]."
        source_key "${start%:*}" || rc=1
    }
    if (( rc != 0 || n != $#walk )); then
        print -u2 "Verification failed at step $n or during restoration."
        return 1
    fi
    print 'PASS - all 12 transitions and the Mac sleep/wake listener checked.'
}

run_action() {
    case "$1" in
        install|restart|uninstall|stop) manage_agent "$1"; return $? ;;
        input) read_input || { print -u2 'No confirmed HDMI input.'; return 1; }; return 0 ;;
        status) query_pc; return $? ;;
    esac
    prepare_helper || return 1
    if [[ $1 == state ]]; then show_state; return $?; fi
    start_observer || return 1
    case "$1" in
        pc|mac) source_key "$1" ;;
        power) power_key ;;
        doctor) doctor ;;
        verify) verify_display ;;
        *) return 2 ;;
    esac
}

# Keep offline suites out of the live display queue. Each gets a fresh shell.
run_tests() {
    local suite failed=0
    local -a suites=( "${controller:h}"/tests/*.zsh(N-.) )
    if (( $#suites == 0 )); then
        print -u2 -r -- "No test suites found in ${controller:h}/tests."
        return 1
    fi
    for suite in "${suites[@]}"; do
        print -r -- "Running tests/${suite:t}"
        if ! /bin/zsh -f "$suite"; then
            print -u2 -r -- "FAIL - tests/${suite:t}"
            (( ++failed ))
        fi
    done
    if (( failed )); then
        print -u2 -- "FAIL - $failed of $#suites offline test suites failed."
        return 1
    fi
    print "PASS - all offline suites passed ($#suites/$#suites)."
}

show_help() {
    cat <<'HELP'
Velina — control one display shared by Mac and Windows

Usage
  ./uwu-display.zsh [command]
  Run without a command or use help, -h or --help to show this guide.

Display controls
  pc         F16   Select Windows (HDMI 2) and wake its display.
  power      F17   Sleep or wake the current output without switching inputs.
  mac        F18   Select Mac (HDMI 1) and wake its display.

Status and diagnostics
  state      Show the selected source and power, e.g. mac:on or pc:off.
             A cached reading is marked and returns exit code 2.
  input      Read the live HDMI input (17 = Mac, 18 = Windows).
  status     Query Windows display power over SSH (on, off or dim).
  test       Run all offline suites in tests/*.zsh without contacting devices.
  doctor     Check the listener, hotkeys if installed, HDMI, SSH and tasks
             without switching inputs or blanking the screen.

Login agent
  install    Enable F16–F18 now and at login.
  restart    Reload the installed agent after an update or stop.
  stop       Stop hotkeys and the listener until restart or next login.
  uninstall  Remove the Mac login agent. Terminal controls remain available.

Live hardware test
  verify     WARNING — tests all 12 transitions and the Mac listener.
             Switches inputs and blanks the screen repeatedly.
             Start with the display awake. Keep the keyboard and mouse idle.
             Velina attempts to restore the original input awake.

Examples
  ./uwu-display.zsh doctor
  ./uwu-display.zsh state
  ./uwu-display.zsh mac
HELP
}

main() {
    # Internal agent events carry metadata. Public commands take no arguments.
    if [[ $1 == _key ]]; then
        shift
        dispatch_hotkey "$@"
        return $?
    fi
    if (( $# > 1 )); then
        print -u2 'Expected a single command. Run ./uwu-display.zsh help.'
        return 2
    fi
    case "${1-help}" in
        help|-h|--help) show_help ;;
        test) run_tests ;;
        _agent) run_agent ;;
        pc|power|mac|state|input|status|doctor|verify|install|restart|uninstall|stop) dispatch "$1" ;;
        *) print -u2 -r -- "Unknown command '$1'. Run ./uwu-display.zsh help."; return 2 ;;
    esac
}

# Allow the offline test suite to load functions without dispatching a key.
[[ $ZSH_EVAL_CONTEXT == *:file ]] && return 0
main "$@"

