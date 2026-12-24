# Troubleshooting

## First: check the log

Every run writes **`Dell3100-Audio-Fix-Log.txt`** to your Desktop. It records the
Windows build, Secure Boot / Test Mode / Memory Integrity state, each audio device
with its problem code and bound driver, and every step the fix took. If sound still
fails, open an issue on this repo and attach that file instead of reinstalling.

## "BLOCKED: Secure Boot is ON"

Windows refuses test-signed drivers while Secure Boot is on, so the fix stops before
changing anything.

1. Restart and press **ESC** at the MrChromebox rabbit/hare splash screen.
2. Open **Device Manager → Secure Boot Configuration**.
3. Untick **Attempt Secure Boot**, save, and exit.
4. Run the `.exe` again.

## "BLOCKED: this Windows build is too old"

The driver needs Windows 10 version 2004 (build 19041) or later, or Windows 11.
Update Windows, then run the fix again.

## "BLOCKED: the Gemini Lake audio DSP or DA7219 codec was not found"

The driver does not match this machine. This fix is for the Dell Chromebook 3100
(Fleex) with the Intel `8086:3198` audio DSP and Dialog DA7219 codec. On other
Chromebooks the hardware differs — check the
[upstream project](https://github.com/ferrellsl/Chromebook-SOF-Audio) for your board.

## `pnputil` "not recognized" / driver error `0xE0000235`

That was the v2.0 bug: a 32-bit process trying to install 64-bit drivers.
Download **v2.1** — it forces 64-bit PowerShell and full tool paths.

## Install "succeeds" but there is still no sound

Windows can silently keep an old, properly signed Intel/CoolStar bus driver because it
outranks a test-signed one. v2.1 forces all four drivers onto their devices and removes
rival packages; if you ran an older pack before, run v2.1 over the top and restart when
asked. Then check the Desktop log for which driver each device is bound to.

## Signature rejected / certificate errors

Check the system clock. The driver certificate is valid from **15 November 2026**;
if the Chromebook's date is earlier, Windows rejects the signature. v2.1 detects and
corrects this, but afterwards turn on **Settings → Time & language → Date & time →
Set time automatically** so it stays right.

## The "Test Mode" watermark

Expected and required. The driver is test-signed, so Windows Test Mode must stay on
for sound to keep working. It is removed when you uninstall the fix.

## Sound stops after sleep

Update to v2.1 (driver 0.6.6), which fixes the Fleex blue-screen / audio loss on wake
from sleep present in 0.6.5.

## Nothing opens after a restart

Run the `.exe` again — it detects where it stopped and continues.

## Manual rollback

Normal route: **Settings → Apps → Dell Chromebook 3100 Audio Fix → Uninstall**, then
restart. If that entry is missing, from an administrator PowerShell:

```powershell
bcdedit /set testsigning off
```

Then remove the driver packages in Device Manager (uninstall the SOF DSP, DA7219,
MAX98357A and HD Audio bus devices, ticking "Attempt to remove the driver" where
offered), remove the test certificate from **Trusted Root Certification Authorities**
and **Trusted Publishers** (`certmgr.msc`), and restart. Sound will stop working
again until a driver is reinstalled — that is the expected rolled-back state.
