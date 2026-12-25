# Xaded Unmask

<a href="https://xaded5.github.io/xaded-unmask/"><img src="docs/img/banner.png" width="100%" alt="Malware, or a false positive? Two results next to each other: a test file that only changes game memory is clean, and a test file with password stealer code is malicious."></a>

Is that cheat, executor or mod really malware, or just a false positive? Xaded Unmask is a free Windows app that looks inside the file and tells you what it found, in plain English.

**[Download it from the website](https://xaded5.github.io/xaded-unmask/)** for Windows 10 and 11. One file, nothing to install.

Antivirus apps flag almost every cheat, because cheats change game memory and hide their code. Xaded Unmask keeps what is **normal for cheats** apart from what is **actually harmful**.

| Normal for cheats | Harmful when the signs fit together |
| --- | --- |
| Reading or changing game memory | Stealing saved passwords, cookies, Discord or Roblox logins |
| Packed or scrambled code | Recording your typing and saving or sending it |
| Changing Roblox FastFlags | Known trojans, like AsyncRAT, XWorm, Quasar and njRAT |
| Hotkeys | Crypto miners and file lockers |

## Four answers

| Verdict | What it means |
| --- | --- |
| **Clean** | We read the whole file and found nothing harmful |
| **Unknown** | Nothing harmful found, but part of it is scrambled or downloaded later |
| **Suspicious** | Real signs, but not enough proof. Software you installed on purpose, like a miner, can land here |
| **Malicious** | Code only a known trojan has, or at least two different kinds of proof that fit together |

Being unsigned, scrambled or in AppData never makes a file malicious. Every result shows what was found, how bad it would be, how sure we are, and what would change our mind.

## Good to know

- **It never deletes or locks away a file by itself**, and it never runs the files it checks.
- **Your files stay on your PC.** What can go online: a look at the website for a newer version, a report if you press Send, the VirusTotal page if you click it, a fingerprint lookup if you allow it, and Windows asking if a signature was cancelled. Offline mode stops all of it.
- **It can be wrong.** Press "Did we get this wrong? Tell us" on the result. You read the report first, and the file is never in it.
- **It is a second opinion.** It does not replace your antivirus, so keep that on.
- **Windows will say the publisher is unknown**, because the app has no paid certificate. [Check your copy](https://xaded5.github.io/xaded-unmask/check.html) before you open it.

## How it is tested

Every rule is tested on 203 legitimate apps (11,011 files) before it goes into the app. None of them are called Malicious now. Those apps also helped fix the rules, so the fairest number is this one: of 65 downloads the rules had never seen, 2 were wrongly called Malicious. Both are fixed.

It has not been measured against a real malware collection, so there is no detection rate here.

- [Test report](https://xaded5.github.io/xaded-unmask/test-report.html)
- [What is proven, and what is not](AUDIT.md)
- [How the tests and rules work](tests/README.md)

## Build it yourself

Download this repo and run `build.ps1` on Windows. It uses the compiler that comes with Windows, so there is nothing to install. Your build will have its own fingerprint, so it will not match the official one.

Made by xadedd. Discord: xaded59
