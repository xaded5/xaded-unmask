# Loads the app's real detection engine, straight out of src/pc_safety_check.bat, without opening the app.
# Nothing here is a copy: when the app changes, the tests test the change.
param([string]$RepoRoot = (Split-Path $PSScriptRoot -Parent))

function Get-Sha([string]$text) { $sha = [Security.Cryptography.SHA256]::Create(); try { -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)) | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() } }
# Changing anything that matters in a rule changes this, and the rule has to pass the tests again
function Get-RuleHash($r) { Get-Sha (@($r.id, $r.category, $r.name, $r.pattern, (@($r.words) -join '|'), $r.group, $r.strength) -join "`n") }
function Quote($t) { "'" + ([string]$t).Replace("'", "''") + "'" }
function Get-RuleList($root) { $out = @(); foreach ($r in (Get-Content (Join-Path $root 'rules/rules.json') -Raw | ConvertFrom-Json)) { $out += $r }; $out }
# The rules as the app stores them
function New-RuleBlock($rules) {
    $list = (@($rules | ForEach-Object { "    @($(Quote $_.category), $(Quote $_.name), $(Quote $_.pattern), $(Quote $_.id), $(Quote $_.group), $(Quote $_.strength))" }) -join ",`n")
    $words = (@($rules | ForEach-Object { "    $(Quote $_.name) = $(Quote (@($_.words) -join '|'))" }) -join "`n")
    $info = (@($rules | ForEach-Object { "    $(Quote $_.id) = @($(Quote $_.severity), $(Quote $_.why), $(Quote $_.stronger), $(Quote $_.weaker))" }) -join "`n")
    "`$rules = foreach (`$r in @(`n$list`n`n)) { [pscustomobject]@{ Cat = `$r[0]; Label = `$r[1]; Pattern = `$r[2]; Id = `$r[3]; Group = `$r[4]; Strength = `$r[5] } }`n`$ruleWords = @{`n$words`n}`n# how bad it is if it is harmful, why it matters, what would make us surer, what would make us less sure`n`$ruleInfo = @{`n$info`n}`n"
}
function Swap($text, $from, $to, $new) { $a = $text.IndexOf("`n", $text.IndexOf($from)) + 1; $b = $text.IndexOf($to); if ($a -lt 1 -or $b -lt $a) { throw "Could not find $from in the app" }; $text.Substring(0, $a) + $new + $text.Substring($b) }

# Every text block in the app, so the scanner and the C# part can be taken out as they are
function Get-AppParts($root) {
    $text = [IO.File]::ReadAllText((Join-Path $root 'src/pc_safety_check.bat')).Replace("`r`n", "`n"); $errors = $null
    $ast = [Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$errors)
    $strings = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.StringConstantExpressionAst] -and $n.Value.Length -gt 5000 }, $true))
    $scanner = @($strings | Where-Object { $_.Value -like 'param($sync, $scanType*' })[0].Value
    $fast = @($strings | Where-Object { $_.Value -match 'class Scan\b' -and $_.Value -match 'namespace Xaded' })[0]
    if (-not $fast) { $fast = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.ExpandableStringExpressionAst] -and $n.Value -match 'class Scan\b' }, $true))[0] }
    if (-not $scanner -or -not $fast) { throw 'Could not find the scanner inside the app.' }
    # the app fills $ in that block the normal way, so do the same
    $code = if ($fast -is [Management.Automation.Language.ExpandableStringExpressionAst]) { $ExecutionContext.InvokeCommand.ExpandString($fast.Value) } else { $fast.Value }
    @{ Ast = $ast; Text = $text; Scanner = $scanner; Fast = $code; Errors = @($errors).Count }
}
# Fingerprint of the engine without its rule list. When it changes, the whole corpus has to be checked again.
function Get-EngineHash($parts) { $t = Swap (Swap $parts.Scanner '# RULES BEGIN' '# RULES END' '') '# KNOWN BEGIN' '# KNOWN END' ''; Get-Sha ($t.Substring(0, $t.IndexOf("`nif (`$targetFile) {")) + "`n" + $parts.Fast) }
# The part of the scanner that only defines things. Dot-source the result to get Get-Verdict, Invoke-FileCheck and the rest.
function Get-EngineBody($parts, $rules) {
    $t = $parts.Scanner; if ($rules) { $t = Swap $t '# RULES BEGIN' '# RULES END' (New-RuleBlock $rules) }
    $t = $t.Substring(0, $t.IndexOf("`nif (`$targetFile) {")); $t.Substring($t.IndexOf(')') + 1)
}
