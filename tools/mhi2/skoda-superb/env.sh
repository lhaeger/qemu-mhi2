# Source before any emulator build or run step.
export MHI2_EMU=/Volumes/Daten/Temp/MIB/emulator
export MHI2_DEPS="$MHI2_EMU/deps"
export PATH="$MHI2_EMU/venv/bin:$MHI2_DEPS/bin:$MHI2_DEPS/toolchain/xpack-arm-none-eabi-gcc-13.3.1-1.1/bin:/opt/homebrew/opt/llvm/bin:/opt/homebrew/opt/bison/bin:$PATH"
export PKG_CONFIG_PATH="$MHI2_DEPS/lib/pkgconfig:/opt/homebrew/lib/pkgconfig:/opt/X11/lib/pkgconfig:/opt/X11/share/pkgconfig"
export DYLD_FALLBACK_LIBRARY_PATH="$MHI2_DEPS/lib:/opt/homebrew/lib:/opt/X11/lib:/usr/lib"
