# Hardware notes

Read from a retail RG Cube on stock V1.11 (Android 13, kernel 5.4.233).
`hardware/stock-live-merged.dts` is the running device tree, i.e. after the
bootloader applied overlay index 2 (`hardware/stock-dtbo-idx2.dts`) to the base.
Regenerate it with `scripts/decode_dt.sh`.

## Boot

- Unisoc LK, A/B slots, boot image v4 with a separate `vendor_boot`.
- The kernel reuses the stock `vendor_boot` device tree unchanged.
- LK passes `lcd_name=lcd_st7703_qv040ynq_mipi_720x720 lcd_id=ID7703
  lcd_base=b0000000`. Its framebuffer stays reserved at `0xb0000000`.
- `fastboot boot` does not work: LK answers OKAY, ignores the image and starts
  the installed system (tested 2026-12-25). Test kernels must be flashed, see
  [slot-b.md](slot-b.md).
- fastboot `max-download-size` is 128 MiB; `boot_b` is 64 MiB. Slot state
  variables (`slot-successful` and similar) come back empty.
- ramoops at `0xfff80000` (256 KiB) is available for crash logs.

## Panel

720x720, pixel clock 50 MHz. Horizontal: front 186, sync 4, back 186.
Vertical: front 20, sync 10, back 10. That gives 1096 x 760 = 60.03 Hz.

The display is taken over from LK as it is. Patch 0101 finds the timings by
panel name in the device tree rather than hardcoding them. The stock tree also
holds the ST7703 init sequence, needed only for a cold panel bring-up.
`sprd,width-mm = 68` / `height-mm = 121` is wrong for a square panel.

## Sticks and triggers

The `singleadc-joypad` node lists ADC channels and an analog mux, but those are
not how the axes are read. The stock driver polls a microcontroller on `spi0.0`
(`sprd,spi-mcu-joy`): 313033 transfers of exactly 64 bytes were counted with no
errors. Disassembling `joypad_spi_data_parse` in the stock `singleadcjoy.ko`:

| RX bytes | Meaning |
|---|---|
| 32-33 | header `5a 3a` |
| 34-35, 36-37 | Y, X |
| 38-39, 40-41 | RY, RX |
| 42-43, 44-45 | Z, RZ (triggers) |
| 46-47 | 16-bit sum of bytes 34-45 |

Values are little endian and shifted left by 3. The first TX bytes are
`5a 3a 66 66 00 0d 0a`. This is the RG Slide's protocol.

The reset GPIO (3) is active high in the device tree and the stock driver leaves
it at 1. The RG Slide driver finished with 0, which patch
`patches/upstream/0001` changes.

## Touch

Goodix GT9xx at i2c-3 `0x14`, interrupt GPIO 13, reset GPIO 14, supply `vdd28`
(always on). The node has `irq-gpios` but no `interrupts`.

A `focaltech,fts` node at `0x38` exists in the same tree but its driver never
binds. Do not load `edt-ft5x06` on the Cube.
