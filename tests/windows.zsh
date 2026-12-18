#!/bin/zsh
# Check the local installer against doctor without executing any PowerShell.
setopt ERR_EXIT PIPE_FAIL
root=${0:A:h:h}
installer=$(<"$root/UwU-Display-Setup.cmd")
installer=${installer//$'\r'/}

# Each Windows task joins two literal PowerShell here-strings with one newline.
here_string() {
    local start="$1 = @'"$'\n' end=$'\n'"'@"
    local body=${installer#*"$start"}
    if [[ $body == "$installer" || $body != *"$end"* ]]; then
        print -u2 -r -- "FAIL - cannot find $1 in Windows installer"
        return 1
    fi
    print -r -- "${body%%"$end"*}"
}

common=$(here_string '$common')
for task in DisplaySleep DisplayWake; do
    action=$(here_string "$task")
    digest=$(printf '%s\n%s' "$common" "$action" | shasum -a 256)
    digest=${digest%% *}
    if ! grep -Fq "$task = '${(U)digest}'" "$root/uwu-display.zsh"; then
        print -u2 -r -- "FAIL - $task action differs from the hash in doctor"
        exit 1
    fi
done
print 'PASS - both Windows installer actions match the hashes in doctor'
