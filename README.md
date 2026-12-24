


# PodsBar

AirPods battery, right in your Mac’s menu bar.

[Download](https://github.com/musaAmir/podsbar/releases/latest) · [Website](https://musaamir.github.io/podsbar/)

<img src="docs/menubar.png" alt="PodsBar in the macOS menu bar" width="420">

<img src="docs/popover.png" alt="The PodsBar popover: left, right, and case battery tiles, menu bar display options, and settings" width="292">

Free and open source. Requires macOS 14+. Supports Apple silicon and Intel.


See it in action:


https://github.com/user-attachments/assets/190ce860-288c-4ac8-a680-6fd76d6d9c2b



## Install

Open the [DMG](https://github.com/musaAmir/podsbar/releases/download/v1.4.1/PodsBar-1.4.1-Installer.dmg) and drag **PodsBar.app** into **Applications**. Eject the disk image, then open PodsBar from Applications to see your battery levels in the menu bar.

Connect your AirPods to see a battery card for four seconds. The card closes automatically and keeps keyboard focus in your current app.

Turn on **Notify at 20% and 10%** in the popover to get a notification before your AirPods run out.

Already on 1.1.0 or later? Choose **Check for Updates…** in the popover to update in place.

## Build

Requires Xcode with Swift 6 or newer.

```sh
swift test
./build.sh
```

[Release guide](docs/updates.md) · [Performance notes](docs/performance.md) · [MIT license](LICENSE)
