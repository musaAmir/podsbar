# PodsBar disk image

From this directory on macOS, use dmgbuild with a signed, stapled release app.

```sh
dmgbuild -s settings.py -D app=/path/to/PodsBar.app PodsBar PodsBar-Installer.dmg
```

Sign and notarize the resulting disk image separately. Staple and validate its
ticket before computing the release SHA-256 checksum.

To change the artwork, edit background.html and capture the 660 × 420 viewport
in Chrome at 1× and 2× as background.png and background@2x.png. Keep the two
icon centers in settings.py aligned with the artwork. Check the Applications
symlink and both signatures on a read-only mount before publishing.
