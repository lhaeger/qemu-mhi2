# Skoda Superb MU1440 (P4526) emulator setup

A local experiment, not meant for upstream.

These files come from the working folder `/Volumes/Daten/Temp/MIB/emulator`, where this repo is checked out as
`qemu-mhi2/`. The scripts still use that absolute path, so change `emu=` and `firmware=` (and `MHI2_EMU`
in `env.sh`) for another location.

| File | In the working folder |
|---|---|
| `NOTES.md` | `NOTES.md`: layout, dependencies, how to run, findings |
| `env.sh` | `env.sh`: source before any build or run step |
| `build_skoda.sh` | `scripts/`: builds QEMU, the graphics bridge and the Skoda media |
| `relayout_emmc.py` | `scripts/`: enlarges the app partition in the eMMC template (972 to 1372 MiB) |
| `test_boot.sh`, `test_switch.sh` | `scripts/`: one scripted boot each, logs to `work/` |
| `guest-commands/` | `work/cmds-*.txt`: guest shell command files used with `test_boot.sh` |

Firmware, bootstrap captures and built media are not part of this repo.
