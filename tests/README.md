# Tests against false positives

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
