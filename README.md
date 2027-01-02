<p align="center">
  <img src="images/icon.png" width="96" alt="Vigyl icon, a blue eye">
</p>

<h1 align="center">Vigyl</h1>

<p align="center">
  A free, open source security and activity monitor for macOS.<br>
  It watches what happens on your Mac, and explains it in plain words.
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download</b></a> ·
  <a href="#install">Install</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="README.fr.md">Français</a>
</p>

https://github.com/user-attachments/assets/73bb8f3e-cbbc-4903-a12d-b27233297240

## Everything Vigyl does

<table>
  <tr>
    <td width="33%" valign="top"><a href="#ai-assistant"><b>AI assistant</b></a><br>Ask what a program, a process, a file or a connection is, and what it is for. Get a plain answer.</td>
    <td width="33%" valign="top"><a href="#whats-going-on"><b>What's going on?</b></a><br>Your Mac acts strange. One button checks it and tells you what to do.</td>
    <td width="33%" valign="top"><a href="#network"><b>Network</b></a><br>See which app talks to the internet. Cut it off with one switch.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#virus-scan"><b>Virus Scan</b></a><br>Each program you download is checked. Drop any file to check it.</td>
    <td width="33%" valign="top"><a href="#fake-commands-clickfix"><b>Fake commands</b></a><br>Warns you when you copy a dangerous command, before you paste it.</td>
    <td width="33%" valign="top"><a href="#crypto-guard-experimental"><b>Crypto Guard</b></a><br>Watches your wallet apps, extensions and the addresses you copy.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#alerts"><b>Alerts</b></a><br>What changed on your Mac in 30 days. Was it you? One click.</td>
    <td width="33%" valign="top"><a href="#startup"><b>Startup</b></a><br>What launches on its own. Turn it off, turn it back on.</td>
    <td width="33%" valign="top"><a href="#defenses"><b>Defenses</b></a><br>Nine macOS protections, checked and explained.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#remote-access"><b>Remote access</b></a><br>Who connects to your Mac, and new accounts.</td>
    <td width="33%" valign="top"><a href="#auto-run-files"><b>Auto-run files</b></a><br>Files that can run code when you open a project.</td>
    <td width="33%" valign="top"><a href="#app-identities"><b>App identities</b></a><br>Two apps that carry the same identity, from different makers.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#performance"><b>Performance</b></a><br>Why your Mac is slow, and which app is responsible.</td>
    <td width="33%" valign="top"><a href="#menu-bar-stats"><b>Menu bar stats</b></a><br>CPU, GPU, memory, disk, network, heat, fans and more. Click one to see which app is behind it.</td>
    <td width="33%" valign="top"><a href="#hide-menu-bar-icons"><b>Hide menu bar icons</b></a><br>Too many icons at the top of your screen? Hide the ones you choose, as with Bartender. One click shows them.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#menu-bar-stats"><b>Batteries</b></a><br>AirPods and their case, mouse, keyboard, iPhone, iPad and Apple Watch, in the menu bar.</td>
    <td width="33%" valign="top"><a href="#cleanup"><b>Cleanup</b></a><br>Leftovers, caches, duplicates and large files, to the Trash.</td>
    <td width="33%" valign="top"><a href="#uninstaller"><b>Uninstaller</b></a><br>Remove several apps at once, with what they left behind.</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="#disk-history"><b>Disk history</b></a><br>What took your space, day by day.</td>
    <td width="33%" valign="top"><a href="#for-developers"><b>For developers</b></a><br>Old Xcode builds, archives, simulators and device files.</td>
    <td width="33%" valign="top"><a href="#freeze-the-scene"><b>Freeze the scene</b></a><br>You think something got in? Keep a full picture of your Mac at this moment.</td>
  </tr>
</table>

<p align="center">
  <img src="images/overview.png" width="900" alt="Vigyl overview: what waits for a decision, then memory, smoothness, disk and network with who uses the most, and the state of each sensor">
</p>

## How it is different

macOS runs hundreds of programs you never opened: `mds_stores`, `trustd`, `WindowServer`. Most security tools show you that list, or ask you to click Allow or Deny. You already need to know macOS to answer.

- **It explains.** What the thing is, where it comes from, who signed it, and whether you have anything to do.
- **It does not interrupt you with questions.** No Allow or Deny window. It writes down what it sees, and warns you when something looks serious.
- **You decide.** It cuts an app from the internet when you say so. The one exception is a wallet app whose signature changed.
- **It never says "your Mac is safe".** It says what it looked at. A sensor that cannot see is shown as blind, never as green.

---

# In detail

## AI assistant

<p align="center">
  <img src="images/assistant.png" width="900" alt="Vigyl assistant answering the question: my Mac is slow and I see mds_stores, is it a virus?">
</p>

Your Mac runs hundreds of processes, with names like `mds_stores` or `trustd`. When you see one you do not know, right click it in Vigyl and choose **Explain**. You learn what it is, what it is for, where it comes from, and whether you have anything to do.

It works on almost every line of the app: a process, a connection, a file, a setting, an alert, a folder. You can also write your question in your own words. Every answer says where it comes from:

- **Measured by Vigyl**: a fact read on your Mac, such as the signature, the location, the parent program or the network use. You get this part even without any AI.
- **Said by a model, not measured**: the explanation written by the AI.

**You choose the AI.** A local one with **Ollama** or **LM Studio**, so nothing leaves your Mac. Or your own key for **ChatGPT, Claude, Gemini, Grok, Mistral or Groq**, or any compatible API. Several of them have a free tier. Until you connect one, the AI is off.

**Ask about your Mac.** A general question goes with a short summary: alerts, memory, processor, heat, free space. A question about your disk goes with what Vigyl measured, including the names of the folders and large files. The conversation shows you the disk summary. With a local AI, it stays on your Mac.

**You can drop a file** in the conversation. Keys and passwords it recognizes are masked first, and you can read the exact text before it goes. If the file contains hidden orders for the AI, Vigyl points them out.

**It stays in its place.** Nothing is sent without a click. The AI cannot delete, block or unblock anything. The buttons under an answer come from Vigyl, not from the AI.

### What's going on?

The blue button of the Overview. Vigyl puts together everything it measures, tells you what is wrong in simple words, and gives you the buttons that can help, such as quitting the app that takes all the memory. This works without AI, and you can then ask the AI for more.

## Network

<p align="center">
  <img src="images/network.png" width="820" alt="List of the apps that use the network, with their rate and a switch to block each one">
</p>

Every connection, by app and by destination, with its rate and its total since midnight. Click an app to see the servers it talks to.

- **One switch cuts an app off**, including its helper programs. Vigyl counts what it stopped.
- **First time**: Vigyl tells you when an app talks to the internet for the first time.
- **Search** by app, address or port.

It needs the Vigyl network extension, which macOS asks you to allow once.

## Virus Scan

<p align="center">
  <img src="images/virus-scan.png" width="820" alt="Virus Scan page: a drop zone, then each download with what every check says about it">
</p>

Each program or archive you download is checked on its own. You can also drop any file.

- **On your Mac**: Apple's own XProtect rules, read with the YARA-X engine.
- **Online, if you add your free keys**: its fingerprint (SHA-256) is looked up on **VirusTotal**, which gathers about 70 antivirus engines, and on **MalwareBazaar**. The file itself never leaves your Mac.
- **Where it came from**: which app brought the file, when, and from which site.

"No one recognizes it" is a measurement, not a promise that the file is safe. Vigyl says so.

## Fake commands (ClickFix)

<p align="center">
  <img src="images/alert.png" width="820" alt="Alert: suspicious command copied, with the hidden command shown">
</p>

A common attack today is a web page that asks you to copy a command and paste it into Terminal "to prove you are human". Vigyl recognizes the shape of these commands **when you copy, before you paste**. The eye in the menu bar turns red and shows you the real command. What you copy is never written to disk.

## Crypto Guard (experimental)

<p align="center">
  <img src="images/crypto.png" width="820" alt="Crypto Guard: a wallet app whose signature changed was cut from the network, with what to do step by step">
</p>

- **Your wallet apps.** Vigyl remembers who signs each one. If the signature changes, which is how thieves replace a wallet with a copy, it cuts the network of that app and lists what to do, step by step. It is the only app it cuts on its own, and only you can lift it. It needs the network extension.
- **Your wallet extensions.** It checks the ones in your browsers, and warns you about a fake that imitates a known wallet.
- **The address you copy.** If another address replaces it right after, Vigyl empties the clipboard and warns you.

It never opens your vault, and never asks for your recovery phrase.

No crypto? Turn this page off in **Settings**: it goes away, and Vigyl stops watching wallets and the addresses you copy.

## Alerts

<p align="center">
  <img src="images/alerts.png" width="820" alt="Alerts page: what waits for an answer, with an It was me button on each line">
</p>

What changed on your Mac over the last 30 days. Red is dangerous, orange is a change: was it you? One click answers.

Every line of the log carries the fingerprint of the one before, so a line changed or removed later shows. You choose what notifies you, kind by kind: off, silent, or with sound.

## Security

### Defenses

<p align="center">
  <img src="images/defenses.png" width="820" alt="Defenses: nine checks, from System Integrity Protection to automatic updates">
</p>

System Integrity Protection, FileVault, Gatekeeper, XProtect rules, Apple's firewall, remote session, administrator account, Lockdown Mode, automatic updates. Click one to know what it is for. When one needs your attention, Vigyl opens the right page of System Settings.

### Startup

<p align="center">
  <img src="images/security.png" width="820" alt="Startup: what launches on its own, with a Turn off button on each line">
</p>

Agents, daemons, login items, scheduled tasks, shell profiles and system extensions. Vigyl warns you when a new one appears. You can turn off those of your own session in one click, and restore them. For those that belong to the system, it shows you the steps.

### Auto-run files

Some files run code when you open a project or install a package: `mcp.json`, npm scripts, git settings that run hooks, editor tasks, the settings of AI coding tools. Vigyl finds them, tells you what they launch, and warns you when one changes.

### App identities

macOS ties your permissions to the identifier of an app. Vigyl shows you when two apps carry the same one without coming from the same maker.

### Remote access

Open sessions, remote access that is turned on, new accounts and new administrators. Vigyl tells you when someone connects to your Mac from another machine.

## Performance

<p align="center">
  <img src="images/performance.png" width="820" alt="Performance page: WindowServer, CPU, memory and heat over the last hour">
</p>

Processor, display, memory pressure and heat, with the app responsible.

- **My Mac is lagging now**: one click keeps a picture of that moment, so you can see what was running.
- **Memory**: who holds it, with Quit and Force Quit.
- **Processes**: every program that runs, and which one started it.

## Menu bar stats

<p align="center">
  <img src="images/widgets.png" width="820" alt="Menu bar items and their panels: CPU, memory, network">
</p>

**Fifteen items to choose from**: CPU, GPU, memory, disk, network, temperature, fans, power, battery, accessories, uptime, microphone in use, connections cut today, apps heard for the first time, wallets. Click one to see which apps are behind it, and quit an app that is stuck. You choose the order, the colors, a number or a graph.

**Batteries**: AirPods, each side and the case, mouse, keyboard, iPhone, iPad and Apple Watch.

### Hide menu bar icons

<p align="center">
  <img src="images/menu-bar.png" width="820" alt="Menu Bar page: icons to keep under the eye, then the items to choose">
</p>

If you know Bartender or Ice, this is the same idea. Drag the icon of each app where you want it:

- **Menu bar**: it stays visible.
- **Under the eye**: it is hidden, and waits in the panel of Vigyl's icon, the eye. Click it there to use it, or show all of them for a few seconds.
- **Never**: it stays hidden.

Vigyl uses the switch that macOS has for each app, so it does not need to record your screen. The icons under the eye come back when you quit Vigyl. It needs Full Disk Access, and it does not change the order of the icons: macOS does that, with ⌘ and drag.

## Cleanup

<p align="center">
  <img src="images/cleanup.png" width="820" alt="Cleanup page: tabs and a search field, the disk, four totals by verdict, then what each part weighs">
</p>

Leftovers from apps you removed, folders no app claims, caches, exact duplicates, large files, old installers. Each line says how long it has been unused, and what Vigyl concludes: **safe to delete**, **rebuilds itself**, **look first**, or **in use now**.

You check what goes, and it goes to the Trash. Folders of wallets, keys and passwords are never offered. Not sure? Click **What is this?**

### Uninstaller

<p align="center">
  <img src="images/uninstall.png" width="820" alt="Uninstall tab: apps sorted by how long they have not been opened">
</p>

Your apps, sorted by how long you have not opened them. Remove several at once. Before anything goes, Vigyl shows you what each one left elsewhere.

### Disk history

<p align="center">
  <img src="images/space.png" width="820" alt="A chart of the free space over a week, then what was written each day, largest first">
</p>

Everything that was added to your Mac, day by day, with the time and the size, and whether it is still there. A chart follows your free space. Vigyl can notify you when you lose more than 10, 20 or 50 GB in one day. You can also ask the assistant what took your space and what you can get back.

### For developers

In one place: old Xcode builds, archives replaced by a newer one, system files copied from your devices, simulators that can no longer start, package caches and downloaded AI models.

## Freeze the scene

You think something got in? One button keeps a disk snapshot and writes a case file: programs, startup items, recent files, settings and the last lines of the log, as they were at that moment. You can read it later, or give it to someone who can help.

---

## Install

**You need** macOS 27 or later, on a Mac with Apple silicon.

1. Download `Vigyl-….dmg` from the [latest release](../../releases/latest).
2. Open the DMG, drag **Vigyl** onto **Applications**, then open it from there.
3. For the Network section, macOS asks you to allow the network extension in System Settings.

Vigyl is signed with a Developer ID and notarized by Apple. It is in English and French. When a new version is out, it offers it: right click on the eye, then Update.

**This is an early version.** It has been used every day on its author's Mac, and on few others so far. If something looks wrong, or if you have an idea, open **Help**, next to Settings: there is a page to report a problem, and one for ideas. You write to the developer directly, and the answer arrives in the app. You can also [open an issue](../../issues/new/choose).

## Privacy

- **No account, no telemetry, no server.** The log, the settings and the quarantine stay on your Mac.
- **Vigyl uses the internet for four things**, and nothing else:
  - the online AI you connect, off until you set it up;
  - the fingerprint lookups of Virus Scan, off until you add a key;
  - once a day, it asks GitHub for the number of the latest version. You can turn that off in Settings;
  - the pages Report a problem and Ideas, in Help, through Apple's iCloud. If you never open them, Vigyl never contacts iCloud.
- **Reports are private**: only you and the developer can read them. The technical log that comes with a report leaves out your name, your files and the sites your apps talk to, and a switch leaves it out completely. Ideas are public.
- **API keys** are kept in the macOS Keychain.
- **Vigyl never asks for your password.** A window that does so in its name is not Vigyl. When you uninstall an app that belongs to the system, the Finder asks for it, in its own name, and Vigyl never sees it.

## Endpoint Security, granted by Apple

macOS gives its real time security events only to apps that Apple has authorized. **Apple granted this entitlement (`com.apple.developer.endpoint-security.client`) to Vigyl in December 2026**, on request.

The extension that uses it is included, and still being tested: today, the features above do not depend on it. It only receives notifications. It never blocks a program. This entitlement is a technical permission, not a review or an endorsement of Vigyl by Apple.

## Limits

- Vigyl is not an antivirus, and it does not replace the protections of macOS.
- A program that already has full control of the Mac can blind any security tool, this one included.
- An explanation written by an AI can be wrong. That is why it is labeled.

## Similar apps

If you use or look for one of these, Vigyl covers a part of what they do, in one app: [LuLu](https://github.com/objective-see/LuLu) or Little Snitch for connections, [Stats](https://github.com/exelban/stats) or iStat Menus for the menu bar stats, Bartender or [Ice](https://github.com/jordanbaird/Ice) for hidden icons, [Pearcleaner](https://github.com/alienator88/Pearcleaner) or CleanMyMac for cleanup. Each of them goes further in its own field. Vigyl is not affiliated with any of them.

## Build it yourself

Swift, SwiftUI, Xcode 27. See [CONTRIBUTING.md](CONTRIBUTING.md). The code and its comments are in French. Found a weakness? Please read [SECURITY.md](SECURITY.md) before opening an issue.

## Other apps by the same developer

[Gramatix](https://github.com/emmgr23/Gramatix) (open source) · [Eko](https://github.com/emmgr23/Eko) (open source) · [Remote Desktop](https://apps.apple.com/app/id6825457720) · [NabuKey](https://apps.apple.com/app/id6807318805) · [Silim](https://apps.apple.com/app/id6804481963) · [Plasma Ball](https://apps.apple.com/app/id6807157622) · [Calib](https://apps.apple.com/app/id6832501235) · [Synapsdex](https://chromewebstore.google.com/detail/synapsdex/dlbcdaecibhalkjebnjoaklfmakjfoml) · [emmgr.dev](https://emmgr.dev/apps)

## License

[GPL-3.0](LICENSE). Vigyl includes [YARA-X](https://github.com/VirusTotal/yara-x) (BSD 3-Clause). The name Vigyl and its icon are not covered by the license.

<sub>The screenshots show the real app with sample data.</sub>
