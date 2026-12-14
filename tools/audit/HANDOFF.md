# Handoff to the ci/ and assets/ chat

1. Apply `git apply tools/audit/updater-script.patch`. It adds E1003 (boot and dtbo exist and are at least 64 MiB and 8 MiB, before any write) and E1004 (super read-back against images.sha256, before boot and dtbo).
2. Keep the 48 MiB margin in `ci/build12.sh`: `--group group_basic:$TARGET` and the cut to `TARGET = BUDGET - 48 MiB`. Never ship a 9 432 989 696 byte image: 0 byte free is the phone that blocked.
3. After every build, the workflow runs `tools/release/update-docs.sh`, which writes the zip size and SHA256 in `docs/ZIP.txt` and `docs/DOWNLOAD.md`. That is the only record: `tools/release/verify-zip.sh` reads `docs/ZIP.txt` before it publishes, and `docs/INSTALL.md`, `docs/TESTING.md` and `docs/INSTALL-FR.md` point there. Never write a size or a hash in a page by hand.
4. Before publishing, run `bash tools/audit/audit-zip.sh --deep <zip>`. It must print `VERDICT: PASS` with 48 MiB free.
