# Device reports

This folder receives boot-log captures pulled from the phone by
`tools/device/boot-log-kit/run-pc.sh`.

Each run gets its own folder, `reports/device/<RUN_ID>/`, containing:

- `pre/` and `post/`: logs captured before the reboot to system and after the
  phone returns, with `inventory.txt` in each phase;
- `pre.done`, `post.done`, `arm.log`, `post.log`: markers and driver logs;
- `MANIFEST.md`: date, device state, file sizes and SHA-256 values;
- `SHA256SUMS`: hashes for every file in the run folder.

See [`docs/BOOT-LOG-KIT.md`](../../docs/BOOT-LOG-KIT.md) for the procedure.
