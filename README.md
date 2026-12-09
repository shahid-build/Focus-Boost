<div align="center">

<img src="AppIcon.png" width="128" alt="Focus Boost icon">

# Focus Boost

**A glass-style macOS utility that keeps your foreground app fast, cleans junk in one tap, tames startup items, and keeps macOS up to date.**

[![Build](https://img.shields.io/github/actions/workflow/status/YOUR_USERNAME/FocusBoost/build.yml?branch=main&logo=githubactions&logoColor=white&label=build)](https://github.com/YOUR_USERNAME/FocusBoost/actions)
[![Latest release](https://img.shields.io/github/v/release/YOUR_USERNAME/FocusBoost?logo=github&label=release)](https://github.com/YOUR_USERNAME/FocusBoost/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/YOUR_USERNAME/FocusBoost/total?logo=github&label=downloads)](https://github.com/YOUR_USERNAME/FocusBoost/releases)
![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-lightgrey?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?logo=swift&logoColor=white)
![Apple Silicon & Intel](https://img.shields.io/badge/CPU-Apple%20Silicon%20%7C%20Intel-6E56CF)

[Download](#-download--install) · [Features](#-features) · [How to use](#-how-to-use) · [Troubleshooting](#-troubleshooting) · [Build from source](#-build-from-source)

</div>

---

## ✨ Features

| Tab | What it does |
|---|---|
| ⚡ **Boost** | Detects the app you're using and puts heavy background apps into macOS background mode, so the foreground app gets more CPU, disk and network priority. |
| ✨ **Clean** | Scans caches, logs, crash reports, saved app states and Xcode build data, then removes them with one tap. |
| ⏻ **Startup** | Lists background launch agents and login items. Switch agents off or remove login items. |
| ⬇️ **Update** | Checks for macOS updates and installs them with one tap. |

It also has a menu-bar icon (⚡) with a quick Boost on/off switch and a native frosted-glass interface.

---

## 📥 Download & Install

1. Open the [**Releases**](../../releases/latest) page and download one of:
   - **`FocusBoost.dmg`** (recommended): open it and drag **Focus Boost** into **Applications**.
   - **`FocusBoost.pkg`**: double-click and follow the installer.
2. Open **Focus Boost** from Applications or Spotlight.

**Requires:** macOS 13 Ventura or later, on Apple Silicon or Intel.

### ⚠️ First launch: "Apple could not verify…"

Focus Boost is built by GitHub and is **not signed or notarized** with a paid Apple Developer ID, so macOS shows a warning the first time. This is expected. To open it:

1. Double-click the file or app so the warning appears, then click **Done**.
2. Open **System Settings → Privacy & Security**.
3. Scroll to **Security** and click **Open Anyway** next to the Focus Boost message.
4. Enter your password and click **Open**.

Prefer Terminal? Run this once after downloading:

```bash
xattr -cr ~/Downloads/FocusBoost.dmg
xattr -cr "/Applications/Focus Boost.app"
```

---

## 🧭 How to use

### ⚡ Boost
- Turn **Boost mode** on with the switch at the top.
- The app in front is shown as **Foreground · Prioritised**.
- Other apps using more than the **threshold** (default 300 MB, adjustable with the slider) are set to low priority and listed under **Background**.
- Click **Protect** on any app you never want slowed down. Music, calls and similar apps are protected by default.
- Turning Boost off, or quitting Focus Boost, restores every app to normal.

### ✨ Clean
1. Wait for the scan to finish. Each category shows its size.
2. Switch off anything you want to keep. The **Trash** is off by default.
3. Tap **Clean**. The result shows how much space was freed.

> Apps may start a little slower the first time after their caches are cleared. That's normal.

### ⏻ Startup
- **Background tasks:** third-party launch agents. A green dot means it's running. Use the switch to disable or re-enable one. Apple's own items are hidden for safety.
- **Login items:** apps that open when you log in. Click **Remove** to take one out.
- **Open Focus Boost at login:** optional switch.
- Some newer background items can only be managed in **System Settings → General → Login Items**. Use the shortcut button on this tab.

### ⬇️ Update
- Updates are checked when you open the tab.
- Tap **Install all updates** and enter your admin password when asked.
- If an update needs a restart, restart your Mac when it finishes.
- Large macOS upgrades may not install this way. Use **Open Software Update…** for those.

---

## 🔐 Permissions

| Permission | Why | When it's asked |
|---|---|---|
| **Automation** (System Events) | To list and remove login items | First time you open the Startup tab |
| **Administrator password** | To install system updates | When you tap **Install all updates** |
| **Full Disk Access** *(optional)* | To clean the Trash and a few protected caches | Add it in **System Settings → Privacy & Security → Full Disk Access** |

---

## ℹ️ What it can and can't do

- macOS manages memory itself, and no app can assign RAM to specific apps. Boost works by **lowering the priority of background apps** (CPU, disk and network), which frees resources for the app you're using.
- Boost only affects your own apps and never touches system processes.
- Clean only touches folders inside your own Library and Trash, never system files.
- Startup can't list every background item. Items registered through the newest macOS mechanism appear only in System Settings.

---

## 🛠 Troubleshooting

| Problem | Fix |
|---|---|
| "Apple could not verify…" or "can't be opened" | Follow the [first-launch steps](#️-first-launch-apple-could-not-verify). |
| "App is damaged" | Run `xattr -cr "/Applications/Focus Boost.app"` in Terminal. |
| Login items list is empty | Allow Focus Boost under **Privacy & Security → Automation**. |
| Trash or some caches won't clean | Give Focus Boost **Full Disk Access**. |
| An app stutters in the background | Click **Protect** next to it on the Boost tab. |
| Icon still looks generic | Run `killall Dock` in Terminal. |

---

## 🗑 Uninstall

1. Switch off **Open Focus Boost at login** (Startup tab) and re-enable anything you disabled.
2. Quit Focus Boost from the ⚡ menu-bar icon.
3. Delete **Focus Boost** from Applications.
4. Optional, to remove saved settings: `defaults delete com.focusboost.app`

---

## 🏗 Build from source

You don't need to build anything to use the app. Just download it from [Releases](../../releases/latest).

**With GitHub (no tools needed):** fork or upload this repo, then open **Actions → Build Focus Boost → Run workflow**. The `.dmg` and `.pkg` appear under **Releases** (turn on **Settings → Actions → General → Workflow permissions → Read and write**).

**On your Mac:**

```bash
xcode-select --install   # one time
git clone https://github.com/YOUR_USERNAME/FocusBoost.git
cd FocusBoost
bash build.sh            # builds, creates the DMG and installs to /Applications
```

**Project layout**

```
Sources/FocusBoostApp.swift   App entry, Boost engine, shared glass components
Sources/Tools.swift           Cleaner, Startup manager, Updater
Sources/Views.swift           Tabs, Clean / Startup / Update screens
Info.plist · AppIcon.icns     App metadata and icon
.github/workflows/build.yml   Cloud build + release
```

> **Setting up the badges:** replace `YOUR_USERNAME` in this file with your GitHub username (and `FocusBoost` if you named the repo differently).

---

<div align="center">

Made with SwiftUI · Not affiliated with Apple

</div>
