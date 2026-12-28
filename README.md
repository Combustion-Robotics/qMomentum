<p align="center">
  <img src="assets/img/firmware/mntm.png" alt="qMomentum" width="96" height="96">
</p>

<p align="center">
  <strong>A Flutter companion app for Flipper Zero, with Momentum, Unleashed and official firmware support.</strong>
  <br>
  BLE/USB connection, firmware updates and DFU repair, remote control, archive,
  file manager and a toolbox — one codebase, five platforms.
  <br>
  A fork of <a href="https://github.com/DarkFlippers/qUnleashed">qUnleashed</a>.
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FCombustion-Robotics%2FqMomentum%2Fmain%2Fpubspec.yaml&query=%24.version&label=version&color=4C8DFF">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Multiplatform-02569B?logo=flutter&logoColor=white">
  <img alt="Dart" src="https://img.shields.io/badge/dynamic/yaml?url=https%3A%2F%2Fraw.githubusercontent.com%2FCombustion-Robotics%2FqMomentum%2Fmain%2Fpubspec.yaml&query=%24.environment.sdk&label=Dart%20SDK&color=0175C2&logo=dart">
  <img alt="Platforms" src="https://img.shields.io/badge/platform-Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Windows%20%7C%20Linux-blue">
  <img alt="License" src="https://img.shields.io/github/license/Combustion-Robotics/qMomentum">
</p>

`qMomentum` is a fork of **[qUnleashed](https://github.com/DarkFlippers/qUnleashed)** by **[DarkFlippers](https://github.com/DarkFlippers)** that adds **[Momentum firmware](https://github.com/Next-Flip/Momentum-Firmware)**:

- **Install and update Momentum** from the firmware card, release and dev channels, with changelogs.
- **A Momentum theme**, dark with the purple of its logo, which the app switches to when a Flipper running Momentum connects.
- **Momentum as an SDK source** for building apps on a computer.

Everything else comes from qUnleashed. qMomentum has its own name, app ID, icon and files folder (`Documents/qMomentum`), so both can be installed side by side. It is not made, endorsed or supported by the qUnleashed or DarkFlippers projects.

This fork has no published releases yet. Every pull request builds an Android test APK, attached to its "Android test APK" run in the Actions tab. Or build it from source for Android, Windows or Linux:

```bash
git clone --recurse-submodules https://github.com/Combustion-Robotics/qMomentum.git
cd qMomentum
.github/scripts/stub_firebase_config.sh
flutter run
```

The stub stands in for the Firebase configuration, so a build made this way gets no push notifications. iOS and macOS builds also need a `GoogleService-Info.plist` of your own in `ios/Runner` or `macos/Runner`.

## Supported systems

| | |
|---|---|
| Android | 10 (API 29) or later |
| iOS | 15.0 or later |
| macOS | 12.0 or later |
| Windows | 10 or later, 64-bit |
| Linux | x64 or arm64; GLib 2.72 and glibc 2.35 or later — Ubuntu 22.04, Debian 12, Mint 21 (which is x64 only) and anything newer |

The Linux build links against the system's GTK 3 and GLib rather than bundling
them, so the versions above are a hard floor: an older system cannot start the
binary at all. The release is built on the oldest of them, and CI refuses a
build that would need anything newer —
[`check_linux_abi.sh`](.github/scripts/check_linux_abi.sh) is where the floor is
enforced, and `check_linux_abi.sh --print-floor` prints it.

The Windows figure is Flutter's own requirement for running a Flutter desktop
app; the other three are this project's build configuration.

### Installing on Linux

Each release has four Linux downloads per architecture, `x64` or `arm64`:

| | |
|---|---|
| Ubuntu, Debian, Mint | `sudo apt install ./qmomentum_<version>_linux_x64.deb` |
| Fedora | `sudo dnf install ./qmomentum_<version>_linux_x64.rpm` |
| openSUSE | `sudo zypper install --allow-unsigned-rpm ./qmomentum_<version>_linux_x64.rpm` |
| Arch | `sudo pacman -U ./qmomentum_<version>_linux_x64.pkg.tar.zst` |
| Anything else | `chmod +x qmomentum_<version>_linux_x64.AppImage`, then run it |

The .deb, the .rpm and the Arch package add qMomentum to the app menu with
its icon, pull in what it needs, and let you open a Flipper Zero over USB
without joining a group. On Arch, Bluetooth also needs its service running:
`sudo systemctl enable --now bluetooth`.

The AppImage installs nothing: it needs no root, and for USB your user has to
be in the group that owns serial ports - `dialout` on most distributions,
`uucp` on Arch. That group does not cover a Flipper in DFU mode, so firmware
repair from an AppImage needs root.

To update, install the newer download the same way. On an ARM computer, take
the `arm64` files.

## Features

qMomentum keeps the familiar companion-app workflows from the original Flipper Android App and extends them for custom firmware: USB support on mobile **and** desktop, firmware repair from DFU mode, phone GPS/internet sharing, a stronger local archive and a bigger toolbox.

### Connection

- **BLE and USB on every platform that allows it.** qMomentum connects to Flipper Zero over BLE on all supported platforms, and over a USB serial cable on **Android, Windows, macOS and Linux** (iOS is BLE-only — Apple does not expose USB serial to apps). Both transports drive the same app surface: device info, archive sync, file manager, apps, remote control and CLI.
- **Multiple devices.** The app remembers known Flippers, keeps warm sessions for them, switches between devices instantly and reconnects automatically (a plugged-in USB device takes priority over the last BLE one).
- **Reliable background link.** On Android a foreground service keeps the BLE connection alive while the app is in the background.

### Firmware

- **Updater.** Release/dev channel tracking with changelogs, downloads and in-app install, including Unleashed variants (base, extra apps, compact). Momentum and official firmware channels work the same way.
- **Repair from DFU mode.** If the firmware is broken, qMomentum can fully re-flash the device over USB in DFU/recovery mode — core firmware, radio stack and FUS handling — mirroring qFlipper's Full Repair flow.
- **Release notifications.** Optional push notifications for new Unleashed and official firmware releases, with a separate opt-in for dev-channel builds. Momentum releases are not covered: the notifications come from qUnleashed's server.

### Device

- **Device info.** Connected Flipper status expanded with firmware version and build date, battery details, internal/external storage state and a raw device-details sheet.
- **GPS and internet sharing.** On firmware builds with the RPC GPS/network extension, the app feeds the phone's location to Flipper apps and proxies network connections from the Flipper through the phone's internet, with live TX/RX traffic stats on the device card.
- **Remote desktop.** Live screen streaming and button control, physical-keyboard input on desktop, screenshot export and GIF recording of the Flipper screen.
- **Command line.** A full CLI terminal session on the device (USB; not available on iOS).

### Archive

- **Local-first per-device archive** with synced, remote-only, local-only and deleted states, favorites, restore actions and local/remote deletion.
- **Categories.** Sub-GHz, Wardriving (including autosaves), RFID 125, NFC, Infrared, iButton, Bad USB and JavaScript files.
- **Launch from the app.** Saved keys can be emulated/launched on the connected Flipper straight from the archive — NFC, RFID and iButton via RPC emulation, Sub-GHz, Infrared, Bad USB and JavaScript via the matching Flipper app.
- **Editing and sharing.** Built-in text editor with Flipper file-format syntax highlighting, plus sharing of remote files.
- **File Manager.** Browse both `/ext` and `/int`, hidden-file visibility, folder creation, rename, delete, download, upload and direct text editing.

### Apps

- **Apps catalog.** Search, categories, sorting, app details and screenshots on top of the official catalog, with install, update and delete actions and detection of already-installed and preinstalled apps.

### Tools

- **Phone Finder** (Android). Lost your phone? The Flipper makes it ring and shows how close it is over Bluetooth. Turn it on and install its Flipper app in Settings > Phone Finder.
- **Pixel Draw.** A pixel-art editor for the Flipper screen: project manager, multi-frame animations, dolphin animation import and live preview directly on the device display.
- **Extract MIFARE Keys.** MIFARE Classic Mfkey32 key recovery from device nonces, computed natively on the phone.
- **Remotes Library.** Official infrared remote source plus the public `Lucaslhm/Flipper-IRDB` repository: browse by brand/category, search the whole library, preview and edit `.ir` files, save remotes into the local archive or send them straight to `/ext/infrared`.
- **Pulse Plotter.** Visualize raw Sub-GHz/Infrared/RFID pulse captures with zooming, histograms and slicing helpers — open captures right from the archive.
- **Saved Locations.** Parses synced archive files for latitude/longitude metadata, shows them as pins on an interactive map with the current phone position, distance, bearing and walking time, and links each pin back to the saved Flipper file.

## Translations

The translations come from qUnleashed's Crowdin project, which this fork is not connected to. Edit `translations/app_*.arb` here directly.

[`docs/translating.md`](docs/translating.md) covers placeholders, plural forms and the terms that stay in Latin script.

### Writing strings

- Keep product names untranslated: **qMomentum**, **Flipper**, **Flipper Zero**, and protocol names such as Sub-GHz, NFC, RFID, iButton.
- After adding or removing a key, or changing its placeholders, run `dart run tool/app_text.dart` and commit the file it writes, or `app_text_test` fails. It is the list of the app's own texts, which a screen recording shows while everything else is masked.
- A number placeholder (`int`, `num`, `double`) puts its message on that list, whatever the number is. One that says something about the user or a tag - a card number, a counter, a coordinate - has to be a `String`, which keeps the message masked.
- Give every new key an `@key` description saying where it appears and, for a bare word, whether it is a verb or a noun. Translators see only the string and that description.
- Name placeholders for what they hold (`{fileName}`, not `{arg0}`); the name is shown to translators.
- Say **tag** for the NFC or RFID object a Flipper or a reader works with: it can be a card, a key fob or a sticker. **Card** is the SD card, or a UI card in an `@key` description. Keys that say Card, such as `rkwReadCard`, keep their names: renaming one deletes its translations in Crowdin.
- A key named `androidWidget*` **also becomes an Android string resource**: `androidWidgetErrorBusy` becomes `@string/widget_error_busy`, written at build time by `tool/widget_strings.dart` for the home-screen widget. Its text is drawn by the launcher and by a broadcast receiver with no Flutter engine guaranteed to be running, so it cannot come from `L10n`. No other ARB key becomes a resource, and `widget_strings_guard_test` holds the two sides together.

## Support ApertureFox projects
<p align="left">
  <a href="https://boosty.to/apfxtech/donate">
    <img src="https://img.shields.io/badge/Boosty-Support-F15F2C?style=for-the-badge&logo=boosty&logoColor=white" alt="Boosty"/>
  </a>
  <a href="https://yoomoney.ru/fundraise/1IV33POM6H4.260711">
    <img src="https://img.shields.io/badge/YooMoney-RU%20only-8B3FFD?style=for-the-badge&logo=yoomoney&logoColor=white" alt="YooMoney"/>
  </a>
</p>
GRAM (TON): UQAntlM9gsL92ODiNxNbH4SPpfL5OpYm2gbbuNYZuE9vDEYK

## Screenshots

<p align="center">
  <img src="screenshots/1_home.png" alt="Home screen" width="24%">
  <img src="screenshots/2_home.png" alt="Home screen with menu" width="24%">
  <img src="screenshots/3_connection.png" alt="Connection screen" width="24%">
  <img src="screenshots/4_install.png" alt="Firmware install screen" width="24%">
</p>
<p align="center">
  <img src="screenshots/5_run_installed.png" alt="Installed firmware screen" width="24%">
  <img src="screenshots/6_remoute.png" alt="Remote control screen" width="24%">
  <img src="screenshots/7_archive.png" alt="Archive screen" width="24%">
  <img src="screenshots/8_category.png" alt="Archive category screen" width="24%">
</p>
<p align="center">
  <img src="screenshots/9_filemanager.png" alt="File manager screen" width="24%">
  <img src="screenshots/10_fileselect.png" alt="File select screen" width="24%">
  <img src="screenshots/11_editor.png" alt="Text editor screen" width="24%">
  <img src="screenshots/12_appcatalog.png" alt="Apps catalog screen" width="24%">
</p>
<p align="center">
  <img src="screenshots/13_appinstall.png" alt="App install screen" width="24%">
  <img src="screenshots/14_tools.png" alt="Tools screen" width="24%">
  <img src="screenshots/15_tools_map.png" alt="FlipperMap pins screen" width="24%">
  <img src="screenshots/16_tools_map.png" alt="FlipperMap details screen" width="24%">
</p>
<p align="center">
  <img src="screenshots/17_tools_cli.png" alt="CLI tool screen" width="24%">
  <img src="screenshots/18_tools_mfkey.png" alt="Mfkey32 tool screen" width="24%">
  <img src="screenshots/19_tools_irlib.png" alt="Infrared library screen" width="24%">
  <img src="screenshots/20_tools_irdb.png" alt="IRDB browser screen" width="24%">
</p>
<p align="center">
  <img src="screenshots/21_tools_draw.png" alt="IRDB browser screen" width="24%">
  <img src="screenshots/22_tools_draw.png" alt="IRDB browser screen" width="24%">
</p>