# Building and contributing

The code, its names and its comments are in French. Issues and pull requests are welcome in English or French.

## What you need

- A Mac with Apple silicon, macOS 27, Xcode 27.
- Rust, to build YARA-X once.

## Build

1. Clone [YARA-X](https://github.com/VirusTotal/yara-x) and check out commit `02a0ddd` (version 1.20.0).
2. Build the library. It is 85 MB, so it is not in this repository:

   ```
   YARA_X=~/path/to/yara-x Outils/construire-yara-x.sh
   ```

3. Open `Vigyl.xcodeproj` and set your own team in Signing & Capabilities, for the three targets.

The **Developer** tab only shows on the Mac that signed the running copy, so you see it in your own build. It holds the measurements that check each sensor.

## What will not work with your own signature

Two parts need permissions that Apple gives to a developer account:

- **Narc**, the network extension: needs the Network Extension capability.
- **Veille**, the Endpoint Security extension: needs an entitlement that Apple grants on request.

Without them, remove these two targets from the app. Everything else builds and runs. Network and wallet blocking are then off, and the app says so.

## Where things are

| Folder | |
|---|---|
| `Vigyl/Capteurs` | The sensors |
| `Vigyl/Noyau` | Log, measures, processes, cleanup rules |
| `Vigyl/Interface` | SwiftUI views |
| `Vigyl/Assistant` | The assistant and its providers |
| `Narc` | Network system extension |
| `Veille` | Endpoint Security system extension |

## Rules of the project

- Never tell the user that the Mac is safe or protected. Say what was looked at.
- A sensor that cannot read something says so. It never shows zero.
- The content of the clipboard is never written, in any log.
- The AI explains. It never decides, deletes, blocks or unblocks.
- Nothing is removed that was not shown first, and it goes to the Trash.
- Every text exists in French and in English.
