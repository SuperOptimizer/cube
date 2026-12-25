# Device setup

These files are not redistributed here.

| What | Source |
|---|---|
| Bootloader unlock (**wipes the device**) | [TheGammaSqueeze/Bootloader_Unlock_Anbernic_T820](https://github.com/TheGammaSqueeze/Bootloader_Unlock_Anbernic_T820) |
| Stock firmware V1.10 for recovery, `ums9620_2h10_rg_cube_1.10.zip` | [Google Drive](https://drive.google.com/file/d/1DBl9ZwvyqUdjMmetA2ekYWKS1uUcmI0b/view), linked from the RG Cube stock DTBO package |

Recovery zip SHA-256:
`250ead15df8a7538c84f844ab01dbf123f3e141e6443edc23ca6f245cd7d2e0b`

An unlocked Cube reports `ro.boot.flash.locked=0`,
`ro.boot.verifiedbootstate=orange` and `ro.boot.vbmeta.device_state=unlocked`,
and shows a "lock flag is unlock, skip verify" banner on every boot.

Stock `su` does not give root over adb, so partitions cannot be backed up that
way. Have the recovery firmware downloaded before flashing anything.
