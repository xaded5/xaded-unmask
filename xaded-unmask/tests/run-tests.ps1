# Tests the real detection engine. Works in Windows PowerShell 5.1 and PowerShell 7. Nothing to install, nothing is ever run or deleted.
#   run-tests.ps1                    quick tests, a few seconds
#   run-tests.ps1 -Corpus            also scans every legitimate app from get-corpus.ps1
#   run-tests.ps1 -Corpus -Approve   when everything passes, marks the rules as tested so build.ps1 will use them
#   run-tests.ps1 -MalwareDir X -Isolated   also reads real malware samples, only inside a virtual machine. They are never opened, only read
param([switch]$Corpus, [switch]$Approve, [string]$Cache = (Join-Path $PSScriptRoot 'corpus/cache'), [string]$MalwareDir = '', [switch]$Isolated, [string]$ReportDir = (Join-Path $PSScriptRoot 'reports'))
$ErrorActionPreference = 'Stop'; $repo = Split-Path $PSScriptRoot -Parent; . (Join-Path $PSScriptRoot 'engine.ps1'); . (Join-Path $PSScriptRoot 'report.ps1')
$book2 = @{ Cases = New-Object 'Collections.Generic.List[object]'; Apps = @(); Files = @(); Rules = @{}; Lab = $null }
$script:pass = 0; $script:failed = @()
function Check($what, $ok, $detail = '') { if ($ok) { $script:pass++ } else { $script:failed += "$what$(if ($detail) { ": $detail" })"; Write-Host "  FAIL  $what$(if ($detail) { ": $detail" })" -ForegroundColor Red } }
function Section($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Read-List($file) { $o = @(); foreach ($x in (Get-Content (Join-Path $PSScriptRoot $file) -Raw | ConvertFrom-Json)) { $o += $x }; $o }
$worse = @{ Clean = 0; Unknown = 1; Suspicious = 2; Malicious = 3 }

# ---------- load the engine that ships in the app, with the rules from rules.json ----------
$appParts = Get-AppParts $repo; $ruleBook = @(Get-RuleList $repo); $engineHash = Get-EngineHash $appParts
Add-Type -TypeDefinition $appParts.Fast -ErrorAction Stop
$work = Join-Path ([IO.Path]::GetTempPath()) "xaded-tests-$PID"; [void][IO.Directory]::CreateDirectory($work)
$keep = @{}; foreach ($n in 'APPDATA', 'LOCALAPPDATA', 'USERPROFILE', 'PUBLIC', 'ProgramData') { $keep[$n] = [Environment]::GetEnvironmentVariable($n); [Environment]::SetEnvironmentVariable($n, (Join-Path $work 'pc')) }
$options = @{ Sensitivity = 1; Trusted = @(); TrustInfo = @(); Tar = $(if ($env:OS -eq 'Windows_NT') { "$env:SystemRoot\System32\tar.exe" } else { '/usr/bin/bsdtar' }) }
$sync = [hashtable]::Synchronized(@{ Queue = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'; Cancel = $false; Hooks = @() }); $selfPaths = @(); $isAdmin = $false; $scanType = 'FullScan'; $targetFile = ''
if (-not $env:SystemRoot) { $env:SystemRoot = '/none' }
. ([scriptblock]::Create((Get-EngineBody $appParts $ruleBook)))
$ErrorActionPreference = 'Stop'
function Get-AuthenticodeSignature { [pscustomobject]@{ Status = 'NotSigned' } }   # the strictest case: as if nothing was signed
$now = Get-Date
function Judge([string[]]$pieces) { $text = 'MZ' + [char]0 + (@($pieces | ForEach-Object { $_.Replace('~', '') }) -join "$([char]0)$([char]0)") + [char]0; Get-VerdictFromBytes ([Text.Encoding]::GetEncoding(28591).GetBytes($text)) $now $combined }
function Judge-Rules($index) { $hit = @{ names = @(); code = @(); parts = 0; hooks = @() }; foreach ($i in $index) { $hit[[int]$i] = $ruleBook[$i].example.Replace('~', ''); if ($i -eq 0) { $hit.names = @('AsyncRAT') }; if ($i -eq 1) { $hit.code = @('<Xwormmm>') } }; Get-VerdictFromHits $hit $false $now }

try {
    Section "The app and its rules ($($ruleBook.Count) rules)"
    Check 'the app has no syntax errors' ($appParts.Errors -eq 0); Check 'the fast scanner loaded' $fast
    Check 'every rule id is used once' (@($ruleBook | Group-Object id | Where-Object { $_.Count -gt 1 }).Count -eq 0)
    foreach ($r in $ruleBook) {
        $i = [array]::IndexOf($ruleBook, $r); Check "$($r.id) has a group, a strength and an example" ($r.id -and $r.group -and $r.strength -in 'proof', 'strong', 'medium', 'weak', 'context' -and $r.example)
        Check "$($r.id) explains itself" ($harmOrder.ContainsKey([string]$r.severity) -and $r.why.Length -gt 15 -and $r.stronger.Length -gt 5 -and $r.weaker.Length -gt 15)
        $v = Judge @($r.example); Check "$($r.id) finds its own example" (@($v.Rules | Where-Object { $_.Id -eq $r.id }).Count -eq 1)
        $most = if ($r.strength -eq 'proof') { 3 } elseif ($r.strength -in 'weak', 'context') { 1 } else { 2 }
        Check "$($r.id) alone is never too much ($($r.strength))" ($worse[$v.Verdict] -le $most) $v.Verdict
    }

    Section 'One kind of evidence is never enough'
    $proof = [array]::IndexOf($ruleBook, @($ruleBook | Where-Object { $_.strength -eq 'proof' })[0]); $soft = @(0..($ruleBook.Count - 1) | Where-Object { $ruleBook[$_].strength -in 'weak', 'context' })
    Check 'all weak signs together' ($worse[(Judge-Rules $soft).Verdict] -le 1) (Judge-Rules $soft).Verdict
    foreach ($g in @($ruleBook | Where-Object { $_.strength -notin 'weak', 'context', 'proof' } | Group-Object group)) {
        $set = @(0..($ruleBook.Count - 1) | Where-Object { $ruleBook[$_].group -eq $g.Name -and $_ -ne $proof }); $v = Judge-Rules @($set + $soft | Select-Object -Unique)
        Check "everything about '$($g.Name)' plus every weak sign" ($v.Verdict -ne 'Malicious') ($v.Labels -join ', ')
    }
    # 3,000 random mixes of rules: Malicious always needs trojan code, or two kinds of evidence that do not depend on each other
    $rand = New-Object Random 1402; $broken = 0; $red = 0; $words = 0
    for ($n = 0; $n -lt 3000; $n++) {
        $set = @(0..($ruleBook.Count - 1) | Where-Object { $rand.NextDouble() -lt 0.22 }); if (-not $set.Count) { continue }; $v = Judge-Rules $set
        if ($v.Verdict -eq 'Malicious') { $red++; $k = @($v.Rules | Where-Object { -not $_.Excused -and $_.Strength -notin 'weak', 'context' } | ForEach-Object { $_.Group } | Select-Object -Unique); if ($k.Count -lt 2 -and $set -notcontains $proof) { $broken++ } }
        if ($v.Reason.Length -lt 10 -or -not $worse.ContainsKey($v.Verdict)) { $words++ }
    }
    Check '3,000 random mixes follow the rule' ($broken -eq 0) "$broken broke it"; Check 'the random mixes reached Malicious at all' ($red -gt 50) "$red"; Check 'every verdict has a reason' ($words -eq 0)

    Section 'How bad and how sure are two different things'
    $at = @{}; foreach ($q in $ruleBook) { $at[$q.id] = [array]::IndexOf($ruleBook, $q) }
    foreach ($id in 'LOCK-01', 'STEAL-02', 'LOG-01', 'EVADE-01', 'RAT-01') { $v = Judge-Rules @($at[$id]); Check "$id alone is serious if true, but never confirmed" ($v.Verdict -eq 'Clean' -or ($v.Verdict -eq 'Suspicious' -and $v.Confidence -eq 'low')) "$($v.Verdict), $($v.Confidence)" }
    $v = Judge-Rules @($at['LOCK-01']); Check 'deleting backups alone: critical if harmful, low confidence, only Suspicious' ($v.Severity -eq 'critical' -and $v.Confidence -eq 'low' -and $v.Verdict -eq 'Suspicious') "$($v.Severity), $($v.Confidence), $($v.Verdict)"
    $say = Get-Meaning $v 'x'; Check 'and the text says so' ($say -match 'If harmful: critical\. Confidence: low' -and $say -match 'not proof') $say
    $v = Judge-Rules @($at['MINE-01'], $at['MINE-02'], $at['MINE-03'], $at['MOD-01'], $at['START-01']); Check 'an open miner is not malware' ($v.Verdict -eq 'Suspicious') $v.Verdict
    $wrong = 0; $raised = 0; $noise = @('MOD-01', 'HIDE-01', 'START-01', 'LOAD-01', 'INST-01', 'RAT-02', 'KEY-02', 'SEND-04', 'MOD-02', 'CTX-01' | ForEach-Object { $at[$_] }); $rand = New-Object Random 77; $moved = 0; $keepLevel = $sensitivity
    for ($n = 0; $n -lt 1500; $n++) {
        $set = @(0..($ruleBook.Count - 1) | Where-Object { $rand.NextDouble() -lt 0.16 }); if (-not $set.Count) { continue }; $v = Judge-Rules $set
        if ($v.Verdict -eq 'Malicious' -and $v.Confidence -notin 'high', 'very high') { $wrong++ }; if ($v.Verdict -eq 'Suspicious' -and $v.Confidence -notin 'low', 'medium') { $wrong++ }
        if ($v.Verdict -ne 'Malicious') { if ((Judge-Rules @($set + $noise | Select-Object -Unique)).Verdict -eq 'Malicious') { $raised++ } }
        $sensitivity = 2; $a = (Judge-Rules $set).Verdict; $sensitivity = 0; $b = (Judge-Rules $set).Verdict; $sensitivity = $keepLevel; if (($a -eq 'Malicious') -ne ($v.Verdict -eq 'Malicious') -or ($b -eq 'Malicious') -ne ($v.Verdict -eq 'Malicious')) { $moved++ }
    }
    Check 'only strong evidence gives high confidence' ($wrong -eq 0) "$wrong"; Check 'injection, hooks, scrambled code, startup and the rest never push a file to Malicious' ($raised -eq 0) "$raised times"; Check 'the sensitivity setting never changes what is Malicious' ($moved -eq 0) "$moved times"
    $e = $null; $logic = [Management.Automation.Language.Parser]::ParseInput($appParts.Scanner, [ref]$null, [ref]$e).FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in 'Get-VerdictFromHits', 'Test-Enough', 'Get-Severity', 'Get-Confidence' }, $true)
    Check 'there is no score in the decision' (@($logic).Count -eq 4 -and (@($logic | ForEach-Object { $_.Extent.Text }) -join ' ') -notmatch '\$score|\.Weight|\+=\s*\d')

    $samples = @(Read-List 'samples.json')
    foreach ($group in @('malware', 'Harmful files are still caught'), @('single', 'Weak or lone signs'), @('regression', 'False positives that were fixed must stay fixed')) {
        Section $group[1]
        foreach ($c in @($samples | Where-Object { $_.what -eq $group[0] })) {
            $v = Judge $c.parts; $ok = if ($c.expect) { $v.Verdict -eq $c.expect } else { $worse[$v.Verdict] -le $worse[$c.atMost] }
            $book2.Cases.Add([pscustomobject]@{ Id = $c.id; What = $c.what; Note = $c.note; Expected = $(if ($c.expect) { $c.expect } else { "$($c.atMost) at most" }); Got = $v.Verdict; Confidence = $v.Confidence; Ok = [bool]$ok; Rules = @($v.Rules | Where-Object { -not $_.Excused } | ForEach-Object { $_.Id }) })
            Check "$($c.id) ($($c.note))" $ok "got $($v.Verdict) $($v.Labels -join ', '), wanted $(if ($c.expect) { $c.expect } else { "$($c.atMost) at most" })"
        }
    }

    Section 'Expected answers only change with a review'
    $now2 = Get-ExpectedMap $PSScriptRoot; $gone = @(Compare-Expected $PSScriptRoot $now2); Check 'nobody changed an expected answer without a review' ($gone.Count -eq 0) "$(@($gone | Select-Object -First 5) -join '; '). Look at them, then run tests/review-expected.ps1"
    foreach ($m in @(Read-List 'corpus/manifest.json')) { $lack = @('app', 'version', 'category', 'url', 'sha256', 'publisher', 'behavior', 'expected', 'provenance' | Where-Object { -not $m.$_ }); if ($lack.Count -or $m.sha256 -notmatch '^[0-9a-f]{64}$' -or -not $m.provenance.how) { Check "$($m.app) has a full record" $false ($lack -join ', ') } }
    $all4 = @(Read-List 'corpus/manifest.json'); Check 'every sample has its own fingerprint' (@($all4 | Group-Object sha256 | Where-Object { $_.Count -gt 1 }).Count -eq 0); Check 'no category is trusted as a whole' (@($all4 | Where-Object { $_.expected -eq 'Malicious' -or @($_.exceptions | Where-Object { $_ -and (-not $_.file -or $_.file -match '[*?]' -or -not $_.why) }).Count }).Count -eq 0)

    Section 'Where a file is, and that it is unsigned, does not make it bad'
    foreach ($place in 'pc/Roaming/tool', 'pc/Local/Temp', 'pc/Downloads', 'pc/Start Menu/Programs/Startup') {
        $dir = Join-Path $work $place; [void][IO.Directory]::CreateDirectory($dir); $f = Join-Path $dir 'tool.exe'; [IO.File]::WriteAllText($f, "MZ`0hello, this is a small unsigned tool`0WriteProcess" + "Memory`0")
        Invoke-FileCheck $f; Check "unsigned tool that uses injection, in $place" ($sync.FileResult.Verdict -eq 'Clean') $sync.FileResult.Verdict
    }

    # a busy, unsigned program in Temp that starts with Windows and goes online: good to know, never a warning
    $busy = Join-Path (Join-Path $work 'pc/Local/Temp') 'busy.exe'; [IO.File]::WriteAllText($busy, "MZ`0hello, this is a game that works hard`0"); $quick = $false; $low = $busy.ToLower()
    foreach ($mix in @('busy', @($low), @(), @()), @('busy and starts with Windows', @($low), @($low), @()), @('starts with Windows and goes online', @(), @($low), @($low)), @('busy, starts with Windows and goes online', @($low), @($low), @($low))) {
        $heavy = @{}; $startPaths = @{}; $netPaths = @{}; $runningPaths = @{ $low = $busy }; foreach ($x in $mix[1]) { $heavy[$x] = 97 }; foreach ($x in $mix[2]) { $startPaths[$x] = $true }; foreach ($x in $mix[3]) { $netPaths[$x] = $true }
        $analyzed = @{}; $flagged = @{}; $results = New-Object Collections.ArrayList; $sync.Cancel = $false; Test-Behavior; $bad = @($results | Where-Object { $_.Level -in 'WARNING', 'CHECK' }); Check "unsigned program in Temp: $($mix[0])" ($bad.Count -eq 0) (@($bad | ForEach-Object { $_.Type }) -join ', ')
    }
    Check 'the busy check really ran' (@($results | Where-Object { $_.Level -eq 'INFO' }).Count -ge 1)

    Section 'Every detection is recorded'
    $bad = @($samples | Where-Object { $_.id -eq 'malware-stealer' })[0]; $dir = Join-Path $work 'lists'; [void][IO.Directory]::CreateDirectory($dir); $one = Join-Path $dir 'one.exe'
    $make = { param($path, $extra) [IO.File]::WriteAllText($path, "MZ`0" + (@($bad.parts | ForEach-Object { $_.Replace('~', '') }) -join "`0") + "`0$extra`0") }
    & $make $one 'first'; $sync.Detections = $null; Invoke-FileCheck $one; $d = @($sync.Detections | Where-Object { $_ })[-1]
    Check 'a record was made' ([bool]$d)
    if ($d) {
        Check 'it has the exact file' ($d.Sha256 -eq (Get-FileHash -LiteralPath $one -Algorithm SHA256).Hash -and $d.Path -eq $one); Check 'it has verdict, severity and reason' ($d.Verdict -eq 'Malicious' -and $d.Severity -and $d.Reason.Length -gt 20)
        Check 'it has every rule with its evidence' (@($d.Rules).Count -ge 4 -and @($d.Rules | Where-Object { -not $_.Id -or -not $_.Rule -or -not $_.Evidence -or -not $_.Strength }).Count -eq 0); Check 'severity and confidence are saved apart' ($d.Severity -eq 'critical' -and $d.Confidence -eq 'high') "$($d.Severity), $($d.Confidence)"
        Check 'every rule says why, and what would make us more or less sure' (@($d.Rules | Where-Object { -not $_.Why -or -not $_.Stronger -or -not $_.Weaker -or -not $_.Severity -or -not $_.Confidence }).Count -eq 0 -and $d.Stronger -and $d.Weaker); Check 'it says nothing was done to the file' ($d.Action -match 'none' -and (Test-Path -LiteralPath $one))
    }

    $sync.Detections = @(); $script:recorded = @{}; Add-Result 'CHECK' 'thing.exe' 'Runs hidden' $null 'Hidden startup script'; Add-Result 'WARNING' 'Virus protection is turned off' 'x' $null 'Protection off'; $s1 = $sync.Detections[0]; $s2 = $sync.Detections[1]
    Check 'findings outside files are explained too' (@($s1, $s2 | Where-Object { -not $_.Severity -or -not $_.Confidence -or -not $_.Stronger -or -not $_.Weaker -or -not $_.Rules[0].Why -or -not $_.Rules[0].Id }).Count -eq 0); Check 'an unsafe setting is not called malware' ($s2.Verdict -eq 'Unsafe setting' -and $s1.Verdict -eq 'Suspicious') "$($s1.Verdict), $($s2.Verdict)"

    Section 'The allowlist trusts one exact file'
    $two = Join-Path $dir 'two.exe'; & $make $two 'second'; $hash = (Get-FileHash -LiteralPath $one -Algorithm SHA256).Hash; [void]$trusted.Add($one.ToLower()); [void]$allowed.Add($hash); $allowHit.Clear(); Check 'an entry from an older version does not hide proof of malware' (-not (Test-Allowed $one (Judge $bad.parts))); $allowFor[$hash.ToUpper()] = @((Judge $bad.parts).Labels)
    Check 'the allowed file is allowed' (Test-Allowed $one); Check 'another file in the same folder is not' (-not (Test-Allowed $two))
    $sync.FileResult = $null; Invoke-FolderCheck $dir; $rows = @($sync.FileResult.Rows | ForEach-Object { "$($_.Name) $($_.Text)" }) -join ' | '; Check 'a folder check still shows the neighbour' ($rows -match 'two\.exe'); Check 'and hides the allowed one' ($rows -notmatch 'one\.exe')
    $moved = Join-Path $work 'moved.exe'; [IO.File]::Copy($one, $moved); Check 'the same file somewhere else is allowed, because it is the same file' (Test-Allowed $moved)
    & $make $one 'swapped by something else'; $allowHit.Clear(); Check 'a new file at the trusted path is checked again' (-not (Test-Allowed $one))
    # the app side: settings, fingerprints and the log
    $need = 'Get-FilePrint', 'Get-TextPrint', 'Add-Chain', 'Test-Chain', 'Add-Audit', 'Test-Audit', 'Get-AuditedPrints', 'Get-AllowedPrints', 'Test-Trusted', 'Test-Hidden', 'Remove-Trusted', 'Save-Detections', 'Get-ProtectedReason', 'Protect-Vault', 'Add-VaultLog', 'Lock-File', 'Unlock-File', 'Save-Quarantine', 'Use-Native'
    $code = @($appParts.Ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $need -contains $n.Name }, $true)); Check 'the allowlist code is in the app' ($code.Count -eq $need.Count) "$($code.Count) of $($need.Count)"
    function Save-Settings { }; $printCache = @{}; $script:uninstalled = $false; $appVersion = 'test'; $newsStamp = 'test'; $recordDir = Join-Path $work 'data'; $auditLog = Join-Path $recordDir 'allowlist_audit.jsonl'; $detectionLog = Join-Path $recordDir 'detections.jsonl'
    . ([scriptblock]::Create((@($code | ForEach-Object { $_.Extent.Text }) -join "`n"))); & $make $one 'first'; $hash = Get-FilePrint $one
    $settings = @{ Trusted = @($one); TrustInfo = @("$one|$hash|1|1|2026-12-24|Password stealer") }; Check 'app: a trust entry that this app did not write is ignored' (-not (Test-Trusted $one)); Add-Audit 'allowed' $one $hash 'test'; Check 'app: trusted file' (Test-Trusted $one); Check 'app: neighbour is not trusted' (-not (Test-Trusted $two)); Check 'app: a folder can not be trusted' (-not (Test-Trusted $dir))
    $settings.TrustInfo = @("$one||1|1|2026-12-24"); Check 'app: a path without a fingerprint trusts nothing' (-not (Test-Trusted $one))
    $settings.TrustInfo = @("$one|$hash|1|1|2026-12-24|Password stealer"); $row = { param($level, $type) [pscustomobject]@{ Level = $level; Type = $type; Path = $one } }
    Check 'app: trust hides the result you were shown' (Test-Hidden (& $row 'WARNING' 'Password stealer (Roblox)')); Check 'app: trust does not hide something new in the same file' (-not (Test-Hidden (& $row 'WARNING' 'Password stealer + Keylogger')))
    foreach ($k in 'Flagged program online', 'Harmful program let in', 'Hidden startup script', 'Protection off', 'Antivirus ignored') { Check "app: trust never hides '$k'" (-not (Test-Hidden (& $row 'WARNING' $k))) }
    $settings.TrustInfo = @("$one|$hash|1|1|2026-12-24"); Check 'app: an old trust entry never hides proof of malware' (-not (Test-Hidden (& $row 'WARNING' 'Password stealer')))
    Remove-Trusted $one; $a = Test-Audit; Check 'app: every change is logged' ($a.Count -eq 2 -and $a.Ok); Check 'app: removing it stops the trust' (-not (Test-Trusted $one))
    $lines = @([IO.File]::ReadAllLines($auditLog)); Check 'app: the log holds the action, fingerprint and time' ((($lines[0] | ConvertFrom-Json).Sha256 -eq $hash) -and ($lines[1] | ConvertFrom-Json).Action -eq 'removed' -and ($lines[1] | ConvertFrom-Json).When)
    $lines[0] = $lines[0].Replace('allowed', 'nothing'); [IO.File]::WriteAllLines($auditLog, $lines); Check 'app: an edited log is noticed' (-not (Test-Audit).Ok)

    Section 'Quarantine keeps the file safe'
    $nat = @($appParts.Ast.FindAll({ param($n) $n -is [Management.Automation.Language.StringConstantExpressionAst] -and $n.Value -match 'class Vault' }, $true))[0]; $nativeCode = $nat.Value; $quarantineDir = Join-Path $work 'vault'; $quarantineFile = Join-Path $quarantineDir 'quarantine.json'; $vaultLog = Join-Path $recordDir 'quarantine_log.jsonl'; $quarantine = New-Object Collections.ArrayList; $denyRun = { }
    $box = Join-Path $work 'box'; [void][IO.Directory]::CreateDirectory($box); $q = Join-Path $box 'thing.exe'; $data = New-Object byte[] 300001; (New-Object Random 5).NextBytes($data); [IO.File]::WriteAllBytes($q, $data); $qh = (Get-FileHash -LiteralPath $q -Algorithm SHA256).Hash
    $item = Lock-File $q 'Password stealer' 'Malicious'; Check 'the file is moved, not deleted' (-not (Test-Path $q) -and (Test-Path $item.Stored)); Check 'it keeps the fingerprint, path, reason and time' ($item.Sha256 -eq $qh -and $item.Original -eq $q -and $item.Reason -eq 'Password stealer' -and $item.Verdict -eq 'Malicious' -and $item.When)
    Check 'the locked copy can not run' ([IO.Path]::GetExtension($item.Stored) -eq '.locked' -and [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($item.Stored), 0, 10) -eq 'XADEDLOCK2'); $done = Unlock-File $item; Check 'it comes back byte for byte' ((Get-FileHash -LiteralPath $q -Algorithm SHA256).Hash -eq $qh -and $done.Path -eq $q -and $quarantine.Count -eq 0)
    $item = Lock-File $q 'x' 'Suspicious'; [IO.File]::WriteAllText($q, 'another file'); $done = Unlock-File $item; Check 'putting back never replaces another file' ([IO.File]::ReadAllText($q) -eq 'another file' -and $done.Path -ne $q -and (Get-FileHash -LiteralPath $done.Path -Algorithm SHA256).Hash -eq $qh)
    $item = Lock-File $done.Path 'x' 'Suspicious'; $raw = [IO.File]::ReadAllBytes($item.Stored); $raw[500] = $raw[500] -bxor 1; [IO.File]::WriteAllBytes($item.Stored, $raw); $err = ''; try { [void](Unlock-File $item) } catch { $err = $_.Exception.Message }; Check 'a changed file is not put back' ($err -match 'not the same' -and -not (Test-Path $item.Original) -and (Test-Path $item.Stored))
    $evil = $item.PSObject.Copy(); $evil.Stored = $q; $err = ''; try { [void](Unlock-File $evil) } catch { $err = $_.Exception.Message }; Check 'an edited quarantine list can not point somewhere else' ($err -match 'changed by something else')
    $log = Test-Chain $vaultLog; $acts = @([IO.File]::ReadAllLines($vaultLog) | ForEach-Object { ($_ | ConvertFrom-Json).Action }); Check 'every step is logged' ($log.Ok -and @($acts | Where-Object { $_ -eq 'locked away' }).Count -eq 3 -and @($acts | Where-Object { $_ -eq 'put back' }).Count -eq 2 -and $acts -contains 'not put back')
    $was = @{}; foreach ($n in 'SystemRoot', 'ProgramFiles', 'SystemDrive') { $was[$n] = [Environment]::GetEnvironmentVariable($n) }; $env:SystemRoot = 'C:\Windows'; $env:ProgramFiles = 'C:\Program Files'; $env:SystemDrive = 'C:'
    if ($env:OS -eq 'Windows_NT') { foreach ($sys in 'C:\Windows\explorer.exe', 'C:\Windows\System32\lsass.exe', 'C:\Program Files\Windows Defender\MsMpEng.exe', '\\server\share\a.exe') { Check "Windows file is protected: $sys" ([bool](Get-ProtectedReason $sys)) } }; foreach ($n in $was.Keys) { [Environment]::SetEnvironmentVariable($n, $was[$n]) }

    Section 'A signature is one clue, not a verdict'
    $sm = @($bad.parts); $v = Judge $sm; $signers = @{}; $signers[$one.ToLower()] = @{ Ok = $true; Name = 'Some Company'; Microsoft = $false }; $results = New-Object Collections.ArrayList; $u = Use-Signature $v $one
    Check 'a signed file with proof of malware is still shown' ($u -and $u.Verdict -eq 'Suspicious' -and $u.Level -eq 'CHECK' -and $u.Reason -match 'signed by Some Company'); $v = Judge @('Add-MpPreference -Exclusion~Path C:\'); $u = Use-Signature $v $one; Check 'a signed file with one small sign is only a note' (-not $u -and @($results | Where-Object { $_.Level -eq 'INFO' }).Count -eq 1)
    $id = Get-Identity $two $false; Check 'file identity reads a file without a signature' ($id.Sha256 -eq (Get-FileHash -LiteralPath $two -Algorithm SHA256).Hash -and $id.Status -eq 'NotSigned' -and $id.Problems.Count -eq 0 -and $id.StatusText -eq 'Not signed'); Invoke-FileCheck $two; Check 'no signature adds nothing to the verdict' (@($sync.FileResult.Rules | Where-Object { $_.Group -eq 'signature' }).Count -eq 0)

    Section 'Updates: only a newer, exact file, and the old one stays if anything fails'
    $need = 'Read-UpdateInfo', 'Switch-Version'; $code = @($appParts.Ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $need -contains $n.Name }, $true)); Check 'the update code is in the app' ($code.Count -eq 2); . ([scriptblock]::Create((@($code | ForEach-Object { $_.Extent.Text }) -join "`n")))
    $appBuild = 202612241700; $sha0 = 'a' * 64; $info = { param($v, $b, $s, $z, $n) @{ version = $v; build = $b; sha256 = $s; size = $z; notes = @($n) } | ConvertTo-Json -Compress }
    $new = Read-UpdateInfo (& $info '1.4.2' '202612241800' $sha0 9000000 'Fixed a thing'); Check 'a newer build is offered' ($new -and $new.Build -eq '202612241800' -and $new.Notes[0] -eq 'Fixed a thing')
    foreach ($x in @('the same build', '1.4.2', '202612241700', $sha0, 9000000), @('an older build', '9.9.9', '202612230000', $sha0, 9000000), @('a broken fingerprint', '1.5', '202612250000', 'abc', 9000000), @('a silly size', '1.5', '202612250000', $sha0, 99999999999), @('a version that is not a number', '<b>1</b>', '202612250000', $sha0, 9000000)) { Check "refused: $($x[0])" ($null -eq (Read-UpdateInfo (& $info $x[1] $x[2] $x[3] $x[4] ''))) }
    foreach ($x in '', 'failed', '<html>404</html>', '[]', '{}') { Check "refused: '$x'" ($null -eq (Read-UpdateInfo $x)) }
    $job = @($appParts.Ast.FindAll({ param($n) $n -is [Management.Automation.Language.StringConstantExpressionAst] -and $n.Value -match 'param\(\$sync, \$url, \$size, \$sha, \$file\)' }, $true))[0].Value; $up = Join-Path $work 'update'; [void][IO.Directory]::CreateDirectory($up); $exe = Join-Path $up 'XadedUnmask.exe'
    $body = New-Object byte[] 200000; (New-Object Random 9).NextBytes($body); $bodySha = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($body)).Replace('-', '')
    $port = 0; $web = $null; foreach ($try in 18731..18739) { try { $web = New-Object Net.HttpListener; $web.Prefixes.Add("http://localhost:$try/"); $web.Start(); $port = $try; break } catch { $web = $null } }
    if ($web) {
        $serve = [powershell]::Create(); [void]$serve.AddScript({ param($web, $body) while ($web.IsListening) { try { $c = $web.GetContext(); $u = $c.Request.Url.AbsolutePath; if ($u -eq '/move') { $c.Response.StatusCode = 302; $c.Response.Headers.Add('Location', 'http://localhost/ok') } elseif ($u -eq '/none') { $c.Response.StatusCode = 404 } else { $c.Response.OutputStream.Write($body, 0, $(if ($u -eq '/half') { 90000 } else { $body.Length })) }; $c.Response.Close() } catch { } } }).AddArgument($web).AddArgument($body); $sh = $serve.BeginInvoke()
        foreach ($x in @('the right file is kept', 'ok', $body.Length, $bodySha, 'ready'), @('a file with another fingerprint is thrown away', 'ok', $body.Length, $sha0, 'failed'), @('half a file is thrown away', 'half', $body.Length, $bodySha, 'failed'), @('a file that is too big is thrown away', 'ok', 1000, $bodySha, 'failed'), @('it does not follow the website to somewhere else', 'move', $body.Length, $bodySha, 'failed'), @('a missing file is no problem', 'none', $body.Length, $bodySha, 'failed')) {
            $state = [hashtable]::Synchronized(@{ Got = [long]0; State = 'busy'; Error = '' }); & ([scriptblock]::Create($job)) $state "http://localhost:$port/$($x[1])" $x[2] $x[3] "$exe.new"
            Check $x[0] ($state.State -eq $x[4] -and (Test-Path "$exe.new") -eq ($x[4] -eq 'ready') -and ($x[4] -eq 'ready' -or $state.Error.Length -gt 20)) "$($state.State) $($state.Error)"
            if ($x[4] -eq 'ready') { [IO.File]::Delete("$exe.new") } }
        $web.Stop(); $serve.Dispose()
    } else { Check 'the download tests could run' $false 'no free port' }
    $put = { [IO.File]::WriteAllText($exe, 'old version'); [IO.File]::WriteAllBytes("$exe.new", $body); [IO.File]::Delete("$exe.old") }
    & $put; $started = ''; $why = Switch-Version $exe $bodySha { param($f) $script:started = $f }; Check 'the new version takes the place of the old one' (-not $why -and $script:started -eq $exe -and [IO.File]::ReadAllBytes($exe).Length -eq $body.Length -and [IO.File]::ReadAllText("$exe.old") -eq 'old version')
    & $put; $why = Switch-Version $exe $bodySha { throw 'blocked' }; Check 'if it can not start, the old version is back' ($why -match 'blocked' -and [IO.File]::ReadAllText($exe) -eq 'old version' -and -not (Test-Path "$exe.new"))
    & $put; [IO.File]::WriteAllText("$exe.new", 'swapped'); $script:started = ''; $why = Switch-Version $exe $bodySha { param($f) $script:started = $f }; Check 'a file that was swapped after the download never starts' ($why -match 'changed' -and -not $script:started -and [IO.File]::ReadAllText($exe) -eq 'old version')
    Check 'updates only come from one fixed website' ($appParts.Text -match '\$\{siteUrl\}latest\.json' -and $appParts.Text -match '\$\{siteUrl\}XadedUnmask\.exe' -and $appParts.Text -notmatch 'Start-Process \$update\.')

    Section 'Behavior: several real things have to fit together'
    $ws = @($appParts.Ast.FindAll({ param($n) $n -is [Management.Automation.Language.StringConstantExpressionAst] -and $n.Value -match '# CORRELATE BEGIN' }, $true))[0].Value; . ([scriptblock]::Create([regex]::Match($ws, '(?s)# CORRELATE BEGIN.*?# CORRELATE END').Value))
    $play = { param($c, $gap) $n = 0; $at = [DateTime]'2026-12-24 12:00'; $ev = @(foreach ($k in $c.events) { $n++; [pscustomobject]@{ At = $at.AddMinutes($n * $gap); Kind = $k; Path = 'C:\Users\x\AppData\Local\Temp\thing.exe'; Pid = 5; What = "test $k" } }); $f = @{}; foreach ($q in $c.facts.PSObject.Properties) { $f[$q.Name] = $q.Value }; @(Get-Stories $ev @{ 'c:\users\x\appdata\local\temp\thing.exe' = $f }) }
    foreach ($c in @(Read-List 'behavior.json')) { $o = @(& $play $c 1); $got = if ($o.Count) { $o[0].Id } else { '' }; $ok = $got -eq $c.expect -and (-not $c.confidence -or $o[0].Confidence -eq $c.confidence); $book2.Cases.Add([pscustomobject]@{ Id = $c.id; What = "behavior $($c.what)"; Note = $c.note; Expected = $(if ($c.expect) { $c.expect } else { 'nothing' }); Got = $(if ($got) { $got } else { 'nothing' }); Confidence = $(if ($o.Count) { $o[0].Confidence } else { '' }); Ok = $ok; Rules = @($got | Where-Object { $_ }) }); Check "$($c.id) ($($c.note))" $ok "got '$got', wanted '$($c.expect)'"
        if ($o.Count) { Check "$($c.id) is explained" ($o[0].Why.Length -gt 40 -and $o[0].Stronger -and $o[0].Weaker -and $o[0].Line.Count -ge 2 -and $o[0].Verdict -eq 'Suspicious') } }
    foreach ($k in @($actKinds.Keys) + @($weakKinds.Keys)) { Check "behavior '$k' alone says nothing" (@(& $play ([pscustomobject]@{ events = @($k, $k, $k); facts = [pscustomobject]@{} }) 1).Count -eq 0) }
    Check 'things that happened hours apart are not linked' (@(& $play ([pscustomobject]@{ events = @('data', 'net'); facts = [pscustomobject]@{} }) 200).Count -eq 0)
    $r1 = Get-CommandReason 'powershell.exe' 'powershell -w hidden -enc SQBFAFgAIAAoAE4AZQB3AC0ATwBiAGoAZQBjAHQA'; $r2 = Get-CommandReason 'cmd.exe' 'cmd /c login --token=abcdefSECRET123 --user me'; $r3 = Get-CommandReason 'powershell.exe' ('powershell -w hidden Add-Mp' + 'Preference -ExclusionPath C:\x --token=abcdefSECRET123'); Check 'hidden commands are seen' ($r1[0] -eq 'hidden'); Check 'a normal command is not' (-not $r2); Check 'weakening Defender is seen, and secrets are blanked' ($r3[0] -eq 'tamper' -and $r3[1] -notmatch 'SECRET123')
    Check 'a website on the normal port is normal' (-not (Get-NetReason 'example.com' '1.2.3.4' 443)); Check 'a tunnel address is not' ((Get-NetReason 'abc.ngrok-free.app' '1.2.3.4' 443)[0] -eq 'net'); Check 'a look-alike name is not a tunnel' (-not (Get-NetReason 'notngrok.io.example.com' '1.2.3.4' 443))
    $tree = @{ '1' = @{ Pid = 1; Ppid = 0; Path = 'C:\Windows\explorer.exe' }; '2' = @{ Pid = 2; Ppid = 1; Path = 'C:\x\cheat.exe' }; '3' = @{ Pid = 3; Ppid = 2; Path = 'C:\Windows\System32\cmd.exe' }; '4' = @{ Pid = 4; Ppid = 3; Path = 'C:\Windows\System32\powershell.exe' } }; Check 'a hidden command is traced back to the program that started it' ((Get-Subject 4 $tree { param($p) $p -like 'C:\Windows*' }).Pid -eq 2)
    $e = $null; $wa = [Management.Automation.Language.Parser]::ParseInput($ws, [ref]$null, [ref]$e); $acts2 = @($wa.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -match '^(Stop-Process|Remove-|Set-|Disable-|Stop-Service|Invoke-WebRequest|Invoke-RestMethod|New-ItemProperty|Move-Item|Start-Process|taskkill)' }, $true)); Check 'behavior watch has no command that stops or changes anything' ($acts2.Count -eq 0 -and @($e).Count -eq 0) (@($acts2 | ForEach-Object { $_.Extent.Text }) -join '; '); Check 'and nothing that reads keys, the screen or the clipboard' ($ws -notmatch 'GetAsyncKeyState|SetWindowsHook|CopyFromScreen|GetClipboard|Clipboard\]|MainWindowTitle')
    Save-Detections @($d); Check 'app: detections are saved to the record' ((Test-Path $detectionLog) -and ((@([IO.File]::ReadAllLines($detectionLog))[0] | ConvertFrom-Json).Rules.Count -ge 4))

    Section 'Nothing is ever deleted or locked away by itself'
    $e = $null; $scan = [Management.Automation.Language.Parser]::ParseInput($appParts.Scanner, [ref]$null, [ref]$e)
    $calls = @($scan.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -match '^(Remove-Item|Move-Item|Clear-Content|Set-Content|Rename-Item|Remove-MpThreat|Move-ToQuarantine|del|rm|erase|ri|mi)$' }, $true)); Check 'the scanner has no delete, move or quarantine command' ($calls.Count -eq 0) (@($calls | ForEach-Object { $_.Extent.Text }) -join '; ')
    $calls = @($scan.FindAll({ param($n) $n -is [Management.Automation.Language.InvokeMemberExpressionAst] -and [string]$n.Member.Value -match '^(Delete|Move|MoveTo|WriteAllBytes|Replace)$' -and $n.Extent.Text -match '^\[(System\.)?IO\.|\.(Delete|MoveTo)\(' }, $true)); Check 'and no .NET one either' ($calls.Count -eq 0) (@($calls | ForEach-Object { $_.Extent.Text }) -join '; ')
    Check 'the fast scanner only reads' ($appParts.Fast -notmatch 'File\.(Delete|Move|Write|Create|Replace)|\.Delete\(|FileMode\.(Create|Truncate|Append)|FileAccess\.(Write|ReadWrite)')
    $loose = @($appParts.Ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Move-ToQuarantine' }, $true) | Where-Object {
        # each call must sit behind an answer the person gave: a menu click, a dialog button or a pop-up button
        $p = $_.Parent; $asked = $false; while ($p) { if ($p -is [Management.Automation.Language.IfStatementAst] -and $p.Clauses[0].Item1.Extent.Text -match "\`$answer -eq|\`$id -eq|ShowDialog") { $asked = $true }; if ($p -is [Management.Automation.Language.InvokeMemberExpressionAst] -and [string]$p.Member.Value -eq 'Add_Click') { $asked = $true }; $p = $p.Parent }; -not $asked })
    Check 'quarantine only happens after a click' ($loose.Count -eq 0) (@($loose | ForEach-Object { "line $($_.Extent.StartLineNumber)" }) -join ', ')
    foreach ($w in @('Lock-File', 'Move-ToQuarantine'), @('Unlock-File', 'Restore-FromQuarantine')) { $who = @($appParts.Ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq $w[0] }, $true) | ForEach-Object { $p = $_.Parent; while ($p -and $p -isnot [Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; $p }); Check "$($w[0]) is only used after you said yes" ($who.Count -eq 1 -and $who[0].Name -eq $w[1] -and $who[0].Extent.Text.IndexOf("if (`$answer -ne 'Yes') { return }") -gt 0 -and $who[0].Extent.Text.IndexOf("if (`$answer -ne 'Yes') { return }") -lt $who[0].Extent.Text.IndexOf($w[0])) }
    $e = $null; Check 'checked files are still there' ((Test-Path $one) -and (Test-Path $two) -and (Test-Path $moved))

    # ---------- the real apps ----------
    $okCorpus = $false
    if ($Corpus) {
        $manifest = @(Read-List 'corpus/manifest.json'); $accepted = @(foreach ($m in $manifest) { foreach ($x in @($m.exceptions)) { if ($x) { [pscustomobject]@{ app = $m.app; file = $x.file; why = $x.why; name = $m.file } } } }); $byFile = @{}; foreach ($m in $manifest) { $byFile[$m.file] = $m }; $root = Join-Path $Cache 'x'
        $have = @($manifest | Where-Object { Test-Path -LiteralPath (Join-Path $root "$($_.file).ok") }); Section "Real, legitimate apps ($($have.Count) of $($manifest.Count))"
        if (-not $have.Count) { Check 'the corpus is downloaded' $false 'run tests/get-corpus.ps1 first' } else {
            $files = New-Object 'Collections.Generic.List[string]'; $owner = @{}
            foreach ($a in $have) { foreach ($f in Get-ChildItem -LiteralPath (Join-Path $root $a.file) -Recurse -File -Force) { if ($f.Extension -match '^\.(exe|scr|com|dll|bat|cmd|vbs|js|ps1|hta|jar|msi|py|pyw|sys)$') { $files.Add($f.FullName); $owner[$f.FullName] = $a.file } } }
            $job = [Xaded.Scan]::Files($files.ToArray(), 1000000000, 86400.0, [Math]::Max(2, [Environment]::ProcessorCount), $true); while (-not $job.Finished) { Start-Sleep -Milliseconds 200 }
            $found = New-Object 'Collections.Generic.List[object]'; $counts = @{ Clean = 0; Unknown = 0; Suspicious = 0; Malicious = 0 }; $hits = @{}; $unread = 0; $perApp = @{}; foreach ($a in $have) { $perApp[$a.file] = @{ Clean = 0; Unknown = 0; Suspicious = 0; Malicious = 0; Skipped = 0 } }
            foreach ($f in $files) {
                $rep = $job.Hits[$f]; if (-not $rep -or $rep.Why) { $unread++; $perApp[$owner[$f]].Skipped++; continue }; $v = Get-VerdictFromHits (ConvertFrom-Report $rep) $rep.Packed $now; $counts[$v.Verdict]++; $perApp[$owner[$f]][$v.Verdict]++
                foreach ($q in $v.Rules) { $hits[$q.Id] = 1 + [int]$hits[$q.Id] }
                if ($v.Rules.Count) { $found.Add([pscustomobject][ordered]@{ App = $byFile[$owner[$f]].app; Sample = $owner[$f]; File = $f.Substring($root.Length + 1).Replace('\', '/'); Verdict = $v.Verdict; Labels = @($v.Labels); Reason = $v.Reason; Rules = @($v.Rules | ForEach-Object { "$($_.Id) $($_.Strength): $($_.Evidence)" }) }) }
            }
            Write-Host "  $($files.Count) programs and scripts: $($counts.Clean) clean, $($counts.Unknown) unknown, $($counts.Suspicious) suspicious, $($counts.Malicious) malicious$(if ($unread) { ", $unread empty or unreadable" })"
            foreach ($x in $found) {
                if ($x.Verdict -eq 'Malicious') { Check "$($x.App) must never be Malicious" $false "$($x.File): $($x.Labels -join ', '). Caused by $($x.Cause)" }
                elseif ($x.Verdict -eq 'Suspicious') { $why = @($accepted | Where-Object { $_.name -eq $x.Sample -and $x.File -like "*$($_.file)" })[0]; $x | Add-Member Known ([bool]$why) -Force; Check "$($x.App) is Suspicious without a known reason" ([bool]$why) "$($x.File): $($x.Labels -join ', '). Caused by $($x.Cause)"; if ($why) { Write-Host "  expected: $($x.App), $($x.Labels -join ', '). $($why.why)" } }
            }
            # which rule tipped it: take the hits away one at a time and see which one changes the answer
            foreach ($x in @($found | Where-Object { $_.Verdict -in 'Malicious', 'Suspicious' })) { $rep = $job.Hits[(Join-Path $root $x.File)]; if (-not $rep) { continue }; $h2 = ConvertFrom-Report $rep; $cause = @(); foreach ($i in @($h2.Keys | Where-Object { $_ -is [int] })) { $less = @{}; foreach ($k in $h2.Keys) { if ($k -isnot [int] -or $k -ne $i) { $less[$k] = $h2[$k] } }; if ($i -eq 0) { $less.names = @() }; if ($i -eq 1) { $less.code = @() }; if ($worse[(Get-VerdictFromHits $less $rep.Packed $now).Verdict] -lt $worse[$x.Verdict]) { $cause += $ruleBook[$i].id } }; $x | Add-Member Cause ($cause -join ' + ') -Force }
            # nothing may get worse than last time without someone looking at it
            $base = Join-Path $PSScriptRoot 'corpus/baseline.json'
            if (Test-Path $base) { $old = @{}; foreach ($b in (Get-Content $base -Raw | ConvertFrom-Json)) { $old[$b.File] = $b.Verdict }; foreach ($x in $found) { if ($old.ContainsKey($x.File) -and $worse[$x.Verdict] -gt $worse[$old[$x.File]]) { Check "$($x.File) got worse" $false "$($old[$x.File]) is now $($x.Verdict). Caused by $(if ($x.Cause) { $x.Cause } else { @($x.Rules) -join ' | ' })" } } }
            $book2.Files = $found; $book2.Rules = $hits; $book2.Total = $files.Count; $book2.Counts = $counts; $book2.Unread = $unread; $book2.Apps = @(foreach ($m in $have) { [pscustomobject]@{ Sample = $m; Counts = $perApp[$m.file] } })
            Check 'the corpus was really scanned' ($files.Count -gt 100 -and $unread -lt ($files.Count / 50)); $okCorpus = $have.Count -ge ($manifest.Count * 0.9)
            Check 'enough of the corpus is here to approve rules' ($okCorpus -or -not $Approve) "$($have.Count) of $($manifest.Count)"
        }
    }
    # ---------- real malware, only when asked for, only inside a virtual machine, only read ----------
    if ($MalwareDir) {
        Section 'Real malware samples (read only)'; $vm = $false; try { $pc = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop; $vm = "$($pc.Manufacturer) $($pc.Model)" -match 'Virtual|VMware|VirtualBox|innotek|QEMU|KVM|Xen|Parallels|Bochs' } catch { }
        if (-not $Isolated -or -not $vm) { Check 'real malware is only read inside a virtual machine' $false 'use a virtual machine without network, and add -Isolated' }
        else { $lab = @(Get-ChildItem -LiteralPath $MalwareDir -Recurse -File -Force); $n = @{ Clean = 0; Unknown = 0; Suspicious = 0; Malicious = 0 }; $job2 = [Xaded.Scan]::Files([string[]]@($lab | ForEach-Object { $_.FullName }), 1000000000, 86400.0, 2, $true); while (-not $job2.Finished) { Start-Sleep -Milliseconds 200 }; foreach ($f in $lab) { $rep = $job2.Hits[$f.FullName]; if ($rep -and -not $rep.Why) { $n[(Get-VerdictFromHits (ConvertFrom-Report $rep) $rep.Packed $now).Verdict]++ } }; $book2.Lab = $n; Write-Host "  $($lab.Count) samples: $($n.Malicious) malicious, $($n.Suspicious) suspicious, $($n.Unknown) unknown, $($n.Clean) clean" }
    }
} finally { foreach ($n in $keep.Keys) { [Environment]::SetEnvironmentVariable($n, $keep[$n]) }; try { [IO.Directory]::Delete($work, $true) } catch { } }

if ($Corpus -or $MalwareDir) { $where = Write-Report $book2 $ruleBook $PSScriptRoot $ReportDir @($script:failed) $script:pass $engineHash; Write-Host "`nReport: $where" }
Write-Host ''
if ($script:failed.Count) { Write-Host "$($script:failed.Count) failed, $($script:pass) passed." -ForegroundColor Red; exit 1 }
Write-Host "All $($script:pass) checks passed." -ForegroundColor Green
if ($Approve) {
    if (-not $okCorpus) { Write-Host 'Rules are only approved together with -Corpus.' -ForegroundColor Yellow; exit 1 }
    $utf = New-Object Text.UTF8Encoding($false); $ids = [ordered]@{}; foreach ($r in $ruleBook) { $ids[$r.id] = [ordered]@{ hash = (Get-RuleHash $r); corpusHits = [int]$hits[$r.id] } }
    $book = [ordered]@{ note = 'Made by tests/run-tests.ps1 -Corpus -Approve. build.ps1 leaves out any rule that is not in here with this exact hash.'; date = (Get-Date).ToString('yyyy-MM-dd'); engine = $engineHash; apps = $have.Count; files = $files.Count; clean = $counts.Clean; unknown = $counts.Unknown; suspicious = $counts.Suspicious; malicious = $counts.Malicious; rules = $ids }
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'approved-rules.json'), ($book | ConvertTo-Json -Depth 5), $utf); [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'corpus/baseline.json'), "[`n" + (@($found | Sort-Object File | ForEach-Object { $_ | ConvertTo-Json -Depth 4 -Compress }) -join ",`n") + "`n]`n", $utf)
    # what the website shows: every app, where it came from, and how many of its files got which answer
    $rows = @($have | Sort-Object app | ForEach-Object {
        $c = $perApp[$_.file]; $page = if ($_.url -match '^https://github\.com/([^/]+/[^/]+)/') { "g:$($Matches[1])" } elseif ($_.url -match '^https://registry\.npmjs\.org/') { "n:$($_.app)" } elseif ($_.url -match 'pythonhosted|pypi') { "p:$($_.app)" } else { '' }
        ConvertTo-Json -Compress @($_.app, $_.category, $page, $c.Clean, $c.Unknown, $c.Suspicious, $c.Malicious, $c.Skipped) })
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'corpus/apps.json'), "[" + ($rows -join ",`n") + "]`n", $utf)
    Write-Host "Approved $($ruleBook.Count) rules."
}
exit 0
