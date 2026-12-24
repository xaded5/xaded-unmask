# Downloads the real, legitimate apps in corpus/manifest.json and unpacks them for testing. About 1.7 GB, kept out of git.
# Every file must have the exact SHA-256 in the manifest, or it is not used. Nothing is ever run.
param([string]$Cache = (Join-Path $PSScriptRoot 'corpus/cache'))
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$dl = Join-Path $Cache 'dl'; $out = Join-Path $Cache 'x'; [void][IO.Directory]::CreateDirectory($dl); [void][IO.Directory]::CreateDirectory($out)
$tar = if ($env:OS -eq 'Windows_NT') { Join-Path $env:SystemRoot 'System32\tar.exe' } else { 'bsdtar' }
$seven = @('7z', "$env:ProgramFiles\7-Zip\7z.exe" | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue })[0]
$list = @(); foreach ($a in (Get-Content (Join-Path $PSScriptRoot 'corpus/manifest.json') -Raw | ConvertFrom-Json)) { $list += $a }; $bad = @()
foreach ($a in $list) {
    $file = Join-Path $dl $a.file; $dir = Join-Path $out $a.file
    try {
        if (-not (Test-Path -LiteralPath $file)) { Write-Host "Downloading $($a.app)"; Invoke-WebRequest -Uri $a.url -OutFile $file -UseBasicParsing }
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $a.sha256) { Remove-Item -LiteralPath $file -Force; throw 'its fingerprint does not match the manifest' }
        if (Test-Path -LiteralPath "$dir.ok") { continue }
        [void][IO.Directory]::CreateDirectory($dir)
        if ($a.file -match '\.(zip|whl|tgz|tar\.gz|7z|nupkg)$') { & $tar -xf $file -C $dir 2>$null; if (-not @(Get-ChildItem -LiteralPath $dir -Force).Count) { throw 'it could not be unpacked' } }
        else { Copy-Item -LiteralPath $file -Destination (Join-Path $dir $a.file) -Force; if ($seven -and $a.file -match '\.(exe|msi)$') { $inner = Join-Path $dir 'inside'; & $seven x -y "-o$inner" $file 2>$null | Out-Null } }
        [IO.File]::WriteAllText("$dir.ok", '')
    } catch { $bad += $a.app; Write-Warning "$($a.app): $($_.Exception.Message)" }
}
Write-Host "$($list.Count - $bad.Count) of $($list.Count) apps ready in $out"
if ($bad.Count) { Write-Host "Not available: $($bad -join ', ')" }
