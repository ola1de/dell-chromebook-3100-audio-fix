# Changelog

## v2.1 — 24 December 2026 (tested working on a real Dell Chromebook 3100)

Fixes two faults found by running v2.0 on the actual hardware:

- **32-bit PowerShell bug (the main failure).** The 32-bit installer launched 32-bit
  PowerShell, where `pnputil` does not exist ("not recognized") and forcing a 64-bit
  driver fails with `0xE0000235` (32-bit process, 64-bit driver). v2.1 always launches
  the real 64-bit PowerShell (`Sysnative`), uses full paths for `pnputil`/`bcdedit`
  instead of trusting `PATH`, and the script relaunches itself in 64-bit if it ever
  starts in 32-bit.
- **Wrong system clock.** The test machine's clock read 27 May 2025, but the driver
  certificate is only valid from 15 November 2026, so Windows would have rejected the
  signature. v2.1 checks the clock against the certificate, tries a time sync first,
  and sets the date if it is still wrong.

## v2.0 — 24 December 2026 (superseded by v2.1, do not use)

First single-`.exe` release:

- Driver updated 0.6.5 → **0.6.6**: fixes the upstream installer "code 1" failure on
  PCs missing the TrustedPublisher registry key, and the Fleex blue screen when waking
  from sleep.
- Forces all four drivers (bus, DA7219 codec, MAX98357A amp, SOF DSP) onto their
  devices. The old pack only forced the DSP driver, so Windows could silently keep the
  old signed Intel/CoolStar bus driver and give no sound.
- Pre-flight checks (Secure Boot, Windows build, DSP, codec) in plain English; changes
  nothing if the machine does not match.
- Turns Memory Integrity and Fast Startup off, clears the driver's crash guard, repairs
  the Windows Audio services, removes rival old driver packages.
- Resumes automatically after each restart, verifies the speaker endpoint, plays a
  test tone, and leaves `Dell3100-Audio-Fix-Log.txt` on the Desktop.

## Earlier driver pack — 19 December 2026 (superseded)

A zip containing the Chromebook-SOF-Audio 0.6.5 setup, a read-only pre-check script,
verification notes and rollback steps. Replaced by the one-click `.exe` above.
