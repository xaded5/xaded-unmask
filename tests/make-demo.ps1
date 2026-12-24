# Fills in the "build a file" demo on the website with answers from the app's real scanner. build.ps1 runs this.
# Every mix of the eight signs is given to the engine once, so the page can never say something the app would not.
param([string]$Page = (Join-Path (Split-Path $PSScriptRoot -Parent) 'docs/index.html'))
$ErrorActionPreference = 'Stop'; $repo = Split-Path $PSScriptRoot -Parent; . (Join-Path $PSScriptRoot 'engine.ps1')
$appParts = Get-AppParts $repo; $ruleBook = @(Get-RuleList $repo); Add-Type -TypeDefinition $appParts.Fast
$options = @{ Sensitivity = 1; Trusted = @(); TrustInfo = @(); Tar = '' }; $sync = [hashtable]::Synchronized(@{ Queue = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'; Cancel = $false; Hooks = @() }); $selfPaths = @(); $isAdmin = $false; $scanType = 'FullScan'; $targetFile = ''
if (-not $env:SystemRoot) { $env:SystemRoot = '/none' }; foreach ($n in 'APPDATA', 'LOCALAPPDATA', 'USERPROFILE', 'PUBLIC', 'ProgramData') { if (-not [Environment]::GetEnvironmentVariable($n)) { [Environment]::SetEnvironmentVariable($n, '/none') } }
. ([scriptblock]::Create((Get-EngineBody $appParts $ruleBook))); $ErrorActionPreference = 'Stop'; $now = Get-Date
# in the same order as the switches on the page
$signs = @(@('MOD-01'), @('HIDE-01'), @('KEY-01', 'KEY-02', 'LOG-01'), @('STEAL-02', 'STEAL-03'), @('STEAL-01'), @('SEND-02'), @('MINE-01', 'MINE-02'), @('EVADE-01'))
$text = @{}; foreach ($r in $ruleBook) { $text[$r.id] = $r.example.Replace('~', '') }; $names = New-Object 'Collections.Generic.List[string]'; $names.Add(''); $codes = @()
for ($n = 0; $n -lt 256; $n++) {
    $pieces = @(); for ($i = 0; $i -lt 8; $i++) { if ($n -band (1 -shl $i)) { foreach ($id in $signs[$i]) { $pieces += $text[$id] } } }
    $v = Get-VerdictFromBytes ([Text.Encoding]::GetEncoding(28591).GetBytes("MZ`0" + ($pieces -join "`0`0") + "`0")) $now $combined
    $name = if ($v.Verdict -in 'Malicious', 'Suspicious') { @($v.Labels) -join ' + ' } else { '' }; if (-not $names.Contains($name)) { $names.Add($name) }
    $codes += "$(@('Clean', 'Unknown', 'Suspicious', 'Malicious').IndexOf($v.Verdict))$($names.IndexOf($name).ToString('x2'))$(@('none', 'low', 'medium', 'high', 'critical').IndexOf([string]$v.Severity))$([Math]::Max(0, @('low', 'medium', 'high', 'very high').IndexOf([string]$v.Confidence)))"
}
$line = "const DEMO = { names: $(ConvertTo-Json -Compress @($names)), codes: '$($codes -join '')' };"
$apps = Join-Path $PSScriptRoot 'corpus/apps.json'; $list = if (Test-Path $apps) { [IO.File]::ReadAllText($apps).Replace("`r", '').Replace("`n", '') } else { '[]' }
$html = [IO.File]::ReadAllText($Page); foreach ($x in @('DEMO', $line), @('APPS', "const APPS = $list;")) { $new = $x[1]; $html = [regex]::Replace($html, "(?m)^const $($x[0]) = .*$", [Text.RegularExpressions.MatchEvaluator] { param($m) $new }) }
[IO.File]::WriteAllText($Page, $html, (New-Object Text.UTF8Encoding($false))); Write-Host "Demo answers and app list written: $($names.Count - 1) different names."; $names; ($codes | Group-Object { $_[0] } | ForEach-Object { "$($_.Name)=$($_.Count)" }) -join ' '
