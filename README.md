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

## Shortcuts, Siri and Spotlight

Since version 1.4 the app offers three actions, with Italian names:

| Action | What it does |
|---|---|
| Scegli profilo di carica (choose a charge preset) | sets one of the three presets |
| Imposta limite di carica (set the charge limit) | sets any limit from 50% to 100% |
| Leggi limite di carica (read the charge limit) | returns the current limit |

Find them in the Shortcuts app under "Soglia Batteria"; they can also be used in automations. An action that changes
the limit succeeds only if the value read back from the laptop matches.

**They need the full Xcode and a signature with a Team ID.** macOS lists the actions of a locally signed app but refuses
to run them ("could not communicate with the app"). A free Apple ID is enough:

1. In Xcode → Settings → Accounts add the Apple ID, then Manage Certificates… → **+** → Apple Development.
2. Run `./app/build.sh`: it finds the certificate by itself.
3. If it is not found, check `security find-identity -v -p codesigning`. With "0 valid identities", Apple's intermediate
   certificate may be missing. Xcode contains it:
   ```bash
   security add-certificates -k ~/Library/Keychains/login.keychain-db /Applications/Xcode.app/Contents/SharedFrameworks/DVTFoundation.framework/Versions/A/Resources/AppleWWDRCA-2030.cer
   ```

An app signed this way carries the name of your certificate: do not share that copy. `SIGN_IDENTITY=- ./app/build.sh`
makes one with a local signature. Without a certificate everything else in the app works.

## Control Center buttons

Since version 1.5 there is one button for each preset (macOS 26). Open Control Center, choose to edit the controls, search
for "Soglia" and add the ones you want. The button of the active preset is on; clicking it again changes nothing, choose
another preset instead. The buttons and the menu bar icon follow each other.

They need the full Xcode and were tested only with an Apple Development signature (the steps are above).

macOS runs these buttons in a sandboxed extension, where commands to a kext are blocked. The extension therefore asks for one
exception, `(allow iokit-set-properties)`, in [`Controlli.entitlements`](app/Controlli/Controlli.entitlements). The app
itself has no special permissions.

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
- values outside the allowed range are refused;
- the limit was still set after a lid sleep (checked once);
- the read and set actions run from the Shortcuts app;
- the Control Center buttons change the limit, and stay in step with the menu bar app.

Not checked: whether Windows sees a limit set from macOS (one set from Linux
did carry over to macOS); the preset action run from the Shortcuts app, Siri and Spotlight.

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

Needs the Xcode Command Line Tools and macOS 14 or later (tested on 26). With the full Xcode the app also gets the layered
macOS 26 icon (light, dark, tinted and clear), the Shortcuts actions and the Control Center buttons; without it, a flat icon
and neither of the other two.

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
