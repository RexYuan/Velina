#!/bin/zsh
# Run with zsh -f tests/controller.zsh. All device I/O is replaced below.
source "${0:A:h:h}/uwu-display.zsh" || exit 1
unsetopt BG_NICE
state_dir=$(mktemp -d "${TMPDIR:-/tmp}/velina-test.XXXXXXXX") || exit 1
trap 'rm -rf -- "$state_dir"' EXIT
helper=/dev/null
fail() { print -u2 -- "FAIL - $*"; exit 1; }

# A live PID and a stale reply must not pass a new challenge.
event_file="$state_dir/listener.1-2-3"
print '1-2-3' > "$state_dir/listener"
print "$$ ready 100 0 initial" > "$event_file"
: > "$event_file.ping"
print stale > "$event_file.pong"
observer_event || fail 'valid listener fixture'
observer_responsive && fail 'stale listener accepted'
stop_observer || fail 'listener cleanup'
[[ ! -e $event_file && ! -e $event_file.ping && ! -e $event_file.pong ]] || fail 'probe files left behind'
print 'PASS - stale listener detection and cleanup'

prepare_helper() { :; }
start_observer() { :; }
observer_responsive() { observer_event; }
sleep() { :; }
run_pc() { fail 'unexpected SSH'; }
mac_state() { print "$mac_power"; }
query_pc() {
    [[ -s $state_dir/pc ]] || return 1
    cat "$state_dir/pc"
}
request_task() {
    print "$1" >> "$state_dir/tasks"
    [[ $fault != timeout ]] || return 1
    case $1 in
        DisplaySleep) print off > "$state_dir/pc" ;;
        DisplayWake) print on > "$state_dir/pc" ;;
        *) fail "unexpected task $1" ;;
    esac
}
read_input() {
    [[ -n $hdmi ]] || return 1
    if [[ $1 == probe && $fault == manual ]]; then print 17; else print "$hdmi"; fi
}
bounded() {
    case "$*" in
        '4 caffeinate -u -t 1') mac_power=on; return 0 ;;
        '5 pmset displaysleepnow') mac_power=off; return 0 ;;
        '7 betterdisplaycli perform -changeInputSource=3') hdmi=17 ;;
        '7 betterdisplaycli perform -changeInputSource=4') hdmi=18 ;;
        *) fail "unexpected hardware call $*" ;;
    esac
    (( ++switches ))
    case $fault in
        dark) mac_power=off; print off > "$state_dir/pc" ;;
        offline) : > "$state_dir/pc" ;;
    esac
    return 0
}
reset_display() {
    hdmi=$1 mac_power=$2 fault='' switches=0
    print "$3" > "$state_dir/pc"
    : > "$state_dir/tasks"
    print "$$ ready 100 0 initial" > "$event_file"
    rm -f "$state_dir/accepted" "$state_dir/state"
}

# Independent expectations in F16, F17, F18 order, with either state on
# the unselected computer. Exercise dispatch, observation and state caching.
for initial in mac:on mac:off pc:on pc:off; do
    case $initial in
        mac:on)  middle=mac:off ;;
        mac:off) middle=mac:on ;;
        pc:on)   middle=pc:off ;;
        pc:off)  middle=pc:on ;;
    esac
    for other in on off; do
        for pair in pc=pc:on power=$middle mac=mac:on; do
            if [[ $initial == mac:* ]]; then
                reset_display 17 "${initial#*:}" "$other"
            else
                reset_display 18 "$other" "${initial#*:}"
            fi
            remember_state "$initial"
            expected=${pair#*=}
            dispatch "${pair%%=*}" >/dev/null || fail "$initial $pair"
            [[ $(observe_state "$hdmi") == "$expected" && $(last_state) == "$expected" ]] ||
                fail "$initial $pair (other $other)"
            if [[ ${initial%:*} == ${expected%:*} ]]; then
                (( switches == 0 )) || fail 'redundant HDMI write'
            else
                (( switches == 1 )) || fail 'wrong HDMI write count'
            fi
        done
    done
done
print 'PASS - 24 routes across all 12 transitions'

reset_display 17 on on
remember_state mac:off
print "$$ wake $((key_ms - 100)) $((key_ms - 5000)) notification" > "$event_file"
dispatch power >/dev/null && [[ $mac_power == on ]] || fail 'F17 wake counted twice'
dispatch power >/dev/null && [[ $mac_power == off ]] || fail 'second F17 ignored'

reset_display '' off on
remember_state pc:on
dispatch power >/dev/null 2>&1 && fail 'accepted missing HDMI'
[[ $mac_power == on && ! -s $state_dir/tasks ]] || fail 'unconfirmed Windows action'
reset_display 18 on on
fault=manual
dispatch power >/dev/null 2>&1 && fail 'ignored manual switch'
[[ ! -s $state_dir/tasks ]] || fail 'Windows task after manual switch'
print 'PASS - wake counted once, missing DDC and manual switch'

for target in mac pc; do
    if [[ $target == mac ]]; then reset_display 18 on on; else reset_display 17 on on; fi
    fault=dark
    dispatch "$target" >/dev/null || fail "failed late wake for $target"
    [[ $(observe_state "$hdmi") == "$target:on" ]] || fail "cached dark $target"
done
for fault_type in manual offline; do
    reset_display 17 on on
    fault=$fault_type
    dispatch pc >/dev/null 2>&1 && fail "missed $fault during switch"
    [[ ! -e $state_dir/state && ! -s $state_dir/tasks ]] || fail "false success during $fault"
done
print 'PASS - destination power recovery and post-switch failures'

# Native keys share the Terminal queue. Simulate a key delayed in Swift
# beyond the wake window and a second key following an ambiguous write.
reset_display 17 on on
print '1-2-3' > "$state_dir/agent"
print "$$ wake $((key_ms - 5100)) $((key_ms - 8000)) notification" > "$event_file"
remember_state mac:off
dispatch_hotkey 1-2-3 power "$((key_ms - 5000))" 0 >/dev/null &&
    [[ $mac_power == on ]] || fail 'agent lost the original wake timestamp'
dispatch_hotkey 1-2-3 toggle "$key_ms" 0 >/dev/null 2>&1 && fail 'legacy toggle accepted'
dispatch_hotkey 1-2-4 power "$key_ms" 0 >/dev/null 2>&1 && fail 'retired agent accepted'
reset_display 18 on on
fault=timeout
dispatch_hotkey 1-2-3 power "$key_ms" 0 >/dev/null 2>&1 && fail 'ambiguous write accepted'
fault=''
dispatch_hotkey 1-2-3 power "$key_ms" 1 >/dev/null 2>&1 && fail 'unsafe queued toggle'
[[ $(<"$state_dir/tasks") == DisplaySleep ]] || fail 'agent repeated uncertain write'
dispatch mac >/dev/null && [[ $hdmi == 17 ]] || fail 'Terminal control after agent failure'
print 'PASS - native timestamps, session tokens, queued failures and Terminal recovery'

# Hold the first dispatch until a second real queue ticket exists.
functions[perform_action]=$functions[run_action]
run_action() {
    if [[ -n $hold ]]; then
        : > "$state_dir/entered"
        for attempt in {1..300}; do
            [[ -e $state_dir/pending.$((serial + 1)) ]] && break
            zselect -t 1 || :
        done
        [[ -e $state_dir/pending.$((serial + 1)) ]] || return 90
        if [[ $hold == read ]]; then hdmi=''; fi
        if [[ $hold == selection ]]; then query_pc() { return 1; }; fi
        if [[ $hold == timeout ]]; then fault=timeout; fi
    fi
    perform_action "$1"
}
queued_pair() {
    local hold=$1 first=$2 child rc=0 attempt
    rm -f "$state_dir/entered"
    dispatch "$first" >/dev/null 2>&1 &
    child=$!
    hold=''
    for attempt in {1..300}; do
        [[ -e $state_dir/entered ]] && break
        zselect -t 1 || :
    done
    [[ -e $state_dir/entered ]] || fail "queue setup $1"
    dispatch power >/dev/null 2>&1 || rc=$?
    wait "$child"
    [[ $? == "$3" ]] || fail "unexpected first result $1"
    [[ $rc == "$4" ]] || fail "unexpected queued result $1 ($rc)"
}
reset_display 18 on on
queued_pair success power 0 0
[[ $(<"$state_dir/tasks") == $'DisplaySleep\nDisplayWake' ]] || fail 'queue order'
reset_display 18 on on
queued_pair read power 1 0
[[ $(<"$state_dir/tasks") == DisplaySleep ]] || fail 'read failure recovery'
reset_display 17 on on
queued_pair selection pc 1 1
[[ $mac_power == on && ! -s $state_dir/tasks ]] || fail 'wrong input toggled'
reset_display 18 on on
queued_pair selection pc 1 0
[[ $(<"$state_dir/tasks") == DisplaySleep ]] || fail 'confirmed selection did not recover'
reset_display 18 on on
queued_pair timeout power 1 1
[[ $(<"$state_dir/tasks") == DisplaySleep ]] || fail 'uncertain write repeated'
reset_display 17 on on
: > "$state_dir/pending.0"
dispatch power >/dev/null 2>&1 && fail 'abandoned predecessor accepted'
dispatch mac >/dev/null || fail 'queue did not recover'
print 'PASS - queue serialization, failed reads, failed selections, timeouts and abandoned tickets'
