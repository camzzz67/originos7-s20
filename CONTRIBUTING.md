# Contributing

This project is a port of OriginOS 7 to the Galaxy S20 `x1s`. Reports from real
phones are the most useful contribution.

## Report a result from a phone

Open an issue with:

- model: SM-G980F or SM-G981B;
- build: date and the SHA256 of the zip you flashed;
- what happens: boot, black screen, loop, logo, error text;
- the last 50 lines of `adb logcat`, or `/proc/last_kmsg`, or
  `/sys/fs/pstore/console-ramoops-0`;
- `recovery.log` from TWRP.

One issue per feature. Do not write that a feature works until you used it on
the phone.

## Send a change

1. Keep the scope small and explain the reason in the commit message.
2. Do not add a feature claim without a measurement in `reports/` or a report
   from a phone.
3. Keep the build scripts working. Run the workflow once, or state that you
   did not.
4. Keep numbers measured. A size, a version or a link must come from a build or
   from the source file, not from an estimate.
5. Documentation is in English. French and Chinese copies of the README are
   translations of the English one.

Commit messages: `docs:`, `ci:`, `fix:`, `feat:`, short, imperative.

## Do not send

- vivo, Samsung or ArtisanROM proprietary files. The repository holds links,
  not binaries.
- A re-host of the ROM zip, the Odin pack or the OTA.
- Changes to `ci/` and `.github/workflows/` that were not run at least once.

## Rules that protect users

- Never write that a feature works without a report from a real SM-G980F or
  SM-G981B.
- Keep the installer model check and the `boot`/`dtbo` backup.
- Keep the SELinux contexts path prefix (`/system/`, `/product/`,
  `/system_ext/`). A rewrite makes every rule miss.
- Keep the disclaimer in the README.

## Links

- Sources and sizes: [docs/SOURCES.md](docs/SOURCES.md)
- Status: [docs/ETAT-DES-FONCTIONS.md](docs/ETAT-DES-FONCTIONS.md)
- Credits and licences: [CREDITS.md](CREDITS.md)
