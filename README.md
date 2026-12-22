# SogliaBatteria

🇬🇧 **English** · 🇮🇹 [Italiano](README.it.md)

Sets the **battery charge limit of a Huawei MateBook from macOS**, like the presets of Huawei PC Manager on Windows.
It is made of a small kext and a menu bar app, "Soglia Batteria" (Italian for "battery threshold").

<img src="docs/panel.png" width="300" alt="The app's panel with the three presets and the custom slider">

| Preset | Charging stops at | Restarts below |
|---|---|---|
| Sempre collegato (always plugged in) | 70% | 65% |
| Equilibrato (balanced) | 80% | 75% |
| In mobilità (on the go) | 100% | 95% |
| Personalizzato (custom) | 50–100%, steps of 5 | 5 points lower |

The menu bar icon shows the active limit: house, leaf, bag, the number for a custom limit, or a question mark when the
limit cannot be read. The app's interface is in Italian only for now.

![Menu bar icons: 70%, 80%, 100%, custom, unreadable](docs/menubar.png)

## ⚠️ Read this first

**Not tested on any other laptop.**

| Laptop | Works? |
|---|---|
| Huawei MateBook D16 2024 (MCLF-XX, i5-12450H), macOS 26 Tahoe (Darwin 25.6.0), OpenCore | Yes, tested |
| Other Intel Huawei MateBooks | Untested. It may work if the BIOS has the same `HWMI` device and commands |
| Other brands | No: the kext does not find the Huawei device and does not start |

To check another MateBook, see whether `ioreg -rn WMI1 -w0` shows `"_UID" = "HWMI"`. If it does, try from a USB stick
and make sure charging really stops at the limit. Reports are welcome in the issues.

What was checked there, with the charger connected:

- the limit is read at boot, and survives a restart;
- limit at 70% with the battery at 80%: charging stops within 10 seconds; back to 100%: it starts again;
- values outside the allowed range are refused.
- the limit was still set after a lid sleep (checked once).

Not checked: whether Windows sees a limit set from macOS (one set from Linux
did carry over to macOS).

Good to know:

- **Above the limit the laptop runs from the battery even with the charger connected** (about 1 A was measured over
  about a minute; it presumably stops at the limit). A percentage that goes down after choosing 70% is not a fault.
- Percentages are the battery's real ones. macOS shows 3–4 points more, unless [PercentualeReale](https://github.com/alessandroamodei90-code/PercentualeReale) is installed.
- No administrator password is needed: any program running on the Mac can change the limit, only between 50% and 100%.

## How it works

The BIOS has a WMI device, `\_SB.WMI1` (`PNP0C14`, `_UID` `HWMI`). The kext attaches to it and calls `WMAA` with an
8-byte request:

| Bytes | Meaning |
|---|---|
| `03 11` | read the thresholds |
| `03 10 start stop` | set the thresholds |

The kext reads at boot and writes only when asked, then reads the values back. It has no timers and no power management
code. The current values are in the I/O Registry:

```bash
ioreg -rc SogliaBatteria -w0
```

The limit is kept by the laptop's embedded controller; the app never stores it.

## Build and install

Needs the Xcode Command Line Tools and macOS 14 or later (tested on 26).

```bash
./fetch-deps.sh     # MacKernelSDK (commit 05094e5) into deps/
./kext/build.sh     # -> build/SogliaBatteria.kext
./app/build.sh      # -> /Applications/Soglia Batteria.app
```

The compiled kext is also in the [Releases](../../releases) page; the app has to be built with `./app/build.sh`.

1. Copy `SogliaBatteria.kext` to `EFI/OC/Kexts` and add it to `Kernel → Add` in `config.plist`. The script does both and
   saves the old `config.plist` (it takes the kext from `build/`):
   ```bash
   bash installa-efi.sh prova "" /path/to/EFI/OC
   ```
   **Try it from a USB stick first.** The `chiavetta` (USB stick) and `interna` (internal disk) shortcuts have this
   machine's volume name and `disk0s1` written in: check them before using them.
2. Reboot and run `bash controlla.sh`: it shows whether the kext is loaded and which thresholds it reads.
3. Open "Soglia Batteria" and pick a preset.

To remove it: `bash installa-efi.sh prova --annulla /path/to/EFI/OC`.

## Credits

- The Linux [huawei-wmi](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/huawei-wmi.c) driver by
  Ayman Bagabas: it documents the same WMI commands. No code was taken from it.
- [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK) by Acidanthera: kernel headers.

Written for the [Hackintosh-Tahoe-Matebook-D16-2024](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024)
project with the help of Claude (Anthropic). Not affiliated with Huawei.

## Licence

MIT – see [LICENSE](LICENSE).
