# IP Bar

[简体中文](README.zh-CN.md)

[**Download IP Bar 1.0 for Mac (.dmg)**](https://github.com/soqt/ip-bar/releases/download/v1.0/IP-Bar-1.0-universal.dmg) · macOS 14+ · Apple silicon and Intel

IP Bar shows your public IP address, country or region flag, and approximate city in the macOS menu bar. It runs without a Dock icon.

**Example**　🇺🇸 192.0.2.12 · Los Angeles

Click the address to copy it, refresh the lookup, or inspect the network behind it. Hover for a quick summary. IP Bar checks again when your Mac wakes, when the network changes, and about every five minutes.

## Install the DMG

Open the disk image, drag **IP Bar** into **Applications**, then eject the image and launch the app from Applications. No developer tools are required.

Version 1.0 has an ad hoc signature and has not been notarized by Apple. macOS may block the first launch. Check the [release notes and SHA-256](https://github.com/soqt/ip-bar/releases/tag/v1.0) and review [Apple’s guidance](https://support.apple.com/en-us/102445) before opening it.

## Build from source

You need macOS 14 or later and a Swift 6 toolchain. Quit any running copy before updating.

```sh
git clone https://github.com/soqt/ip-bar.git
cd ip-bar
./build.sh "$HOME/Applications"
open "$HOME/Applications/IP Bar.app"
```

The build script signs the app locally. Running `./build.sh` without a destination writes to `.build/IP Bar.app`. Use a local destination outside cloud-synced folders to avoid extra Finder metadata.

## Menu controls

- **Language** follows your preferred supported language on first launch. Choose **Language → English** or **语言 → 简体中文** to switch immediately. The app remembers your selection.
- **Open at Login** starts IP Bar when you sign in. Quitting the app leaves that setting unchanged.
- **Refresh Now** checks your public IP again. With a VPN or split tunnel, the displayed city belongs to the exit seen by the lookup service.

## Read the indicators

The menu lists the autonomous system number (ASN), network type, ISP, organization, domain, and regional registry when available. Click a detail to copy its value.

| Indicator | Meaning |
| --- | --- |
| 🔴 Red | A data center, VPN, proxy, or Tor exit was detected in that row. |
| 🟢 Green | A mobile or ISP network, or no match for the check in that row. |
| 🟠 Orange | Hosting inferred from the ASN. |
| ⚪ Gray | Pending, unavailable, or another network category. |

These indicators describe network classifications. A missing data center match does not establish that an IP is residential. The proxy check cannot tell whether a proxy is running on your Mac.

## Optional ASN traffic

To show the seven-day **Human / Bot** split below the ASN, install Node.js and Wrangler, sign in with a Cloudflare account that can read Radar, then build with the integration enabled.

```sh
IPBAR_RADAR=1 ./build.sh "$HOME/Applications"
```

The helper uses the local Wrangler session to request [Cloudflare Radar](https://developers.cloudflare.com/api/radar/http/methods/summary/) statistics for the ASN. The percentages cover HTTP requests across that whole network. Results are cached in memory for one hour. The app stores the local tool paths in the build and includes no account credentials. Rebuild if those paths change. Standard builds skip this integration.

## Privacy and data sources

IP Bar requests your public address and location from [ipwho.is](https://ipwhois.io/documentation), with ipinfo.io and api64.ipify.org as fallbacks. It also requests classifications from [IPQuery](https://ipquery.io/developers/fields/) and uses them only when the addresses match. Each service sees the IP used to reach it. IP Bar does not request Location Services access or save a history of your IPs.

## Verify a build

Run `swift test` for offline tests. The following live checks require a graphical macOS session and print your public IP and menu details before exiting. Redact the output before sharing it.

```sh
"$HOME/Applications/IP Bar.app/Contents/MacOS/IPBar" --check -IPBarLanguage en
"$HOME/Applications/IP Bar.app/Contents/MacOS/IPBar" --check -IPBarLanguage zh-Hans
```
