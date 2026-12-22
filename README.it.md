# SogliaBatteria

🇬🇧 [English](README.md) · 🇮🇹 **Italiano**

Imposta il **limite di ricarica di un Huawei MateBook da macOS**, come i preset di Huawei PC Manager su Windows.
È fatto di un piccolo kext e di un'app per la barra dei menu, "Soglia Batteria".

<img src="docs/panel.png" width="300" alt="Il pannello dell'app con i tre preset e il cursore personalizzato">

| Preset | La carica si ferma al | Riparte sotto il |
|---|---|---|
| Sempre collegato | 70% | 65% |
| Equilibrato | 80% | 75% |
| In mobilità | 100% | 95% |
| Personalizzato | 50–100%, a passi di 5 | 5 punti sotto |

L'icona nella barra mostra il limite attivo: casa, foglia, borsa, il numero se è personalizzato, un punto interrogativo
se non si riesce a leggerlo.

![Icone della barra: 70%, 80%, 100%, personalizzato, non leggibile](docs/menubar.png)

## ⚠️ Da leggere prima

**Non è testato su nessun altro portatile.**

| Portatile | Funziona? |
|---|---|
| Huawei MateBook D16 2024 (MCLF-XX, i5-12450H), macOS 26 Tahoe (Darwin 25.6.0), OpenCore | Sì, provato |
| Altri Huawei MateBook Intel | Non testato. Può funzionare se il BIOS ha lo stesso dispositivo `HWMI` e gli stessi comandi |
| Altre marche | No: il kext non trova il dispositivo Huawei e non si avvia |

Per controllare un altro MateBook, guarda se `ioreg -rn WMI1 -w0` mostra `"_UID" = "HWMI"`. Se c'è, prova da una
chiavetta e verifica che la carica si fermi davvero al limite. Le segnalazioni sono benvenute nelle issue.

Cosa è stato verificato, con l'alimentatore collegato:

- il limite viene letto all'avvio e resta dopo un riavvio;
- limite al 70% con la batteria all'80%: la carica si ferma entro 10 secondi; di nuovo al 100%: riparte;
- i valori fuori dall'intervallo ammesso vengono rifiutati.
- il limite è rimasto impostato dopo uno stop col coperchio (verificato una volta).

Non verificato: se Windows vede un limite impostato da macOS (uno impostato da Linux
era rimasto valido su macOS).

Da sapere:

- **Sopra il limite il portatile usa la batteria anche con l'alimentatore collegato** (circa 1 A, misurato per circa un
  minuto; presumibilmente si ferma al limite). Se la percentuale cala dopo aver scelto 70%, non è un guasto.
- Le percentuali sono quelle reali della batteria. macOS ne mostra 3–4 in più, a meno di installare [PercentualeReale](https://github.com/alessandroamodei90-code/PercentualeReale).
- Non serve la password di amministratore: qualsiasi programma sul Mac può cambiare il limite, solo tra 50% e 100%.

## Come funziona

Il BIOS ha un dispositivo WMI, `\_SB.WMI1` (`PNP0C14`, `_UID` `HWMI`). Il kext si aggancia lì e chiama `WMAA` con una
richiesta di 8 byte:

| Byte | Significato |
|---|---|
| `03 11` | legge le soglie |
| `03 10 inizio fine` | imposta le soglie |

Il kext legge all'avvio e scrive solo su richiesta, poi rilegge i valori. Non ha timer né codice di gestione energetica.
I valori attuali sono nel registro IOKit:

```bash
ioreg -rc SogliaBatteria -w0
```

Il limite lo conserva il controller del portatile; l'app non lo memorizza mai.

## Compilazione e installazione

Servono gli Xcode Command Line Tools e macOS 14 o successivo (provato su 26).

```bash
./fetch-deps.sh     # MacKernelSDK (commit 05094e5) in deps/
./kext/build.sh     # -> build/SogliaBatteria.kext
./app/build.sh      # -> /Applications/Soglia Batteria.app
```

Il kext già compilato è anche nella pagina [Releases](../../releases); l'app va compilata con `./app/build.sh`.

1. Copia `SogliaBatteria.kext` in `EFI/OC/Kexts` e aggiungilo a `Kernel → Add` in `config.plist`. Lo script fa entrambe
   le cose e salva il vecchio `config.plist` (prende il kext da `build/`):
   ```bash
   bash installa-efi.sh prova "" /percorso/EFI/OC
   ```
   **Provalo prima da una chiavetta.** Le scorciatoie `chiavetta` e `interna` contengono il nome del volume di questa
   macchina e `disk0s1`: controllali prima di usarle.
2. Riavvia e lancia `bash controlla.sh`: dice se il kext è caricato e quali soglie legge.
3. Apri "Soglia Batteria" e scegli un preset.

Per toglierlo: `bash installa-efi.sh prova --annulla /percorso/EFI/OC`.

## Crediti

- Il driver Linux [huawei-wmi](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/huawei-wmi.c) di
  Ayman Bagabas: documenta gli stessi comandi WMI. Non ne è stato copiato codice.
- [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK) di Acidanthera: header del kernel.

Scritto per il progetto [Hackintosh-Tahoe-Matebook-D16-2024](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024)
con l'aiuto di Claude (Anthropic). Non affiliato a Huawei.

## Licenza

MIT – vedi [LICENSE](LICENSE).
