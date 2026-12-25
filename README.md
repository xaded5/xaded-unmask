<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/logo_white.png">
  <img src="docs/img/logo_dark.png" alt="Xaded Unmask" width="440">
</picture>

*Is that cheat, executor or mod really malware, or just a false positive?*

[![Latest release](https://img.shields.io/github/v/release/xaded5/xaded-unmask?label=release&color=4326cf)](https://github.com/xaded5/xaded-unmask/releases/latest)
[![Windows 10 and 11](https://img.shields.io/badge/Windows-10_%7C_11-4326cf)](https://xaded5.github.io/xaded-unmask/)
[![Free](https://img.shields.io/badge/price-free-4326cf)](https://xaded5.github.io/xaded-unmask/)
[![Discord](https://img.shields.io/badge/Discord-join-5865F2?logo=discord&logoColor=white)](https://discord.gg/8q7nh4ZbyX)
[![Tested on 203 apps](https://img.shields.io/badge/tested_on-203_apps-4326cf)](https://xaded5.github.io/xaded-unmask/test-report.html)

**[Website and download](https://xaded5.github.io/xaded-unmask/)** | **[Check your copy](https://xaded5.github.io/xaded-unmask/check.html)** | **[Test report](https://xaded5.github.io/xaded-unmask/test-report.html)** | **[Discord](https://discord.gg/8q7nh4ZbyX)**

</div>

---

## What is Xaded Unmask?

A free Windows app that looks inside a file and tells you what it found, in plain English. Antivirus apps flag almost every cheat, because cheats change game memory and hide their code. Xaded Unmask keeps what is **normal for cheats** apart from what is **actually harmful**.

| Normal for cheats | Harmful when the signs fit together |
| --- | --- |
| Reading or changing game memory | Stealing saved passwords, cookies, Discord or Roblox logins |
| Packed or scrambled code | Recording your typing and saving or sending it |
| Changing Roblox FastFlags | Known trojans, like AsyncRAT, XWorm, Quasar and njRAT |
| Hotkeys | Crypto miners and file lockers |

<a href="https://xaded5.github.io/xaded-unmask/"><img src="docs/img/banner.png" width="100%" alt="Malware, or a false positive? Two results next to each other: a test file that only changes game memory is clean, and a test file with password stealer code is malicious."></a>

---

## Download

1. Get `XadedUnmask.exe` from the **[website](https://xaded5.github.io/xaded-unmask/)** or the [latest release](https://github.com/xaded5/xaded-unmask/releases/latest). One file, nothing to install.
2. Drop it on **[Check your copy](https://xaded5.github.io/xaded-unmask/check.html)** to make sure it is the real one.
3. Open it. Windows will say the publisher is unknown, because the app has no paid certificate.

---

## See it in action

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/img/app/home.png"><img src="docs/img/app/home.png" alt="Home page of the app" width="100%"></a>
      <h3>Home</h3>
      <p>Your result and what to do next, in one place</p>
    </td>
    <td width="50%" valign="top">
      <a href="docs/img/app/quick_check.png"><img src="docs/img/app/quick_check.png" alt="Quick Check page of the app" width="100%"></a>
      <h3>Quick Check</h3>
      <p>New files, hiding spots and what is running, usually in under two minutes</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/img/app/check_a_file.png"><img src="docs/img/app/check_a_file.png" alt="Check a file page of the app" width="100%"></a>
      <h3>Check a file</h3>
      <p>Drop in a program, script, .zip, .rar or .7z before you open it</p>
    </td>
    <td width="50%" valign="top">
      <a href="docs/img/app/tools.png"><img src="docs/img/app/tools.png" alt="Tools page of the app" width="100%"></a>
      <h3>Tools</h3>
      <p>Scam links, Discord changes, browser hijacks, webcam use and more</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/img/app/behavior_watch.png"><img src="docs/img/app/behavior_watch.png" alt="Behavior watch page of the app" width="100%"></a>
      <h3>Behavior watch</h3>
      <p>Links what programs do over time. It only tells you, and it never records what you type</p>
    </td>
    <td width="50%" valign="top">
      <a href="docs/img/app/quarantine.png"><img src="docs/img/app/quarantine.png" alt="Quarantine page of the app" width="100%"></a>
      <h3>Quarantine</h3>
      <p>Lock a file away and put it back later. Windows files can not be moved</p>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/img/app/what_now.png"><img src="docs/img/app/what_now.png" alt="What do I do now? page of the app" width="100%"></a>
      <h3>What do I do now?</h3>
      <p>Step by step help if something bad did run</p>
    </td>
    <td width="50%" valign="top">
      <a href="docs/img/app/themes.png"><img src="docs/img/app/themes.png" alt="Themes page of the app" width="100%"></a>
      <h3>Themes</h3>
      <p>Pick a color theme, or make your own</p>
    </td>
  </tr>
</table>

---

## Four answers

| Verdict | What it means |
| --- | --- |
| **Clean** | We read the whole file and found nothing harmful |
| **Unknown** | Nothing harmful found, but part of it is scrambled or downloaded later |
| **Suspicious** | Real signs, but not enough proof. Software you installed on purpose, like a miner, can land here |
| **Malicious** | Code only a known trojan has, or at least two different kinds of proof that fit together |

Being unsigned, scrambled or in AppData never makes a file malicious. Every result shows what was found, how bad it would be, how sure we are, and what would change our mind.

---

## Good to know

- **It never deletes or locks away a file by itself**, and it never runs the files it checks.
- **Your files stay on your PC.** What can go online: a look at the website for a newer version, a report if you press Send, the VirusTotal page if you click it, a fingerprint lookup if you allow it, and Windows asking if a signature was cancelled. Offline mode stops all of it.
- **It can be wrong.** Press "Did we get this wrong? Tell us" on the result. You read the report first, and the file is never in it.
- **It is a second opinion.** It does not replace your antivirus, so keep that on.
- **Some antivirus apps flag this app too.** It contains the malware names and patterns it searches for, which is the most likely reason. [See the VirusTotal scan](https://www.virustotal.com/gui/file/c08ea8300f119d033ad0fedbd864793db62adaf9b008e89fde5c98b0feff118a) and decide for yourself. Never turn off your antivirus to run it.
- **Windows will say the publisher is unknown**, because the app has no paid certificate. [Check your copy](https://xaded5.github.io/xaded-unmask/check.html) before you open it.

---

## How it is tested

Every rule is tested on 203 legitimate apps (11,011 files) before it goes into the app. None of them are called Malicious now. Those apps also helped fix the rules, so the fairest number is this one: of 65 downloads the rules had never seen, 2 were wrongly called Malicious. Both are fixed.

It has not been measured against a real malware collection, so there is no detection rate here.

- [Test report](https://xaded5.github.io/xaded-unmask/test-report.html)
- [What is proven, and what is not](AUDIT.md)
- [How the tests and rules work](tests/README.md)

---

## Build it yourself

Download this repo and run `build.ps1` on Windows. It uses the compiler that comes with Windows, so there is nothing to install. Your build will have its own fingerprint, so it will not match the official one.

---

## Community

Questions, ideas, or something it got wrong? **[Join the Discord](https://discord.gg/8q7nh4ZbyX)**.

---

<div align="center">

Made by **xadedd** | Discord: **xaded59** | **[Join the server](https://discord.gg/8q7nh4ZbyX)**

</div>
