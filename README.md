<p align="center">
  <img src="images/icon.png" width="128" alt="Vigyl icon, a blue eye">
</p>

<h1 align="center">Vigyl</h1>

<p align="center">
  A free, open source security and activity monitor for macOS.<br>
  It watches what happens on your Mac, and explains it in plain words.
</p>

<p align="center">
  <a href="../../releases">Download</a> ·
  <a href="#what-it-does">What it does</a> ·
  <a href="#the-assistant">The assistant</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="README.fr.md">Français</a>
</p>

<p align="center">
  <img src="images/overview.png" width="900" alt="Vigyl overview: what waits for a decision, then memory, smoothness, disk and network with who uses the most, and the state of each sensor">
</p>

## Why Vigyl is different

macOS runs hundreds of programs you never opened. Their names say nothing: `mds_stores`, `trustd`, `WindowServer`. Most security tools show you that list, or ask you to click Allow or Deny. You need to know macOS already to answer.

Vigyl starts from the other end. **It tells you what the thing is, where it comes from, who signed it, and whether you have anything to do.** If you know nothing about macOS, you can still understand what is happening on your Mac.

- **It explains.** Right click a program, a file or a connection and choose Explain.
- **It does not interrupt you with questions.** No Allow or Deny window. It writes down what it sees, and warns you when something looks serious.
- **You decide.** It cuts an app from the internet when you say so. There is one exception, for crypto wallets, described below.
- **It never says "your Mac is safe".** It says what it looked at. A sensor that cannot see is shown as blind, never as green.

## The assistant

<p align="center">
  <img src="images/assistant.png" width="900" alt="Vigyl assistant answering the question: what is mds_stores, is it a virus?">
</p>

Ask a question in your own words, or right click a line and choose Explain. Something new appeared on your Mac and you do not know what it is? Ask.

Each answer says where it comes from:

- **Measured by Vigyl**: a fact read on your Mac (signature, location, parent program, network use).
- **Said by a model, not measured**: the explanation written by the AI.

The assistant is off until you connect a model. You can use a local one with **Ollama** or **LM Studio**, so nothing leaves your Mac, or your own key for ChatGPT, Claude, Gemini, Grok, Mistral or Groq. Nothing is sent without a click. When you attach a file, keys and passwords are masked, and you can read the exact text before it goes. The AI cannot delete, block or unblock anything.

## What it does

### Network: who talks to the internet

<p align="center">
  <img src="images/network.png" width="820" alt="List of the apps that use the network, with their rate and a switch to block each one">
</p>

Every outgoing connection, by app and by destination, with its rate. One switch cuts an app off. Vigyl tells you when an app talks for the first time.

### Virus Scan

<p align="center">
  <img src="images/virus-scan.png" width="820" alt="Virus Scan page: a drop zone, then each download with what every check says about it">
</p>

Each program or archive you download is checked on its own, and you can drop any file to check it. On your Mac, Apple's own XProtect rules read programs, with the YARA-X engine. With your own free keys, its fingerprint (SHA-256) is looked up on VirusTotal and MalwareBazaar. The file itself never leaves your Mac. Each line also says which app brought the file, and from which site.

"No one recognizes it" is a measurement, not a promise that the file is safe. Vigyl says so.

### Security

<p align="center">
  <img src="images/security.png" width="820" alt="Security page: four tiles, Defenses, Startup, Auto-run and App identities">
</p>

- **Defenses**: FileVault, SIP, Gatekeeper, firewall, updates, what each one is for, and who can get into this Mac.
- **Startup**: what launches on its own, agents, daemons, login items, cron, shell profiles. Disable and restore.
- **Auto-run**: `mcp.json`, npm scripts, git hooks, files that can run something when you open a project.
- **App identities**: two apps that carry the same identifier without coming from the same publisher.

### Alerts

<p align="center">
  <img src="images/alerts.png" width="820" alt="Alerts page: what waits for an answer, with an It was me button on each line">
</p>

What changed on your Mac over the last 30 days. Red is dangerous, orange is a change: was it you? One click answers. Every line of the log carries the fingerprint of the one before, so a changed line shows.

### Clipboard: the fake "paste this in Terminal" pages

<p align="center">
  <img src="images/alert.png" width="380" alt="Alert: suspicious command copied, with the hidden command shown">
</p>

A common attack today, called ClickFix, is a web page that asks you to copy a command and paste it into Terminal "to prove you are human". Vigyl recognizes the shape of these commands **when you copy, before you paste**. The menu bar eye turns red. What you copy is never written to disk.

### Crypto Guard (experimental)

<p align="center">
  <img src="images/crypto.png" width="820" alt="Crypto Guard: the wallet app, the browser extension and the copied address, with the state of each">
</p>

Vigyl remembers who signs each wallet app. If the signature changes, which is how thieves replace a wallet with a copy, it cuts the network of that app and lists what to do, step by step. This is the only app it cuts on its own, and only you can lift it. It needs the network extension to be on. It also checks wallet extensions in your browsers, and when an address you copied is replaced by another one, it empties the clipboard and warns you. It never opens your vault, and never asks for your recovery phrase.

### Menu bar

<p align="center">
  <img src="images/widgets.png" width="820" alt="Menu bar items and their panels: CPU, memory, network">
</p>

CPU, GPU, memory, disk, network, battery and more, in the menu bar. Click one to see which apps use it, and quit an app that is stuck. Choose the items, their order, colors and spacing.

It also shows the battery of your AirPods, mouse, keyboard, iPhone, iPad and Apple Watch, and keeps the menu bar icons you do not need under the eye.

### Cleanup

<p align="center">
  <img src="images/cleanup.png" width="820" alt="Cleanup page: tabs and a search field, the disk, four totals by verdict, then what each part weighs">
</p>

Find what you no longer use: leftovers from apps you removed, folders no app claims, caches, what your projects can rebuild, exact duplicates, large files and apps you have not opened in a while, simulators. Each line says how long it has been unused and what Vigyl concludes: safe to delete, rebuilds itself, look first, or in use now. You check what goes, and it goes to the Trash. Apps are sorted by how long you have not opened them, and you can uninstall several at once with what they left behind. Folders of wallets, keys and passwords are never offered.

<p align="center">
  <img src="images/space.png" width="820" alt="A chart of the free space over a week, then what was written each day, largest first">
</p>

**Disk history** shows everything that was added to your Mac, day by day, with the time and the size, and tells you if it is still there or deleted since. A chart follows your free space. Vigyl can notify you when you lose more than 10, 20 or 50 GB in one day.

For developers, one place for old Xcode builds, archives replaced by a newer build, system files copied from your devices, and simulators that can no longer start.

Not sure about a big folder? Click **What is this?** Vigyl shows what it knows about it, and you can ask the AI if you can delete it.

### And also

| | |
|---|---|
| **Remote access** | Open sessions, remote access ports, new accounts and administrators. |
| **Performance** | Why the Mac is slow: processor, memory pressure, heat, and which app is responsible. Also every program that runs, and which one started it. |
| **Freeze the scene** | You think something got in? Vigyl keeps a disk snapshot and a case file of that moment. |

## Endpoint Security, granted by Apple

macOS gives its real time security events only to apps that Apple has authorized. **Apple granted this entitlement (`com.apple.developer.endpoint-security.client`) to Vigyl in December 2026**, on request.

The extension that uses it is included, and still being tested: today, the sensors above do not depend on it. It only receives notifications. It never blocks a program. This entitlement is a technical permission, not a review or an endorsement of Vigyl by Apple.

## Install

**You need** macOS 27 or later, on a Mac with Apple silicon.

1. Download `Vigyl-….dmg` from the [latest release](../../releases/latest).
2. Open the DMG, drag **Vigyl** onto **Applications**, then open it from there.
3. For the Network section, macOS asks you to allow the network extension in System Settings.

Vigyl is signed with a Developer ID and notarized by Apple. It is in English and French. When a new version is out, it offers it: right click on the eye, then Update.

**This is an early version.** It has been used every day on its author's Mac, and on few others so far. If something looks wrong, open Feedback, next to Settings, to report it privately, or [open an issue](../../issues/new/choose).

## Privacy

- No account, no telemetry, no server.
- The log, the settings and the quarantine stay on your Mac.
- Vigyl uses the internet for four things. The online AI you connect and the fingerprint lookups are off until you set them up. Once a day it asks GitHub for the number of the latest version, and sends nothing else. You can turn that off in Settings. And when you report a problem or suggest an idea from Vigyl, it goes through Apple's iCloud. Reports are private: only you and the developer can read them. The technical log that comes with a report leaves out your name, your files and the sites your apps talk to, and a switch leaves it out completely. Ideas are public. If you never open that page, Vigyl never contacts iCloud.
- API keys are kept in the macOS Keychain.
- Vigyl never asks for your password. A window that does so in its name is not Vigyl. When you uninstall an app that belongs to the system, the Finder asks for it, in its own name, and Vigyl never sees it.

## Limits

- Vigyl is not an antivirus, and it does not replace the protections of macOS.
- A program that already has full control of the Mac can blind any security tool, this one included.
- An explanation written by an AI can be wrong. That is why it is labeled.

## Similar apps

If you use or look for one of these, Vigyl covers a part of what they do, in one app: [LuLu](https://github.com/objective-see/LuLu) or Little Snitch for connections, [Stats](https://github.com/exelban/stats) or iStat Menus for the menu bar, [Pearcleaner](https://github.com/alienator88/Pearcleaner) or CleanMyMac for cleanup. Each of them goes further in its own field. Vigyl is not affiliated with any of them.

## Build it yourself

Swift, SwiftUI, Xcode 27. See [CONTRIBUTING.md](CONTRIBUTING.md). The code and its comments are in French.

## Security

Found a weakness? Please read [SECURITY.md](SECURITY.md) before opening an issue.

## Other apps by the same developer

[Remote Desktop](https://apps.apple.com/app/id6825457720) · [NabuKey](https://apps.apple.com/app/id6807318805) · [Silim](https://apps.apple.com/app/id6804481963) · [Plasma Ball](https://apps.apple.com/app/id6807157622) · [Calib](https://apps.apple.com/app/id6832501235) · [Synapsdex](https://chromewebstore.google.com/detail/synapsdex/dlbcdaecibhalkjebnjoaklfmakjfoml) · [emmgr.dev](https://emmgr.dev/apps)

## License

[GPL-3.0](LICENSE). Vigyl includes [YARA-X](https://github.com/VirusTotal/yara-x) (BSD 3-Clause). The name Vigyl and its icon are not covered by the license.

<sub>The screenshots show the real app with sample data.</sub>
