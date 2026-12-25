# Audit of Xaded Unmask V1.4.2

December 24, 2026. Done by Claude for xadedd, on the code and the test results in this repo.

## Is it ready?

**As a free second opinion on cheats and mods, labeled as an early release: yes.** Finish the rest of problem 1 below first.

**As an antivirus, or as proof that a file is safe: no.** It has never been measured against real malware, and it can not stop anything that is already running. Do not advertise a detection rate.

## What was measured

| Test | Result |
| --- | --- |
| Regression tests | all 359 pass (353 without the app collection) |
| Legitimate apps | 203 apps, 11,011 files: 10,849 Clean, 124 Unknown, 4 Suspicious, 0 Malicious, 34 empty or unreadable |
| Apps it had never seen, scanned once before any rule was changed | 65 downloads, 1,804 files: **2 wrongly Malicious**, 2 wrongly Suspicious. All four causes are fixed |
| Made-up malware samples | 20 of 20 found. They were written for these rules, so this says nothing about real malware |

The 203 apps helped to tune the rules, so their result shows that nothing broke. The 65 are the fairest number: about 3 in 100 new downloads were wrongly called Malicious before the fixes. Expect new apps to bring new mistakes.

Everything ran on Linux and in a Windows emulator. The owner has since run it on one real Windows PC: a full check (30,068 files), sending a report and a self-update all worked there.

## Problems left, most important first

### Fix or check before a public release

1. **Only partly tested on real Windows.** A full check, reports and updates work on one PC. Not confirmed: the permissions on the quarantine folder, program start and connection tracking, the Windows event log, scheduled tasks, certificate cancellation, online lookups, sound. *Do: open it on Windows 10 and 11, run a Quick Check, lock away a harmless file and put it back, turn on Behavior watch for ten minutes, once as a normal user and once as administrator.*
2. **The GitHub tests have never run.** `.github/workflows/tests.yml` is written but unproven. It is also the cheapest way to test the engine on real Windows. *Do: push the repo, open the Actions tab, and fix what fails.*
3. **The exe is not signed.** Windows SmartScreen will warn, and other antivirus apps may flag it, because it is a small program that starts PowerShell and carries malware search words. *Do: if Defender calls it malware, send it to Microsoft as the developer. They do not approve apps ahead of time. A paid certificate shows your name and starts to build trust, but new files can still get the warning for a while. SignPath signs open source projects for free, but its rules leave out security tools for now.*
4. **Updates are only as safe as the GitHub account.** The app checks that an update is newer and matches the fingerprint on the website, but someone who takes over the account could change both. *Do: turn on two-factor sign-in, and never share the account. Signing the exe would add a second lock.*

### Detection

5. **Unknown misses on real malware.** Nobody knows how much it misses. *Do: have someone with a proper isolated lab run `tests/run-tests.ps1 -MalwareDir <folder> -Isolated`. Never do that on a normal PC.*
6. **It reads files, it does not run them.** Packed malware, or a small loader that downloads the rest later, ends up as Unknown at best. Unknown must never be sold as safe.
7. **Malware that does only one kind of thing shows as Suspicious, not Malicious.** This is the price of fewer false positives.
8. **CODE-01 is the only rule that can decide alone.** It looks for text that only known trojans carry. It is also the rule behind one of the two wrong answers above, so it is the first suspect when a new false positive comes in. A tool that carries a trojan's text to detect it can still trip it, unless it lists four or more families.
9. **Weakest rules:** `NAME-01` (names of malware), `RAT-03` (hidden commands), `STEAL-01` (Roblox cookie, which account managers also use) and `MINE-01` (mining is legal). None of them decides alone. The four Suspicious apps come from here: xmrig, Optimizer, impacket's secretsdump and Roblox Manager.

### Behavior watch

10. **Off by default, and it only works while the app is open.** Without administrator it sees much less. It says so on its page.
11. **It looks every few seconds.** A program that grabs a file and closes can be missed. It can not see keylogging directly, only things around it.
12. **It has only been tested with recorded and made-up events,** and with one real startup entry in the emulator.

### The app's own safety

13. **Malware that runs as you can change the app's settings, trust list and logs.** The logs show that they were changed, but a careful attacker could rebuild them. A trusted entry with no log line is ignored.
14. **Quarantine scrambles files, it does not encrypt them.** That is enough to stop them from running and from being found by accident. It does not hide them from someone who wants them.
15. **The report relay's limit resets** whenever Cloudflare restarts it, so someone could flood the Discord channel. *Do: add a Cloudflare rate limiting rule. If it is abused, change the webhook. The app does not need an update for that.*

### Smaller things

16. **40 of 203 apps have one source only.** Their fingerprint could not be compared with a second place. The other 163 matched one. This proves where a file came from, not that it is harmless.
17. **Few Roblox tools in the collection (6), and no closed executors.** Their downloads could not be verified, so they were left out. This is the group people care about most. *Do: add ones you got from the official source with `tests/add-sample.ps1`.*
18. **The updater only works with a website address.** While `$siteUrl` is empty, no copy ever looks for updates. A full update worked on a real Windows PC on December 24, 2026. *Do: try every update on your own PC first.*
19. **Speed is only known from the emulator:** 981 files in 28 to 44 seconds. The animated window kept a processor core busy there because it had no graphics card. Check it in Task Manager on a weak laptop.
20. **Some errors are swallowed on purpose** (about 130 places), so one locked file does not stop a check. Skipped files are counted, but other failures can be hard to trace. The app keeps the last errors in `%TEMP%\xaded_ui_errors.log`.

## All 16 areas

| Area | State |
| --- | --- |
| Detection accuracy | Unproven on real malware (5) |
| False positive prevention | Strong for apps it knows, about 3% wrong on new ones before the fixes |
| False negative risks | Real, by design (6, 7) |
| Behavior detection | Works on recorded events, needs real Windows (1, 10 to 12) |
| Signatures | A valid signature never hides proof of malware. Cancelled, changed and pretend signatures are shown |
| Trust list | One exact file by SHA-256. A changed file loses trust. Every change is logged (13) |
| Quarantine | Copy is read back before the original goes, and compared again before it returns. Windows and Microsoft files are refused. Folder permissions need a real test (1) |
| Performance | Emulator only (19) |
| Processor and memory | Behavior watch used about 5% of one core in the emulator (19) |
| Windows compatibility | Code checked against Windows PowerShell 5.1 rules, not run on it (1) |
| Error handling | Mostly good (20) |
| Logging | Every detection, trust change and quarantine step is kept, in logs that show if they were edited |
| What the screen says | Checked. The wrong statements we found were fixed, see below |
| Launcher and BAT | The exe passes the script straight to PowerShell, so nobody can swap it on disk. The BAT starts too, but has no such protection. Share only the exe |
| Offline | Every check works offline, and Offline mode stops everything in the list below |
| Privacy | No tracking. The full list is below |

## Fixed during this audit

- A check that did not finish still showed green ticks and "none found". Now it says "not fully checked".
- If Windows or an antivirus blocked PowerShell, the app did nothing at all when opened. Now it tells you.
- The app said one sign alone can never make a file malicious. That is not true for code that only a known trojan has, so the text is corrected.
- An empty Windows event log was shown as a problem.
- The "How sure are we?" bar could say "Very likely safe" for a file the app called Unknown, and "Verified safe" just because of a signature. Now it matches the verdict.
- With Behavior watch on, quitting left a hidden copy running. Now it always quits.
- Pressing the X turned Behavior watch off, even if you chose to keep the app running. Now it stays on.
- The app came with a well-known song that we had no license for. It now starts with its own music.
- The website loaded its fonts from Google. Now they come from the site itself, so visitors are not sent anywhere.

## Everything that can go online

| What | When | What is sent |
| --- | --- | --- |
| Report | You press Send, after reading it | The text you saw. Your user name is taken out. Never the file |
| VirusTotal page | You click it | The fingerprint, in your browser |
| Fingerprint lookup (CIRCL, and VirusTotal with your own key) | You press "Look it up online" | The fingerprint only |
| Signature check | You open File identity | Windows asks the certificate company if it was cancelled |
| Update check | When the app opens and every six hours, once `$siteUrl` is filled in. You can turn it off | Nothing about you, but GitHub sees your internet address like any website does |
| Windows Defender scan | You start a Full Check with the Defender option on | Started by this app, but it follows your own Defender settings, which may send samples to Microsoft |

Offline mode stops all of these except the last one. Turn off sample sending in Windows Security if you want that too.
