# SogliaBatteria

🇬🇧 [English](README.md) · 🇮🇹 **Italiano**

Imposta il **limite di ricarica di un Huawei MateBook da macOS**, come i preset di Huawei PC Manager su Windows.
È fatto di un piccolo kext e di un'app per la barra dei menu, "Soglia Batteria".

<img src="docs/panel.png" width="300" alt="Il pannello dell'app con i tre preset e il cursore personalizzato">

<sub>Versione 1.7 a batteria.</sub>

| Preset | La carica si ferma al | Riparte sotto il |
|---|---|---|
| Sempre collegato | 70% | 65% |
| Equilibrato | 80% | 75% |
| In mobilità | 100% | 95% |
| Personalizzato | 50–100%, a passi di 5 | 5 punti sotto |

L'icona nella barra mostra il limite attivo: casa, foglia, borsa, il numero se è personalizzato, un punto interrogativo
se non si riesce a leggerlo.

![Icone della barra: 70%, 80%, 100%, personalizzato, non leggibile](docs/menubar.png)

## Comandi Rapidi, Siri e Spotlight

Dalla versione 1.4 l'app offre tre azioni:

| Azione | Cosa fa |
|---|---|
| Scegli profilo di carica | imposta uno dei tre preset |
| Imposta limite di carica | imposta un limite qualsiasi dal 50% al 100% |
| Leggi limite di carica | restituisce il limite attuale |

Si trovano nell'app Comandi Rapidi sotto "Soglia Batteria" e si possono usare anche nelle automazioni. Un'azione che
cambia il limite riesce solo se il valore riletto dal portatile coincide.

**Servono Xcode completo e una firma con Team ID.** macOS elenca le azioni di un'app con firma locale, ma si rifiuta di
eseguirle ("non ha potuto comunicare con l'app"). Basta un Apple ID gratuito:

1. In Xcode → Settings → Accounts aggiungi l'Apple ID, poi Manage Certificates… → **+** → Apple Development.
2. Lancia `./app/build.sh`: trova il certificato da solo.
3. Se non lo trova, controlla `security find-identity -v -p codesigning`. Con "0 valid identities" può mancare il
   certificato intermedio di Apple. Xcode lo contiene:
   ```bash
   security add-certificates -k ~/Library/Keychains/login.keychain-db /Applications/Xcode.app/Contents/SharedFrameworks/DVTFoundation.framework/Versions/A/Resources/AppleWWDRCA-2030.cer
   ```

Un'app firmata così contiene il nome del tuo certificato: non condividere quella copia. `SIGN_IDENTITY=- ./app/build.sh`
ne crea una con firma locale. Senza certificato, tutto il resto dell'app funziona.

## Pulsanti nel Centro di Controllo

Dalla versione 1.5 c'è un pulsante per ogni preset (macOS 26). Apri il Centro di Controllo, scegli Modifica controlli,
cerca "Soglia" e aggiungi quelli che vuoi. Il pulsante del preset attivo è acceso; cliccarlo di nuovo non cambia nulla,
per lasciarlo scegline un altro. I pulsanti e l'icona nella barra dei menu si aggiornano a vicenda.

Serve Xcode completo; i pulsanti sono stati provati solo con una firma Apple Development (i passaggi sono qui sopra).

macOS esegue questi pulsanti in un'estensione isolata (sandbox), da cui i comandi a un kext sono bloccati. L'estensione chiede
quindi una sola eccezione, `(allow iokit-set-properties)`, in [`Controlli.entitlements`](app/Controlli/Controlli.entitlements).
L'app in sé non ha permessi speciali.

## Modalità prestazioni, blocco Fn, ventole e temperature

Il kext 1.1 e l'app 1.6 aggiungono gli altri comandi della stessa interfaccia del BIOS risultati utili su questo portatile:

| Funzione | Dove | Risultato sul D16 2024 |
|---|---|---|
| Modalità prestazioni (come Fn+P) | interruttore nell'app | Funziona. Da sola **accelera solo le ventole**; con TurboHWP comanda anche il turbo pieno della CPU: vedi sotto |
| Blocco Fn | interruttore nell'app | Il controller lo accetta e lo rilegge; l'effetto sui tasti non è stato verificato |
| Velocità delle due ventole | [Sensori](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024/tree/main/Sensori) 1.6 | Funziona |
| Temperature di batteria, memoria, circuito di ricarica, USB-C, tastiera e uscita aria | Sensori 1.6 | Funziona |

Un interruttore compare solo se il controller risponde. L'app accende la modalità prestazioni solo con l'alimentatore collegato.
Dalla versione 1.9 la spegne anche, circa 2 secondi dopo aver staccato l'alimentatore. Quando lo ricolleghi resta spenta: la
riaccendi tu.

**Cosa fa la modalità prestazioni da sola.** 13 minuti di carico massimo su 12 thread, media degli ultimi 2 minuti di ogni fase
([dati](misure/prestazioni-20261228.txt)):

| Fase | Potenza CPU | Ventole (giri/min) |
|---|---|---|
| Spenta, 4 min | 34,9 W | 2915 / 2668 |
| Accesa, 5 min | 34,9 W | 3180 / 3060 |
| Spenta, 4 min | 33,7 W | 2880 / 2580 |

Il limite di potenza resta a circa 35 W, quindi la velocità non aumenta. A parità di potenza la CPU era più fresca di circa
2–4 °C, un dato meno certo perché le temperature oscillano. Con carichi sotto i 90 secondi non si è vista differenza. Altri
modelli possono comportarsi diversamente.

### Turbo pieno con TurboHWP

Su questo processore macOS tiene i core veloci a 3,4 GHz invece di 4,4. [TurboHWP](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024/tree/main/TurboHWP) toglie quel
limite. Con la sua versione 0.1.3 o successiva, l'app 1.9 accende e spegne il turbo pieno insieme alla modalità prestazioni. Senza
TurboHWP, o con una versione precedente alla 0.1.2, l'interruttore agisce solo sulle ventole.

Con la modalità accesa l'app guarda il carico della CPU una volta al secondo e decide come dividere la potenza:

- **fino a circa 7 core logici occupati su 12:** turbo pieno;
- **oltre:** la preferenza energetica di macOS. Al limite di 35 W i core veloci toglierebbero altrimenti la potenza a quelli
  efficienti, che scendevano a 1,2 GHz, e la CPU intera faceva circa il 13% di lavoro in meno che senza turbo.

| Thread al lavoro | Core veloci, modalità spenta | Core veloci, modalità accesa | Lavoro svolto |
|---|---|---|---|
| 1 | 3,39 GHz | 4,39 GHz | +28% (+48% di potenza CPU) |
| 4 | 3,39 GHz | 4,09 GHz | +21% (+46% di potenza CPU) |
| 12, a 35 W | 3,39 GHz | 3,49 GHz | circa uguale |

Una sequenza mista di lavori veri (compilazione Swift e C++, compressione) ha richiesto il 12% di tempo in meno che con il turbo
spento. Sono poche misure su un solo portatile; programmi con finestre, export video e giochi non sono stati provati. [Dati](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024/blob/main/TurboHWP/test/misure-20261231.txt).

L'app deve restare aperta: se la chiudi con la modalità accesa, il turbo resta attivo con la preferenza di macOS e un core solo
arriva a circa 3,8 GHz.

## Durata stimata della batteria

Dalla versione 1.7, quando il portatile va a batteria, il pannello mostra sotto la carica il tempo che resta ("Durata
stimata"). È la stima di macOS, la stessa che scrive `pmset -g batt`. Il valore del driver della batteria non è stato usato
perché salta a ogni lettura. La riga è nascosta con l'alimentatore collegato e dice "calcolo in corso…" finché macOS non ha
una stima. Vale se continui a usare il portatile come negli ultimi minuti: prendila come indicazione di massima.

## ⚠️ Da leggere prima

**Non è testato su nessun altro portatile.**

| Portatile | Funziona? |
|---|---|
| Huawei MateBook D16 2024 (MCLF-XX, i5-12450H), macOS 26 Tahoe (Darwin 25.6.0), OpenCore | Sì, provato |
| Altri Huawei MateBook Intel | Non testato. Può funzionare se il BIOS ha lo stesso dispositivo `HWMI` e gli stessi comandi |
| Altre marche | No: il kext non trova il dispositivo Huawei e non si avvia |

Per controllare un altro MateBook, guarda se `ioreg -rn WMI1 -w0` mostra `"_UID" = "HWMI"`. Se c'è, prova da una
chiavetta e verifica che la carica si fermi davvero al limite. Le segnalazioni sono benvenute nelle issue.

Cosa è stato verificato, con l'alimentatore collegato se non indicato diversamente:

- il limite viene letto all'avvio e resta dopo un riavvio;
- limite al 70% con la batteria all'80%: la carica si ferma entro 10 secondi; di nuovo al 100%: riparte;
- i valori fuori dall'intervallo ammesso vengono rifiutati;
- il limite è rimasto impostato dopo uno stop col coperchio (verificato una volta);
- le azioni di lettura e di impostazione funzionano dall'app Comandi Rapidi;
- i pulsanti del Centro di Controllo cambiano il limite e restano allineati con l'app nella barra dei menu;
- app 1.9: l'interruttore accende ventole e turbo; staccare davvero l'alimentatore (verificato con la 1.8) spegne entrambi, e restano
  spenti quando lo si ricollega;
- app 1.9: sotto carico la preferenza energetica cambia entro 1–2 secondi e poi torna com'era;
- a batteria, un'immagine di prova del pannello della 1.7 mostrava lo stesso tempo residuo di `pmset`;
- kext 1.1: stop e risveglio regolari (fino a 5 h 25 min a batteria);
- kext 1.1: ventole e temperature rispondono; modalità prestazioni e blocco Fn si impostano, si rileggono e si ripristinano.

Non verificato: se Windows vede un limite impostato da macOS (uno impostato da Linux
era rimasto valido su macOS); la durata stimata mentre si collega e
scollega l'alimentatore; l'azione dei profili eseguita da Comandi Rapidi, Siri e Spotlight.

Da sapere:

- **Sopra il limite il portatile usa la batteria anche con l'alimentatore collegato** (circa 1 A, misurato per circa un
  minuto; presumibilmente si ferma al limite). Se la percentuale cala dopo aver scelto 70%, non è un guasto.
- Le percentuali sono quelle reali della batteria. macOS ne mostra 3–4 in più, a meno di installare [PercentualeReale](https://github.com/alessandroamodei90-code/PercentualeReale).
- Non serve la password di amministratore: qualsiasi programma sul Mac può cambiare il limite, solo tra 50% e 100%,
  e la modalità prestazioni, il blocco Fn e, con TurboHWP, il turbo.

## Come funziona

Il BIOS ha un dispositivo WMI, `\_SB.WMI1` (`PNP0C14`, `_UID` `HWMI`). Il kext si aggancia lì e chiama `WMAA` con una
richiesta di 8 byte:

| Byte | Significato |
|---|---|
| `03 11` | legge le soglie |
| `03 10 inizio fine` | imposta le soglie |
| `04 0E` / `04 0F valore` | legge / imposta la modalità prestazioni (0 o 1) |
| `04 06` / `04 07 valore` | legge / imposta il blocco Fn (1 spento, 2 acceso) |
| `02 08 ventola` | velocità della ventola 0 o 1, in giri/min |
| `02 02 sensore` | temperatura di un sensore |

I nomi dei sensori vengono dal BIOS stesso: l'SSDT di questo portatile li descrive uno per uno (per esempio `0x0B` è "DDR NTC").
Su un altro modello possono essere diversi.

All'avvio il kext legge solo le soglie. Tutto il resto avviene su richiesta, e ogni scrittura viene riletta. Le ventole si leggono
al massimo ogni 1,5 secondi e le temperature ogni 4, perché ogni comando occupa il controller per almeno 10 ms. Non ha timer né
codice di gestione energetica.
I valori attuali sono nel registro IOKit:

```bash
ioreg -rc SogliaBatteria -w0
```

Il limite lo conserva il controller del portatile; l'app non lo memorizza mai.

## Compilazione e installazione

Servono gli Xcode Command Line Tools e macOS 14 o successivo (provato su 26). Con Xcode completo l'app ha anche l'icona
a livelli di macOS 26 (chiara, scura, colorata e trasparente), le azioni per Comandi Rapidi e i pulsanti del Centro di
Controllo; senza, un'icona piatta e nient'altro di questo.

```bash
./fetch-deps.sh     # MacKernelSDK (commit 05094e5) in deps/
./kext/build.sh     # -> build/SogliaBatteria.kext
./app/build.sh      # -> /Applications/Soglia Batteria.app
```

La pagina [Releases](../../releases) contiene il kext compilato. La versione 1.0.0 imposta solo il limite di ricarica; per le altre
funzioni serve la 1.1.0, che puoi anche compilare dai sorgenti. L'app va compilata con `./app/build.sh`.

1. Copia `SogliaBatteria.kext` in `EFI/OC/Kexts` e aggiungilo a `Kernel → Add` in `config.plist`. Lo script fa entrambe
   le cose e salva il vecchio `config.plist` (prende il kext da `build/`):
   ```bash
   bash installa-efi.sh prova "" /percorso/EFI/OC
   ```
   **Provalo prima da una chiavetta.** Le scorciatoie `chiavetta` e `interna` contengono il nome del volume di questa
   macchina e `disk0s1`: controllali prima di usarle.
2. Riavvia e lancia `bash controlla.sh`: dice se il kext è caricato e quali soglie legge.
3. Apri "Soglia Batteria" e scegli un preset.

Per leggere dal Terminale tutto ciò che offre il kext 1.1:

```bash
clang controlla-wmi.c -framework IOKit -framework CoreFoundation -o build/controlla-wmi
build/controlla-wmi
```

Se il kext è già installato, `aggiorna-kext.sh` sostituisce solo il kext e non tocca `config.plist`. Conserva una copia di quello
vecchio come `build/SogliaBatteria-1.0.0.kext`: `--annulla` lo rimette.

Per toglierlo: `bash installa-efi.sh prova --annulla /percorso/EFI/OC`.

## Crediti

- Il driver Linux [huawei-wmi](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/huawei-wmi.c) di
  Ayman Bagabas: documenta gli stessi comandi WMI. Non ne è stato copiato codice.
- [HuaweiWMI-macOS](https://github.com/Miemdert/HuaweiWMI-macOS) di Miemdert: ha mostrato che i comandi per ventole, temperature e
  modalità prestazioni funzionano su questo modello. Non ne è stato copiato codice.
- [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK) di Acidanthera: header del kernel.

Scritto per il progetto [Hackintosh-Tahoe-Matebook-D16-2024](https://github.com/alessandroamodei90-code/Hackintosh-Tahoe-Matebook-D16-2024)
con l'aiuto di Claude (Anthropic). Non affiliato a Huawei.

## Licenza

MIT – vedi [LICENSE](LICENSE).
