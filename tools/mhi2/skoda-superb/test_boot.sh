#!/usr/bin/env bash
# One writable emulator boot (MHI2_SNAPSHOT=off, changes persist in the media).
# Usage: test_boot.sh <label> <media dir> <sd image or -> [guest command file]
# Waits for the shell and the HMI, sends the command file to the guest shell,
# saves the console log as work/test-<label>.console.log, syncs and stops the session.
set -uo pipefail
emu=/Volumes/Daten/Temp/MIB/emulator
label="$1"; media="$2"; sd="$3"; cmds="${4:-}"
log="$emu/work/test-$label.console.log"
console=/tmp/mhi2-debug-console.log

if [[ "$sd" != "-" ]]; then export MHI2_SD1="$sd"; else unset MHI2_SD1; fi
export MHI2_SNAPSHOT=off
bash "$emu/skoda-build/run.sh" --headless --media "$media" > "$emu/work/test-$label.session.log" 2>&1 &
session=$!

sleep 15
for _ in $(seq 1 100); do
    grep -q '^UI_DIAGNOSTIC_SHELL_READY' "$console" 2>/dev/null && break
    sleep 3
done
sleep 120

{
    [[ -n "$cmds" ]] && cat "$cmds"
    echo 'echo MARK_ARGS; pidin -P j9 arg; echo MARK_ARGS_END'
    echo 'sync; echo MARK_DONE'
} > /tmp/mhi2-shell-commands
for _ in $(seq 1 60); do
    grep -a -q '^MARK_DONE' "$console" && break
    sleep 2
done
sleep 3
cp "$console" "$log"

echo "== $label (sd: $sd)"
grep -a -E 'MIBPATCH|Unknown|unrecogni' "$log" | grep -a -v -E '^#' | LC_ALL=C cut -c1-200 | head -20
echo "frames: $(grep -a -c 'frames swapped' /tmp/mhi2-glhost.log)  irq-storm lines: $(grep -a -c 'Out of interrupt events' "$log")"
echo "class errors: $(grep -a -c -E 'VerifyError|NoClassDefFoundError:|LinkageError:|NoSuchMethodError' "$log")"

kill -TERM "$session" 2>/dev/null
wait "$session" 2>/dev/null
sleep 5
pgrep -f qemu-system-arm >/dev/null && echo "WARNING: qemu still running" || echo "session stopped"
