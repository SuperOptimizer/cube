# Linux for the Anbernic RG Cube

Work-in-progress port of mainline Linux 6.18 to the Anbernic RG Cube
(Unisoc T820 / UMS9620, `ums9620_2h10`).

**Status: runs on a retail RG Cube (first boot 2026-12-25), from
slot B, with Android's system left in slot A.** The display, sticks, triggers, touch,
sound, battery gauge and a USB shell work. The boot menu switches back to Android and starts
another kernel with kexec ([micros](https://github.com/SuperOptimizer/micros) has
run that way), and it starts a small Alpine Linux that runs from memory, with a
shell and a network over USB; Wi-Fi and Bluetooth
work as far as tried (table below). `slotb/desktop` adds a small desktop to it, and `slotb/games` RetroArch, Nintendo 64, PlayStation 2, GameCube and Wii included. `cube-install` puts all of that into the
internal storage, in place of Android's apps and data (docs/slot-b.md, "Installed"). Starting a Linux system from a microSD card is written but not
tried.

The Cube shares its SoC, PMIC, Wi-Fi and stick controller with other Anbernic
T820 handhelds, so this repo is only a small delta on top of
[crisazas/rgslide-linux](https://github.com/crisazas/rgslide-linux) (pinned in
`scripts/env.sh`), which runs on the RG Slide.

## Hardware

| Part | RG Cube | Driver | State |
|---|---|---|---|
| Panel | ST7703 (`lcd_st7703_qv040ynq_mipi_720x720`), 4-lane DSI, 60 Hz | `sprd-drm`, bootloader handoff, `patches/kernel/0101` | works, 720x720 at 60 Hz; mounted a quarter turn to the left |
| Touch | Goodix GT9xx, i2c-3 `0x14` | mainline `goodix`, `patches/kernel/0102`, `0106` | works; reported in the coordinates of the turned panel |
| Sticks, triggers | SPI microcontroller, 64-byte frames | upstream `rgslide_joypad`, `patches/upstream/0001` | work, directions and reach checked by hand |
| Buttons | 18 GPIOs (`singleadc-joypad` node) | upstream `rgslide_joypad` | all work; Home is `KEY_BACK` |
| Backlight | PWM channel 0 | upstream | on; changing it not tried |
| Fan | PWM channel 3, enable GPIO 121 | `pwm-fan`, `patches/kernel/0107`, `slotb/fan.sh` | works, by temperature |
| Temperature limits | `soc-thmzone`, a virtual sensor | `patches/kernel/0108` | processors slowed at 85 °C (tried under load); switching off at 110 °C not tried |
| Vibration | UMP9620 `0x2390` | upstream | works |
| GPU | Mali-G57 | Panfrost | works: OpenGL ES 3.1 and Vulkan 1.4 with Mesa (`scripts/mesa.sh`; Vulkan for this generation of Mali is ours, `patches/mesa`), `glcube` at 60 Hz |
| Wi-Fi, Bluetooth | Marlin3-Lite over SDIO | upstream modules, `slotb/wifi.sh`, `slotb/bluetooth.sh` | Wi-Fi joins WPA2 on 5 GHz, about 2.8 MB/s seen; Bluetooth scans, pairing not tried |
| Sound | AGDSP, UMP9620 codec | upstream modules, `slotb/sound.sh` | speakers work; headphones and microphone not tried |
| Storage | UFS | upstream | works: Linux runs from `userdata` (ext4); 1 GB written in four places and read back, nothing else on it changed |
| Battery, charger | UMP9620 gauge, AW32257 | upstream | level and charging state reported |
| microSD | `22210000.sdio` | upstream | detected, no card tried |
| Stick LEDs | driven through the stick controller | none yet | not started |

See [docs/hardware.md](docs/hardware.md) for how each of these was established.

## Build

On Debian or Ubuntu (WSL2 works), from a clone of this repo:

```sh
sudo apt-get install build-essential gcc-aarch64-linux-gnu bc bison flex \
    libssl-dev libelf-dev device-tree-compiler lz4 cpio xz-utils zstd gpgv \
    curl git patch python3 kmod
./scripts/build.sh
```

Output goes to `~/cube-work/out` (override with `CUBE_WORK`):

- `boot-rescue.img`: kernel plus a RAM-only shell over USB. Never mounts storage.
- `slotb/pack.sh OUT.img` then makes the slot B image: our own startup script,
  a shell on the USB serial port without a password, and the display and button drivers.
- `boot.img`: boots a root filesystem from `userdata`. **Do not use this with
  Android installed**; it needs `userdata` replaced first.

## Not in this repo

Anbernic firmware, vendor kernel modules and the bootloader unlock tools are
not redistributed here. [docs/device-setup.md](docs/device-setup.md) lists where
they come from, with checksums.

## Licence

Kernel patches are GPL-2.0. Scripts and docs are MIT, matching rgslide-linux.
`hardware/*.dts` is decompiled from the device's own device tree and is included
as hardware documentation; the serial number has been removed.
