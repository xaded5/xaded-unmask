# Builds XadedUnmask.exe on any Windows 10 or 11 PC. Nothing to install.
# Right-click this file > Run with PowerShell, or: powershell -ExecutionPolicy Bypass -File build.ps1
param([switch]$RulesOnly)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot; $script = Join-Path $root 'src/pc_safety_check.bat'
. (Join-Path $root 'tests/engine.ps1') $root

# 1. Read the rules and make sure each one works
$rules = @(Get-RuleList $root)
if ($rules[0].category -ne 'NAME' -or $rules[1].category -ne 'CODE') { throw 'The first rule must be NAME and the second CODE.' }
foreach ($r in $rules) {
    try { [void](New-Object Text.RegularExpressions.Regex($r.pattern, 'IgnoreCase')) } catch { throw "Rule '$($r.name)' has a broken pattern: $($_.Exception.Message)" }
    if (-not @($r.words).Count) { throw "Rule '$($r.name)' needs at least one word to search for." }
}
if (@($rules | Group-Object name | Where-Object { $_.Count -gt 1 }).Count) { throw 'Two rules have the same name.' }
$known = Get-Content (Join-Path $root 'rules/known_clean.json') -Raw | ConvertFrom-Json

# 2. Only rules that passed the tests on real, legitimate apps get into the app
$book = Get-Content (Join-Path $root 'tests/approved-rules.json') -Raw | ConvertFrom-Json
$on = @(foreach ($r in $rules) { $a = $book.rules.PSObject.Properties[[string]$r.id]; if ($a -and $a.Value.hash -eq (Get-RuleHash $r)) { $r } else { Write-Warning "Left out: $($r.id) '$($r.name)' is new or changed and was not tested yet. Run tests/run-tests.ps1 -Corpus -Approve." } })
if ($on.Count -lt 2 -or $on[0].category -ne 'NAME' -or $on[1].category -ne 'CODE') { throw 'The NAME and CODE rules can not be left out. Run tests/run-tests.ps1 -Corpus -Approve first.' }
$total = $rules.Count; $rules = $on

# 3. Put them into the app
$block = New-RuleBlock $rules
$hashes = (@($known.PSObject.Properties | ForEach-Object { if ($_.Name -notmatch '^[0-9A-Fa-f]{64}$') { throw "Not a SHA-256: $($_.Name)" }; "    $(Quote $_.Name.ToUpper()) = $(Quote $_.Value)`n" }) -join '')
$text = [IO.File]::ReadAllText($script).Replace("`r`n", "`n")
$text = Swap $text '# RULES BEGIN' '# RULES END' $block
$text = Swap $text '# KNOWN BEGIN' '# KNOWN END' "`$knownClean = @{`n$hashes}`n"
if ($text -match '[^\x00-\x7F]') { throw 'Please use plain English letters only in the rules.' }
[IO.File]::WriteAllText($script, $text.Replace("`n", "`r`n"), (New-Object Text.ASCIIEncoding))
Write-Host "$($rules.Count) of $total rules added."
if ($RulesOnly) { return }

# 4. Test the app that is about to be built. A false positive that was fixed before stops the build here.
& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tests/run-tests.ps1')
if ($LASTEXITCODE) { throw 'The tests failed, so nothing was built.' }
if ((Get-EngineHash (Get-AppParts $root)) -ne $book.engine) { throw 'The detection engine changed since it was last tested on real apps. Run tests/get-corpus.ps1, then tests/run-tests.ps1 -Corpus -Approve.' }

# Every build gets a number from the clock, so the app can tell if another one is newer
$build = [DateTime]::UtcNow.ToString('yyyyMMddHHmm')
$text = [IO.File]::ReadAllText($script); if ($text -notmatch '(?m)^\$appBuild = \d+') { throw 'The build number line is missing.' }
[IO.File]::WriteAllText($script, [regex]::Replace($text, '(?m)^\$appBuild = \d+', "`$appBuild = $build"), (New-Object Text.ASCIIEncoding))
if ($text -match "(?m)^\`$siteUrl = ''") { Write-Warning 'No website address is set, so this build never looks for updates. Fill in $siteUrl in src/pc_safety_check.bat.' }

# 5. Pack everything into one exe with the compiler that comes with Windows
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$exe = Join-Path $root 'XadedUnmask.exe'
$args2 = @('/nologo', '/target:winexe', "/win32icon:$(Join-Path $root 'file.ico')", '/r:System.Windows.Forms.dll', "/out:$exe", "/resource:$script,pc_safety_check.bat")
foreach ($f in Get-ChildItem (Join-Path $root 'assets') -File) { $args2 += "/resource:$($f.FullName),$($f.Name)" }
& $csc $args2 (Join-Path $root 'src\Launcher.cs')
if ($LASTEXITCODE) { throw 'The build failed.' }
Write-Host "Done: $exe"; Write-Host "SHA-256: $((Get-FileHash $exe -Algorithm SHA256).Hash)"

# 6. Put the new fingerprint on the website
$version = [regex]::Match([IO.File]::ReadAllText($script), "appVersion = '([\d.]+)'").Groups[1].Value
$line = "const RELEASE = { version: '$version', date: '$((Get-Date).ToString('yyyy-MM-dd'))', size: $((Get-Item $exe).Length), sha: '$((Get-FileHash $exe -Algorithm SHA256).Hash.ToLower())' };"
$tested = "const TESTED = { apps: $($book.apps), files: $($book.files), clean: $($book.clean), unknown: $($book.unknown), suspicious: $($book.suspicious), malicious: $($book.malicious) };"
foreach ($page in Get-ChildItem (Join-Path $root 'docs') -Filter *.html) {
    $html = [IO.File]::ReadAllText($page.FullName); if ($html -notmatch 'const RELEASE = \{') { continue }
    [IO.File]::WriteAllText($page.FullName, [regex]::Replace([regex]::Replace($html, 'const RELEASE = \{.*?\};', $line), 'const TESTED = \{.*?\};', $tested), (New-Object Text.UTF8Encoding($false))); Write-Host "Updated $($page.Name)"
}
# The examples and the test results on the website come from the real scanner too
& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tests/make-demo.ps1')
$report = Join-Path $root 'tests/reports/latest.html'; if (Test-Path $report) { Copy-Item $report (Join-Path $root 'docs/test-report.html') -Force; Write-Host 'Updated docs/test-report.html' }
# What the app reads to see if there is an update. The notes come from whats-new.txt, one short line each, five at most
$notes = @(Get-Content (Join-Path $root 'whats-new.txt') | ForEach-Object { ($_ -replace '[^\x20-\x7E]', '').Trim() } | Where-Object { $_ } | Select-Object -First 5)
$latest = [ordered]@{ version = $version; build = $build; size = (Get-Item $exe).Length; sha256 = (Get-FileHash $exe -Algorithm SHA256).Hash.ToLower(); notes = $notes } | ConvertTo-Json
[IO.File]::WriteAllText((Join-Path $root 'docs/latest.json'), $latest, (New-Object Text.ASCIIEncoding)); Write-Host 'Updated docs/latest.json, which tells the app that there is an update'
Copy-Item $exe (Join-Path $root 'docs/XadedUnmask.exe') -Force; Write-Host 'Updated docs/XadedUnmask.exe, which is what the download button gives people'
Write-Host 'Upload this exact XadedUnmask.exe, or the fingerprint on the website will not match.'
