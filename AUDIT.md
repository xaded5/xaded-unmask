# What is proven, and what is not

Xaded Unmask V1.4.2, December 24, 2026. This is the project's own review of itself, not an outside audit. The code, the rules and the tests are all in this repo, so you can check any of it.

## In short

**It is an early release and a second opinion.** It helps you understand why a cheat, mod or executor was flagged.

**It is not an antivirus, and it can not prove that a file is safe.** It can not stop something that is already running. It has never been measured against a real malware collection, so there is no detection rate.

## What was measured

| Test | Result |
| --- | --- |
| Regression tests | all 359 pass (353 without the app collection) |
| Legitimate apps | 203 apps, 11,011 files: 10,849 Clean, 124 Unknown, 4 Suspicious, 0 Malicious, 34 empty or unreadable |
| Apps it had never seen, scanned once before any rule was changed | 65 downloads, 1,804 files: **2 wrongly Malicious**, 2 wrongly Suspicious. All four causes are fixed |
| Made-up malware samples | 20 of 20 found. They were written for these rules, so this says nothing about real malware |

The 203 apps helped to tune the rules, so their result shows that nothing broke. The 65 are the fairest number: about 3 in 100 new downloads were wrongly called Malicious before the fixes. Expect new apps to bring new mistakes.

Most testing was done on Linux and in a Windows emulator. On a real Windows PC, a full check of 30,068 files, sending a report and installing an update all worked.

## What it can get wrong

1. **Real malware can be missed.** Nobody knows how often, because that has not been measured.
2. **It reads files, it does not run them.** Packed malware, or a small loader that downloads the rest later, ends up as Unknown at best. **Unknown does not mean safe.**
3. **Malware that does only one kind of thing shows as Suspicious, not Malicious.** That is the price of fewer false positives.
4. **New apps can still be flagged wrongly.** One rule, CODE-01, can decide by itself, because it looks for text that only known trojans carry. A tool that carries that text to detect trojans can trip it. Every other Malicious result needs different kinds of proof that fit together.
5. **Four legitimate apps in the collection are called Suspicious:** xmrig, Optimizer, impacket's secretsdump and Roblox Manager. Each has a written reason in `tests/corpus/manifest.json`.
6. **The collection has few Roblox tools (6) and no closed executors,** because their downloads could not be verified.
7. **40 of the 203 apps have one source only.** The other 163 matched a second one. That proves where a file came from, not that it is harmless.

## What else to know

- **The app is not signed.** Windows will say the publisher is unknown, and some antivirus apps may flag it, because it starts PowerShell and contains the malware words it searches for. [Check your copy](https://xaded5.github.io/xaded-unmask/check.html) before you open it.
- **Behavior watch is off until you turn it on.** It only works while the app is running, looks every few seconds, and sees less without administrator. It never records what you type. So far it was tested mostly with recorded and made-up events.
- **Not confirmed on real Windows yet:** the folder permissions of the quarantine, and every source Behavior watch uses.
- **Quarantine scrambles a file so it can not run.** It does not encrypt it. The copy is compared with the original before the original goes, and again before it comes back. Windows files are refused.
- **Malware that already runs as you could change the app's settings and logs.** The logs are made to show edits, but that is not a guarantee.
- **An update only installs if it is newer and matches the fingerprint on the website,** and only after you say yes.

## Everything that can go online

| What | When | What is sent |
| --- | --- | --- |
| Report | You press Send, after reading it | The text you saw. Your user name is taken out. Never the file |
| VirusTotal page | You click it | The fingerprint, in your browser |
| Fingerprint lookup (CIRCL, and VirusTotal with your own key) | You press "Look it up online" | The fingerprint only |
| Signature check | You open File identity | Windows asks the certificate company if it was cancelled |
| Update check | When the app opens and every six hours. You can turn it off | Nothing about you, but GitHub sees your internet address like any website does |
| Windows Defender scan | You start a Full Check with the Defender option on | Started by this app, but it follows your own Defender settings, which may send samples to Microsoft |

Offline mode stops all of these except the last one. Turn off sample sending in Windows Security if you want that too.
