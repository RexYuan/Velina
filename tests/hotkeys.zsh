#!/bin/zsh
# Exercise the real Carbon handler in a separate process. Never register
# global keys, post system keyboard events, or run the display controller.
source "${0:A:h:h}/uwu-display.zsh" || exit 1
scratch=$(mktemp -d "${TMPDIR:-/tmp}/velina-keys.XXXXXXXX") || exit 1
trap 'rm -rf -- "$scratch"' EXIT
setopt ERR_EXIT
cd "$scratch"
cat > "test controller.zsh" <<'MOCK'
[[ $1 == _key && $2 == 1-2-3 ]] || exit 1
[[ $3 == pc ]] && sleep 0.25
print "$3 $4 $5" >> results
MOCK

helper_source | sed '/^@main$/,$d' > Test.swift
cat >> Test.swift <<'SWIFT'
@main
struct Test {
    static func send(_ id: UInt32, _ kind: Int) {
        var event: EventRef?
        precondition(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kind),
                                 GetCurrentEventTime(), 0, &event) == noErr)
        defer { ReleaseEvent(event) }
        var key = EventHotKeyID(signature: 0x564C4E41, id: id)
        precondition(SetEventParameter(event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &key) == noErr)
        precondition(SendEventToEventTarget(event, GetApplicationEventTarget()) == noErr)
    }

    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let keys = HotKeys(script: "test controller.zsh", token: "1-2-3")
        keys.installHandler()
        let start = milliseconds()
        for id: UInt32 in [0, 1, 1, 2] {
            send(id, kEventHotKeyPressed)
            send(id, kEventHotKeyPressed)
            send(id, kEventHotKeyReleased)
        }
        let end = milliseconds()
        withExtendedLifetime(keys) {
            for _ in 0..<100 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                if let results = try? String(contentsOfFile: "results", encoding: .utf8),
                   results.split(separator: "\n").count >= 4 { break }
            }
        }
        let log = try String(contentsOfFile: "results", encoding: .utf8)
        let rows = log.split(separator: "\n").map { $0.split(separator: " ") }
        precondition(rows.map { $0[0] } == ["pc", "power", "power", "mac"], log)
        precondition(rows.map { $0[2] } == ["0", "1", "1", "1"], log)
        precondition(rows.allSatisfy { (start...end).contains(Int64($0[1])!) }, log)
        print("PASS - local Carbon events, held keys, rapid taps, queue order and arrival times")
    }
}
SWIFT
swiftc -parse-as-library -swift-version 5 -module-cache-path "${TMPDIR:-$scratch}/velina-swift-module-cache" Test.swift -o test-keys
./test-keys
