# Skoda P4526/MU1440 in qemu-mhi2 (M3, macOS)

Emulator only. Never flash anything from here to the car.

## Layout
- `qemu-mhi2/`: github.com/iscle/qemu-mhi2, branch `skoda` = PR #2 head (f59dc6a, on main 78b8cb2).
  Local change (experiment, not for upstream; see the repo's AGENTS.md):
  `tools/mhi2/debug_shell_local.py` accepts `MHI2_SD1=<raw image>` and inserts it as an SD card in reader 1.
- `deps/`: libusb 1.0.30, libslirp 4.9.9, ffmpeg 9.1, Mesa 26.3.3 (llvmpipe, EGL, Zink only so EGL builds),
  xPack arm-none-eabi-gcc 13.3.1. Built from source because Workbrew forbids these formulae.
  Sources and logs are in `src/`, tarballs checked against Homebrew's SHA-256.
  Mesa needs `-Dplatforms=x11,macos` and `-Dmoltenvk-dir=src/moltenvk/MoltenVK` (headers only).
- `venv/`: Python 3.13 with requirements-audi.txt plus mako, pyyaml, packaging.
- `env.sh`: source before anything else.
- `bootstrap/bootstrap-v1/`: VW K3342 capture (NOR, IRAM, 4 GiB eMMC template), checksum-verified.
- `media-base/emmc-skoda-template.raw`: from `scripts/relayout_emmc.py`. The app slot grows from 972 to 1372 MiB,
  everything after it moves by 400 MiB, and the disk is 8 GiB sparse.
- `scripts/build_skoda.sh`: builds `skoda-build/` (qemu, bridge, media/base, media/ui, run.sh).
- `skoda-build/media/ui`: stock firmware. `patch-work`: both patches installed (persistent).
  `verbose-work`: like patch-work plus `-verbose:class`.
- `work/patch/`: JARs, `lsd.sh` (stock plus one `-Xbootclasspath/p:` line), `lsd-verbose.sh`.
  `work/sd-patch.img`: FAT32 SD image with these files.

## Run
    bash skoda-build/run.sh                       # viewer, stock media, snapshot (changes discarded)
    bash skoda-build/run.sh --headless
    MHI2_SNAPSHOT=off bash skoda-build/run.sh --media "$PWD/skoda-build/media/patch-work"
    MHI2_SD1="$PWD/work/sd-patch.img" ...         # SD card appears in the guest as /fs/sda0
`--media` needs an absolute path (run_ui.sh changes directory).
The launcher sets `MHI2_GL_MAIN_WIDTH/HEIGHT=1280/640`. Without them the bridge window is 800x480 and the picture is clipped.

Guest shell: `printf '%s\n' 'cmd' > /tmp/mhi2-shell-commands`, output in `/tmp/mhi2-debug-console.log`.
Touch: write JSON to `/tmp/mhi2-rcc-input`, using `press` then `release` (a single `tap` is ignored).
Hard keys: `{"type":"key","code":N,"pressed":1/0}`, NAV=4, CAR=6, MENU=78, RADIO=15.
Frame: `/tmp/glhost_frame.ppm` (redrawn only on change; the clock does not tick, there is no car time).

## Findings (2026-12-23)
- Boot: QNX, the diagnostic shell and the J9 HMI come up in about 1.5 min. Home screen is the radio, 1280x640.
  Touch works. Navigation stays at "Checking navigation data..." (no map database).
- Patches: J9 accepts several JARs in one `-Xbootclasspath/p:` list. With both JARs the HMI boots as before,
  with no VerifyError, LinkageError or NoClassDefFoundError. `-verbose:class` shows `car/fpa/StateWork` followed by
  `car/fpa/ReselectIndividual`; only the patched StateWork references that helper, so /p: overrides the JXE.
  The map touchgesture classes (also the patched ones) load without errors when NAV opens.
  `PinchFollow` itself was not exercised: there is no map view, and the input path has no second finger.
- The serial upload (`guest_file.py`) corrupts single bytes now and then on macOS and leaves the shell in a
  here-document. Close it by sending the last `MHI2_FILE_...` token. Use the SD image for files instead.
- `sox` was not built; host audio is off (harmless log lines). 0 Kanzi shaders were extracted; rendering works anyway.

## SD card switch, first version (2026-12-23, opt-out marker MIBPATCH_OFF, replaced by the opt-in markers below)
- `skoda-build/media/switch-work2`: patches plus `work/patch/lsd-switch.sh` (the switch block with a diagnostic probe line).
- `scripts/test_switch.sh <label> [sd image]` boots it once (snapshot) and reports the MIBPATCH lines and J9 `/p:`.
- Results: card without marker: waited 2 s, `/p:` set. `work/sd-off.img` (marker only): `/p:` absent, stock HMI.
  No card: 0 s, `/p:` set. Without the wait, `/fs` is still empty while `/dev/sda0` already exists.
- One boot hung with a flood of `Out of interrupt events! (vector=27 ...)` (log in `work/console-irq-storm.log`);
  the next boot was fine. Treat it as emulator flakiness and simply restart.
- macOS `cp` here asks before overwriting; use `command cp -f` in scripts.

## M.I.B. installer (2026-12-24)
- `scripts/test_boot.sh <label> <media> <sd image|-> [guest command file]`: one writable boot (MHI2_SNAPSHOT=off),
  sends the command file to the guest shell, syncs, stops. Media `skoda-build/media/mib-work` (clone of `ui`).
- Cards: `work/sd-mib.img` (M.I.B. 3.6.0 + `prepare_sd.sh`, marker ReselectIndividual, plus `test/` with
  NavActiveIgnore.jar and the M.I.B. line), `work/sd-mib-nomark.img` (same, no markers). Command files `work/cmds-*.txt`.
- Results: install, re-install and remove via `/net/mmx/fs/sda0/mibpatch/*.sh`; with the M.I.B. NavActiveIgnore line
  J9 gets two `/p:` options and `pidin -P j9 fds` shows both JARs open; no card: 0 s, none; card without markers:
  3 s, none; after remove `lsd.sh` = stock + M.I.B.'s two lines (host check with qnx6_read, app at byte 2048*512).
- `-verbose:dynload` is accepted but prints no source path, and the flood over the serial console slows start-up.
- Guest quirks: the SD card is mounted read-only (`mount -uw /net/mmx/fs/sda0`); QNX grep rejects an empty
  pattern (`grep -c ''`) and has no `-B`/`-A`; no `wc` or `date` on MMX. `/net/mmx/...` paths work on MMX itself.

## Cleanup
Remove `deps/` and `src/` (source builds outside Workbrew), or the whole `emulator/` folder (13 GB).
