# Dell Chromebook 3100 — One-Click Audio Fix for Windows

**Free, one-click fix for no sound on a Dell Chromebook 3100 running Windows 10 / 11.**

After installing Windows on the Dell Chromebook 3100 (board name **Fleex**, Gemini Lake),
the speakers, headphone jack and microphone usually do not work, because Windows has no
in-box driver for this machine's audio hardware. This tool installs a free, open-source
audio driver stack and configures everything for you — no manual Device Manager steps,
no paid licence.

> **Status: tested and working** on a real Dell Chromebook 3100 running Windows 11
> (24 December 2026, v2.1).

---

## ⬇️ Download

### [Download Dell3100-Audio-Fix-OneClick-v2.1.exe](https://github.com/ola1de/dell-chromebook-3100-audio-fix/releases/download/v2.1/Dell3100-Audio-Fix-OneClick-v2.1.exe)

- **Size:** 383 KB (391,445 bytes) — one single `.exe`, nothing else to download
- **SHA-256:** `6ad41a1f1142b5df11895b187beaf6769b7fe00b0d1345e5e3be5e69897fc999`
- **Release page:** https://github.com/ola1de/dell-chromebook-3100-audio-fix/releases/tag/v2.1
- **Direct file in this repo:** [`release/Dell3100-Audio-Fix-OneClick-v2.1.exe`](release/Dell3100-Audio-Fix-OneClick-v2.1.exe)

Verify the download in PowerShell (optional):

```powershell
Get-FileHash .\Dell3100-Audio-Fix-OneClick-v2.1.exe -Algorithm SHA256
```

---

## Who this is for

| Requirement | Details |
|---|---|
| Device | Dell Chromebook 3100 / 3100 2-in-1 (Fleex, Octopus family) |
| Audio hardware | Intel Gemini Lake audio DSP `PCI\VEN_8086&DEV_3198`, Dialog DA7219 codec (`ACPI\DLGS7219`), MAX98357A speaker amp (`ACPI\MX98357A`) |
| Operating system | 64-bit Windows 10 version 2004 (build 19041) or later, or Windows 11 |
| Firmware | MrChromebox / TianoCore UEFI firmware, **Secure Boot OFF** |
| Privileges | Administrator (the installer asks automatically) |

The tool checks all of the above first, in plain English, and **changes nothing** if the
machine does not match.

---

## How to use

1. Copy `Dell3100-Audio-Fix-OneClick-v2.1.exe` to the Chromebook.
2. Double-click it. Click **Yes** if Windows asks for permission.
3. Click **Install**. A black window opens and shows every step.
4. When it asks, restart. After the restart the fix opens again by itself
   (click **Yes** if asked), finishes, asks for one more restart, then checks
   the speakers and plays a test tone.
5. If nothing opens after a restart, just run the `.exe` again — it continues
   from where it stopped.

Turn on **automatic date/time** in Windows Settings afterwards, so the clock stays correct.

---

## What it does

- Installs the free open-source driver stack from
  [ferrellsl/Chromebook-SOF-Audio](https://github.com/ferrellsl/Chromebook-SOF-Audio)
  **0.6.6** (driver `.sys` files unmodified):
  - `sklhdaudbus` — HD Audio bus driver
  - `da7219` — headset codec driver
  - `max98357a` — speaker amplifier driver
  - `cbsof` — Sound Open Firmware (SOF) DSP driver + Gemini Lake firmware/topology
- **Forces all four drivers onto their devices.** This matters: a plain driver install
  can silently keep the old signed Intel/CoolStar bus driver, so the install "succeeds"
  and there is still no sound. This tool binds each driver explicitly and removes rival
  old driver packages so Windows cannot fall back to them.
- Checks Secure Boot, Windows build, the audio DSP and the codec before changing anything.
- Corrects the system clock if it falls outside the driver certificate's validity window
  (a wrong clock makes Windows reject the driver signature).
- Turns **Memory Integrity (Core Isolation)** off if it is on — it blocks test-signed
  drivers — and turns **Fast Startup** off so restarts really reload drivers.
- Enables Windows Test Mode (required, see trade-offs below), trusts the project's
  test certificate, clears the driver's crash guard, and sets the Windows Audio
  services to Automatic.
- Continues automatically after each restart, verifies the speaker endpoint,
  restarts the audio services if needed, and plays a test tone.
- Writes one log to the Desktop: `Dell3100-Audio-Fix-Log.txt`.

## Honest trade-offs — read before installing

- The driver is **test-signed, not Microsoft-signed**. Windows must run in **Test Mode**
  (you will see a "Test Mode" watermark on the desktop) and **Secure Boot must stay OFF**
  in the MrChromebox firmware. Some anti-cheat games refuse to run in Test Mode.
- The fix trusts the upstream project's test certificate (code-signing only — it cannot
  issue HTTPS certificates) and turns Memory Integrity off. Treat this Windows install
  as a test machine: avoid banking and other sensitive logins while Test Mode is on.
- It replaces the existing Intel/CoolStar audio drivers on this device.

## Uninstall / rollback

**Settings → Apps → Dell Chromebook 3100 Audio Fix → Uninstall**

This removes the free driver and its certificate and turns Test Mode off.
Restart afterwards. See [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) for manual
rollback steps.

## If it still fails

Do not reinstall repeatedly. Open an issue on this repo and attach
`Dell3100-Audio-Fix-Log.txt` from your Desktop (or a photo of the black window).
The log shows the exact device, problem code and driver state.

Common blockers are covered in [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md),
including Secure Boot still on, `pnputil` errors, and a wrong system clock.

---

## Repository layout

```
├── README.md                  ← you are here
├── CHANGELOG.md               ← version history (v2.0 → v2.1)
├── LICENSE                    ← MIT, for the one-click wrapper in this repo
├── docs/
│   └── TROUBLESHOOTING.md     ← blockers, error codes, manual rollback
├── src/
│   └── Fix-Audio.ps1          ← the one-click install / finish / verify / uninstall logic
├── payload/                   ← driver payload exactly as bundled in the .exe
│   ├── cbsof/                 ← SOF DSP driver + firmware/topology
│   ├── da7219/                ← headset codec driver
│   ├── max98357a/             ← speaker amp driver
│   ├── sklhdaudbus/           ← HD Audio bus driver
│   ├── licenses/              ← third-party licences + notices
│   └── *.ps1                  ← upstream helper scripts
└── release/
    ├── Dell3100-Audio-Fix-OneClick-v2.1.exe   ← the tested download
    └── SHA256SUMS.txt
```

## Credits and licences

- **One-click fix pack built by Omotoso Omotayo Olawande — [github.com/ola1de](https://github.com/ola1de)**
- Audio driver: [ferrellsl/Chromebook-SOF-Audio](https://github.com/ferrellsl/Chromebook-SOF-Audio)
  0.6.6 (open source, `.sys` files unmodified), building on CoolStar's open-source
  bus/codec/amp drivers and Intel Sound Open Firmware.
- The wrapper script in `src/` is MIT-licensed (see [LICENSE](LICENSE)).
  Every bundled driver keeps its own licence — see
  [`payload/licenses/THIRD-PARTY-NOTICES.md`](payload/licenses/THIRD-PARTY-NOTICES.md).
- This project does not contain, and was not derived from, CoolStar's closed
  `csaudiointcsof` driver.

If this saved you money or time, a coffee is appreciated ☕

- **BTC:** `bc1qylg5s8eta989ltn6ggyvrqfk0ptjztv3h5q3ty`
- **ETH / BNB:** `0x158Fe4B4e1d0F456586fcFE4D2F1a7e64aF50185`
