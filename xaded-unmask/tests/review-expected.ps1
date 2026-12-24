# Signs off changed expected answers. run-tests.ps1 fails until somebody does this, so an answer can never change by accident.
#   review-expected.ps1 -Reviewer "xadedd" -Reason "Added three new launchers"
param([Parameter(Mandatory = $true)][string]$Reviewer, [Parameter(Mandatory = $true)][string]$Reason, [switch]$Yes)
$ErrorActionPreference = 'Stop'; . (Join-Path $PSScriptRoot 'engine.ps1'); . (Join-Path $PSScriptRoot 'report.ps1')
if ($Reviewer.Trim().Length -lt 2 -or $Reason.Trim().Length -lt 10) { throw 'Say who looked at it, and why it changed (at least 10 letters).' }
$now = Get-ExpectedMap $PSScriptRoot; $list = @(Compare-Expected $PSScriptRoot $now); if (-not $list.Count) { Write-Host 'Nothing changed, so there is nothing to sign off.'; return }
Write-Host "$($list.Count) expected answer(s) changed:"; $list | ForEach-Object { Write-Host "  $_" }
if (-not $Yes -and (Read-Host "`nDid you look at every line, and is each one right? Type yes") -ne 'yes') { Write-Host 'Nothing was saved.'; exit 1 }
$file = Join-Path $PSScriptRoot 'expected-review.json'; $old = @(); if (Test-Path -LiteralPath $file) { foreach ($x in (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json).reviews) { $old += $x } }
$old += [ordered]@{ when = (Get-Date).ToString('o'); reviewer = $Reviewer; reason = $Reason; changes = $list.Count; first = @($list | Select-Object -First 40) }
[IO.File]::WriteAllText($file, ([ordered]@{ note = 'Made by review-expected.ps1. Do not edit by hand.'; reviews = $old; expected = $now } | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false))); Write-Host "Signed off by $Reviewer."
