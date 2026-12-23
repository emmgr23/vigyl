<p align="center">
  <img src="images/icon.png" width="128" alt="Vigyl icon, a blue eye">
</p>

<h1 align="center">Vigyl</h1>

<p align="center">
  A free, open source security and activity monitor for macOS.<br>
  It watches what happens on your Mac, and explains it in plain words.
</p>

<p align="center">
  <a href="../../releases/latest">Download</a> ·
  <a href="#what-it-does">What it does</a> ·
  <a href="#the-assistant">The assistant</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="README.fr.md">Français</a>
</p>

<p align="center">
  <img src="images/overview.png" width="900" alt="Vigyl overview: what waits for a decision, memory, processor, network flows and the state of each sensor">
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

### Clipboard: the fake "paste this in Terminal" pages

<p align="center">
  <img src="images/alert.png" width="380" alt="Alert: suspicious command copied, with the hidden command shown">
</p>

A common attack today, called ClickFix, is a web page that asks you to copy a command and paste it into Terminal "to prove you are human". Vigyl recognizes the shape of these commands **when you copy, before you paste**. The menu bar eye turns red. What you copy is never written to disk.

### Crypto wallets

<p align="center">
  <img src="images/crypto.png" width="820" alt="A wallet app whose signature changed: Vigyl cut its network and lists what to do">
</p>

Vigyl remembers who signs each wallet app. If the signature changes, which is how thieves replace a wallet with a copy, it cuts the network of that app and lists what to do, step by step. This is the only automatic block, and only you can lift it. It needs the network extension to be on. It also checks wallet extensions in your browsers, and warns you when a copied address is replaced by another one. It never reads your vault or your recovery phrase.

### Menu bar

<p align="center">
  <img src="images/widgets.png" width="820" alt="Menu bar items and their panels: CPU, memory, network">
</p>

CPU, GPU, memory, disk, network, battery and more, in the menu bar. Click one to see which apps use it, and quit an app that is stuck. Choose the items, their order, colors and spacing.

### Cleanup

<p align="center">
  <img src="images/cleanup.png" width="440" alt="Cleanup window: leftovers from removed apps, caches, developer files, with checkboxes">
</p>

Leftovers from apps you removed, caches, old logs, developer files, forgotten installers. You see everything before, you check what goes, and it goes to the Trash. Folders of wallets, keys and passwords are never offered.

### And also

| | |
|---|---|
| **Files** | Each new download gets a fingerprint (SHA-256), looked up on VirusTotal and MalwareBazaar with your own keys. The file itself never leaves your Mac. |
| **Startup** | What launches on its own: agents, daemons, login items, cron, shell profiles. Disable and restore. |
| **Auto-run files** | `mcp.json`, npm scripts, git hooks: files that can run something when you open a project. |
| **Apple's rules** | Apple's own XProtect rules, applied to programs by the YARA-X engine. |
| **Remote access** | Open sessions, remote access ports, new accounts and administrators. |
| **Defenses** | FileVault, SIP, Gatekeeper, firewall, updates, and what each one is for. |
| **Performance** | Why the Mac is slow: processor, memory pressure, heat, and which app is responsible. |
| **Programs** | Everything that runs, and which program started it. |
| **Logbook** | A timeline of what happened. Each line carries the fingerprint of the one before, so a changed line shows. |
| **Freeze the scene** | You think something got in? Vigyl keeps a disk snapshot and a case file of that moment. |

## Endpoint Security, granted by Apple

macOS gives its real time security events only to apps that Apple has authorized. **Apple granted this entitlement (`com.apple.developer.endpoint-security.client`) to Vigyl in December 2026**, on request.

The extension that uses it is included, and still being tested: today, the sensors above do not depend on it. It only receives notifications. It never blocks a program. This entitlement is a technical permission, not a review or an endorsement of Vigyl by Apple.

## Install

**You need** macOS 27 or later, on a Mac with Apple silicon.

1. Download the latest version from [Releases](../../releases/latest).
2. Move **Vigyl** to your **Applications** folder and open it.
3. For the Network section, macOS asks you to allow the network extension in System Settings.

Vigyl is signed with a Developer ID and notarized by Apple. It is in English and French.

**This is an early version.** It has been used every day on its author's Mac, and on few others so far. If something looks wrong, [open an issue](../../issues/new/choose).

## Privacy

- No account, no telemetry, no server.
- The log, the settings and the quarantine stay on your Mac.
- Vigyl uses the internet for two things, both off until you set them up: the online AI you connect, and the fingerprint lookups.
- API keys are kept in the macOS Keychain.
- Vigyl never asks for your password. A window that does so in its name is not Vigyl.

## Limits

- Vigyl is not an antivirus, and it does not replace the protections of macOS.
- A program that already has full control of the Mac can blind any security tool, this one included.
- An explanation written by an AI can be wrong. That is why it is labeled.

## Build it yourself

Swift, SwiftUI, Xcode 27. See [CONTRIBUTING.md](CONTRIBUTING.md). The code and its comments are in French.

## Security

Found a weakness? Please read [SECURITY.md](SECURITY.md) before opening an issue.

## Other apps by the same developer

[Remote Desktop](https://apps.apple.com/app/id6825457720) · [NabuKey](https://apps.apple.com/app/id6807318805) · [Silim](https://apps.apple.com/app/id6804481963) · [Plasma Ball](https://apps.apple.com/app/id6807157622) · [Calib](https://apps.apple.com/app/id6832501235) · [Synapsdex](https://chromewebstore.google.com/detail/synapsdex/dlbcdaecibhalkjebnjoaklfmakjfoml) · [emmgr.dev](https://emmgr.dev/apps)

## License

[GPL-3.0](LICENSE). Vigyl includes [YARA-X](https://github.com/VirusTotal/yara-x) (BSD 3-Clause). The name Vigyl and its icon are not covered by the license.

<sub>The screenshots show the real app with sample data.</sub>
