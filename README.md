# Xaded Unmask

Is that cheat, executor or cracked app really dangerous, or just a false positive? Xaded Unmask looks inside and tells you what it found, in plain English.

Antiviruses flag almost every cheat as a "HackTool" because it injects into games or hides its code. Xaded Unmask separates what is **normal for cheats** from what is **actually harmful**.

| Normal for cheats (never a warning) | Harmful (warning when the signs fit together) |
| --- | --- |
| Reading or changing game memory | Stealing saved passwords, cookies, Discord or Roblox logins |
| Packed or scrambled code | Recording your typing and saving or sending it |
| Changing Roblox FastFlags | Known trojans, named: AsyncRAT, XWorm, Quasar, njRAT and more |
| Hotkeys | Crypto miners, file lockers |

## Four answers

Being unsigned, scrambled, in AppData, or changing another program's memory never makes a file malware. That is normal for this kind of software.

| Verdict | What it means |
| --- | --- |
| **Clean** | We read the whole file and found nothing harmful. If an antivirus flags it, that is a false positive |
| **Unknown** | Nothing harmful found, but part of it is scrambled or downloaded later |
| **Suspicious** | Real signs, but not enough proof. Software you installed on purpose, like a miner, can land here |
| **Malicious** | Code only a known trojan has, or at least two different kinds of proof that fit together |

Each result also says how bad it would be and how sure we are. Those are kept apart on purpose, and there is no score that adds up small signs.

<img src="docs/img/result_clean.png" width="380" alt="A cheat that is clean"> <img src="docs/img/result_bad.png" width="380" alt="A test file with password stealer code">

It never deletes or locks away a file by itself. Every detection is kept with the rule, the exact text and the reason.

## More than a scan

- **Behavior watch** links what programs do over time, like settling into startup and then reaching into your browser. It is off until you turn it on, it only tells you, and it never records what you type
- **File identity** shows who made a file, if the signature is real, and its version. Looking up the fingerprint online is off until you allow it
- **Quarantine** checks that a locked file is still exactly the same before it goes back. Windows files can't be moved
- **Offline mode** stops everything that would go online
- **Updates** come from your own website. The app asks first, takes only a newer build, checks its SHA-256 and keeps the old version until the new one has started
- **Search every feature** from the box at the top
- **Search** every file a scan came across, and see if it was clean, only partly readable, or not checked and why
- **Download guard** looks inside new programs as soon as they finish downloading, while the app is open
- **Folder check**, **compare two versions**, and a **trust list**. You trust one exact file by its fingerprint, never its folder, and every change is logged
- **Live watch** shows new files, startup entries and connections while a program runs. It shows what happened, it does not stop it
- **Account lockdown** and **report a webhook** for when something bad did run
- **Startup guard** and **bundled programs check** tell you when something adds itself to startup, or an installer adds extras
- **Junk cleaner** and **leftover finder**. Nothing is removed until you say yes
- **Tell us** on any result sends a report you read first. The file itself is never in it
- **Removed tab** keeps old Defender detections apart from what is on the PC now

## Good to know

- No scanner catches everything. Files that download more code when they run can only be checked for what is inside them now.
- What can go online: a look at this website for a newer version (you can turn it off), a report if you press Send, the VirusTotal page if you click it, a fingerprint lookup if you allow it, and Windows asking if a signature was cancelled when you open File identity. Offline mode stops all of it.
- It is a second opinion. It does not replace Windows Security. See [AUDIT.md](AUDIT.md) for what is not proven yet.
- It never runs the files it checks.
- Windows 10 or 11.

## Put the website online

`docs/index.html` is the website. `docs/check.html` lets people drop their copy on it to see if it is real.

1. On GitHub, open **Settings > Pages**, pick your main branch and the `/docs` folder, then press Save.
2. That's it. The download button gives people `docs/XadedUnmask.exe`, which is already in the folder.

Have a Discord server? Put the invite in `const SERVER` in `docs/index.html` and in `$serverUrl` in `src/pc_safety_check.bat`. The buttons show up by themselves.

## Send out an update

1. Set `$siteUrl` in `src/pc_safety_check.bat` to your website, like `https://you.github.io/xaded-unmask/`. You only do this once.
2. Write what changed in `whats-new.txt`, one short line each.
3. Run `build.ps1`, then upload the whole folder to GitHub.
4. To count downloads, open **Releases > Draft a new release**, make a new tag like `build-202612250036`, and add the same `docs/XadedUnmask.exe`. The button on the website uses it when it is exactly the version on the page. If you skip this, the button gives people the copy on the website, which is not counted.

Everyone who has the app sees "A new version is ready" the next time it looks: when it opens, and every six hours. Nothing installs until they press Update now. Upload `docs/latest.json` and `docs/XadedUnmask.exe` together, because an update that does not match is thrown away.

**Whoever can change your GitHub repo can send an update to everyone.** Turn on two-factor sign-in for GitHub and never share your account.

Building the app gives it a new fingerprint. `build.ps1` puts the new one on both pages, so always upload the exe and the pages together.

## Build it yourself

Download this repo and run `build.ps1`. It uses the compiler that comes with Windows, so there is nothing to install.

## Tests against false positives

The tests load the real engine out of `src/pc_safety_check.bat`, so they test what people actually run.

| Command | What it does |
| --- | --- |
| `tests/run-tests.ps1` | Quick tests, about a minute |
| `tests/get-corpus.ps1` | Downloads 203 legitimate apps (4 GB) and checks each fingerprint. Nothing is run |
| `tests/run-tests.ps1 -Corpus` | Also scans every one of those apps |
| `tests/run-tests.ps1 -Corpus -Approve` | If everything passes, marks the rules as tested |
| `tests/add-sample.ps1` | Adds an app to the collection with its SHA-256, version and where it came from |
| `tests/review-expected.ps1` | The only way to change an expected answer. It asks for your name and a reason |

- `build.ps1` leaves out any rule that is new or changed and has not passed on the real apps. It also stops if a test fails or the engine changed since the last full test.
- The build fails if any of these apps is called Malicious, if one is Suspicious without a written reason (`exceptions` in `tests/corpus/manifest.json`), or if a file gets a worse answer than last time (`tests/corpus/baseline.json`).
- On GitHub the tests run by themselves on a Windows machine after every change.

**Found a false positive?** Add the text that caused it to `tests/samples.json` with `"what": "regression"`, fix the rule, and it can not come back without the tests noticing. Put a `~` in the middle of each piece so the test file does not look like malware itself. To add the whole app, use `tests/add-sample.ps1`.

Every full run writes a report to `tests/reports`. The apps in the collection also helped fix the rules, so a perfect run shows that nothing broke, not how often the app is right in the wild. `tests/corpus/first-run.json` has the fairest number: 65 downloads that were scanned once before the rules had seen them, 2 of them wrongly called Malicious. Both are fixed.

The malware tests use made-up files with the same text real malware has. No real malware is in this repo, and the engine has not been measured against a real malware collection.

## Changing the rules

Everything it looks for is in `rules/rules.json`. After a change, run the tests with `-Corpus -Approve`, then `build.ps1`.

- `id`, `name`, `category`: the app decides with these, so keep them when you edit a rule
- `pattern`: what to look for (a regular expression)
- `words`: short pieces of plain text, in lower case, that must be in any match. They make the search fast
- `group`: the kind of evidence. Two hits in the same group count as one
- `strength`: `proof`, `strong`, `medium`, `weak` or `context`. Weak and context never decide anything alone
- `example`: a piece of text the rule must find

`rules/known_clean.json` holds SHA-256 fingerprints of official releases, like `"FINGERPRINT": "Bloxstrap 1.2.3"`. Only add fingerprints you got from the official release page.

Made by xadedd.
