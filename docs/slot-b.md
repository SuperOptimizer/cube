# Slot B

Android's system stays in slot A. Our kernel goes into `boot_b`; the other slot B
partitions are the same as slot A's on stock V1.11.

## Trying an image once

`misc` holds the slot settings at offset 2048 (Android's `bootloader_control`,
CRC-32 in its last four bytes). With slot B at priority 15, 2 tries and not
successful, and slot A at priority 14 and successful, the bootloader starts slot
B once and goes back to Android at the next restart. Tested twice.

    fastboot flash boot_b slotb.img
    fastboot flash misc misc-b-once.img   # made from the device's own misc
    fastboot reboot

Use platform-tools r34. Version 37 first tries to fetch `super`, which this
bootloader cannot do, and gives up.

## Slot B as the default

`cube-slot b` (on the device) makes slot B first with seven tries, and `init`
does this at every start. It is never marked successful, so an image that stops
getting that far uses its tries up and the bootloader goes back to Android.
The menu has no entry for Android. `cube-slot a`, in the shell that the menu has on the
USB serial port, makes slot A first again. Android does not switch back by itself; use fastboot with a `misc` image for that.

## Hangs, and their logs

The PMIC watchdog runs from the bootloader on, and patch 0103 keeps it running
over restarts and kexec, so a hang ends in a reset after a minute. The log from
before is then in `/sys/fs/pstore`. A forced power-off loses it.

## Off, with the cable in

Power-off cuts the power, by the PMIC. With the cable in, the bootloader then starts the device again at once, with
`androidboot.mode=charger` in its command line; after a restart that says `normal`. `init` does not go to the menu then: it
shows "Charging", turns the backlight off after 20 seconds, and goes on to the menu at any button or touch. The power key
restarts, which comes to the same. Without the cable it is meant to switch off after five seconds. That needs three
readings to agree (charger, connector, battery) and is not tried, nor is switching off without a cable.

## kexec

Load with `KEXEC_FILE_NO_CMA` (`cube-kexec` does). Without it Linux 6.18 puts the
next kernel into the device tree's `cma_share` at `0xf0000000`, and it hangs.

## Installed

`cube-install`, in "Linux in memory" (below), puts the system that runs there into the internal storage, with everything
that was unpacked into it: the desktop, the games. It takes `userdata`, 111 of the 118 GB, where Android has its apps and
data, and **all of that is gone then**. It asks first. No other partition is written.

The boot menu then has it as the first entry and starts it after ten seconds, or stops counting at any key. It is up in 25
seconds, with the desktop (delete `/etc/desktop-now` for a text console). `e2fsck` checks it before every start. "Linux in
memory" stays in the menu, to repair it from. `SMALL=1 slotb/pack.sh` makes an image without the desktop, which is
installed by then.

The rest of the storage is left as it is, for good reasons:

- The bootloader, its security parts and this device's calibration are on the same disk (the bootloader itself writes the
  time into `miscdata` and its log into `uboot_log` at each start, so these two always differ from a backup). `init` sets every partition but
  `misc`, `boot_b` and `userdata` read-only at each start, so that a slip does not reach them.
- `super`, Android's system: the Wi-Fi chip's firmware is read from it (once; an installed system keeps a copy).
- Slot A is what the bootloader falls back to if `boot_b` stops working. Android finds no data that it knows there, and is
  expected to offer to erase it, **which would be the end of the installed Linux**. Not tried. That is why the menu
  has no entry for Android; from there it takes fastboot to get back.

Back up everything but `userdata` before, and compare the checksums. A backup made with the unlock tool holds `nr_fixnv1`
in another form, 512 bytes further on; the ones read by Linux are the partitions as they are.

Tried: restarts, programs from `apk` that stay, Wi-Fi joined again by itself, the clock, the file system closed properly at
each restart, a PlayStation 2 game from the disk. Not tried: a full disk, losing power while it writes.

## Linux in memory

`slotb/ramroot.sh $CUBE_WORK/ramroot` puts an Alpine Linux for AArch64 together
(no root needed) and `pack.sh` takes it into the image, about 12 MB. The menu's
"Linux in memory" unpacks it into a tmpfs and switches to it. It has a root shell
without a password on the USB serial port and on the panel, and nothing in it
outlives a restart.

Over the same cable it is a network card (NCM; Windows 11 has the driver) with
ssh, also without a password and on that cable only: `root@fe80::cb:e0ff:fe00:1%N`,
N being the interface's number on the computer.

`wifi` starts the Marlin3 chip and joins a network. The firmware is the maker's,
so it is in neither this repo nor the image: it is read from Android's `odm` and
`vendor` in `super`, which is set read-only first and stays mounted read-only. An installed system
keeps the network's name and key in `/etc/wpa.conf`, for root only, and joins again at each start.

`bluetooth` starts the same chip's other half; then use `bluetoothctl`. It gets the
Wi-Fi's address with the bit for "nobody was given this" set.

`sound` starts the speakers' path. The sound processor's firmware is read from
`l_agdsp_a`. Two things to know when changing it: the AGCP block stops the whole
device (a synchronous external abort) when it is touched while asleep, so hold it
with the `agdsp_access_en` control, and let go of that before the processor is
started again; and playback stalls with large periods, 1024 frames are fine.

Do not read `/sys/kernel/debug/clk/clk_summary`: it touches blocks without power
and stops the device too.

`glcube` shows a turning cube by OpenGL ES; the left stick turns it, Start ends it. It is
there if `scripts/mesa.sh` has run before `slotb/ramroot.sh`.

The first three of `patches/mesa` make OpenGL faster, most of all for programs with many draws, or several pictures into
each other; the other three are for Vulkan (below):

1. Two heaps for the tiler, taken in turn. With one, the vertices of a picture waited until the
   picture before was drawn to the end.
2. Within a picture, a draw may start before the one before it is completely done; the order
   stays. A small draw takes 0.9 us instead of 2.4.
3. Memory for the lists of draws stays mapped for the processor when it is used again.

`patches/kernel/0109` belongs to it: the kernel warned at the number of jobs that this leads to.

A known fault, older than these: the first drawing after the `panfrost` module is loaded gets
stuck, and the kernel throws it away after half a second ("gpu sched timeout"). One picture is
missing, everything after it is right.

### Vulkan

Mesa's Vulkan driver for Mali, PanVK, has the generations before this chip and those after it, but not this one: the
Mali-G57 (Valhall, "v9", like the G68, G77 and G78) has the new descriptors and shaders, and the old way of handing in
work. `patches/mesa/mesa-0005.patch` puts the two together, and `mesa-0004` repairs images with several samples, which no
program had used on v9 before. `scripts/mesa.sh` builds it, and `slotb/games` brings it, as the image for slot B has no
room left. What a driver for this generation has to know is in the patches' texts.

It says Vulkan 1.4, but nobody has certified it, so Mesa wants to be asked for it: `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1`
is set in the desktop and by `games`.

Tried with Khronos' conformance tests (vulkan-cts 1.4.7.2), every 30th of the 2.7 million there are, on the Cube: 23,948
passed, 66,520 ask for something the chip or the driver does not have, none failed, and 6 did not end in time (below). An
earlier sample, of 90,474 other tests, had one failure. This is a sample, not a conformance run. Known:

- That failure is Mesa's own decision for chips like this: a queue asked for with a priority other than the usual one is
  refused.
- Shaders with tens of thousands of constants take minutes to compile, by a step that is the same for all of Mesa's
  drivers.
- 504 tests are not counted, by an exception that Arm got for the hardware: textures repeated in mirror image, read with an
  offset larger than the texture.
- No geometry or tessellation shaders, as with every Mali in Mesa.

`patches/mesa/mesa-0006.patch` came later, for the PlayStation 2: shaders that read the picture they draw into, in the
order of the drawing (`VK_EXT_rasterization_order_attachment_access`). Mesa has that for the later generations only. The
107 tests for it that the chip can run pass, and so do 730 others around it. Every 100th of all tests, again with this
patch: 6,972 passed, 20,168 not supported, none failed, 2 did not end in time (the constants).

| | OpenGL ES | Vulkan |
|---|---|---|
| 2048 in RetroArch, no speed limit | 1,382 frames a second | 1,605 |
| Rogue Leader, the saved flight, no speed limit | 97 | 103 to 105 |
| the same at twice the resolution | 52 | 51 |
| the same at three times | 32 | 33 |
| memory, with the shaders of several scenes | 1,252 MB | 675 MB |

The processors are the limit at the console's own resolution, the graphics chip above it. What counts more than the speed:
with Vulkan the pictures of Rogue Leader are complete (see there).

### The desktop

`slotb/desktop/build.sh`, after `scripts/mesa.sh` and `slotb/ramroot.sh`, makes
`$CUBE_WORK/desktop/desktop.tar.xz`: labwc, a bar, a terminal, files, an editor, NetSurf
and a keyboard for the screen. Wayland only, there is no Xwayland. `slotb/pack.sh` puts it
into the image, and the menu then has "Linux desktop"; in "Linux in memory" the command
`desktop` starts it. Linux unpacks it when it is first wanted, which takes 3 seconds.

`trim.py` takes out what the desktop never uses (a third of it), or the image would not fit
into `boot_b`; with it, the image is 66.1 of 67.1 MB. The list is in `/etc/desktop/trimmed`,
and `apk fix --reinstall PACKAGE` brings a package back whole.

Tried on the Cube: the packed desktop on a freshly started "Linux in memory", over the USB
network. Not tried: an image of this size with the bootloader, and the menu's new entry.

`desktop stop` ends it. The pad is the mouse (`slotb/desktop/pad-mouse.c`): left stick
pointer, right stick wheel, A left and B right button, X the keyboard, Start the menu,
D-pad and Y arrows and Enter, L1 and R1 the windows; Home gives the pad to a game and
takes it back. "Games" takes the pad by itself, and then Home opens RetroArch's menu, and
only Home held for a second gives the pad back to the desktop. The panel sits a quarter turn round, so the output is turned by 270.

The red button at the end of the bar asks: shut down, restart, cancel. The desktop's user may do neither, so `power` writes
it into `/run/power`, where a loop of root's (`desktop.sh`) reads it. An installed system ends a running game first and
waits for it, up to ten seconds, so that its memory card gets written.

### Games

`scripts/retroarch.sh` builds RetroArch as released, with only what the Cube uses (Wayland,
OpenGL ES 3, Vulkan, ALSA, the pad), `scripts/cores.sh` the emulators for the Nintendo 64, the PlayStation 2, and the GameCube and Wii, and
`slotb/games/build.sh` adds 17 of Alpine's emulators:
`$CUBE_WORK/games/games.tar.xz`, 28 MB. That does not fit into the slot B image beside the
desktop, so it goes over the USB network for now, before the desktop is started:

```sh
xz -dc games.tar.xz | ssh root@CUBE 'tar -xf - -C /'
```

"Games" in the desktop's menu starts it, and the pad is the game's until it ends. A confirms
and B goes back. Held with Select: X opens the menu, R1 saves, L1 loads, Start twice ends.
Games go into `/home/cube/games`. In "Linux in memory" they and what they save are gone
at the next restart; in an installed system they stay.

Tried on the Cube with a pretended pad: 2048, and free programs for the Game Boy, the GBA
and the NES, at 60 frames a second with none dropped. The other emulators are not tried.
There is no sound in games yet: nothing starts the sound hardware for them.

`quick` (`slotb/games/quick.c`) starts RetroArch with a floor under its speed. Many games work
hard in every second or third picture only; the kernel sees a core that is half idle, and
gives it half the clock. With the floor (a `uclamp` of 771 of 1024, about 2.0 GHz) the opening
of Majora's Mask drops 15 of 1,654 frames, and 138 without. It counts only while the program
computes. One degree warmer. `QUICK=0 games` is without, `QUICK=1024` the full clock.

#### Nintendo 64

Mupen64Plus-Next, with the N64's processor translated to ARM and GLideN64 on the Mali. As
released it ran none of the newer homebrew here. `patches/games` has what was missing (the
patches are under the emulator's own GPL-2.0):

1. A conditional call (`bgezal`) was always made.
2. Code that runs from the cartridge itself was refused.
3. Interrupts that a program on the signal processor asks for got lost.
4. A 64-bit shift of which only the lower half is used became an illegal instruction.
5. The drawing chip's interrupt came with every list, finished or not.
6. GLideN64 read the width of a picture with two bits too many and painted over the program.
7. Addresses for the sound and the drawing lists were not cut to the chip's 24 bits.
8. Programs that are none of Nintendo's own kind now go to the full signal processor
   emulator by themselves, so nothing needs to be set per game.

Tried with a pretended pad and the default settings, at 60 frames a second, 68 % of one
core, 40 degrees, fan off: FlappyBird 1.7, sblobber64, Platform64, and Kumi-Daiko Beatoff 64
for a whole round. The last two use Nintendo's library, as commercial games do.

Four commercial games, from their own cartridge images, silent, with the pretended pad: Ocarina
of Time (a new file, outside, saved in the game and loaded after a restart), GoldenEye (in the
Dam mission), Rogue Squadron (in its first mission) and Majora's Mask (the opening only). All
draw as they should; in their openings, where it was counted, at 60 frames a second, with about
half a core, under 45 degrees, fan off.

- The N64's A is the Cube's B and its B the Cube's Y, as RetroArch has it everywhere; Z is L2,
  the C buttons are the right stick.
- A state saved on Ocarina's pause screen has a garbled background when it is loaded, until
  the game goes on.
- FissionFailure64 paints part of its picture into memory, and GLideN64 does not show that
  part. With "RDP Plugin" on Angrylion it is right, at about 43 frames a second.
- ParaLLEl-RDP ("RDP Plugin", with "RSP Plugin" on ParaLLEl) also draws exactly, on the graphics chip by Vulkan. Ocarina's
  title runs at 60 frames a second, Rogue Squadron's opening at 34; Angrylion has 62 and 51 there, for two to three times
  the processors' work.
- Angrylion draws exactly, on the processors: 36 to 60 frames a second here. One program
  (eggmagic64) stays black with it, without the patches as well.
- The N64brew Game Jam 2024 ROM stops at its start: it looks for flash cartridges with
  64-bit addresses, which this emulator does not have.

#### PlayStation 2

[ARMSX2](https://github.com/ARMSX2/ARMSX2), which is PCSX2 with translators for ARM64
(PCSX2 itself has them for x86 only), as a RetroArch core. It draws with Vulkan, or with
OpenGL ES 3.1 or on the processors (core option "GS Renderer"). `patches/games/armsx2-*.patch`:

1. What Alpine's C library needed.
2. It also starts without a game.
3. With Vulkan, two of three attempts to quit hung, and building the picture anew (full screen on
   and off) ended the program: it went on drawing after RetroArch had taken the device away.
4. Many small changes of the picture go to the graphics chip as one. That was one pass of the chip
   each, for each letter of a text.
5. It may read the picture in the chip's own memory, which it avoids with Arm's driver.
6. No warning in the picture at each start about a choice that it does not have.

It wants a BIOS. **Put the one of your own console into `/home/cube/games/system/pcsx2/bios`.**
For as long as there is none, `games` gives it
[OpenPS2BIOS](https://github.com/TamaribaEmu/OpenPS2BIOS), a free one (MIT, no Sony code in
it, and by its own words not a clean-room work), built from source here. It starts programs
and discs, but it is experimental, and has no system menu and no modules or fonts of Sony's.
With several, choose one in the core options ("BIOS"); "auto" takes the first it finds.

With a console's BIOS, "Load Core", "PlayStation 2" and "Start Core" lead to the console's own
menu. Tried with versions 1.60 and 2.30 (USA): logos, first setup, main menu. With 1.60 also: the
browser (60 frames a second, 0.7 cores, 43 degrees), formatting a memory card, saving and loading a state, our
disc image, started directly and through the BIOS, and the development kit's pad example, which
uses the pad driver in the BIOS. Cross is B on the Cube, Circle A.

Tried with a pretended pad, the free BIOS and the default settings: four 3D examples of the
PS2 development kit (one of them on the vector unit, 60 frames a second for two minutes,
1.4 cores, 40 degrees, fan off; three of them compared with the exact software renderer,
which gives the same picture); and a program of ours, started from a disc image, that shows buttons and sticks, with saving
and loading.

One commercial game, Shadow of the Colossus (USA, as `.chd`), its first minutes only: 60 frames a second standing in the
shrine, 55 to 60 running through its hall, and 18 to 50 in the scenes before the title. Not tried outside or against a
colossus. Vulkan is the faster one here (below), and "Blending Accuracy" on Full, which the emulator recommends for this game, costs
nothing measurable.

Without the speed limit, frames a second (60 is full speed), with version 1.60 of the console's BIOS:

| | OpenGL ES | Vulkan |
|---|---|---|
| [Dungeon Game](https://github.com/glampert/ps2-homebrew), a small free 3D game | 175 | 172 |
| the same at twice the resolution | 135 | 150 |
| at three times | 70 | 86 |
| at four times | 43 | 51 |
| 360 letters a frame, each a picture of its own | 116 (45 before) | 109 |
| Shadow of the Colossus, standing in the shrine | 73 | 91 |
| the same, running | 60 | 74 |

At the console's own resolution the processors are the limit: in the small programs the core that is the console's main
processor, in Shadow of the Colossus the one that prepares the drawing, and there Vulkan has less for it to do. The pictures are the same but for rounding. One difference: in the console's
browser the light on the chosen memory card is now and then drawn twice for one frame with OpenGL (3 of 1,400 pictures),
and never with Vulkan (2,600).

- A game on DVD has up to 4.7 GB, too much for "Linux in memory", where 3.5 GB are free. Packed as `.chd` many fit;
  an installed system has 104 GB.

#### GameCube and Wii

[Dolphin](https://github.com/libretro/dolphin), release 2612, as a RetroArch core: its
translator for ARM64, and Vulkan or OpenGL ES 3.1. It needs no BIOS. Games go into
`/home/cube/games` as `.rvz` (the smallest), `.iso`, `.gcz`, `.wbfs` and so on.
`patches/games/dolphin-*.patch`:

1. Its threads need more stack than Alpine's C library gives them.
2. Depth as the console has it (`EXT_clip_control`), which was only looked for by its
   desktop name.
3. A game could hang before its first frame: the frontend's first step paused a processor
   that already ran, and then waited for it.
4. A program that ends by itself (homebrew does) hung RetroArch. Now it goes back to the menu.
5. The video thread looked for work without a pause, and so held up the emulated processor
   at each write to the graphics chip. The buttons test takes 20 % of a core now, 77 % before.
6. The emulated processor gets the one fast core for itself.
7. The Wii is set to 4:3, which fills more of a square screen. "Widescreen" in the core
   options is the other one.
8. The translator: programs send their drawing commands through one address (the gather pipe),
   a few bytes at a time. It wrote them directly if it knew the address when it translated;
   with the address in a register, each write went through the memory management, 17 % of the
   processor thread's time. Now the translated code looks for that address, and appends.
9. Two flags that both threads stored over and over are stored only when they change.
10. The emulated processor computed a frame, stopped, and waited until the other thread had
    drawn it; so the two took turns. Now it goes on with the next frame meanwhile. A button
    can reach the game up to a frame later for it; the core option "Emulate Ahead (Dual Core)"
    switches it off.
11. With both at work at once, it can be the drawing thread that needs the fast core. Once a
    second the one with more to do gets it.
12. A program that ends by itself ran on for a while, into whatever came after it.
13. The core option "Graphics Backend" offers Vulkan and OpenGL; before, it was whatever
    RetroArch's own menu used. Vulkan is the default.

Without the speed limit, the title screen of Neverball went from 54 to 77 frames a second with
5, 6 and the instructions that these cores have (`-mcpu`), to 88 with 8 and 9, and to about 110
with 10, 11 and `patches/mesa`.

One commercial game has been tried, a demanding one, from its own disc: **Rogue Leader**. In the
first mission's flight over the Death Star it is at 103 to 105 frames a second without the speed
limit, and at 94 to 97 with OpenGL. It was 54 to 57 before 10, 11 and `patches/mesa`, too close to
the 60 it needs; 62 with "Emulate Ahead" off. From its start through the menus and the opening scenes to that flight
it keeps to 60 but for about three seconds at a change of scene, when it drops to 30 to 50.

With OpenGL the small wire models at the bottom of the screen, the ship and the torpedo, are missing. The game softens its
lines with a texture across their width; Dolphin widens lines in a geometry shader, or in a vertex shader that reads
buffers, and Mesa's OpenGL ES has neither here. With Vulkan they are there. A state loaded with OpenGL can also have
the wrong shadows for a while.

Tried with a pretended pad and the default settings:

- Neverball (Wii), a level for two minutes: 60 frames a second, 1.3 cores, up to 58 degrees,
  the fan at times. Saving, loading, reset and leaving work.
- gl-117 and BillardGL (Wii): the console runs at its full 60 fields a second; gl-117 itself
  draws only about 20 frames in that time. Newo Zero (Wii): the start of a race.
- GC Controller Test (GameCube): each button it shows, both sticks, both triggers.

What to know:

- Neverball asks for a picture of 800x600, more than the console can hold, and part of it is
  missing until 640x480 is set in its options. That is the game, not the emulator.
- The right stick is the Wii's pointer, where the stick is, the pointer is.
- The Wii's microSD card is the file `saves/dolphin-emu/User/Load/WiiSD.raw`.
- Left out: a timer that calls the Wii's online service, dead for years, every few minutes. It
  also kept RetroArch from ending for up to a minute.
- A GameCube disc has up to 1.4 GB, a Wii disc 4.7 GB or more. "Linux in memory" has 3.2 GB free: as `.rvz` one or two
  GameCube games at a time.

### The fan

`fan` says what the fan does; `fan off`, `fan full`, `fan 128` and `fan auto` change
it. By itself it goes on at 55 degrees and off under 48. From 75 degrees on it runs at
full speed whatever was asked for. The kernel starts it at full speed, so a system
without `fan run` has a loud fan and not a hot chip.

The kernel slows the processors from 85 degrees on and switches off at 110. To try this
without heating anything, write millidegrees to
`/sys/module/sprd_virtual_thermal/parameters/add`; more than 110 in all switches off.

## Turning it off

The PMIC's forced power-off is set to two keys: hold **Power and Volume Up**.
Power alone does nothing until `slotb/init` has set `keypad_mode` to 1 (that
Power alone works after this has not been tried yet).

## Getting in

`slotb.img` shows up as a USB serial port with a root shell and no password.
Upstream's rescue image asks for a login that does not exist.

## Controllers

`22210000.sdio` (`mmc1`) is the microSD slot, by its card-detect GPIO.
`22220000.sdio` (`mmc2`) logs "Got command interrupt" errors while nothing drives it.
