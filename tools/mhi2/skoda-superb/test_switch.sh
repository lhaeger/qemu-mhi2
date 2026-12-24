#!/usr/bin/env bash
# One emulator boot of the switch-work2 media (snapshot, nothing persists).
# Usage: test_switch.sh <label> [sd image]
# Prints the MIBPATCH lines lsd.sh wrote, J9's -Xbootclasspath/p: argument and
# whether the HMI drew frames, then stops the session.
set -uo pipefail
emu=/Volumes/Daten/Temp/MIB/emulator
label="$1"; sd="${2:-}"
log="$emu/work/test-$label.console.log"
console=/tmp/mhi2-debug-console.log

if [[ -n "$sd" ]]; then export MHI2_SD1="$sd"; else unset MHI2_SD1; fi
bash "$emu/skoda-build/run.sh" --headless --media "$emu/skoda-build/media/switch-work2" \
    > "$emu/work/test-$label.session.log" 2>&1 &
session=$!

# The launcher recreates the console log; wait for this boot's shell.
sleep 15
for _ in $(seq 1 100); do
    grep -q '^UI_DIAGNOSTIC_SHELL_READY' "$console" 2>/dev/null && break
    sleep 3
done
sleep 120

printf '%s\n' 'echo MARK_ARGS; pidin -P j9 arg; echo MARK_ARGS_END' > /tmp/mhi2-shell-commands
sleep 8
cp "$console" "$log"

echo "== $label (sd: ${sd:-none})"
grep -a 'MIBPATCH' "$log" | grep -a -v -E '^#|grep|cp ' | LC_ALL=C cut -c1-200
start=$(grep -a -n 'MARK_ARGS' "$log" | grep -a -v -E 'echo|_END' | tail -1 | cut -d: -f1)
if [[ -n "$start" ]]; then
    tail -n +"$start" "$log" | sed -n '1,/^MARK_ARGS_END/p' | tr ' ' '\n' \
        | grep -a -E 'bootclasspath/p|^/ifs/jre/bin/j9$' || echo "J9 running without /p:"
else
    echo "no j9 argument listing captured"
fi
echo "frames: $(grep -a -c 'frames swapped' /tmp/mhi2-glhost.log)  irq-storm lines: $(grep -a -c 'Out of interrupt events' "$log")"
echo "class errors: $(grep -a -c -E 'VerifyError|NoClassDefFoundError:|LinkageError:|NoSuchMethodError' "$log")"

kill -TERM "$session" 2>/dev/null
wait "$session" 2>/dev/null
sleep 5
pgrep -f qemu-system-arm >/dev/null && echo "WARNING: qemu still running" || echo "session stopped"
