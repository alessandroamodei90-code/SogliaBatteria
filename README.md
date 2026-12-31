# SogliaBatteria

🇬🇧 **English** · 🇮🇹 [Italiano](README.it.md)

Sets the **battery charge limit of a Huawei MateBook from macOS**, like the presets of Huawei PC Manager on Windows.
It is made of a small kext and a menu bar app, "Soglia Batteria" (Italian for "battery threshold").

<img src="docs/panel.png" width="300" alt="The app's panel with the three presets and the custom slider">

<sub>Version 1.7 on battery power.</sub>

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

## Performance mode, Fn lock, fans and temperatures

Kext 1.1 and app 1.6 add the other commands of the same BIOS interface that turned out to be useful on this laptop:

| Function | Where | Result on the D16 2024 |
|---|---|---|
| Performance mode (same as Fn+P) | switch in the app | Works. By itself **it only speeds up the fans**; with TurboHWP it also switches the full CPU turbo: see below |
| Fn lock | switch in the app | The controller accepts it and reads it back; the effect on the keys was not checked |
| Speed of the two fans | [Sensori](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024/tree/main/Sensori) 1.6 | Works |
| Battery, memory, charger, USB-C, keyboard and air outlet temperatures | Sensori 1.6 | Works |

A switch appears only if the controller answers. The app turns performance mode on only with the charger connected.
Since version 1.9 it also turns it off about 2 seconds after the charger is unplugged. It stays off when the charger comes back:
you turn it on again.

**What performance mode does by itself.** 13 minutes of full load on 12 threads, average of the last 2 minutes of each phase
([data](misure/prestazioni-20261228.txt)):

| Phase | CPU power | Fans (rpm) |
|---|---|---|
| Off, 4 min | 34.9 W | 2915 / 2668 |
| On, 5 min | 34.9 W | 3180 / 3060 |
| Off, 4 min | 33.7 W | 2880 / 2580 |

The power limit stays at about 35 W, so there is no gain in speed. At equal power the CPU was about 2–4 °C cooler, a less
certain figure because temperatures swing. Loads under 90 seconds showed no difference. Other models may behave differently.

### Full turbo with TurboHWP

On this processor macOS keeps the fast cores at 3.4 GHz instead of 4.4. [TurboHWP](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024/tree/main/TurboHWP) removes that
limit. With its version 0.1.3 or later, app 1.9 turns the full turbo on and off together with performance mode. Without
TurboHWP, or with a version before 0.1.2, the switch works on the fans only.

While the mode is on, the app looks at the CPU load once a second and decides how the power is shared:

- **up to about 7 of the 12 logical cores busy:** full turbo;
- **more than that:** macOS's own energy preference. At the 35 W limit the fast cores would otherwise take the power of the
  efficient ones, which dropped to 1.2 GHz, and the whole CPU did about 13% less work than without turbo.

| Busy threads | Fast cores, mode off | Fast cores, mode on | Work done |
|---|---|---|---|
| 1 | 3.39 GHz | 4.39 GHz | +28% (+48% CPU power) |
| 4 | 3.39 GHz | 4.09 GHz | +21% (+46% CPU power) |
| 12, at 35 W | 3.39 GHz | 3.49 GHz | about the same |

A mixed sequence of real jobs (Swift and C++ compilation, compression) took 12% less time than with the turbo off. These are few
runs on one laptop; programs with windows, video export and games were not tried. [Data](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024/blob/main/TurboHWP/test/misure-20261231.txt).

The app must be running: if it is closed with the mode on, the turbo stays on with macOS's preference, and a single core
reaches about 3.8 GHz.

## Estimated battery life

Since version 1.7, on battery power, the panel shows the time left ("Durata stimata") under the charge. It is macOS's own
estimate, the same one `pmset -g batt` prints. The battery driver's value was not used because it jumps with every reading.
The line is hidden with the charger connected, and says "calcolo in corso…" (calculating) while macOS has no estimate yet.
It assumes you keep using the laptop as in the last few minutes, so take it as a rough guide.

## ⚠️ Read this first

**Not tested on any other laptop.**

| Laptop | Works? |
|---|---|
| Huawei MateBook D16 2024 (MCLF-XX, i5-12450H), macOS 26 Tahoe (Darwin 25.6.0), OpenCore | Yes, tested |
| Other Intel Huawei MateBooks | Untested. It may work if the BIOS has the same `HWMI` device and commands |
| Other brands | No: the kext does not find the Huawei device and does not start |

To check another MateBook, see whether `ioreg -rn WMI1 -w0` shows `"_UID" = "HWMI"`. If it does, try from a USB stick
and make sure charging really stops at the limit. Reports are welcome in the issues.

What was checked there, with the charger connected unless noted:

- the limit is read at boot, and survives a restart;
- limit at 70% with the battery at 80%: charging stops within 10 seconds; back to 100%: it starts again;
- values outside the allowed range are refused;
- the limit was still set after a lid sleep (checked once);
- the read and set actions run from the Shortcuts app;
- the Control Center buttons change the limit, and stay in step with the menu bar app;
- app 1.9: the switch turns fans and turbo on, really unplugging the charger (checked with 1.8) turns both off, and they stay off when
  it is plugged back in;
- app 1.9: under load the energy preference changes within 1–2 seconds and goes back afterwards;
- on battery power, a test picture of the 1.7 panel showed the same time left as `pmset`;
- kext 1.1: the laptop sleeps and wakes normally (up to 5 h 25 min on battery);
- kext 1.1: fans and temperatures answer, performance mode and Fn lock can be set, read back and restored.

Not checked: whether Windows sees a limit set from macOS (one set from Linux
did carry over to macOS); the time left while plugging and
unplugging the charger; the preset action run from the Shortcuts app, Siri and Spotlight.

Good to know:

- **Above the limit the laptop runs from the battery even with the charger connected** (about 1 A was measured over
  about a minute; it presumably stops at the limit). A percentage that goes down after choosing 70% is not a fault.
- Percentages are the battery's real ones. macOS shows 3–4 points more, unless [PercentualeReale](https://github.com/alessandroamodei90-code/PercentualeReale) is installed.
- No administrator password is needed: any program running on the Mac can change the limit, only between 50% and 100%,
  and switch performance mode, Fn lock and, with TurboHWP, the turbo.

## How it works

The BIOS has a WMI device, `\_SB.WMI1` (`PNP0C14`, `_UID` `HWMI`). The kext attaches to it and calls `WMAA` with an
8-byte request:

| Bytes | Meaning |
|---|---|
| `03 11` | read the thresholds |
| `03 10 start stop` | set the thresholds |
| `04 0E` / `04 0F value` | read / set performance mode (0 or 1) |
| `04 06` / `04 07 value` | read / set Fn lock (1 off, 2 on) |
| `02 08 fan` | speed of fan 0 or 1, in rpm |
| `02 02 sensor` | temperature of a sensor |

The sensor names come from the BIOS itself: this laptop's SSDT describes each one (for example `0x0B` is "DDR NTC").
On another model they may differ.

At boot the kext reads only the thresholds. Everything else happens on request, and every write is read back. Fans are read at
most once every 1.5 seconds and temperatures once every 4, because each command keeps the controller busy for at least 10 ms.
It has no timers and no power management code. The current values are in the I/O Registry:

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

The [Releases](../../releases) page has the compiled kext. Version 1.0.0 sets the charge limit only; the other functions need 1.1.0,
which you can also build from the source. The app has to be built with `./app/build.sh`.

1. Copy `SogliaBatteria.kext` to `EFI/OC/Kexts` and add it to `Kernel → Add` in `config.plist`. The script does both and
   saves the old `config.plist` (it takes the kext from `build/`):
   ```bash
   bash installa-efi.sh prova "" /path/to/EFI/OC
   ```
   **Try it from a USB stick first.** The `chiavetta` (USB stick) and `interna` (internal disk) shortcuts have this
   machine's volume name and `disk0s1` written in: check them before using them.
2. Reboot and run `bash controlla.sh`: it shows whether the kext is loaded and which thresholds it reads.
3. Open "Soglia Batteria" and pick a preset.

To read everything kext 1.1 offers from the Terminal:

```bash
clang controlla-wmi.c -framework IOKit -framework CoreFoundation -o build/controlla-wmi
build/controlla-wmi
```

If the kext is already installed, `aggiorna-kext.sh` replaces only the kext and leaves `config.plist` alone. Keep a copy of the
old one as `build/SogliaBatteria-1.0.0.kext`: `--annulla` puts it back.

To remove it: `bash installa-efi.sh prova --annulla /path/to/EFI/OC`.

## Credits

- The Linux [huawei-wmi](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/huawei-wmi.c) driver by
  Ayman Bagabas: it documents the same WMI commands. No code was taken from it.
- [HuaweiWMI-macOS](https://github.com/Miemdert/HuaweiWMI-macOS) by Miemdert: it showed that the fan, temperature and
  performance mode commands work on this model. No code was taken from it.
- [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK) by Acidanthera: kernel headers.

Written for the [Hackintosh-Tahoe-Matebook-D16-2024](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024)
project with the help of Claude (Anthropic). Not affiliated with Huawei.

## Licence

MIT – see [LICENSE](LICENSE).
