<# :
@echo off
set "SELF=%~f0"
start "" conhost.exe powershell -NoProfile -STA -ExecutionPolicy Bypass -Command "iex (Get-Content -LiteralPath $env:SELF -Raw)"
exit /b
#>
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
# Hidden next to the clock already? Then opening the app again brings that one back, and does not start a second one.
if (-not $env:XADED_FILE -and -not $env:XADED_AUTO) {
    $wake = $null; try { $wake = [Threading.EventWaitHandle]::OpenExisting('Local\XadedUnmask.Show') } catch { $Error.Clear() }
    if ($wake) { [void]$wake.Set(); $wake.Dispose(); exit 0 }
}

# Give the app its own taskbar identity, so it shows its own icon instead of PowerShell's
Add-Type -Namespace Xaded -Name Shell -MemberDefinition '[DllImport("shell32.dll")] public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id); [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state);'
[void][Xaded.Shell]::SetCurrentProcessExplicitAppUserModelID('XadedUnmask')

# Rounded font shipped next to this file (falls back to Segoe UI)
$here = Split-Path $env:SELF -Parent
$fonts = New-Object Drawing.Text.PrivateFontCollection
foreach ($file in 'XadedRound.ttf', 'XadedRound-Bold.ttf', 'XadedText.ttf', 'XadedIcons.ttf') {
    $fontFile = Join-Path $here $file
    if (Test-Path -LiteralPath $fontFile) { $fonts.AddFontFile($fontFile) }
}
$round = $fonts.Families | Where-Object Name -eq 'Xaded Round' | Select-Object -First 1
$roundBold = $fonts.Families | Where-Object Name -eq 'Xaded Round Bold' | Select-Object -First 1
if (-not $round) { $round = New-Object Drawing.FontFamily('Segoe UI') }
if (-not $roundBold) { $roundBold = $round }
$bodyFamily = $fonts.Families | Where-Object Name -eq 'Xaded Text' | Select-Object -First 1
if (-not $bodyFamily) { $bodyFamily = $round }
# Windows sometimes swaps a font it does not like for its own without saying so. If that happens, use the bubbly one instead.
try {
    $probe = [Drawing.Graphics]::FromImage((New-Object Drawing.Bitmap(1, 1))); $wide = { param($family) $pf = New-Object Drawing.Font($family, [single]60); $probe.MeasureString('Press Quick Check to start, mimi', $pf, 9000, [Drawing.StringFormat]::GenericTypographic).Width }
    $plain = & $wide (New-Object Drawing.FontFamily('Segoe UI'))
    if ([Math]::Abs((& $wide $round) - $plain) -lt 2) { $round = $roundBold }; if ([Math]::Abs((& $wide $bodyFamily) - $plain) -lt 2) { $bodyFamily = $round }
} catch { }
# Bold or large text uses the bubbly font; small regular text uses the easier-to-read one
function New-Font($size, [switch]$Bold) {
    $family = if ($Bold) { $roundBold } elseif ($size -lt 12.5) { $bodyFamily } else { $round }
    $scale = if ($textScale) { $textScale } else { 1.0 }
    New-Object Drawing.Font($family, [single]($size * $scale))
}

# Color themes and saved settings
function New-Theme($accent, $accent2, $glow, $night, $panel, $deep, $pageTop, $pageBottom, $light, $strong, $buttonTop, $buttonBottom, $ink, $soft) {
    $c = { param($v) [Drawing.Color]::FromArgb($v[0], $v[1], $v[2]) }
    @{ Accent = & $c $accent; Accent2 = & $c $accent2; Glow = & $c $glow; Night = & $c $night; Panel = & $c $panel; Deep = & $c $deep
       PageTop = & $c $pageTop; PageBottom = & $c $pageBottom; Light = & $c $light; Strong = & $c $strong
       ButtonTop = & $c $buttonTop; ButtonBottom = & $c $buttonBottom; Ink = & $c $ink; Soft = & $c $soft }
}
$themes = [ordered]@{
    'Violet Night' = New-Theme @(124,77,255) @(0,200,255) @(80,230,255) @(14,10,34) @(38,22,74) @(62,30,120) @(246,242,255) @(230,244,255) @(150,100,255) @(105,60,235) @(112,72,235) @(78,44,190) @(55,35,100) @(120,100,165)
    'Sakura' = New-Theme @(225,80,150) @(255,140,200) @(255,185,225) @(30,10,24) @(72,22,54) @(120,30,82) @(255,243,249) @(250,232,244) @(245,120,180) @(190,50,120) @(215,75,145) @(160,40,105) @(95,30,70) @(165,100,140)
    'Ocean' = New-Theme @(20,130,230) @(0,220,200) @(120,240,255) @(6,16,32) @(14,40,74) @(20,72,124) @(238,248,255) @(226,244,250) @(80,170,250) @(10,95,190) @(25,125,225) @(10,85,170) @(20,50,90) @(85,120,160)
    'Toxic' = New-Theme @(50,190,90) @(190,255,70) @(170,255,130) @(8,18,10) @(20,46,26) @(32,92,48) @(244,255,244) @(232,250,236) @(110,220,130) @(30,140,65) @(45,165,80) @(25,115,55) @(25,70,40) @(90,140,100)
    'Blood Moon' = New-Theme @(210,40,60) @(255,130,70) @(255,160,130) @(20,6,8) @(62,14,20) @(112,22,32) @(255,244,244) @(250,234,234) @(240,90,100) @(160,25,40) @(195,40,60) @(135,20,35) @(90,25,30) @(160,95,100)
    'Mono' = New-Theme @(120,120,145) @(215,215,235) @(230,230,255) @(10,10,14) @(34,34,44) @(62,62,82) @(246,246,250) @(234,236,242) @(160,160,185) @(80,80,100) @(95,95,118) @(58,58,74) @(40,40,55) @(115,115,135)
}
$settingsFile = Join-Path $env:APPDATA 'XadedChecker\settings.json'
$settings = @{ Theme = 'Violet Night'; Snow = 2; ShowStart = $true; AskAdmin = $true; CloseToTray = $false; Sensitivity = 1; Trusted = @(); CustomAccent = $null; Character = ''; TextSize = 0
              Sounds = $true; Notify = $true; Calm = $false; AutoQuick = $false; Music = $true; Background = $true; Song = ''; MusicVolume = 0.12; SongTitle = ''; SongArtist = ''; SongCover = ''
              Weather = 0; AnimSpeed = 1; Language = 0; Compact = $false; ContextMenu = $true; WatchDownloads = $true; Schedule = 0; ScheduledExe = ''; Ignore = @(); SecretUnlocked = $false; CheckUpdates = $true; UpdateLater = ''; Badges = @()
              XP = 0; XPDay = ''; XPToday = 0; Codes = @(); MadeTheme = ''; Seasonal = $true; Speech = $true; Outfit = 0; LastDay = ''; UndoLog = @(); StartupOff = @(); SeasonSkip = ''; Pinned = @(); SortBy = 0; TrustInfo = @(); StartupGuard = $true; BundleCheck = $true; TourDone = $false; SeenNews = ''; LeftOff = @(); BgSong = 0; DefenderScan = $false; BehaviorWatch = $false; Offline = $false; Reputation = $false; VtKey = ''; TrustMoved = $false }
$script:brandNew = -not (Test-Path -LiteralPath $settingsFile)
try {
    if (Test-Path -LiteralPath $settingsFile) {
        $saved = Get-Content -LiteralPath $settingsFile -Raw | ConvertFrom-Json
        foreach ($name in @($settings.Keys)) { if ($null -ne $saved.$name) { $settings[$name] = $saved.$name } }
        $settings.Trusted = @($settings.Trusted | Where-Object { $_ })
        $settings.Ignore = @($settings.Ignore | Where-Object { $_ })
        foreach ($name in 'Badges', 'Codes', 'UndoLog', 'StartupOff', 'Pinned', 'TrustInfo', 'LeftOff') { $settings[$name] = @($settings[$name] | Where-Object { $_ }) }
    }
} catch { }
function New-CustomTheme($rgb) {
    $mix = { param($a, $b, $f) @([int]($a[0] + ($b[0] - $a[0]) * $f), [int]($a[1] + ($b[1] - $a[1]) * $f), [int]($a[2] + ($b[2] - $a[2]) * $f)) }
    $c = @([int]$rgb[0], [int]$rgb[1], [int]$rgb[2]); $w = @(255, 255, 255); $k = @(0, 0, 0)
    New-Theme $c (& $mix $c $w 0.45) (& $mix $c $w 0.65) (& $mix $c $k 0.9) (& $mix $c $k 0.72) (& $mix $c $k 0.5) (& $mix $c $w 0.95) (& $mix $c $w 0.88) (& $mix $c $w 0.25) (& $mix $c $k 0.2) (& $mix $c $k 0.1) (& $mix $c $k 0.35) (& $mix $c $k 0.65) (& $mix (& $mix $c $k 0.4) @(128, 128, 128) 0.4)
}
if ($settings.CustomAccent) { $themes['Custom'] = New-CustomTheme $settings.CustomAccent }
# Secret theme, unlocked by typing xaded on the start screen
$secretTheme = New-Theme @(255,45,120) @(255,200,80) @(255,130,190) @(6,2,8) @(30,6,18) @(70,10,38) @(255,243,248) @(248,232,240) @(255,95,150) @(190,20,80) @(225,40,110) @(140,15,65) @(85,15,45) @(165,95,125)
if ($settings.SecretUnlocked) { $themes['XADED Secret'] = $secretTheme }
# Theme codes: XC-<main>-<second>-<dark>, like XC-7C4DFF-00C8FF-0E0A22
function New-CodeTheme($code) {
    $m = [regex]::Match([string]$code, '^\s*XC-([0-9A-Fa-f]{6})-([0-9A-Fa-f]{6})-([0-9A-Fa-f]{6})\s*$'); if (-not $m.Success) { return $null }
    $rgb = @(1..3 | ForEach-Object { $h = $m.Groups[$_].Value; ,@([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16)) })
    $made = New-CustomTheme $rgb[0]; $mk = { param($c, $f, $to) [Drawing.Color]::FromArgb([int]($c[0] + ($to - $c[0]) * $f), [int]($c[1] + ($to - $c[1]) * $f), [int]($c[2] + ($to - $c[2]) * $f)) }
    # keep the dark color dark enough for white text
    $dark = $rgb[2]; $lum = (0.3 * $dark[0] + 0.59 * $dark[1] + 0.11 * $dark[2]); if ($lum -gt 70) { $s = 70 / $lum; $dark = @([int]($dark[0] * $s), [int]($dark[1] * $s), [int]($dark[2] * $s)) }
    $made.Accent2 = & $mk $rgb[1] 0 0; $made.Glow = & $mk $rgb[1] 0.35 255; $made.Night = & $mk $dark 0.35 0
    $made.Panel = & $mk $dark 0.08 255; $made.Deep = & $mk $dark 0.2 255
    $made
}
# Themes earned by leveling up, and ones found with secret words
$levelThemes = [ordered]@{
    'Starlight' = @(2, (New-Theme @(90,120,255) @(255,220,120) @(255,235,170) @(6,8,26) @(18,24,62) @(36,46,110) @(242,245,255) @(250,246,232) @(130,155,255) @(65,90,225) @(80,105,235) @(50,70,180) @(28,36,90) @(95,105,155)))
    'Cotton Candy' = @(4, (New-Theme @(240,110,190) @(110,200,255) @(170,225,255) @(26,14,36) @(66,34,80) @(110,60,130) @(255,244,251) @(236,247,255) @(255,150,215) @(215,85,165) @(230,100,180) @(120,130,215) @(90,40,90) @(150,105,150)))
    'Galaxy' = @(7, (New-Theme @(150,60,240) @(255,90,170) @(120,240,255) @(5,3,16) @(26,12,58) @(70,24,116) @(248,241,255) @(255,238,248) @(185,100,255) @(115,35,205) @(135,50,225) @(75,25,150) @(56,22,96) @(125,90,165)))
}
$codeThemes = @{
    'Godly' = (New-Theme @(214,158,30) @(255,95,95) @(255,220,110) @(14,9,4) @(44,30,10) @(92,62,18) @(255,250,236) @(255,241,224) @(245,195,70) @(180,125,15) @(205,150,30) @(140,95,10) @(84,56,10) @(150,120,65))
    'Far Away' = (New-Theme @(110,120,140) @(190,205,225) @(215,225,240) @(7,8,11) @(26,29,36) @(52,58,70) @(244,246,249) @(230,235,241) @(150,160,180) @(75,84,102) @(92,101,120) @(52,59,73) @(36,41,52) @(108,116,132))
}
function Get-Level($xp) { [int][Math]::Floor((1 + [Math]::Sqrt(1 + 4 * [Math]::Max([double]0, [int]$xp) / 50.0)) / 2) }
foreach ($n in $levelThemes.Keys) { if ((Get-Level $settings.XP) -ge $levelThemes[$n][0]) { $themes[$n] = $levelThemes[$n][1] } }
foreach ($n in @($settings.Codes)) { if ($n -and $codeThemes.ContainsKey([string]$n)) { $themes[[string]$n] = $codeThemes[[string]$n] } }
if ($settings.MadeTheme) { $made = New-CodeTheme $settings.MadeTheme; if ($made) { $themes['My theme'] = $made } }
# Seasonal looks: shown by date without touching the saved theme
$seasons = @{
    Christmas = @{ Theme = (New-Theme @(205,45,60) @(50,175,105) @(255,225,150) @(10,16,16) @(20,52,42) @(110,24,36) @(255,248,246) @(236,250,242) @(235,85,95) @(165,28,42) @(195,42,56) @(24,104,70) @(80,26,34) @(125,110,105)); Effect = 0; Outfit = 5 }
    Halloween = @{ Theme = (New-Theme @(238,112,30) @(150,75,240) @(255,185,90) @(12,6,16) @(42,20,54) @(86,38,20) @(255,247,238) @(245,238,255) @(255,150,75) @(195,82,12) @(222,100,24) @(98,42,150) @(78,38,20) @(140,108,125)); Effect = 6; Outfit = 6 }
    Valentine = @{ Theme = (New-Theme @(230,55,115) @(255,150,185) @(255,195,215) @(24,6,16) @(76,18,46) @(130,28,72) @(255,242,247) @(255,234,241) @(250,100,150) @(190,30,88) @(218,50,108) @(150,25,72) @(100,22,56) @(165,98,128)); Effect = 8; Outfit = 1 }
}
function Get-Season($date) {
    $d = $date.Month * 100 + $date.Day
    if ($d -ge 1015 -and $d -le 1031) { 'Halloween' } elseif ($d -ge 1210 -or $d -le 101) { 'Christmas' } elseif ($d -ge 207 -and $d -le 214) { 'Valentine' } else { '' }
}
$season = @{ name = $(if ($settings.Seasonal) { Get-Season (Get-Date) } else { '' }) }
# someone who picked their own theme keeps it until the next season
if ($season.name -and $settings.SeasonSkip -eq "$($season.name) $((Get-Date).AddDays(-5).Year)") { $season.name = '' }
if (-not $themes.Contains([string]$settings.Theme)) { $settings.Theme = 'Violet Night' }
$textScale = @(1.0, 1.12, 1.25)[[Math]::Max([double]0, [Math]::Min(2, [int]$settings.TextSize))]
if ($settings.Compact) { $textScale *= 0.9 }
$theme = if ($season.name) { $seasons[$season.name].Theme } else { $themes[[string]$settings.Theme] }
function Save-Settings {
    $script:uiVersion++
    if ($script:uninstalled) { return }
    try {
        [void](New-Item -ItemType Directory -Force -Path (Split-Path $settingsFile -Parent))
        [pscustomobject]$settings | ConvertTo-Json | Set-Content -LiteralPath $settingsFile -Encoding UTF8
    } catch { }
}
# Translations: English is built in, other languages map the English text to theirs
$langNames = @('English', [regex]::Unescape('Espa\u00f1ol'), [regex]::Unescape('Portugu\u00eas'))
$lang = New-Object 'Collections.Generic.Dictionary[string,string]'
foreach ($pair in @(
    @(1, 'Home', 'Inicio'), @(2, 'Home', 'In\u00edcio'),
    @(1, 'Quick Check', 'Revisi\u00f3n r\u00e1pida'), @(2, 'Quick Check', 'Verifica\u00e7\u00e3o r\u00e1pida'),
    @(1, 'Full Check (more thorough)', 'Revisi\u00f3n completa (m\u00e1s a fondo)'), @(2, 'Full Check (more thorough)', 'Verifica\u00e7\u00e3o completa (mais a fundo)'),
    @(1, 'Check a file', 'Revisar un archivo'), @(2, 'Check a file', 'Verificar um arquivo'),
    @(1, 'Show file in folder', 'Mostrar en la carpeta'), @(2, 'Show file in folder', 'Mostrar na pasta'),
    @(1, 'Startup apps', 'Apps de inicio'), @(2, 'Startup apps', 'Apps de inicializa\u00e7\u00e3o'),
    @(1, 'Info', 'Info'), @(2, 'Info', 'Info'),
    @(1, 'Settings', 'Ajustes'), @(2, 'Settings', 'Configura\u00e7\u00f5es'),
    @(1, 'Themes and options', 'Temas y opciones'), @(2, 'Themes and options', 'Temas e op\u00e7\u00f5es'),
    @(1, 'Click or drag and drop', 'Haz clic o arrastra y suelta'), @(2, 'Click or drag and drop', 'Clique ou arraste e solte'),
    @(1, 'New files and main hiding spots', 'Archivos nuevos y escondites comunes'), @(2, 'New files and main hiding spots', 'Arquivos novos e esconderijos comuns'),
    @(1, 'Every folder in your profile, slower', 'Todas las carpetas de tu perfil, m\u00e1s lento'), @(2, 'Every folder in your profile, slower', 'Todas as pastas do seu perfil, mais lento'),
    @(1, 'Click a result row first', 'Primero haz clic en un resultado'), @(2, 'Click a result row first', 'Primeiro clique em um resultado'),
    @(1, 'How the checker decides', 'C\u00f3mo decide el revisor'), @(2, 'How the checker decides', 'Como o verificador decide'),
    @(1, 'What starts with Windows', 'Lo que arranca con Windows'), @(2, 'What starts with Windows', 'O que inicia com o Windows'),
    @(1, 'All', 'Todo'), @(2, 'All', 'Tudo'),
    @(1, 'Warnings', 'Alertas'), @(2, 'Warnings', 'Alertas'),
    @(1, 'False positives', 'Falsos positivos'), @(2, 'False positives', 'Falsos positivos'),
    @(1, 'Extensions', 'Extensiones'), @(2, 'Extensions', 'Extens\u00f5es'),
    @(1, 'Keyloggers', 'Keyloggers'), @(2, 'Keyloggers', 'Keyloggers'),
    @(1, 'Crypto miners', 'Mineros cripto'), @(2, 'Crypto miners', 'Mineradores cripto'),
    @(1, 'Stealers', 'Ladrones de datos'), @(2, 'Stealers', 'Ladr\u00f5es de dados'),
    @(1, 'File lockers', 'Bloqueadores de archivos'), @(2, 'File lockers', 'Bloqueadores de arquivos'),
    @(1, 'rat, keylogger, crypto miner detection  |  never deletes without asking  |  made by xadedd', 'detecci\u00f3n de rat, keylogger y minero cripto  |  nunca borra sin preguntar  |  hecho por xadedd'), @(2, 'rat, keylogger, crypto miner detection  |  never deletes without asking  |  made by xadedd', 'detec\u00e7\u00e3o de rat, keylogger e minerador cripto  |  nunca apaga sem perguntar  |  feito por xadedd'),
    @(1, 'Checking your PC. You can minimize this, but keep it running.', 'Revisando tu PC. Puedes minimizar esto, pero d\u00e9jalo abierto.'), @(2, 'Checking your PC. You can minimize this, but keep it running.', 'Verificando seu PC. Pode minimizar, mas deixe aberto.'),
    @(1, 'Press Quick Check to start, or check a single file.', 'Pulsa Revisi\u00f3n r\u00e1pida para empezar, o revisa un archivo.'), @(2, 'Press Quick Check to start, or check a single file.', 'Clique em Verifica\u00e7\u00e3o r\u00e1pida para come\u00e7ar, ou verifique um arquivo.'),
    @(1, 'Let go to check this file.', 'Suelta para revisar este archivo.'), @(2, 'Let go to check this file.', 'Solte para verificar este arquivo.'),
    @(1, 'Please wait for the current check to finish first.', 'Espera a que termine la revisi\u00f3n actual.'), @(2, 'Please wait for the current check to finish first.', 'Espere a verifica\u00e7\u00e3o atual terminar.'),
    @(1, 'Please wait for the file check to finish first.', 'Espera a que termine la revisi\u00f3n del archivo.'), @(2, 'Please wait for the file check to finish first.', 'Espere a verifica\u00e7\u00e3o do arquivo terminar.'),
    @(1, 'Please pick a single file, not a folder.', 'Elige un solo archivo, no una carpeta.'), @(2, 'Please pick a single file, not a folder.', 'Escolha um \u00fanico arquivo, n\u00e3o uma pasta.'),
    @(1, 'Run a check first, then save a report.', 'Primero haz una revisi\u00f3n y luego guarda un informe.'), @(2, 'Run a check first, then save a report.', 'Fa\u00e7a uma verifica\u00e7\u00e3o primeiro e depois salve um relat\u00f3rio.'),
    @(1, 'Click a row first. Some rows have no file to show.', 'Primero haz clic en una fila. Algunas filas no tienen archivo.'), @(2, 'Click a row first. Some rows have no file to show.', 'Primeiro clique em uma linha. Algumas linhas n\u00e3o t\u00eam arquivo.'),
    @(1, 'Nothing harmful found by these checks.', 'Estas revisiones no encontraron nada da\u00f1ino.'), @(2, 'Nothing harmful found by these checks.', 'Estas verifica\u00e7\u00f5es n\u00e3o encontraram nada perigoso.'),
    @(1, 'Scanning your PC now!', '\u00a1Revisando tu PC ahora!'), @(2, 'Scanning your PC now!', 'Verificando seu PC agora!'),
    @(1, 'All clear! Your PC looks clean.', '\u00a1Todo bien! Tu PC se ve limpia.'), @(2, 'All clear! Your PC looks clean.', 'Tudo certo! Seu PC parece limpo.'),
    @(1, 'Uh oh... we found something.', 'Uy... encontramos algo.'), @(2, 'Uh oh... we found something.', 'Ops... encontramos algo.'),
    @(1, 'All done! Here is what we found.', '\u00a1Listo! Esto es lo que encontramos.'), @(2, 'All done! Here is what we found.', 'Pronto! Veja o que encontramos.'),
    @(1, 'Ready when you are!', '\u00a1Listo cuando t\u00fa digas!'), @(2, 'Ready when you are!', 'Pronto quando voc\u00ea quiser!'),
    @(1, 'Looking around...', 'Buscando...'), @(2, 'Looking around...', 'Procurando...'),
    @(1, 'Nothing in this group!', '\u00a1Nada en este grupo!'), @(2, 'Nothing in this group!', 'Nada neste grupo!'),
    @(1, 'Pick a filter above to see every result. Start with Warnings.', 'Elige un filtro arriba para ver todo. Empieza por Alertas.'), @(2, 'Pick a filter above to see every result. Start with Warnings.', 'Escolha um filtro acima para ver tudo. Comece por Alertas.'),
    @(1, 'View list', 'Ver lista'), @(2, 'View list', 'Ver lista'),
    @(1, 'so far', 'hasta ahora'), @(2, 'so far', 'at\u00e9 agora'),
    @(1, 'none found', 'ninguno'), @(2, 'none found', 'nenhum'),
    @(1, 'Pick a check', 'Elige una revisi\u00f3n'), @(2, 'Pick a check', 'Escolha uma verifica\u00e7\u00e3o'),
    @(1, 'Quick, or Full for more', 'R\u00e1pida, o Completa para m\u00e1s'), @(2, 'Quick, or Full for more', 'R\u00e1pida, ou Completa para mais'),
    @(1, 'Wait a bit', 'Espera un poco'), @(2, 'Wait a bit', 'Espere um pouco'),
    @(1, 'Watch the bar fill up', 'Mira c\u00f3mo se llena la barra'), @(2, 'Watch the bar fill up', 'Veja a barra encher'),
    @(1, 'Read results', 'Lee los resultados'), @(2, 'Read results', 'Leia os resultados'),
    @(1, 'Red rows first', 'Primero las filas rojas'), @(2, 'Red rows first', 'Primeiro as linhas vermelhas'),
    @(1, 'You can keep using your PC. Results also appear in the filters as they are found.', 'Puedes seguir usando tu PC. Los resultados salen en los filtros al encontrarlos.'), @(2, 'You can keep using your PC. Results also appear in the filters as they are found.', 'Voc\u00ea pode continuar usando o PC. Os resultados aparecem nos filtros quando encontrados.'),
    @(1, 'Tip: Full Check searches every folder in your user profile, so it takes longer.', 'Consejo: la Revisi\u00f3n completa busca en todas las carpetas de tu perfil, as\u00ed que tarda m\u00e1s.'), @(2, 'Tip: Full Check searches every folder in your user profile, so it takes longer.', 'Dica: a Verifica\u00e7\u00e3o completa procura em todas as pastas do seu perfil, ent\u00e3o demora mais.'),
    @(1, 'Save a report', 'Guardar informe'), @(2, 'Save a report', 'Salvar relat\u00f3rio'),
    @(1, 'History', 'Historial'), @(2, 'History', 'Hist\u00f3rico'),
    @(1, 'clean check in a row', 'revisi\u00f3n limpia seguida'), @(2, 'clean check in a row', 'verifica\u00e7\u00e3o limpa seguida'),
    @(1, 'clean checks in a row', 'revisiones limpias seguidas'), @(2, 'clean checks in a row', 'verifica\u00e7\u00f5es limpas seguidas'),
    @(1, 'A fast look at the places malware usually hides.', 'Un vistazo r\u00e1pido a donde suele esconderse el malware.'), @(2, 'A fast look at the places malware usually hides.', 'Uma olhada r\u00e1pida onde o malware costuma se esconder.'),
    @(1, 'Usually takes a few minutes.', 'Suele tardar unos minutos.'), @(2, 'Usually takes a few minutes.', 'Costuma levar alguns minutos.'),
    @(1, 'New files', 'Archivos nuevos'), @(2, 'New files', 'Arquivos novos'),
    @(1, 'Anything added in the last 30 days', 'Todo lo a\u00f1adido en los \u00faltimos 30 d\u00edas'), @(2, 'Anything added in the last 30 days', 'Tudo que foi adicionado nos \u00faltimos 30 dias'),
    @(1, 'Hiding spots', 'Escondites'), @(2, 'Hiding spots', 'Esconderijos'),
    @(1, 'Downloads, Desktop, app folders, Temp', 'Descargas, Escritorio, carpetas de apps, Temp'), @(2, 'Downloads, Desktop, app folders, Temp', 'Downloads, \u00c1rea de Trabalho, pastas de apps, Temp'),
    @(1, 'Running now', 'Ahora mismo'), @(2, 'Running now', 'Rodando agora'),
    @(1, 'Programs, startup and connections', 'Programas, inicio y conexiones'), @(2, 'Programs, startup and connections', 'Programas, inicializa\u00e7\u00e3o e conex\u00f5es'),
    @(1, 'Looks inside every program in your user profile.', 'Mira dentro de cada programa de tu perfil.'), @(2, 'Looks inside every program in your user profile.', 'Olha dentro de cada programa do seu perfil.'),
    @(1, 'Can take a long time on a big PC.', 'Puede tardar bastante en una PC grande.'), @(2, 'Can take a long time on a big PC.', 'Pode demorar bastante em um PC grande.'),
    @(1, 'Every folder', 'Todas las carpetas'), @(2, 'Every folder', 'Todas as pastas'),
    @(1, 'Your whole user profile, new and old', 'Todo tu perfil, nuevo y viejo'), @(2, 'Your whole user profile, new and old', 'Todo o seu perfil, novo e antigo'),
    @(1, 'Extra scan', 'Escaneo extra'), @(2, 'Extra scan', 'Verifica\u00e7\u00e3o extra'),
    @(1, 'Plus Windows'' built-in scanner', 'M\u00e1s el esc\u00e1ner de Windows'), @(2, 'Plus Windows'' built-in scanner', 'Mais o antiv\u00edrus do Windows'),
    @(1, 'Stop this check', 'Detener esta revisi\u00f3n'), @(2, 'Stop this check', 'Parar esta verifica\u00e7\u00e3o'),
    @(1, 'Stop the running check', 'Detener la revisi\u00f3n en curso'), @(2, 'Stop the running check', 'Parar a verifica\u00e7\u00e3o atual'),
    @(1, 'You can keep using your PC. Stopping keeps the results found so far.', 'Puedes seguir usando tu PC. Al detenerla se guardan los resultados hasta ahora.'), @(2, 'You can keep using your PC. Stopping keeps the results found so far.', 'Pode continuar usando o PC. Parar mant\u00e9m os resultados at\u00e9 agora.'),
    @(1, 'Check a single file', 'Revisa un solo archivo'), @(2, 'Check a single file', 'Verifique um \u00fanico arquivo'),
    @(1, 'We look inside it for RATs, keyloggers, stealers, crypto miners and file lockers.', 'Miramos dentro buscando RATs, keyloggers, ladrones, mineros y bloqueadores.'), @(2, 'We look inside it for RATs, keyloggers, stealers, crypto miners and file lockers.', 'Olhamos dentro procurando RATs, keyloggers, ladr\u00f5es, mineradores e bloqueadores.'),
    @(1, 'Let go to check it!', '\u00a1Suelta para revisarlo!'), @(2, 'Let go to check it!', 'Solte para verificar!'),
    @(1, 'Drag and drop a file or folder here', 'Arrastra y suelta un archivo aqu\u00ed'), @(2, 'Drag and drop a file or folder here', 'Arraste e solte um arquivo aqui'),
    @(1, 'or click this box to choose one', 'o haz clic aqu\u00ed para elegir uno'), @(2, 'or click this box to choose one', 'ou clique aqui para escolher um'),
    @(1, 'Programs, scripts, .zip, .rar and .7z', 'Programas, scripts, .zip, .rar y .7z'), @(2, 'Programs, scripts, .zip, .rar and .7z', 'Programas, scripts, .zip, .rar e .7z'),
    @(1, 'Tip: you can also drop a file straight onto the Checker Icon.', 'Consejo: tambi\u00e9n puedes soltar un archivo sobre el icono del Checker.'), @(2, 'Tip: you can also drop a file straight onto the Checker Icon.', 'Dica: voc\u00ea tamb\u00e9m pode soltar um arquivo no \u00edcone do Checker.'),
    @(1, 'Pick a file to check', 'Elige un archivo para revisar'), @(2, 'Pick a file to check', 'Escolha um arquivo para verificar'),
    @(1, 'Harmful signs found!', '\u00a1Se\u00f1ales da\u00f1inas encontradas!'), @(2, 'Harmful signs found!', 'Sinais perigosos encontrados!'),
    @(1, 'Disguised program!', '\u00a1Programa disfrazado!'), @(2, 'Disguised program!', 'Programa disfar\u00e7ado!'),
    @(1, 'It pretends to be a normal file, a trick used to spread malware. Do not open it.', 'Finge ser un archivo normal, un truco para propagar malware. No lo abras.'), @(2, 'It pretends to be a normal file, a trick used to spread malware. Do not open it.', 'Finge ser um arquivo normal, um truque para espalhar malware. N\u00e3o abra.'),
    @(1, 'Couldn''t see inside', 'No se pudo ver dentro'), @(2, 'Couldn''t see inside', 'N\u00e3o deu para ver dentro'),
    @(1, 'It is packed or encrypted, which hides what it does. Cheats do this, but so does malware.', 'Est\u00e1 empaquetado o cifrado y oculta lo que hace. Los cheats lo hacen, pero el malware tambi\u00e9n.'), @(2, 'It is packed or encrypted, which hides what it does. Cheats do this, but so does malware.', 'Est\u00e1 compactado ou criptografado e esconde o que faz. Cheats fazem isso, mas malware tamb\u00e9m.'),
    @(1, 'No programs inside', 'No hay programas dentro'), @(2, 'No programs inside', 'N\u00e3o h\u00e1 programas dentro'),
    @(1, 'This zip has no programs or scripts in it, so there was nothing to check.', 'Este zip no tiene programas ni scripts, as\u00ed que no hab\u00eda nada que revisar.'), @(2, 'This zip has no programs or scripts in it, so there was nothing to check.', 'Este zip n\u00e3o tem programas nem scripts, ent\u00e3o n\u00e3o havia nada para verificar.'),
    @(1, 'No harmful signs found', 'No se encontraron se\u00f1ales da\u00f1inas'), @(2, 'No harmful signs found', 'Nenhum sinal perigoso encontrado'),
    @(1, 'No RAT, keylogger, stealer, miner or file locker signs. No scanner catches everything.', 'Sin se\u00f1ales de RAT, keylogger, ladr\u00f3n, minero o bloqueador. Ning\u00fan esc\u00e1ner lo detecta todo.'), @(2, 'No RAT, keylogger, stealer, miner or file locker signs. No scanner catches everything.', 'Sem sinais de RAT, keylogger, ladr\u00e3o, minerador ou bloqueador. Nenhum antiv\u00edrus pega tudo.'),
    @(1, 'SHOW IN FOLDER', 'VER EN CARPETA'), @(2, 'SHOW IN FOLDER', 'VER NA PASTA'),
    @(1, 'Open where it is', 'Abrir donde est\u00e1'), @(2, 'Open where it is', 'Abrir onde est\u00e1'),
    @(1, 'DONE', 'LISTO'), @(2, 'DONE', 'PRONTO'),
    @(1, 'Close this', 'Cerrar esto'), @(2, 'Close this', 'Fechar isto'),
    @(1, 'Trust this file (hide it from results)', 'Confiar en este archivo (ocultarlo)'), @(2, 'Trust this file (hide it from results)', 'Confiar neste arquivo (esconder)'),
    @(1, 'Copy file path', 'Copiar ruta del archivo'), @(2, 'Copy file path', 'Copiar caminho do arquivo'),
    @(1, 'Save a report of all results...', 'Guardar un informe de todo...'), @(2, 'Save a report of all results...', 'Salvar um relat\u00f3rio de tudo...'),
    @(1, 'Wait a sec!', '\u00a1Espera!'), @(2, 'Wait a sec!', 'Espera a\u00ed!'),
    @(1, 'Leaving already?', '\u00bfYa te vas?'), @(2, 'Leaving already?', 'J\u00e1 vai embora?'),
    @(1, 'KEEP RUNNING', 'SEGUIR ABIERTO'), @(2, 'KEEP RUNNING', 'CONTINUAR'),
    @(1, 'Hide it for now', 'Ocultarlo por ahora'), @(2, 'Hide it for now', 'Esconder por enquanto'),
    @(1, 'CLOSE APP', 'CERRAR APP'), @(2, 'CLOSE APP', 'FECHAR APP'),
    @(1, 'Quit Xaded Unmask', 'Salir de Xaded Unmask'), @(2, 'Quit Xaded Unmask', 'Sair do Xaded Unmask'),
    @(1, 'Run as administrator?', '\u00bfEjecutar como administrador?'), @(2, 'Run as administrator?', 'Executar como administrador?'),
    @(1, 'YES, RESTART', 'S\u00cd, REINICIAR'), @(2, 'YES, RESTART', 'SIM, REINICIAR'),
    @(1, 'Deeper check', 'Revisi\u00f3n m\u00e1s profunda'), @(2, 'Deeper check', 'Verifica\u00e7\u00e3o mais profunda'),
    @(1, 'SKIP', 'OMITIR'), @(2, 'SKIP', 'PULAR'),
    @(1, 'Limited check', 'Revisi\u00f3n limitada'), @(2, 'Limited check', 'Verifica\u00e7\u00e3o limitada'),
    @(1, 'Not restarted. Continuing with a limited check.', 'No se reinici\u00f3. Sigue con una revisi\u00f3n limitada.'), @(2, 'Not restarted. Continuing with a limited check.', 'N\u00e3o reiniciou. Continuando com uma verifica\u00e7\u00e3o limitada.'),
    @(1, 'Xaded Unmask is still running', 'Xaded Unmask sigue abierto'), @(2, 'Xaded Unmask is still running', 'Xaded Unmask continua aberto'),
    @(1, 'Click here to re-open it.', 'Haz clic aqu\u00ed para abrirlo.'), @(2, 'Click here to re-open it.', 'Clique aqui para abrir de novo.'),
    @(1, 'Running your scheduled Quick Check. Click here to watch.', 'Haciendo tu Revisi\u00f3n r\u00e1pida programada. Haz clic para verla.'), @(2, 'Running your scheduled Quick Check. Click here to watch.', 'Fazendo sua Verifica\u00e7\u00e3o r\u00e1pida agendada. Clique para ver.'),
    @(1, 'What will this scan?', '\u00bfQu\u00e9 revisa?'), @(2, 'What will this scan?', 'O que verifica?'),
    @(1, 'What this detects!', '\u00a1Qu\u00e9 detecta!'), @(2, 'What this detects!', 'O que detecta!'),
    @(1, 'Credits', 'Cr\u00e9ditos'), @(2, 'Credits', 'Cr\u00e9ditos'),
    @(1, 'READ BEFORE CONTINUING', 'LEE ANTES DE SEGUIR'), @(2, 'READ BEFORE CONTINUING', 'LEIA ANTES DE CONTINUAR'),
    @(1, 'Everything a check looks at', 'Todo lo que mira una revisi\u00f3n'), @(2, 'Everything a check looks at', 'Tudo o que uma verifica\u00e7\u00e3o olha'),
    @(1, 'Warning signs it looks for', 'Las se\u00f1ales que busca'), @(2, 'Warning signs it looks for', 'Os sinais que procura'),
    @(1, 'Two things to know first', 'Dos cosas que saber primero'), @(2, 'Two things to know first', 'Duas coisas para saber primeiro'),
    @(1, 'The people behind Xaded Unmask', 'La gente detr\u00e1s de Xaded Unmask'), @(2, 'The people behind Xaded Unmask', 'As pessoas por tr\u00e1s do Xaded Unmask'),
    @(1, 'UI Library', 'Librer\u00eda de UI'), @(2, 'UI Library', 'Biblioteca de UI'),
    @(1, 'click to start ', 'clic para empezar '), @(2, 'click to start ', 'clique para come\u00e7ar '),
    @(1, 'Cheats, executors, random downloads: we look inside to see if they''re actually dangerous or just a false positive.', 'Cheats, executors, descargas al azar: miramos dentro para ver si son peligrosos o solo un falso positivo.'), @(2, 'Cheats, executors, random downloads: we look inside to see if they''re actually dangerous or just a false positive.', 'Cheats, executors, downloads aleat\u00f3rios: olhamos dentro para ver se s\u00e3o perigosos ou s\u00f3 um falso positivo.'),
    @(1, 'Your antivirus says it''s a virus? We look to see if it really is.', '\u00bfTu antivirus dice que es un virus? Miramos si de verdad lo es.'), @(2, 'Your antivirus says it''s a virus? We look to see if it really is.', 'Seu antiv\u00edrus diz que \u00e9 v\u00edrus? A gente v\u00ea se \u00e9 mesmo.'),
    @(1, 'Inside unverified programs', 'Dentro de programas sin verificar'), @(2, 'Inside unverified programs', 'Dentro de programas n\u00e3o verificados'),
    @(1, 'Looks inside programs without a verified publisher for signs of RATs, keyloggers, stealers, crypto miners and file lockers.', 'Mira dentro de programas sin editor verificado buscando RATs, keyloggers, ladrones, mineros y bloqueadores.'), @(2, 'Looks inside programs without a verified publisher for signs of RATs, keyloggers, stealers, crypto miners and file lockers.', 'Olha dentro de programas sem editor verificado procurando RATs, keyloggers, ladr\u00f5es, mineradores e bloqueadores.'),
    @(1, 'Hidden folders and disguised files', 'Carpetas ocultas y archivos disfrazados'), @(2, 'Hidden folders and disguised files', 'Pastas ocultas e arquivos disfar\u00e7ados'),
    @(1, 'Searches hidden places and catches tricks like photo.jpg.exe.', 'Busca en lugares ocultos y detecta trucos como foto.jpg.exe.'), @(2, 'Searches hidden places and catches tricks like photo.jpg.exe.', 'Procura em lugares ocultos e pega truques como foto.jpg.exe.'),
    @(1, 'Startup', 'Inicio de Windows'), @(2, 'Startup', 'Inicializa\u00e7\u00e3o'),
    @(1, 'Registry entries, scheduled tasks, services, hidden triggers, login settings and launch hijacks.', 'Registro, tareas programadas, servicios, disparadores ocultos, inicio de sesi\u00f3n y secuestros de arranque.'), @(2, 'Registry entries, scheduled tasks, services, hidden triggers, login settings and launch hijacks.', 'Registro, tarefas agendadas, servi\u00e7os, gatilhos ocultos, login e sequestros de inicializa\u00e7\u00e3o.'),
    @(1, 'Running programs and connections', 'Programas abiertos y conexiones'), @(2, 'Running programs and connections', 'Programas abertos e conex\u00f5es'),
    @(1, 'What is running right now, how hard it works your processor, and what it connects to.', 'Lo que corre ahora, cu\u00e1nto usa tu procesador y a qu\u00e9 se conecta.'), @(2, 'What is running right now, how hard it works your processor, and what it connects to.', 'O que est\u00e1 rodando agora, quanto usa o processador e com o que se conecta.'),
    @(1, 'Browser extensions', 'Extensiones del navegador'), @(2, 'Browser extensions', 'Extens\u00f5es do navegador'),
    @(1, 'Every Chrome, Edge, Brave and Opera extension, and what each one is allowed to do.', 'Cada extensi\u00f3n de Chrome, Edge, Brave y Opera, y lo que puede hacer.'), @(2, 'Every Chrome, Edge, Brave and Opera extension, and what each one is allowed to do.', 'Cada extens\u00e3o do Chrome, Edge, Brave e Opera, e o que ela pode fazer.'),
    @(1, 'Remote access tools (RATs)', 'Herramientas de acceso remoto (RATs)'), @(2, 'Remote access tools (RATs)', 'Ferramentas de acesso remoto (RATs)'),
    @(1, 'Known RAT names, free tunnel addresses, RAT ports, and unverified programs that start with Windows and go online.', 'Nombres de RAT conocidos, t\u00faneles gratis, puertos de RAT y programas sin verificar que arrancan con Windows y se conectan.'), @(2, 'Known RAT names, free tunnel addresses, RAT ports, and unverified programs that start with Windows and go online.', 'Nomes de RAT conhecidos, t\u00faneis gr\u00e1tis, portas de RAT e programas n\u00e3o verificados que iniciam com o Windows e se conectam.'),
    @(1, 'Keyloggers and stealers', 'Keyloggers y ladrones'), @(2, 'Keyloggers and stealers', 'Keyloggers e ladr\u00f5es'),
    @(1, 'Keyboard watching paired with key logs or sending data out, and programs that go after passwords, cookies, Discord tokens and Roblox logins.', 'Espiar el teclado junto con guardar teclas o enviar datos, y programas que buscan contrase\u00f1as, cookies, tokens de Discord y cuentas de Roblox.'), @(2, 'Keyboard watching paired with key logs or sending data out, and programs that go after passwords, cookies, Discord tokens and Roblox logins.', 'Espionar o teclado junto com salvar teclas ou enviar dados, e programas atr\u00e1s de senhas, cookies, tokens do Discord e logins do Roblox.'),
    @(1, 'Mining pool addresses, miner settings, known miners and heavy processor use.', 'Pools de miner\u00eda, ajustes de minero, mineros conocidos y uso alto del procesador.'), @(2, 'Mining pool addresses, miner settings, known miners and heavy processor use.', 'Pools de minera\u00e7\u00e3o, configura\u00e7\u00f5es de minerador, mineradores conhecidos e uso alto do processador.'),
    @(1, 'File lockers (ransomware)', 'Bloqueadores de archivos (ransomware)'), @(2, 'File lockers (ransomware)', 'Bloqueadores de arquivos (ransomware)'),
    @(1, 'Commands that delete Windows backups, and ransom note wording.', 'Comandos que borran copias de seguridad de Windows y textos de rescate.'), @(2, 'Commands that delete Windows backups, and ransom note wording.', 'Comandos que apagam backups do Windows e textos de resgate.'),
    @(1, 'Flagged does not mean malware', 'Marcado no significa malware'), @(2, 'Flagged does not mean malware', 'Marcado n\u00e3o quer dizer malware'),
    @(1, 'Some legitimate apps add startup entries or run unsigned from AppData. Look up the name before deleting anything.', 'Algunas apps leg\u00edtimas arrancan con Windows o corren sin firma desde AppData. Busca el nombre antes de borrar nada.'), @(2, 'Some legitimate apps add startup entries or run unsigned from AppData. Look up the name before deleting anything.', 'Alguns apps leg\u00edtimos iniciam com o Windows ou rodam sem assinatura do AppData. Pesquise o nome antes de apagar algo.'),
    @(1, 'A clean result is not a guarantee', 'Un resultado limpio no es una garant\u00eda'), @(2, 'A clean result is not a guarantee', 'Um resultado limpo n\u00e3o \u00e9 garantia'),
    @(1, 'NOW PLAYING', 'SONANDO'), @(2, 'NOW PLAYING', 'TOCANDO'),
    @(1, 'secret theme unlocked', 'tema secreto desbloqueado'), @(2, 'secret theme unlocked', 'tema secreto desbloqueado'),
    @(1, 'XADED Secret is now in Settings', 'XADED Secret ya est\u00e1 en Ajustes'), @(2, 'XADED Secret is now in Settings', 'XADED Secret agora est\u00e1 nas Configura\u00e7\u00f5es'),
    @(1, 'Changes save automatically and apply straight away.', 'Los cambios se guardan solos y se aplican al instante.'), @(2, 'Changes save automatically and apply straight away.', 'As mudan\u00e7as salvam sozinhas e valem na hora.'),
    @(1, 'Color theme', 'Tema de color'), @(2, 'Color theme', 'Tema de cor'),
    @(1, 'Custom (click to change)', 'Personalizado (clic para cambiar)'), @(2, 'Custom (click to change)', 'Personalizado (clique para mudar)'),
    @(1, 'Pick your own color', 'Elige tu propio color'), @(2, 'Pick your own color', 'Escolha sua pr\u00f3pria cor'),
    @(1, 'Character', 'Personaje'), @(2, 'Character', 'Personagem'),
    @(1, 'The picture shown around the app', 'La imagen que se ve en la app'), @(2, 'The picture shown around the app', 'A imagem que aparece no app'),
    @(1, 'Using your own picture.', 'Usando tu propia imagen.'), @(2, 'Using your own picture.', 'Usando sua pr\u00f3pria imagem.'),
    @(1, 'Using the default character.', 'Usando el personaje por defecto.'), @(2, 'Using the default character.', 'Usando o personagem padr\u00e3o.'),
    @(1, 'Choose picture or GIF', 'Elegir imagen o GIF'), @(2, 'Choose picture or GIF', 'Escolher imagem ou GIF'),
    @(1, 'Use default', 'Usar por defecto'), @(2, 'Use default', 'Usar padr\u00e3o'),
    @(1, 'Background effect', 'Efecto de fondo'), @(2, 'Background effect', 'Efeito de fundo'),
    @(1, 'Snow', 'Nieve'), @(2, 'Snow', 'Neve'),
    @(1, 'Rain', 'Lluvia'), @(2, 'Rain', 'Chuva'),
    @(1, 'Fireflies', 'Luci\u00e9rnagas'), @(2, 'Fireflies', 'Vaga-lumes'),
    @(1, 'Aurora', 'Aurora'), @(2, 'Aurora', 'Aurora'),
    @(1, 'Effect amount', 'Cantidad del efecto'), @(2, 'Effect amount', 'Quantidade do efeito'),
    @(1, 'Off', 'No'), @(2, 'Off', 'N\u00e3o'),
    @(1, 'On', 'S\u00ed'), @(2, 'On', 'Sim'),
    @(1, 'A little', 'Un poco'), @(2, 'A little', 'Um pouco'),
    @(1, 'Lots', 'Mucho'), @(2, 'Lots', 'Muito'),
    @(1, 'Animation speed', 'Velocidad de animaci\u00f3n'), @(2, 'Animation speed', 'Velocidade da anima\u00e7\u00e3o'),
    @(1, 'Slow', 'Lenta'), @(2, 'Slow', 'Lenta'),
    @(1, 'Normal', 'Normal'), @(2, 'Normal', 'Normal'),
    @(1, 'Fast', 'R\u00e1pida'), @(2, 'Fast', 'R\u00e1pida'),
    @(1, 'Detection sensitivity', 'Sensibilidad de detecci\u00f3n'), @(2, 'Detection sensitivity', 'Sensibilidade da detec\u00e7\u00e3o'),
    @(1, 'Relaxed', 'Relajada'), @(2, 'Relaxed', 'Relaxada'),
    @(1, 'Balanced', 'Equilibrada'), @(2, 'Balanced', 'Equilibrada'),
    @(1, 'Strict', 'Estricta'), @(2, 'Strict', 'Rigorosa'),
    @(1, 'Fewer flags: needs more warning signs before flagging a file.', 'Menos marcas: necesita m\u00e1s se\u00f1ales antes de marcar un archivo.'), @(2, 'Fewer flags: needs more warning signs before flagging a file.', 'Menos marca\u00e7\u00f5es: precisa de mais sinais antes de marcar um arquivo.'),
    @(1, 'Recommended: a file needs a few warning signs that line up.', 'Recomendado: un archivo necesita varias se\u00f1ales que coincidan.'), @(2, 'Recommended: a file needs a few warning signs that line up.', 'Recomendado: um arquivo precisa de alguns sinais que batem.'),
    @(1, 'More flags: one fewer warning sign is enough, so expect more false positives.', 'M\u00e1s marcas: basta una se\u00f1al menos, as\u00ed que habr\u00e1 m\u00e1s falsos positivos.'), @(2, 'More flags: one fewer warning sign is enough, so expect more false positives.', 'Mais marca\u00e7\u00f5es: basta um sinal a menos, ent\u00e3o espere mais falsos positivos.'),
    @(1, 'Text size', 'Tama\u00f1o del texto'), @(2, 'Text size', 'Tamanho do texto'),
    @(1, 'Large', 'Grande'), @(2, 'Large', 'Grande'),
    @(1, 'Extra large', 'Muy grande'), @(2, 'Extra large', 'Muito grande'),
    @(1, 'Applies next time you open the app.', 'Se aplica la pr\u00f3xima vez que abras la app.'), @(2, 'Applies next time you open the app.', 'Vale na pr\u00f3xima vez que abrir o app.'),
    @(1, 'Language', 'Idioma'), @(2, 'Language', 'Idioma'),
    @(1, 'Buttons, menus and main text. Restart the app so everything switches.', 'Botones, men\u00fas y texto principal. Reinicia la app para cambiarlo todo.'), @(2, 'Buttons, menus and main text. Restart the app so everything switches.', 'Bot\u00f5es, menus e texto principal. Reinicie o app para mudar tudo.'),
    @(1, 'Sound and music', 'Sonido y m\u00fasica'), @(2, 'Sound and music', 'Som e m\u00fasica'),
    @(1, 'Sound effects', 'Efectos de sonido'), @(2, 'Sound effects', 'Efeitos sonoros'),
    @(1, 'A soft chime when a check finishes, and an alert when something is found.', 'Un sonido suave al terminar y una alerta si se encuentra algo.'), @(2, 'A soft chime when a check finishes, and an alert when something is found.', 'Um som suave ao terminar e um alerta se algo for encontrado.'),
    @(1, 'Notify me when a check finishes', 'Avisarme cuando termine una revisi\u00f3n'), @(2, 'Notify me when a check finishes', 'Me avisar quando uma verifica\u00e7\u00e3o terminar'),
    @(1, 'Shows a small pop-up if the app is minimized or in the background.', 'Muestra una notificaci\u00f3n si la app est\u00e1 minimizada o en segundo plano.'), @(2, 'Shows a small pop-up if the app is minimized or in the background.', 'Mostra uma notifica\u00e7\u00e3o se o app estiver minimizado ou em segundo plano.'),
    @(1, 'Start screen music', 'M\u00fasica de la pantalla de inicio'), @(2, 'Start screen music', 'M\u00fasica da tela inicial'),
    @(1, 'Plays on the start screen until you click start.', 'Suena en la pantalla de inicio hasta que empiezas.'), @(2, 'Plays on the start screen until you click start.', 'Toca na tela inicial at\u00e9 voc\u00ea come\u00e7ar.'),
    @(1, 'Options', 'Opciones'), @(2, 'Options', 'Op\u00e7\u00f5es'),
    @(1, 'Show the start screen when opening', 'Mostrar la pantalla de inicio al abrir'), @(2, 'Show the start screen when opening', 'Mostrar a tela inicial ao abrir'),
    @(1, 'The animated screen with the tabs and "click to start".', 'La pantalla animada con las pesta\u00f1as y "clic para empezar".'), @(2, 'The animated screen with the tabs and "click to start".', 'A tela animada com as abas e "clique para come\u00e7ar".'),
    @(1, 'Ask to run as administrator', 'Preguntar para ejecutar como administrador'), @(2, 'Ask to run as administrator', 'Perguntar para executar como administrador'),
    @(1, 'Lets the checker look deeper. Turn off to always run a limited check.', 'Deja que el revisor mire m\u00e1s a fondo. Ap\u00e1galo para revisar siempre de forma limitada.'), @(2, 'Lets the checker look deeper. Turn off to always run a limited check.', 'Deixa o verificador olhar mais a fundo. Desligue para sempre fazer a verifica\u00e7\u00e3o limitada.'),
    @(1, 'Check on startup', 'Revisar al abrir'), @(2, 'Check on startup', 'Verificar ao abrir'),
    @(1, 'Runs a Quick Check automatically every time the app opens.', 'Hace una Revisi\u00f3n r\u00e1pida cada vez que se abre la app.'), @(2, 'Runs a Quick Check automatically every time the app opens.', 'Faz uma Verifica\u00e7\u00e3o r\u00e1pida sempre que o app abre.'),
    @(1, 'Reduce motion', 'Reducir movimiento'), @(2, 'Reduce motion', 'Reduzir movimento'),
    @(1, 'Stops the bouncing, spinning and falling effects. Easier on the eyes and on slower PCs.', 'Detiene los rebotes, giros y efectos que caen. Mejor para la vista y PCs lentas.'), @(2, 'Stops the bouncing, spinning and falling effects. Easier on the eyes and on slower PCs.', 'Para os pulos, giros e efeitos caindo. Melhor para os olhos e PCs lentos.'),
    @(1, 'Compact mode', 'Modo compacto'), @(2, 'Compact mode', 'Modo compacto'),
    @(1, 'Smaller buttons and text for laptop screens. Applies next time you open the app.', 'Botones y texto m\u00e1s peque\u00f1os para laptops. Se aplica al volver a abrir la app.'), @(2, 'Smaller buttons and text for laptop screens. Applies next time you open the app.', 'Bot\u00f5es e texto menores para notebooks. Vale na pr\u00f3xima vez que abrir o app.'),
    @(1, 'Protection', 'Protecci\u00f3n'), @(2, 'Protection', 'Prote\u00e7\u00e3o'),
    @(1, 'Right-click "Check with XADED"', 'Clic derecho "Revisar con XADED"'), @(2, 'Right-click "Check with XADED"', 'Clique direito "Verificar com XADED"'),
    @(1, 'Right-click any file to check it. On Windows 11 it is under Show more options.', 'Clic derecho en cualquier archivo. En Windows 11 est\u00e1 en Mostrar m\u00e1s opciones.'), @(2, 'Right-click any file to check it. On Windows 11 it is under Show more options.', 'Clique direito em qualquer arquivo. No Windows 11 fica em Mostrar mais op\u00e7\u00f5es.'),
    @(1, 'Check with XADED', 'Revisar con XADED'), @(2, 'Check with XADED', 'Verificar com XADED'),
    @(1, 'Watch my Downloads', 'Vigilar mis Descargas'), @(2, 'Watch my Downloads', 'Vigiar meus Downloads'),
    @(1, 'Offers to check new programs and zips as they finish downloading.', 'Ofrece revisar programas y zips nuevos al terminar de descargarse.'), @(2, 'Offers to check new programs and zips as they finish downloading.', 'Oferece verificar programas e zips novos quando terminam de baixar.'),
    @(1, 'Scheduled check', 'Revisi\u00f3n programada'), @(2, 'Scheduled check', 'Verifica\u00e7\u00e3o agendada'),
    @(1, 'Every day', 'Cada d\u00eda'), @(2, 'Every day', 'Todo dia'),
    @(1, 'Every Sunday', 'Cada domingo'), @(2, 'Every Sunday', 'Todo domingo'),
    @(1, 'Runs a Quick Check at 6 PM in the background. If your PC is off then, it runs next time it is on.', 'Hace una Revisi\u00f3n r\u00e1pida a las 6 PM en segundo plano. Si la PC est\u00e1 apagada, se hace al encenderla.'), @(2, 'Runs a Quick Check at 6 PM in the background. If your PC is off then, it runs next time it is on.', 'Faz uma Verifica\u00e7\u00e3o r\u00e1pida \u00e0s 18h em segundo plano. Se o PC estiver desligado, roda quando ligar.'),
    @(1, 'Trusted files', 'Archivos de confianza'), @(2, 'Trusted files', 'Arquivos confi\u00e1veis'),
    @(1, 'None yet. Right-click a result and choose "Trust this file" to hide it from future checks.', 'Ninguno todav\u00eda. Clic derecho en un resultado y elige "Confiar en este archivo".'), @(2, 'None yet. Right-click a result and choose "Trust this file" to hide it from future checks.', 'Nenhum ainda. Clique direito em um resultado e escolha "Confiar neste arquivo".'),
    @(1, 'Remove', 'Quitar'), @(2, 'Remove', 'Remover'),
    @(1, 'Folders to skip', 'Carpetas a omitir'), @(2, 'Folders to skip', 'Pastas para pular'),
    @(1, 'None. Add big folders you trust, like a game library, to make checks faster.', 'Ninguna. A\u00f1ade carpetas grandes de confianza, como juegos, para revisar m\u00e1s r\u00e1pido.'), @(2, 'None. Add big folders you trust, like a game library, to make checks faster.', 'Nenhuma. Adicione pastas grandes confi\u00e1veis, como jogos, para verificar mais r\u00e1pido.'),
    @(1, 'Add a folder', 'A\u00f1adir carpeta'), @(2, 'Add a folder', 'Adicionar pasta'),
    @(1, 'Pick a folder for checks to skip, like a big game library.', 'Elige una carpeta para omitir, como una biblioteca de juegos.'), @(2, 'Pick a folder for checks to skip, like a big game library.', 'Escolha uma pasta para pular, como uma biblioteca de jogos.'),
    @(1, 'Check history', 'Historial de revisiones'), @(2, 'Check history', 'Hist\u00f3rico de verifica\u00e7\u00f5es'),
    @(1, 'Your last checks on this PC, newest first. Only kept on this PC.', 'Tus \u00faltimas revisiones, las nuevas primero. Solo se guardan en esta PC.'), @(2, 'Your last checks on this PC, newest first. Only kept on this PC.', 'Suas \u00faltimas verifica\u00e7\u00f5es, as novas primeiro. Ficam s\u00f3 neste PC.'),
    @(1, 'Clean streak', 'Racha limpia'), @(2, 'Clean streak', 'Sequ\u00eancia limpa'),
    @(1, 'in a row', 'seguidas'), @(2, 'in a row', 'seguidas'),
    @(1, 'PC checks run', 'Revisiones hechas'), @(2, 'PC checks run', 'Verifica\u00e7\u00f5es feitas'),
    @(1, 'Last clean check', '\u00daltima revisi\u00f3n limpia'), @(2, 'Last clean check', '\u00daltima verifica\u00e7\u00e3o limpa'),
    @(1, 'Not yet', 'A\u00fan no'), @(2, 'Not yet', 'Ainda n\u00e3o'),
    @(1, 'No checks yet. Run a Quick Check and it will show up here.', 'A\u00fan no hay revisiones. Haz una Revisi\u00f3n r\u00e1pida y saldr\u00e1 aqu\u00ed.'), @(2, 'No checks yet. Run a Quick Check and it will show up here.', 'Nenhuma verifica\u00e7\u00e3o ainda. Fa\u00e7a uma Verifica\u00e7\u00e3o r\u00e1pida e ela aparece aqui.'),
    @(1, 'Not finished', 'Sin terminar'), @(2, 'Not finished', 'N\u00e3o terminou'),
    @(1, 'Clean', 'Limpia'), @(2, 'Clean', 'Limpa'),
    @(1, 'worth a look', 'para revisar'), @(2, 'worth a look', 'para olhar'),
    @(1, 'warning(s)', 'alerta(s)'), @(2, 'warning(s)', 'alerta(s)'),
    @(1, 'Clear history', 'Borrar historial'), @(2, 'Clear history', 'Limpar hist\u00f3rico'),
    @(1, 'Clear your whole check history? This resets your clean streak.', '\u00bfBorrar todo el historial? Esto reinicia tu racha limpia.'), @(2, 'Clear your whole check history? This resets your clean streak.', 'Limpar todo o hist\u00f3rico? Isso zera sua sequ\u00eancia limpa.'),
    @(1, 'Startup apps ', 'Apps de inicio '), @(2, 'Startup apps ', 'Apps de inicializa\u00e7\u00e3o '),
    @(1, 'Programs that start by themselves when Windows turns on. Turning one off deletes nothing, and you can switch it back on any time.', 'Programas que arrancan solos al encender Windows. Apagar uno no borra nada y puedes volver a encenderlo cuando quieras.'), @(2, 'Programs that start by themselves when Windows turns on. Turning one off deletes nothing, and you can switch it back on any time.', 'Programas que iniciam sozinhos quando o Windows liga. Desligar um n\u00e3o apaga nada e voc\u00ea pode religar quando quiser.'),
    @(1, 'Looking at what starts with Windows...', 'Mirando lo que arranca con Windows...'), @(2, 'Looking at what starts with Windows...', 'Vendo o que inicia com o Windows...'),
    @(1, 'apps start with Windows', 'apps arrancan con Windows'), @(2, 'apps start with Windows', 'apps iniciam com o Windows'),
    @(1, 'turned off', 'apagadas'), @(2, 'turned off', 'desligados'),
    @(1, 'Refresh', 'Actualizar'), @(2, 'Refresh', 'Atualizar'),
    @(1, 'needs admin', 'requiere admin'), @(2, 'needs admin', 'precisa de admin'),
    @(1, 'Needs administrator', 'Requiere administrador'), @(2, 'Needs administrator', 'Precisa de administrador'),
    @(1, 'Nothing starts with Windows from the usual places.', 'Nada arranca con Windows desde los lugares habituales.'), @(2, 'Nothing starts with Windows from the usual places.', 'Nada inicia com o Windows dos lugares de sempre.'),
    @(1, 'Your account', 'Tu cuenta'), @(2, 'Your account', 'Sua conta'),
    @(1, 'All users', 'Todos los usuarios'), @(2, 'All users', 'Todos os usu\u00e1rios'),
    @(1, 'Startup folder', 'Carpeta de inicio'), @(2, 'Startup folder', 'Pasta de inicializa\u00e7\u00e3o'),
    @(1, 'Startup folder, all users', 'Carpeta de inicio, todos'), @(2, 'Startup folder, all users', 'Pasta de inicializa\u00e7\u00e3o, todos'),
    @(1, 'Runs a hidden or encoded script, a trick malware uses to stay on a PC. Turn it off unless you know it.', 'Ejecuta un script oculto o codificado, un truco del malware para quedarse. Ap\u00e1galo si no lo conoces.'), @(2, 'Runs a hidden or encoded script, a trick malware uses to stay on a PC. Turn it off unless you know it.', 'Roda um script oculto ou codificado, um truque de malware para ficar no PC. Desligue se n\u00e3o conhece.'),
    @(1, 'We could not tell which program this runs. Look it up if you do not recognise it.', 'No pudimos saber qu\u00e9 programa ejecuta. B\u00fascalo si no lo reconoces.'), @(2, 'We could not tell which program this runs. Look it up if you do not recognise it.', 'N\u00e3o deu para saber qual programa roda. Pesquise se n\u00e3o reconhece.'),
    @(1, 'The program it points to is gone, so it does nothing. Safe to turn off.', 'El programa ya no existe, as\u00ed que no hace nada. Puedes apagarlo.'), @(2, 'The program it points to is gone, so it does nothing. Safe to turn off.', 'O programa n\u00e3o existe mais, ent\u00e3o n\u00e3o faz nada. Pode desligar.'),
    @(1, 'Runs from a temporary folder, which normal apps almost never do. Look into this one.', 'Corre desde una carpeta temporal, algo raro en apps normales. Rev\u00edsalo.'), @(2, 'Runs from a temporary folder, which normal apps almost never do. Look into this one.', 'Roda de uma pasta tempor\u00e1ria, algo raro em apps normais. Veja isso.'),
    @(1, 'Part of Windows or Microsoft software. Leave it on unless you know you do not need it.', 'Parte de Windows o de Microsoft. D\u00e9jalo encendido salvo que no lo necesites.'), @(2, 'Part of Windows or Microsoft software. Leave it on unless you know you do not need it.', 'Parte do Windows ou da Microsoft. Deixe ligado a n\u00e3o ser que n\u00e3o precise.'),
    @(1, 'Made by', 'Hecho por'), @(2, 'Made by', 'Feito por'),
    @(1, 'verified', 'verificado'), @(2, 'verified', 'verificado'),
    @(1, 'Safe to keep, or turn off to start Windows faster.', 'Puedes dejarlo, o apagarlo para que Windows arranque m\u00e1s r\u00e1pido.'), @(2, 'Safe to keep, or turn off to start Windows faster.', 'Pode manter, ou desligar para o Windows iniciar mais r\u00e1pido.'),
    @(1, 'No verified publisher. Fine if you recognise it, otherwise look it up before keeping it.', 'Sin editor verificado. Bien si lo reconoces; si no, b\u00fascalo antes de dejarlo.'), @(2, 'No verified publisher. Fine if you recognise it, otherwise look it up before keeping it.', 'Sem editor verificado. Tudo bem se reconhece; se n\u00e3o, pesquise antes de manter.'),
    @(1, 'will start with Windows again.', 'volver\u00e1 a arrancar con Windows.'), @(2, 'will start with Windows again.', 'vai iniciar com o Windows de novo.'),
    @(1, 'will no longer start with Windows. Nothing was deleted.', 'ya no arrancar\u00e1 con Windows. No se borr\u00f3 nada.'), @(2, 'will no longer start with Windows. Nothing was deleted.', 'n\u00e3o vai mais iniciar com o Windows. Nada foi apagado.'),
    @(1, 'New download', 'Nueva descarga'), @(2, 'New download', 'Novo download'),
    @(1, 'Want to check it before you open it?', '\u00bfQuieres revisarlo antes de abrirlo?'), @(2, 'Want to check it before you open it?', 'Quer verificar antes de abrir?'),
    @(1, 'Check it', 'Revisar'), @(2, 'Check it', 'Verificar'),
    @(1, 'Not now', 'Ahora no'), @(2, 'Not now', 'Agora n\u00e3o'),
    @(1, 'Roblox risks', 'Riesgos de Roblox'), @(2, 'Roblox risks', 'Riscos do Roblox'),
    @(1, 'Sakura', 'Sakura'), @(2, 'Sakura', 'Sakura'),
    @(1, 'Stars', 'Estrellas'), @(2, 'Stars', 'Estrelas'),
    @(1, 'Embers', 'Brasas'), @(2, 'Embers', 'Brasas'),
    @(1, 'Bubbles', 'Burbujas'), @(2, 'Bubbles', 'Bolhas'),
    @(1, 'Hearts', 'Corazones'), @(2, 'Hearts', 'Cora\u00e7\u00f5es'),
    @(1, 'Match theme', 'Seg\u00fan tema'), @(2, 'Match theme', 'Do tema'),
    @(1, 'Each theme picks its own effect, like bubbles for Ocean and petals for Sakura.', 'Cada tema elige su efecto, como burbujas en Ocean y p\u00e9talos en Sakura.'), @(2, 'Each theme picks its own effect, like bubbles for Ocean and petals for Sakura.', 'Cada tema escolhe seu efeito, como bolhas no Ocean e p\u00e9talas no Sakura.'),
    @(1, 'Mini mode', 'Modo mini'), @(2, 'Mini mode', 'Modo mini'), @(1, 'Music on', 'M\u00fasica on'), @(2, 'Music on', 'M\u00fasica on'), @(1, 'Music off', 'M\u00fasica off'), @(2, 'Music off', 'M\u00fasica off'), @(1, 'Start screen', 'Pantalla de inicio'), @(2, 'Start screen', 'Tela inicial'),
    @(1, 'Update to', 'Actualizar a'), @(2, 'Update to', 'Atualizar para'),
    @(1, 'Share result', 'Compartir resultado'), @(2, 'Share result', 'Compartilhar resultado'),
    @(1, 'Quarantine', 'Cuarentena'), @(2, 'Quarantine', 'Quarentena'),
    @(1, 'Lock this file away?', '\u00bfEncerrar este archivo?'), @(2, 'Lock this file away?', 'Trancar este arquivo?'),
    @(1, 'QUARANTINE', 'CUARENTENA'), @(2, 'QUARANTINE', 'QUARENTENA'),
    @(1, 'Lock it away', 'Encerrarlo'), @(2, 'Lock it away', 'Trancar'),
    @(1, 'CANCEL', 'CANCELAR'), @(2, 'CANCEL', 'CANCELAR'),
    @(1, 'Leave it', 'Dejarlo'), @(2, 'Leave it', 'Deixar'),
    @(1, 'That file is no longer there. It was probably removed already.', 'Ese archivo ya no est\u00e1. Seguramente ya se borr\u00f3.'), @(2, 'That file is no longer there. It was probably removed already.', 'Esse arquivo n\u00e3o est\u00e1 mais l\u00e1. Provavelmente j\u00e1 foi removido.'),
    @(1, 'It moves to a locked XADED folder and is renamed so it cannot run. Nothing is deleted. Put it back any time from Settings.', 'Se mueve a una carpeta bloqueada de XADED y se renombra para que no pueda ejecutarse. No se borra nada. Devu\u00e9lvelo cuando quieras desde Ajustes.'), @(2, 'It moves to a locked XADED folder and is renamed so it cannot run. Nothing is deleted. Put it back any time from Settings.', 'Ele vai para uma pasta trancada do XADED e \u00e9 renomeado para n\u00e3o rodar. Nada \u00e9 apagado. Devolva quando quiser nas Configura\u00e7\u00f5es.'),
    @(1, 'Locked away', 'Encerrado'), @(2, 'Locked away', 'Trancado'),
    @(1, 'You can put it back from Settings.', 'Puedes devolverlo desde Ajustes.'), @(2, 'You can put it back from Settings.', 'Voc\u00ea pode devolver nas Configura\u00e7\u00f5es.'),
    @(1, 'Couldn''t move it', 'No se pudo mover'), @(2, 'Couldn''t move it', 'N\u00e3o deu para mover'),
    @(1, 'If it is running, close it first. Files in Program Files need the app running as administrator.', 'Si est\u00e1 abierto, ci\u00e9rralo primero. Los archivos en Program Files necesitan la app como administrador.'), @(2, 'If it is running, close it first. Files in Program Files need the app running as administrator.', 'Se estiver aberto, feche primeiro. Arquivos em Program Files precisam do app como administrador.'),
    @(1, 'Put back', 'Devolver'), @(2, 'Put back', 'Devolver'),
    @(1, 'Couldn''t put it back', 'No se pudo devolver'), @(2, 'Couldn''t put it back', 'N\u00e3o deu para devolver'),
    @(1, 'Taking the file''s fingerprint...', 'Sacando la huella del archivo...'), @(2, 'Taking the file''s fingerprint...', 'Tirando a impress\u00e3o digital do arquivo...'),
    @(1, 'Opened VirusTotal. Only the fingerprint was used, the file was not uploaded. If VirusTotal has never seen it, the page will say so.', 'VirusTotal abierto. Solo se us\u00f3 la huella, el archivo no se subi\u00f3. Si VirusTotal nunca lo vio, la p\u00e1gina lo dir\u00e1.'), @(2, 'Opened VirusTotal. Only the fingerprint was used, the file was not uploaded. If VirusTotal has never seen it, the page will say so.', 'VirusTotal aberto. S\u00f3 a impress\u00e3o digital foi usada, o arquivo n\u00e3o foi enviado. Se o VirusTotal nunca viu, a p\u00e1gina vai dizer.'),
    @(1, 'Couldn''t read the file', 'No se pudo leer el archivo'), @(2, 'Couldn''t read the file', 'N\u00e3o deu para ler o arquivo'),
    @(1, 'Badge unlocked!', '\u00a1Insignia desbloqueada!'), @(2, 'Badge unlocked!', 'Conquista desbloqueada!'),
    @(1, 'First check', 'Primera revisi\u00f3n'), @(2, 'First check', 'Primeira verifica\u00e7\u00e3o'),
    @(1, 'Finish your first PC check', 'Termina tu primera revisi\u00f3n'), @(2, 'Finish your first PC check', 'Termine sua primeira verifica\u00e7\u00e3o'),
    @(1, 'Squeaky clean', 'Impecable'), @(2, 'Squeaky clean', 'Brilhando'),
    @(1, '3 clean checks in a row', '3 revisiones limpias seguidas'), @(2, '3 clean checks in a row', '3 verifica\u00e7\u00f5es limpas seguidas'),
    @(1, 'Clean all week', 'Limpia toda la semana'), @(2, 'Clean all week', 'Limpo a semana toda'),
    @(1, 'Clean checks on 7 days in a row', 'Revisiones limpias 7 d\u00edas seguidos'), @(2, 'Clean checks on 7 days in a row', 'Verifica\u00e7\u00f5es limpas 7 dias seguidos'),
    @(1, 'Deep diver', 'Buzo profundo'), @(2, 'Deep diver', 'Mergulhador'),
    @(1, 'Finish a Full Check', 'Termina una Revisi\u00f3n completa'), @(2, 'Finish a Full Check', 'Termine uma Verifica\u00e7\u00e3o completa'),
    @(1, 'Download guard', 'Guardi\u00e1n de descargas'), @(2, 'Download guard', 'Guarda dos downloads'),
    @(1, 'Check 10 files', 'Revisa 10 archivos'), @(2, 'Check 10 files', 'Verifique 10 arquivos'),
    @(1, 'Caught one', 'Atrapado'), @(2, 'Caught one', 'Pegou um'),
    @(1, 'A check found something', 'Una revisi\u00f3n encontr\u00f3 algo'), @(2, 'A check found something', 'Uma verifica\u00e7\u00e3o achou algo'),
    @(1, 'Quarantine a file', 'Pon un archivo en cuarentena'), @(2, 'Quarantine a file', 'Coloque um arquivo em quarentena'),
    @(1, 'Spring cleaning', 'Limpieza a fondo'), @(2, 'Spring cleaning', 'Faxina'),
    @(1, 'Turn off a startup app', 'Apaga una app de inicio'), @(2, 'Turn off a startup app', 'Desligue um app de inicializa\u00e7\u00e3o'),
    @(1, 'Show off', 'Presumido'), @(2, 'Show off', 'Exibido'),
    @(1, 'Save a result card', 'Guarda una tarjeta de resultado'), @(2, 'Save a result card', 'Salve um cart\u00e3o de resultado'),
    @(1, 'Night owl', 'B\u00faho nocturno'), @(2, 'Night owl', 'Coruja'),
    @(1, 'Run a check after midnight', 'Revisa despu\u00e9s de medianoche'), @(2, 'Run a check after midnight', 'Verifique depois da meia-noite'),
    @(1, 'Secret keeper', 'Guardi\u00e1n del secreto'), @(2, 'Secret keeper', 'Guardi\u00e3o do segredo'),
    @(1, 'Find the secret theme', 'Encuentra el tema secreto'), @(2, 'Find the secret theme', 'Ache o tema secreto'),
    @(1, 'Badges', 'Insignias'), @(2, 'Badges', 'Conquistas'),
    @(1, 'Update available', 'Actualizaci\u00f3n disponible'), @(2, 'Update available', 'Atualiza\u00e7\u00e3o dispon\u00edvel'),
    @(1, 'A newer version is out.', 'Sali\u00f3 una versi\u00f3n nueva.'), @(2, 'A newer version is out.', 'Saiu uma vers\u00e3o nova.'),
    @(1, 'Get it', 'Descargar'), @(2, 'Get it', 'Baixar'),
    @(1, 'Run a check first, then share your result.', 'Primero haz una revisi\u00f3n y luego comparte el resultado.'), @(2, 'Run a check first, then share your result.', 'Fa\u00e7a uma verifica\u00e7\u00e3o primeiro e depois compartilhe.'),
    @(1, 'My PC is clean!', '\u00a1Mi PC est\u00e1 limpia!'), @(2, 'My PC is clean!', 'Meu PC est\u00e1 limpo!'),
    @(1, 'Xaded Unmask caught something on my PC', 'Xaded Unmask encontr\u00f3 algo en mi PC'), @(2, 'Xaded Unmask caught something on my PC', 'Xaded Unmask achou algo no meu PC'),
    @(1, 'made by', 'hecho por'), @(2, 'made by', 'feito por'),
    @(1, 'Saved your result card to Downloads and copied it. You can paste it straight into Discord.', 'Tarjeta guardada en Descargas y copiada. P\u00e9gala directo en Discord.'), @(2, 'Saved your result card to Downloads and copied it. You can paste it straight into Discord.', 'Cart\u00e3o salvo em Downloads e copiado. Cole direto no Discord.'),
    @(1, 'Couldn''t save it', 'No se pudo guardar'), @(2, 'Couldn''t save it', 'N\u00e3o deu para salvar'),
    @(1, 'Checking...', 'Revisando...'), @(2, 'Checking...', 'Verificando...'),
    @(1, 'All clear!', '\u00a1Todo bien!'), @(2, 'All clear!', 'Tudo certo!'),
    @(1, 'Found something', 'Algo encontrado'), @(2, 'Found something', 'Achou algo'),
    @(1, 'Stop', 'Detener'), @(2, 'Stop', 'Parar'),
    @(1, 'Open full app', 'Abrir la app'), @(2, 'Open full app', 'Abrir o app'),
    @(1, 'Empty. Right-click a result and choose Quarantine to lock a file away.', 'Vac\u00eda. Clic derecho en un resultado y elige Cuarentena.'), @(2, 'Empty. Right-click a result and choose Quarantine to lock a file away.', 'Vazia. Clique direito em um resultado e escolha Quarentena.'),
    @(1, 'Check for updates', 'Buscar actualizaciones'), @(2, 'Check for updates', 'Procurar atualiza\u00e7\u00f5es'),
    @(1, 'Looks once when the app opens and tells you if a newer version is out.', 'Mira una vez al abrir y te avisa si hay una versi\u00f3n nueva.'), @(2, 'Looks once when the app opens and tells you if a newer version is out.', 'Olha uma vez ao abrir e avisa se tem vers\u00e3o nova.'),
    @(1, 'FOLDER', 'CARPETA'), @(2, 'FOLDER', 'PASTA'),
    @(1, 'Second opinion', 'Segunda opini\u00f3n'), @(2, 'Second opinion', 'Segunda opini\u00e3o'),
    @(1, 'Quarantine this file (lock it away)', 'Poner en cuarentena (encerrarlo)'), @(2, 'Quarantine this file (lock it away)', 'Colocar em quarentena (trancar)'),
    @(1, 'Look it up on VirusTotal', 'Buscarlo en VirusTotal'), @(2, 'Look it up on VirusTotal', 'Procurar no VirusTotal'),
    @(1, 'Roblox safety', 'Seguridad de Roblox'), @(2, 'Roblox safety', 'Seguran\u00e7a do Roblox'),
    @(1, 'Start Quick Check', 'Iniciar revisi\u00f3n r\u00e1pida'), @(2, 'Start Quick Check', 'Iniciar verifica\u00e7\u00e3o r\u00e1pida'),
    @(1, 'Start Full Check', 'Iniciar revisi\u00f3n completa'), @(2, 'Start Full Check', 'Iniciar verifica\u00e7\u00e3o completa'),
    @(1, "Keep running hides the app. Your check keeps going.`nClose app stops your check and quits.", 'Seguir abierto oculta la app y la revisi\u00f3n sigue.\u000aCerrar app detiene la revisi\u00f3n y sale.'), @(2, "Keep running hides the app. Your check keeps going.`nClose app stops your check and quits.", 'Continuar esconde o app e a verifica\u00e7\u00e3o segue.\u000aFechar app para a verifica\u00e7\u00e3o e sai.'),
    @(1, "This lets the checker look deeper.`nWindows will ask first. Skip for a limited check.", 'As\u00ed el revisor mira m\u00e1s a fondo.\u000aWindows preguntar\u00e1 primero. Omite para una revisi\u00f3n limitada.'), @(2, "This lets the checker look deeper.`nWindows will ask first. Skip for a limited check.", 'Assim o verificador olha mais a fundo.\u000aO Windows vai perguntar antes. Pule para uma verifica\u00e7\u00e3o limitada.'),
    @(1, "Press Quick Check to start. This app never deletes anything without asking.`nTip: for a deeper check, close this, right-click the file and choose Run as administrator.", 'Pulsa Revisi\u00f3n r\u00e1pida para empezar. Esta app nunca borra nada sin preguntar.\u000aConsejo: para revisar m\u00e1s a fondo, ci\u00e9rrala, haz clic derecho y elige Ejecutar como administrador.'), @(2, "Press Quick Check to start. This app never deletes anything without asking.`nTip: for a deeper check, close this, right-click the file and choose Run as administrator.", 'Clique em Verifica\u00e7\u00e3o r\u00e1pida para come\u00e7ar. Este app nunca apaga nada sem perguntar.\u000aDica: para verificar mais a fundo, feche, clique direito e escolha Executar como administrador.'),
    @(1, "This one starts for every user, so Windows only lets an administrator change it.`nRestart Xaded Unmask as administrator to switch it.", 'Este arranca para todos los usuarios, as\u00ed que solo un administrador puede cambiarlo.\u000aReinicia Xaded Unmask como administrador para cambiarlo.'), @(2, "This one starts for every user, so Windows only lets an administrator change it.`nRestart Xaded Unmask as administrator to switch it.", 'Este inicia para todos os usu\u00e1rios, ent\u00e3o s\u00f3 um administrador pode mudar.\u000aReinicie o Xaded Unmask como administrador para mudar.')
)) { $lang["$($pair[0])|$($pair[1])"] = [regex]::Unescape($pair[2]) }
function L($text) {
    $t = $null
    if ([int]$settings.Language -gt 0 -and $text -and $lang.TryGetValue("$([int]$settings.Language)|$text", [ref]$t)) { return $t }
    $text
}


$form = New-Object Windows.Forms.Form -Property @{ Text='Xaded Unmask V1.4.2'; Size='1100,780'; StartPosition='CenterScreen'; WindowState='Maximized'; Font=(New-Object Drawing.Font('Segoe UI',10)) }
$list = New-Object Windows.Forms.ListView -Property @{ View='Details'; Dock='Fill'; FullRowSelect=$true; ShowItemToolTips=$true }
[void]$list.Columns.Add('Level',118); [void]$list.Columns.Add('Type',200); [void]$list.Columns.Add('What we found',280); [void]$list.Columns.Add('What it means / what to do',600); [void]$list.Columns.Add('How sure',122); $list.Columns[4].DisplayIndex = 1
$top = New-Object Windows.Forms.FlowLayoutPanel -Property @{ Dock='Top'; AutoSize=$true; AutoSizeMode='GrowAndShrink'; Padding='8,8,8,6' }
$homeButton = New-Object Windows.Forms.Button -Property @{ Text='Home'; Size='130,62' }
$quick = New-Object Windows.Forms.Button -Property @{ Text='Quick Check'; Size='200,62' }
$full = New-Object Windows.Forms.Button -Property @{ Text='Full Check (more thorough)'; Size='255,62' }
$fileButton = New-Object Windows.Forms.Button -Property @{ Text='Check a file'; Size='150,62' }
$infoButton = New-Object Windows.Forms.Button -Property @{ Text='Info'; Size='150,62' }
$show = New-Object Windows.Forms.Button -Property @{ Text='Show file in folder'; Size='215,62' }
$settingsButton = New-Object Windows.Forms.Button -Property @{ Text='Settings'; Size='150,62' }
$toolsButton = New-Object Windows.Forms.Button -Property @{ Text='Tools'; Size='150,62' }
$startupButton = New-Object Windows.Forms.Button -Property @{ Text='Startup apps'; Size='150,62' }
$top.Controls.AddRange(@($homeButton,$quick,$full,$fileButton,$toolsButton,$show,$startupButton,$infoButton,$settingsButton))
$buttonNotes = @{ 'Home' = 'Overview'; 'Quick Check' = 'New and risky files'; 'Full Check (more thorough)' = 'More thorough, slower'; 'Check a file' = 'Click or drag it in'; 'Tools' = 'Links, Discord, webcam'; 'Show file in folder' = 'Pick a result first'; 'Startup apps' = 'Runs with Windows'; 'Info' = 'How it decides'; 'Settings' = 'Themes and more' }
if ($settings.Compact) { $buttonNotes = @{} }
$status = New-Object Windows.Forms.Panel -Property @{ Dock='Bottom'; Height=70; Padding='10,8,10,8'; Text=(L "Press Quick Check to start. This app never deletes anything without asking.`nTip: for a deeper check, close this, right-click the file and choose Run as administrator.") }
$content = New-Object Windows.Forms.Panel -Property @{ Dock='Fill' }
$content.Controls.Add($list)
$form.Controls.AddRange(@($content,$top,$status))

# Results are plain objects; list rows are made from them for whichever filter is showing
$all = New-Object Collections.ArrayList
$view = @{ filter = 'ALL'; page = 'home'; checkType = 'QuickScan' }
$rank = @{ WARNING = 0; CHECK = 1; INFO = 2; OK = 3; EXT = 4 }
$extRank = @{ 'High risk' = 0; 'Medium risk' = 1; 'Low risk' = 2 }
$chipOrder = 'ALL', 'WARNING', 'FP', 'ROBLOX', 'INFO', 'OK', 'EXT', 'PAST'
function Get-RowLevel($r) { if ($r.Path -eq 'PAST') { if ($r.Level -eq 'WARNING') { 'RAN BEFORE' } else { 'REMOVED' } } elseif ($r.Level -eq 'EXT') { 'EXTENSION' } elseif ($r.Meaning -like 'SAFE TO USE*') { 'SAFE' } elseif ($r.Meaning -like 'LIKELY SAFE*') { 'LIKELY SAFE' } elseif ($r.Meaning -like 'NOT SURE*') { 'NOT SURE' } else { $r.Level } }
function Get-RowShown($r) { if ($r.Path -ne 'PAST' -and $r.Verdict) { ([string]$r.Verdict).ToUpper() } else { $k = Get-RowLevel $r; if ($k -in 'SAFE', 'LIKELY SAFE') { 'CLEAN' } elseif ($k -eq 'NOT SURE') { 'UNKNOWN' } else { $k } } }
function Get-Rank($r) { if ($r.Path -eq 'PAST' -and $r.Level -ne 'WARNING') { 2.5 } else { $rank[$r.Level] } }
function Test-InView($r, $name) {
    if ($name -like 'TYPE:*') { return (Test-Counted $r) -and $r.Type -match $tallyRules[$name.Substring(5)] }
    $falsePositive = $r.Type -match 'false positive'
    switch ($name) {
        'ALL' { return $r.Level -ne 'EXT' }
        'ROBLOX' { return $r.Type -match 'Roblox' -or ($r.Level -ne 'OK' -and $r.Meaning -match 'Roblox login') }
        'WARNING' { return $r.Level -in 'WARNING', 'CHECK' -and -not $falsePositive -and ($r.Path -ne 'PAST' -or $r.Level -eq 'WARNING') }
        'FP' { return $falsePositive -and $r.Path -ne 'PAST' }
        'PAST' { return $r.Path -eq 'PAST' }
        'INFO' { return $r.Level -eq 'INFO' -and -not $falsePositive -and $r.Path -ne 'PAST' }
        default { return $r.Level -eq $name }
    }
}
function Set-RowColor($item) { $item.UseItemStyleForSubItems = $false; foreach ($c in $item.SubItems) { $c.BackColor = $item.BackColor; $c.ForeColor = $item.ForeColor } }
function New-Row($r) {
    $item = New-Object Windows.Forms.ListViewItem((Get-RowShown $r)); $item.Name = Get-RowLevel $r
    foreach ($text in $r.Type, "$(if (Test-Pinned (Get-PinKey $r.What $r.Path)) { "$([char]0x2605) " })$($r.What)", $r.Meaning) { [void]$item.SubItems.Add([string]$text) }
    $sure = Get-ListSure $r; $cell = $item.SubItems.Add($(if ($sure) { [string]$sure.Text } else { '' })); $cell.Tag = $sure
    $item.Tag = $r.Path; $item.ToolTipText = "$($r.What)$(if ($sure) { "`nHow sure: $($sure.Text)" })`n$($r.Meaning)"
    if ($r.Path -eq 'PAST') { $item.BackColor = if ($r.Level -eq 'WARNING') { 'PapayaWhip' } else { 'AliceBlue' }; if ($r.Level -ne 'WARNING') { $item.ForeColor = [Drawing.Color]::FromArgb(92, 104, 135) }; Set-RowColor $item; return $item }
    $item.BackColor = if ($r.Type -match 'false positive') { if ($r.Meaning -match '^(LIKELY )?SAFE TO USE') { 'Honeydew' } else { 'LemonChiffon' } } elseif ($r.Level -eq 'EXT') { switch ($r.Type) { 'High risk' { 'MistyRose' } 'Medium risk' { 'LightYellow' } default { 'White' } } }
                      else { switch ($r.Level) { 'WARNING' { 'MistyRose' } 'CHECK' { 'LightYellow' } 'OK' { 'Honeydew' } default { 'White' } } }
    Set-RowColor $item; $item
}
function Add-Row($r) {
    if ($r.Path -and @($script:sync.Changed) -notcontains [string]$r.Path -and (Test-Hidden $r)) { return }
    [void]$all.Add($r)
    if ($chipTarget) { foreach ($name in $chipOrder) { if (Test-InView $r $name) { $chipTarget[$name]++ } } }
    if (-not $find.newOnly -and (Test-InView $r $view.filter) -and (Test-Words $r)) { [void]$list.Items.Add((New-Row $r)); if ($empty -and $view.page -eq 'results') { $empty.Visible = $false } }
}
function Update-Chips {
    if (-not $chipTarget) { return }
    foreach ($name in $chipOrder) { $chipTarget[$name] = @($all | Where-Object { Test-InView $_ $name }).Count }
    foreach ($chip in $chips) { $chip.Invalidate() }
}
function Say($text) { $status.Text = $text }

# Sounds, notifications, trusted files and reports
function Play-Sound($name) {
    if (-not $settings.Sounds) { return }
    try { $file = Join-Path $here "$name.wav"; if (Test-Path -LiteralPath $file) { (New-Object Media.SoundPlayer($file)).Play() } } catch { }
}
# ---------- Records: what was flagged and why, and every change to your allowlist ----------
$recordDir = Split-Path $settingsFile -Parent; $detectionLog = Join-Path $recordDir 'detections.jsonl'; $auditLog = Join-Path $recordDir 'allowlist_audit.jsonl'; $printCache = @{}
# SHA-256 of a file, remembered until the file changes
function Get-FilePrint($path) {
    try { $i = Get-Item -LiteralPath $path -Force -ErrorAction Stop; if ($i.PSIsContainer) { return '' }; $key = "$($i.FullName.ToLower())|$($i.Length)|$($i.LastWriteTimeUtc.Ticks)"; if (-not $printCache.ContainsKey($key)) { $printCache[$key] = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash }; $printCache[$key] } catch { '' }
}
function Get-TextPrint([string]$text) { $sha = [Security.Cryptography.SHA256]::Create(); try { -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)) | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() } }
# Logs where each line holds the fingerprint of the line before it, so a line that was changed or removed later shows up
function Add-Chain($file, $record) {
    if ($script:uninstalled) { return }
    try {
        [void][IO.Directory]::CreateDirectory((Split-Path $file -Parent)); $before = ''; if ([IO.File]::Exists($file)) { $last = @([IO.File]::ReadAllLines($file) | Where-Object { $_ })[-1]; if ($last) { $before = Get-TextPrint $last } }
        $record['Before'] = $before; [IO.File]::AppendAllText($file, "$($record | ConvertTo-Json -Compress)`r`n")
    } catch { }
}
function Test-Chain($file) {
    $n = 0; $ok = $true; $before = ''
    if ([IO.File]::Exists($file)) { foreach ($line in [IO.File]::ReadAllLines($file)) { if (-not $line) { continue }; $n++; try { if ([string]($line | ConvertFrom-Json).Before -ne $before) { $ok = $false } } catch { $ok = $false }; $before = Get-TextPrint $line } }
    @{ Count = $n; Ok = $ok }
}
function Add-Audit($action, $path, $hash, $note = '', $signed = '') { Add-Chain $auditLog ([ordered]@{ When = (Get-Date).ToString('o'); Action = $action; Sha256 = [string]$hash; Name = [IO.Path]::GetFileName([string]$path); Path = [string]$path; Signature = [string]$signed; Note = [string]$note }) }
function Test-Audit { Test-Chain $auditLog }
# Trust only counts when this app wrote it down. A line that something else added to the settings file is ignored.
function Get-AuditedPrints {
    $on = @{}; if ([IO.File]::Exists($auditLog)) { foreach ($line in [IO.File]::ReadAllLines($auditLog)) { if (-not $line) { continue }; try { $a = $line | ConvertFrom-Json; $h = ([string]$a.Sha256).ToUpper(); if ($a.Action -eq 'removed') { $on.Remove($h) } elseif ($h -match '^[0-9A-F]{64}$') { $on[$h] = $true } } catch { } } }; $on
}
# The fingerprints you allowed. A path, a folder, a file name or a publisher is never enough.
function Get-AllowedPrints { $set = @{}; $paths = @{}; $logged = Get-AuditedPrints; foreach ($t in @($settings.Trusted)) { if ($t) { $paths[([string]$t).ToLower()] = 1 } }; foreach ($line in @($settings.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 5 -and $p[1] -match '^[0-9A-Fa-f]{64}$' -and $paths[$p[0].ToLower()] -and $logged[$p[1].ToUpper()]) { $set[$p[1].ToUpper()] = @{ Path = $p[0]; Hides = $(if ($p.Count -ge 6) { [string]$p[5] } else { $null }) } } }; $set }
# Trust hides only what you were shown when you trusted the file. Something new about it, or something it does while it runs, still shows up.
function Test-Hidden($r) {
    if (-not $r.Path -or $r.Path -eq 'PAST' -or -not @($settings.Trusted).Count) { return $false }
    $h = Get-FilePrint ([string]$r.Path); if (-not $h) { return $false }; $entry = (Get-AllowedPrints)[$h.ToUpper()]; if (-not $entry) { return $false }
    if ($r.Level -notin 'WARNING', 'CHECK') { return $true }; if ($r.Type -match 'Flagged program|Harmful program|Antivirus|Protection|Firewall|startup|Trusted file') { return $false }
    if ($null -eq $entry.Hides) { return $r.Level -ne 'WARNING' }
    $seen3 = @($entry.Hides.Split(';') | Where-Object { $_ }); @(($r.Type -replace ' \(Roblox\)$', '').Split('+') | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $seen3 -notcontains $_ }).Count -eq 0
}
function Remove-Trusted($path) {
    $hash = ''; foreach ($line in @($settings.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 5 -and $p[0] -ieq $path) { $hash = $p[1] } }
    $settings.Trusted = @($settings.Trusted | Where-Object { $_ -and $_ -ne $path }); $settings.TrustInfo = @($settings.TrustInfo | Where-Object { $_ -and ([string]$_).Split('|')[0] -ne $path }); Save-Settings; Add-Audit 'removed' $path $hash
}
function Save-Detections($items) {
    $items = @($items | Where-Object { $_ }); if (-not $items.Count -or $script:uninstalled) { return }
    try {
        [void][IO.Directory]::CreateDirectory($recordDir); if ([IO.File]::Exists($detectionLog) -and (New-Object IO.FileInfo($detectionLog)).Length -gt 4MB) { Copy-Item -LiteralPath $detectionLog -Destination "$detectionLog.old" -Force; [IO.File]::WriteAllText($detectionLog, '') }
        $text = New-Object Text.StringBuilder; foreach ($d in $items) { $d | Add-Member App "V$appVersion ($newsStamp)" -Force; [void]$text.AppendLine(($d | ConvertTo-Json -Depth 4 -Compress)) }; [IO.File]::AppendAllText($detectionLog, $text.ToString())
    } catch { }
}
# The record in plain words, newest first
function Open-DetectionLog {
    if (-not [IO.File]::Exists($detectionLog)) { [void](Show-Message 'Nothing was flagged yet, so there is no record.'); return }
    $out = New-Object 'Collections.Generic.List[string]'; $out.Add('Xaded Unmask detection record'); $out.Add('Every time something was flagged: which rules matched, the exact text, how bad it would be, how sure we are, and what would change that. Newest first. The app never deletes or moves a file by itself.'); $lines = @([IO.File]::ReadAllLines($detectionLog) | Where-Object { $_ }); [array]::Reverse($lines)
    foreach ($line in @($lines | Select-Object -First 400)) {
        try { $d = $line | ConvertFrom-Json } catch { continue }
        $out.Add(''); $out.Add("$(([DateTime]$d.When).ToString('MMM d, yyyy h:mm tt'))  $($d.Verdict.ToUpper())  $($d.Name)"); $out.Add("  If harmful: $($d.Severity)   Confidence: $(if ($d.Confidence) { $d.Confidence } else { 'not saved' })   Found by: $($d.Source)   App: $($d.App)"); if ($d.Path) { $out.Add("  Path: $($d.Path)") }; if ($d.Sha256) { $out.Add("  SHA-256: $($d.Sha256)") }
        $out.Add("  Why: $($d.Reason)"); foreach ($q in @($d.Rules)) { $out.Add("    [$($q.Id)] $($q.Rule)  |  kind: $($q.Group)$(if ($q.Excused) { ', not counted because it has a web browser built in' })  |  found: $($q.Evidence)"); if ($q.Why) { $out.Add("        If harmful: $($q.Severity). This sign alone: $($q.Confidence) confidence. Why it matters: $($q.Why)"); $out.Add("        Surer if: $($q.Stronger)"); $out.Add("        Less sure if: $($q.Weaker)") } }
    }
    $file = Join-Path $env:TEMP 'Xaded Unmask detection record.txt'; try { [IO.File]::WriteAllLines($file, $out); Start-Process notepad.exe "`"$file`"" } catch { [void](Show-Message "Couldn't open the record: $($_.Exception.Message)") }
}

function Test-Trusted($path) {
    if (-not $path -or $path -eq 'PAST' -or -not @($settings.Trusted).Count) { return $false }
    $prints = Get-AllowedPrints; if (-not $prints.Count) { return $false }; $h = Get-FilePrint $path; $h -and $prints.ContainsKey($h.ToUpper())
}   # this exact file. A changed file has a new fingerprint, so it falls out by itself
function Get-ScanOptions { @{ Sensitivity = [int]$settings.Sensitivity; Trusted = @($settings.Trusted); Ignore = @($settings.Ignore); TrustInfo = @($(foreach ($line in @($settings.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 5 -and (Get-AllowedPrints).ContainsKey($p[1].ToUpper())) { $line } })); DefenderScan = [bool]$settings.DefenderScan; Online = -not [bool]$settings.Offline } }
function Add-Trusted($path) {
    if (-not $path -or $path -eq 'PAST') { return }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { [void](Show-Message 'You can only trust one file at a time, never a folder. Everything else in the folder still gets checked.'); return }
    Say 'Reading the file...'; $id = $null; try { $id = Get-Identity $path $false } catch { }; $hash = Get-FilePrint $path; if (-not $hash) { [void](Show-Message "Couldn't read that file, so it was not trusted. We only trust exact files, by their fingerprint."); return }
    $known = @($all | Where-Object { $_.Path -and ([string]$_.Path) -ieq $path -and $_.Level -in 'WARNING', 'CHECK' } | Sort-Object { Get-Rank $_ }); $f = if ($script:fileSync) { $script:fileSync.FileResult }
    $labels = @($known | ForEach-Object { ($_.Type -replace ' \(Roblox\)$', '').Split('+') } | ForEach-Object { $_.Trim() }); $bad = @($known | Where-Object { $_.Level -eq 'WARNING' }).Count -gt 0; if ($f -and $f.Path -and ([string]$f.Path) -ieq $path) { $labels += @($f.Labels); if ($f.Level -eq 'WARNING') { $bad = $true } }
    $labels = @($labels | Where-Object { $_ -and $_ -ne '-' } | Select-Object -Unique)
    $who = if ($id -and $id.Publisher) { "$($id.StatusText). Publisher: $($id.Publisher)" } else { 'Not signed, so we can not say who made it' }
    $answer = Show-FancyDialog 'Trust this file' $(if ($bad) { 'This file has proof of malware in it' } else { 'Trust this exact file?' }) $(if ($bad) { 'Only do this if you are completely sure we are wrong.' } else { 'Results for this one file will be hidden.' }) @(
        @{ Text = 'CANCEL'; Note = 'Keep checking it'; Result = 'No'; From = $(if ($bad) { @(0,190,240) } else { @(95,70,175) }); To = $(if ($bad) { @(124,77,255) } else { @(60,40,130) }); Safe = $true }, @{ Text = $(if ($bad) { 'TRUST ANYWAY' } else { 'TRUST IT' }); Note = 'Only this file'; Result = 'Yes'; From = $(if ($bad) { @(255,95,150) } else { @(0,190,240) }); To = $(if ($bad) { @(190,40,110) } else { @(124,77,255) }) }) $form 0 $(if ($bad) { @(255,110,140) }) @(
        ,@('The file', @(130,200,255), @([IO.Path]::GetFileName($path), "Folder: $(Split-Path $path -Parent)", "SHA-256: $($hash.Substring(0, 32)) $($hash.Substring(32))", $who)) + ,@('What trusting does', @(255,200,90), @($(if ($labels.Count) { "Hides these results for this exact file: $($labels -join ', ')" } else { $(if ($f -and $f.Path -and ([string]$f.Path) -ieq $path) { 'Hides notes about this exact file. We found nothing bad in it' } else { 'You have not checked this file yet. Check it first, so you know what you are trusting' }) }), 'Stops by itself if even one letter in the file changes', 'Other files, anything new we find in it, and what it does while it runs are still shown')))
    if ($answer -ne 'Yes') { Say 'Not trusted. Nothing changed.'; return }
    if ($bad -and (Show-Message "Last question: do you really want to hide this? We found $($labels -join ', ') in $([IO.Path]::GetFileName($path))." -Question) -ne 'Yes') { return }
    if (@($settings.Trusted) -notcontains [string]$path) { $settings.Trusted = @(@($settings.Trusted) + [string]$path | Where-Object { $_ }); Save-Settings }
    Add-Audit 'allowed' $path $hash $(if ($labels.Count) { "hides: $($labels -join '; ')" } else { 'nothing bad was found' }) $who
    Save-TrustInfo $path ($labels -join ';'); if ($watch.told) { $watch.told.Remove($path) }; if ($script:sync -and $script:sync.Changed) { $script:sync.Changed = @($script:sync.Changed | Where-Object { $_ -ne $path }) }
    foreach ($r in @($all)) { if ($r.Path -and ([string]$r.Path) -ieq $path -and (Test-Hidden $r)) { $all.Remove($r) } }
    Show-Filter $view.filter; $script:tally = Get-Tally
    Say "Trusted $([IO.Path]::GetFileName($path)). You can undo this in Tools > Trust list."
}
function Save-Report {
    if (-not $all.Count) { [void](Show-Message ((L 'Run a check first, then save a report.'))); return }
    $dialog = New-Object Windows.Forms.SaveFileDialog -Property @{ Title = (L 'Save a report'); Filter = 'Text file|*.txt'; FileName = "Xaded Unmask report $((Get-Date).ToString('yyyy-MM-dd HHmm')).txt"; InitialDirectory = [Environment]::GetFolderPath('Desktop') }
    if ($dialog.ShowDialog($form) -ne 'OK') { return }
    $lines = New-Object 'Collections.Generic.List[string]'
    $lines.Add('Xaded Unmask V1.4.2 report'); $lines.Add('')
    $lines.Add("Date: $(Get-Date -Format 'MMMM d, yyyy h:mm tt')")
    $lines.Add("Check: $($script:checkName)")
    $lines.Add("Windows: $([Environment]::OSVersion.VersionString)")
    $lines.Add("Run as administrator: $(if ($isAdmin) { 'yes' } else { 'no' })")
    $lines.Add("Sensitivity: $(@('Relaxed', 'Balanced', 'Strict')[[int]$settings.Sensitivity])")
    $lines.Add('Note: this report lists file paths on this PC, which can include your Windows username.')
    $lines.Add(''); if ($script:summaryText) { $lines.Add($script:summaryText) }
    if ($script:tally) { $lines.Add(''); foreach ($name in $script:tally.Keys) { $lines.Add("$($name): $($script:tally[$name])") } }
    foreach ($group in @(@('WARNING', 'Warnings'), @('FP', 'Possible false positives'), @('INFO', 'Info'), @('OK', 'OK'), @('EXT', (L 'Browser extensions')), @('PAST', 'Already removed, not on this PC anymore'))) {
        $rows = @($all | Where-Object { Test-InView $_ $group[0] })
        if (-not $rows.Count) { continue }
        $lines.Add(''); $lines.Add("== $($group[1]) ($($rows.Count)) ==")
        foreach ($r in $rows) { $lines.Add("[$(Get-RowLevel $r)] $($r.Type) | $($r.What)"); $lines.Add("    $($r.Meaning)") }
    }
    try {
        [IO.File]::WriteAllLines($dialog.FileName, $lines)
        Say "Report saved to $($dialog.FileName)"
        Start-Process explorer.exe "/select,`"$($dialog.FileName)`""
    } catch { [void](Show-Message ("Couldn't save the report: $($_.Exception.Message)")) }
}
function Set-Page($name) {
    $script:uiVersion++
    $view.page = $name
    $infoPanel.Visible = $name -eq 'info'
    $filePanel.Visible = $name -eq 'file'
    $checkPanel.Visible = $name -eq 'check'
    $settingsPanel.Visible = $name -eq 'settings'
    if ($historyPanel) { $historyPanel.Visible = $name -eq 'history'; $startupPanel.Visible = $name -eq 'startup'; $toolsPanel.Visible = $name -eq 'tools' }
    if ($summaryPanel) { $summaryPanel.Visible = $name -eq 'summary'; $findBar.Visible = $name -eq 'results'; if ($name -eq 'summary') { $summaryPanel.BringToFront(); $empty.Visible = $false } }
    if ($newsPanel) { foreach ($pg in @($newsPanel, 'news'), @($supportPanel, 'support')) { $pg[0].Visible = $name -eq $pg[1]; if ($name -eq $pg[1]) { $pg[0].BringToFront(); $empty.Visible = $false } } }
    if ($name -eq 'info') { $infoPanel.BringToFront() }
    elseif ($name -eq 'file') { $filePanel.BringToFront() }
    elseif ($name -eq 'check') { $checkPanel.BringToFront() }
    elseif ($name -eq 'settings') { $settingsPanel.BringToFront() }
    elseif ($name -eq 'history') { $historyPanel.BringToFront() }
    elseif ($name -eq 'startup') { $startupPanel.BringToFront() }
    elseif ($name -eq 'tools') { $toolsPanel.BringToFront() }
    elseif ($name -eq 'home') { $empty.Visible = $true; $empty.BringToFront() }
    elseif ($name -in 'summary', 'news', 'support') { }
    else { $empty.Visible = $list.Items.Count -eq 0 }
    foreach ($chip in $chips) { $chip.Invalidate() }; $top.Refresh()
}

# Progress bar
$prog = @{ value = 0.0; shown = 0.0; text = ''; done = 0.0; tone = 'ok'; hold = 3.5 }
function Start-Bar { $prog.done = 0.0; $prog.value = 0; $prog.shown = 0; $bar.Height = 52; $bar.Visible = $true }
function Complete-Bar($text, $tone, $hold = 3.5) { $prog.value = 100; $prog.shown = 100; $prog.text = $text; $prog.tone = $tone; $prog.hold = $hold; $prog.done = $clock.Elapsed.TotalSeconds; if ($bar -and $bar.Visible) { $bar.Refresh() } }   # painted now, because a result window can open right after
function Update-Bar($now) {
    if (-not $prog.done -or -not $bar.Visible) { return }
    $p = ($now - $prog.done - $prog.hold) / 0.3; if ($p -le 0) { return }
    if ($p -ge 1) { $bar.Visible = $false; $bar.Height = 52; $prog.done = 0.0 } else { $bar.Height = [int](52 * (1 - $p * $p * (3 - 2 * $p))) }
}
$scanClock = New-Object Diagnostics.Stopwatch
$barFont = New-Font 10.5; $barBold = New-Font 11.5 -Bold
$bar = New-Object Windows.Forms.Panel -Property @{ Dock='Bottom'; Height=52; Visible=$false }
$barStop = @{ rect = $null; hover = $false }
$bar.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($bar, $true, $null)
$bar.Add_Paint({
    param($sender, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
    $g.Clear($theme.Night)
    $t = $snow.t; $w = $sender.Width - 28
    $track = Get-Rounded 14 9 $w 34 34
    $trackFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(22,255,255,255))
    $g.FillPath($trackFill, $track); $trackFill.Dispose(); $track.Dispose()
    $fillWidth = [Math]::Max(34, $w * $prog.shown / 100)
    $fill = Get-Rounded 14 9 $fillWidth 34 34
    $area = New-Object Drawing.RectangleF(14, 9, $fillWidth, 34)
    $grad = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Strong, $theme.Light, [single]0)
    $g.FillPath($grad, $fill); $grad.Dispose()
    # light sweeping across the filled part
    $saved = $g.Save(); $g.SetClip($fill)
    $sweep = New-Object Drawing.RectangleF(([single](14 + (($t * 220) % ($fillWidth + 160)) - 160)), 9, 160, 34)
    $shine = New-Object Drawing.Drawing2D.LinearGradientBrush($sweep, [Drawing.Color]::Transparent, [Drawing.Color]::Transparent, [single]0)
    $blend = New-Object Drawing.Drawing2D.ColorBlend(3)
    $blend.Colors = [Drawing.Color[]]@([Drawing.Color]::FromArgb(0,255,255,255), [Drawing.Color]::FromArgb(90,255,255,255), [Drawing.Color]::FromArgb(0,255,255,255))
    $blend.Positions = [single[]]@(0, 0.5, 1)
    $shine.InterpolationColors = $blend
    $g.FillRectangle($shine, $sweep); $shine.Dispose()
    $g.Restore($saved); $fill.Dispose()
    if ($prog.done) {
        # finished: the result in its own color, with a tick
        $since = $clock.Elapsed.TotalSeconds - $prog.done; $c = switch ($prog.tone) { 'bad' { [Drawing.Color]::FromArgb(205, 48, 84) } 'warn' { [Drawing.Color]::FromArgb(190, 125, 18) } 'off' { [Drawing.Color]::FromArgb(92, 92, 112) } default { [Drawing.Color]::FromArgb(28, 145, 92) } }
        $solid = Get-Rounded 14 9 $w 34 34; $sb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](255 * [Math]::Min([double]1, $since / 0.3)), $c)); $g.FillPath($sb, $solid); $sb.Dispose(); $solid.Dispose(); $barStop.rect = $null
        $g.DrawString((Icon $(switch ($prog.tone) { 'bad' { 0x26A0 } 'warn' { 0x1F440 } default { 0x2705 } })), $emojiFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(24, 9, 28, 35)), $iconMid)
        $lm = New-Object Drawing.StringFormat; $lm.LineAlignment = 'Center'; $lm.FormatFlags = 'NoWrap'; $lm.Trimming = 'EllipsisCharacter'; $rm = New-Object Drawing.StringFormat; $rm.LineAlignment = 'Center'; $rm.Alignment = 'Far'
        $g.DrawString($prog.text, $barBold, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(56, 9, ($w - 220), 34)), $lm)
        $sec = [int][Math]::Round($scanClock.Elapsed.TotalSeconds); $g.DrawString("Took $(if ($sec -ge 60) { "$([Math]::Floor($sec / 60)) min $($sec % 60) sec" } elseif ($sec -le 1) { '1 second' } else { "$sec seconds" })", $barFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(($w - 200), 9, 200, 34)), $rm)
        return
    }
    # glowing tip
    $pulse = 10 + 4 * [Math]::Sin($t * 6)
    $tip = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(120,190,245,255))
    $g.FillEllipse($tip, [single](14 + $fillWidth - 17 - $pulse / 2), [single](26 - $pulse / 2), [single]$pulse, [single]$pulse); $tip.Dispose()
    # text
    $mid = New-Object Drawing.StringFormat; $mid.LineAlignment = 'Center'
    $right = New-Object Drawing.StringFormat; $right.LineAlignment = 'Center'; $right.Alignment = 'Far'
    $g.DrawString("$([int][Math]::Round($prog.shown))%", $barBold, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(28, 9, 60, 34)), $mid)
    $g.DrawString($prog.text, $barFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(84, 9, ($w - 160), 34)), $mid)
    $busy = $script:scanning -or $script:fileChecking
    $timeRight = if ($busy) { $w - 100 } else { $w - 14 }
    $g.DrawString(('{0:m\:ss}' -f $scanClock.Elapsed), $barFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(14, 9, $timeRight, 34)), $right)
    if ($busy) {
        $stopShape = Get-Rounded ($w - 76) 13 84 26 26
        $stopFill = New-Object Drawing.SolidBrush($(if ($barStop.hover) { [Drawing.Color]::FromArgb(255,95,150) } else { [Drawing.Color]::FromArgb(215,55,130) }))
        $g.FillPath($stopFill, $stopShape); $stopFill.Dispose(); $stopShape.Dispose()
        $stopMid = New-Object Drawing.StringFormat; $stopMid.Alignment = 'Center'; $stopMid.LineAlignment = 'Center'
        $g.DrawString((L 'Stop'), $barBold, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(($w - 76), 13, 84, 26)), $stopMid)
        $barStop.rect = New-Object Drawing.Rectangle([int]($w - 76), 13, 84, 26)
    } else { $barStop.rect = $null }
})

# The scanner runs on its own thread so the app stays animated and responsive
$scannerCode = @'
param($sync, $scanType, $isAdmin, $selfPaths, $targetFile, $options)
# 0 = relaxed, 1 = balanced, 2 = strict. This only changes what is shown as Suspicious. What counts as Malicious is always the same.
$sensitivity = [int]$(if ($options -and $null -ne $options.Sensitivity) { $options.Sensitivity } else { 1 })
$trusted = New-Object 'Collections.Generic.HashSet[string]'
if ($options -and $options.Trusted) { foreach ($item in $options.Trusted) { [void]$trusted.Add(([string]$item).ToLower()) } }
$allowed = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
if ($options) { foreach ($line in @($options.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 5 -and $p[1] -match '^[0-9A-Fa-f]{64}$' -and $trusted.Contains($p[0].ToLower())) { [void]$allowed.Add($p[1]) } } }
$allowHit = @{}
# true only when the file's own fingerprint is on the list. A new file at the same path, or a neighbour in the same folder, is checked like any other.
# It hides only the results you were shown when you trusted it. Anything new in the same file still shows up.
$allowFor = @{}; if ($options) { foreach ($line in @($options.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 6) { $allowFor[$p[1].ToUpper()] = @($p[5].Split(';') | Where-Object { $_ }) } } }
function Test-Allowed($path, $v = $null) {
    if (-not $allowed.Count -or -not $path) { return $false }; $key = ([string]$path).ToLower()
    if (-not $allowHit.ContainsKey($key)) { $h = ''; try { $h = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }; $allowHit[$key] = $(if ($h -and $allowed.Contains($h)) { $h.ToUpper() } else { '' }) }
    $h = $allowHit[$key]; if (-not $h) { return $false }; if (-not $v -or -not $v.Labels.Count) { return $true }
    if (-not $allowFor.ContainsKey($h)) { return $v.Verdict -ne 'Malicious' }   # trusted in an older version, before we kept what was shown
    @($v.Labels | Where-Object { $allowFor[$h] -notcontains $_ }).Count -eq 0
}
$ignored = New-Object 'Collections.Generic.HashSet[string]'
if ($options -and $options.Ignore) { foreach ($item in $options.Ignore) { if ($item) { [void]$ignored.Add(([string]$item).TrimEnd('\').ToLower()) } } }
$script:ignoredHit = 0; $sync.Detections = @()
$results = New-Object Collections.ArrayList
$failed = New-Object Collections.ArrayList
$sigCache = @{}; $startPaths = @{}; $startSeen = @{}; $runningPaths = @{}; $netPaths = @{}; $heavy = @{}
$analyzed = @{}; $flagged = @{}; $conns = New-Object Collections.ArrayList; $candidates = New-Object Collections.ArrayList
$script:excluded = @(); $script:packedExcluded = 0; $script:packedList = @(); $script:skippedFiles = 0

# Findings that are not about what is inside a file. For each kind: verdict, how bad it is if it is harmful, how sure we are, why it matters, what would make us surer, what would make us less sure.
# "Unsafe setting" means the setting is really there. It does not say you have malware.
$sysInfo = @(
    @('Flagged program online|Harmful program let in', 'Malicious', 'critical', 'high', 'A program with proof of malware inside can reach the internet.', 'It is still connected after a restart.', 'You trusted that exact file on purpose.'),
    @('Antivirus ignored|Protection off|Antivirus blocked|Blocks security', 'Unsafe setting', 'high', 'high', 'Malware turns this off so it is not caught, but people and tweak tools do it too.', 'You did not change it yourself, or it comes back after you fix it.', 'You or a tool you use changed it.'),
    @('Firewall', 'Unsafe setting', 'medium', 'high', 'Other computers can reach more on this PC than they need to.', 'You did not make the rule.', 'You made the rule, or a program you use needs it.'),
    @('Disguised program', 'Suspicious', 'high', 'medium', 'The name is made to look like a picture or document so you open it.', 'It has harmful code inside, or a stranger sent it.', 'You named it that way yourself.'),
    @('Hidden startup|Hidden trigger|hijack|Login change', 'Suspicious', 'high', 'low', 'It runs by itself in a place where people rarely look.', 'The program it starts has harmful signs inside.', 'You know the program, or a work or school set it up.'),
    @('Possible miner|Mining software', 'Suspicious', 'medium', 'low', 'It has the name or connection of a miner. Using a lot of processor or graphics card does not count as evidence.', 'It also hides from Defender, or you did not install it.', 'You installed a miner, or it is a game or video app working hard.'),
    @('Possible RAT|Remote access|Unusual port', 'Suspicious', 'critical', 'low', 'Someone could control this PC from outside.', 'The program has harmful code inside, or you never set up remote access.', 'You use it for help, work or gaming.'),
    @('Roblox risk', 'Suspicious', 'high', 'low', 'It can reach your Roblox login.', 'You did not add it, or things on your account changed.', 'It is an extension or account manager you picked yourself.'),
    @('Another copy', 'Suspicious', 'medium', 'low', 'It uses the name and code of this app, but it is not the copy you opened.', 'It does not match the fingerprint on the download page.', 'It is an older version you downloaded.'),
    @('Trusted file changed', 'Suspicious', 'medium', 'low', 'Malware sometimes swaps a file you already trust.', 'You did not update it.', 'You updated it.'),
    @('false positive', 'Unknown', 'medium', 'low', 'Defender flagged it with a name that is often wrong about cheats and new programs.', 'Many well-known scanners on VirusTotal agree.', 'Only a few unknown scanners flag it.'),
    @('^Past', 'Suspicious', 'medium', 'medium', 'Defender removed it before this check, so we can not look at it anymore.', 'You opened it before it was removed.', 'You never opened it.'),
    @('.', 'Suspicious', 'medium', 'low', 'It is unusual, but we found no harmful code.', 'Harmful code in the program behind it.', 'You know what it is.'))
function Get-SysInfo($kind) { foreach ($s in $sysInfo) { if ([string]$kind -match $s[0]) { return $s } } }
$script:recorded = @{}
function Add-Detection($path, $v, $where = 'file') {
    if (-not $v -or -not $v.Labels.Count) { return }
    $key = ([string]$path).ToLower(); if ($script:recorded[$key]) { return }; $script:recorded[$key] = $true; $hash = ''; try { $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
    $sync.Detections += @([pscustomobject]@{ When = (Get-Date).ToString('o'); Source = $where; Name = [IO.Path]::GetFileName([string]$path); Path = [string]$path; Sha256 = $hash; Verdict = $v.Verdict; Severity = $v.Severity; Confidence = $v.Confidence; Labels = @($v.Labels); Reason = $v.Reason; Stronger = $v.Stronger; Weaker = $v.Weaker; Rules = @($v.Rules); Action = 'none, only reported' })
}
function Add-Result($level, $what, $meaning, $path, $kind = '-', $verdict = '') {
    # checks that are not about what is inside a file: startup, connections, settings
    if ($level -in 'WARNING', 'CHECK' -and -not ($path -and $script:recorded[([string]$path).ToLower()])) {
        $id = 'SYS-' + (([string]$kind -replace '\(.*?\)|[^A-Za-z ]', '').Trim() -replace '\s+', '-').ToUpper(); $about = Get-SysInfo $kind; $said = if ($verdict) { $verdict } elseif ($level -eq 'WARNING' -and $about[1] -eq 'Suspicious') { 'Malicious' } else { $about[1] }; $sure2 = if ($said -eq 'Malicious') { 'high' } else { $about[3] }
        $sync.Detections += @([pscustomobject]@{ When = (Get-Date).ToString('o'); Source = 'system'; Name = [string]$what; Path = [string]$path; Sha256 = ''; Verdict = $said; Severity = $about[2]; Confidence = $sure2; Labels = @([string]$kind); Reason = [string]$meaning; Stronger = $about[5]; Weaker = $about[6]; Rules = @([pscustomobject]@{ Id = $id; Rule = [string]$kind; Group = 'system'; Strength = 'system'; Evidence = [string]$what; Excused = $false; Severity = $about[2]; Confidence = $sure2; Why = $about[4]; Stronger = $about[5]; Weaker = $about[6] }); Action = 'none, only reported' })
    }
    $r = [pscustomobject]@{ Level = $level; Type = $kind; What = [string]$what; Meaning = [string]$meaning; Path = $path; New = $false; Verdict = $verdict }
    [void]$results.Add($r); $sync.Queue.Enqueue($r)
}
function Step($percent, $text) {
    if ($sync.Cancel) { throw 'cancelled' }
    $sync.Percent = [double]$percent; $sync.Text = [string]$text
}
$logFile = Join-Path $env:TEMP 'xaded_scan_errors.log'
$script:logged = 0
function Write-ScanLog($where, $err) {
    if ($script:logged -ge 50) { return }
    $script:logged++
    try { Add-Content -LiteralPath $logFile "$(Get-Date) $where : $($err.Exception.Message) (line $($err.InvocationInfo.ScriptLineNumber))" } catch { }
}
$steps = New-Object Collections.ArrayList
function Invoke-Check($name, $work) {
    $clock1 = [Diagnostics.Stopwatch]::StartNew(); $ok = $true
    try { & $work } catch {
        $ok = $false
        if ($sync.Cancel) { throw }
        Write-ScanLog $name $_; [void]$failed.Add($name)
        Add-Result 'INFO' "Part of the check stopped: $name" "Reason: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber)). Please send this to xadedd. Details are in $logFile" $null 'Check problem'
    } finally { [void]$steps.Add([pscustomobject]@{ Name = $name; Seconds = $clock1.Elapsed.TotalSeconds; Ok = $ok }) }
}
# IDENT BEGIN
# ---------- Who made this file, and can we prove it ----------
# A good signature shows who made a file and that nobody changed it. It does not show the file is safe, and no signature does not show it is bad.
$sigWords = @{ Valid = 'Signed, and not changed since'; NotSigned = 'Not signed'; HashMismatch = 'The file was changed after it was signed'; NotTrusted = 'Signed, but Windows does not trust who signed it'; UnknownError = 'Signed, but Windows could not check it'; NotSupportedFileFormat = 'This kind of file can not be signed'; Incompatible = 'Windows could not read the signature' }
function Get-CertName([string]$subject) { if ($subject -match '(?:^|,\s*)O="([^"]+)"|(?:^|,\s*)O=([^,]+)') { "$($Matches[1])$($Matches[2])".Trim() } elseif ($subject -match 'CN="([^"]+)"|CN=([^,]+)') { "$($Matches[1])$($Matches[2])".Trim() } else { '' } }
# $online is only true when you did not turn on offline mode. The certificate company then gets asked if the certificate was cancelled. The file never leaves the PC.
function Get-Identity($path, [bool]$online) {
    $o = [ordered]@{ Name = [IO.Path]::GetFileName([string]$path); Path = [string]$path; Sha256 = ''; Size = 0; Created = $null; Changed = $null; Kind = ''; Status = 'NotSigned'; StatusText = ''; Publisher = ''; Issuer = ''; ValidFrom = $null; ValidTo = $null; Expired = $false; Stamped = $false; ChainOk = $false; ChainText = ''; Revoked = 'not checked'; IsWindows = $false; Product = ''; Company = ''; About = ''; Version = ''; OriginalName = ''; Source = ''; Notes = @(); Problems = @() }
    $i = Get-Item -LiteralPath $path -Force -ErrorAction Stop; $o.Size = $i.Length; $o.Created = $i.CreationTime; $o.Changed = $i.LastWriteTime; try { $o.Sha256 = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
    try { $vi = [Diagnostics.FileVersionInfo]::GetVersionInfo($i.FullName); $o.Product = "$($vi.ProductName)".Trim(); $o.Company = "$($vi.CompanyName)".Trim(); $o.About = "$($vi.FileDescription)".Trim(); $o.Version = "$($vi.FileVersion)".Trim(); $o.OriginalName = "$($vi.OriginalFilename)".Trim() } catch { }
    try { $s = [IO.File]::Open($i.FullName, 'Open', 'Read', 'ReadWrite, Delete'); try { $b = New-Object byte[] 4096; $n = $s.Read($b, 0, 4096); if ($n -gt 64 -and $b[0] -eq 77 -and $b[1] -eq 90) { $pe = [BitConverter]::ToInt32($b, 60); if ($pe -gt 0 -and $pe + 26 -lt $n -and $b[$pe] -eq 80) { $o.Kind = "$(@{ 0x14c = '32-bit'; 0x8664 = '64-bit'; 0xAA64 = 'ARM 64-bit' }[[int][BitConverter]::ToUInt16($b, $pe + 4)]) $(if ([BitConverter]::ToUInt16($b, $pe + 22) -band 0x2000) { 'library' } else { 'program' })".Trim() } } } finally { $s.Dispose() } } catch { }
    try { $zone = [string](Get-Content -LiteralPath $path -Stream Zone.Identifier -Raw -ErrorAction Stop); $o.Source = if ($zone -match '(?m)^HostUrl=(https?://[^/\s]+)') { $Matches[1] } elseif ($zone -match 'ZoneId=3') { 'the internet' } else { '' } } catch { }
    $sig = $null; try { $sig = Get-AuthenticodeSignature -LiteralPath $path -ErrorAction Stop } catch { }
    if ($sig) {
        $o.Status = [string]$sig.Status; $o.IsWindows = [bool]$sig.IsOSBinary; $cert = $sig.SignerCertificate
        if ($cert) {
            $o.Publisher = Get-CertName $cert.Subject; $o.Issuer = Get-CertName $cert.Issuer; $o.ValidFrom = $cert.NotBefore; $o.ValidTo = $cert.NotAfter; $o.Expired = (Get-Date) -gt $cert.NotAfter; $o.Stamped = [bool]$sig.TimeStamperCertificate
            $chain = New-Object Security.Cryptography.X509Certificates.X509Chain
            try {
                $chain.ChainPolicy.RevocationMode = $(if ($online) { 'Online' } else { 'Offline' }); $chain.ChainPolicy.RevocationFlag = 'ExcludeRoot'; $chain.ChainPolicy.UrlRetrievalTimeout = [TimeSpan]::FromSeconds(8); [void]$chain.ChainPolicy.ApplicationPolicy.Add((New-Object Security.Cryptography.Oid('1.3.6.1.5.5.7.3.3')))
                [void]$chain.Build($cert); $flags = @($chain.ChainStatus | ForEach-Object { [string]$_.Status })
                $o.Revoked = if ($flags -contains 'Revoked') { 'cancelled' } elseif ($flags -match 'RevocationStatusUnknown|OfflineRevocation') { if ($online) { 'could not be checked' } else { 'not checked, offline mode is on' } } else { 'not cancelled' }
                $real = @($flags | Where-Object { $_ -notmatch 'RevocationStatusUnknown|OfflineRevocation|NoError' -and -not ($_ -eq 'NotTimeValid' -and $o.Stamped) }); $o.ChainOk = -not $real.Count; $o.ChainText = $real -join ', '
            } catch { $o.ChainText = 'could not be checked' } finally { $chain.Reset() }
        }
    }
    $o.StatusText = if ($sigWords[$o.Status]) { $sigWords[$o.Status] } else { $o.Status }
    # These need a closer look. None of them is proof of malware.
    if ($o.Revoked -eq 'cancelled') { $o.Problems += ,@('SIG-REVOKED', 'its certificate was cancelled', "Certificate of $($o.Publisher), cancelled by $($o.Issuer)", 'high', 'A certificate gets cancelled when it was stolen or misused.', 'Harmful code inside, or the maker says the certificate was stolen.', 'The maker only replaced an old certificate.') }
    if ($o.Status -eq 'HashMismatch') { $o.Problems += ,@('SIG-CHANGED', 'was changed after it was signed', "The signature of $($o.Publisher) does not fit this file", 'medium', 'Someone changed the file after its maker signed it.', 'You got it from a stranger, or it has harmful code inside.', 'It is a cracked or modded file, those are always changed.') }
    if ($o.Company -match '^Microsoft (Corporation|Windows)' -and $o.Status -eq 'NotSigned' -and $o.Kind -match 'program' -and "$($o.OriginalName) $($o.About)" -match 'svchost|explorer\.exe|lsass|csrss|winlogon|services\.exe|taskhostw|RuntimeBroker|Windows (Defender|Security|Update)') { $o.Problems += ,@('SIG-PRETEND', 'says it is a part of Windows, but Microsoft did not sign it', "It calls itself $($o.OriginalName) by $($o.Company)", 'high', 'Malware copies the name of Windows files so people trust it.', 'It runs from a Temp or AppData folder, or starts with Windows.', 'It is a very old or unpacked Windows file.') }
    if ($o.Expired -and $o.Status -eq 'Valid') { $o.Notes += "The certificate ran out on $($o.ValidTo.ToString('MMM d, yyyy')), but the file was signed before that. That is normal." }
    if ($o.OriginalName -and $o.OriginalName -notmatch '\.mui$' -and [IO.Path]::GetFileNameWithoutExtension($o.OriginalName) -ne [IO.Path]::GetFileNameWithoutExtension($o.Name)) { $o.Notes += "It was called $($o.OriginalName) when it was made. Renaming is normal, so this is only good to know." }
    [pscustomobject]$o
}
# IDENT END
# A valid signature makes small signs less worrying, but it never hides proof of malware. Certificates get stolen.
$signers = @{}
function Get-Signer($path) { $k = ([string]$path).ToLower(); if (-not $signers.ContainsKey($k)) { $w = @{ Ok = $false; Name = ''; Microsoft = $false }; try { $g2 = Get-AuthenticodeSignature -LiteralPath $path -ErrorAction Stop; if ([string]$g2.Status -eq 'Valid' -and $g2.SignerCertificate) { $w.Ok = $true; $w.Name = Get-CertName $g2.SignerCertificate.Subject; $w.Microsoft = [bool]$g2.IsOSBinary -or $g2.SignerCertificate.Subject -match 'O=Microsoft (Corporation|Windows)' } } catch { }; $signers[$k] = $w }; $signers[$k] }
function Use-Signature($v, $path) {
    if (-not $v -or -not ($v.Labels.Count -or $v.Packed -or $v.Normal.Count)) { return $v }; $g2 = Get-Signer $path; if (-not $g2.Ok) { return $v }
    if ($g2.Microsoft -or -not $v.Labels.Count) { return $null }
    if ($v.Verdict -eq 'Malicious') { $v.Verdict = 'Suspicious'; $v.Level = 'CHECK'; $v.Confidence = 'medium'; $v.Labels = @($v.Labels | ForEach-Object { if ($_ -match '^Possible') { $_ } else { "Possible $($_.Substring(0, 1).ToLower())$($_.Substring(1))" } }); $v.Reason = "It has several signs of malware, but it is signed by $($g2.Name). Signatures get stolen, so this needs a look. $($v.Reason)"; $v.Weaker = "You know $($g2.Name) and got the file from them."; return $v }
    Add-Result 'INFO' ([IO.Path]::GetFileName([string]$path)) "Signed by $($g2.Name), and nobody changed it since. It has something unusual inside ($($v.Labels -join ', ')), which is common for tools like this. Nothing to do if you know who made it. $path" $path 'Signed, with unusual parts' 'Clean'; $null
}
function Test-NotSigned($path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    if (-not $sigCache.ContainsKey($path)) { $sigCache[$path] = (Get-AuthenticodeSignature -LiteralPath $path -ErrorAction SilentlyContinue).Status -ne 'Valid' }
    return $sigCache[$path]
}
function Get-ExePath($command) {
    $m = [regex]::Match([Environment]::ExpandEnvironmentVariables([string]$command), '[A-Za-z]:\\[^"]+?\.(exe|bat|cmd|ps1|vbs|js|dll|scr)(?![\w\\])', 'IgnoreCase')
    if ($m.Success) { $m.Value }
}
$ownCode = @{}; $ownMark = 'function Get-' + 'VerdictFromHits($hit, $packed, $appeared)'
function Test-OwnName($path) { [IO.Path]::GetFileName([string]$path) -match '^(XadedChecker|XadedUnmask|pc_safety_check)' }
function Test-Running($path) { foreach ($s in $selfPaths) { if ($s -and $path -ieq $s) { return $true } }; $false }
$ownHash = $null; $ownSize = [long]-1
function Test-Identical($path) {
    try {
        if ($script:ownSize -lt 0) { $script:ownSize = 0; foreach ($s in $selfPaths) { if ($s -like '*.exe' -and [IO.File]::Exists($s)) { $script:ownSize = (New-Object IO.FileInfo($s)).Length; $script:ownHash = (Get-FileHash -LiteralPath $s -Algorithm SHA256 -ErrorAction Stop).Hash; break } } }
        $script:ownSize -gt 0 -and (New-Object IO.FileInfo($path)).Length -eq $script:ownSize -and (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash -eq $script:ownHash
    } catch { $false }
}
function Test-Self($path) {
    if (-not $path) { return $false }
    if (Test-Running $path) { return $true }
    # our own data folder: pictures and sounds are ours, but we never put a program there
    foreach ($s in $selfPaths) { if ($s -and $path.StartsWith($s.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $path -notmatch '\.(exe|scr|com|dll|bat|cmd|vbs|js|ps1|hta|jar|msi|py|pyw|zip|rar|7z)$' } }
    if (-not (Test-OwnName $path)) { return $false }
    $key = $path.ToLower()
    if (-not $ownCode.ContainsKey($key)) { $ownCode[$key] = $false; try { $info = New-Object IO.FileInfo($path); if ($info.Exists -and $info.Length -lt 60MB) { $ownCode[$key] = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($path)).Contains($ownMark) } } catch { } }
    $ownCode[$key]
}
function Test-InExcluded($path) {
    foreach ($e in $script:excluded) {
        if ($path -ieq $e -or $path.StartsWith($e.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# What we look for inside files. One weak sign never flags a file on its own.
# RULES BEGIN (made from rules/rules.json by build.ps1, edit that file instead)
$rules = foreach ($r in @(
    @('NAME', 'mentions known malware by name', '\b(AsyncRAT|Quasar ?RAT|njRAT|DcRat|Remcos|NanoCore|XWorm|VenomRAT|DarkComet|BitRAT|Warzone ?RAT|SpyNote|hVNC|StormKitty|Stealerium|LummaC2|RedLine ?Stealer|Umbral ?Stealer|Blank ?Grabber|Luna ?Grabber|Phemedrone|Rhadamanthys|Raccoon ?Stealer|Vidar ?Stealer|Creal ?Stealer)\b', 'NAME-01', 'name', 'medium'),
    @('CODE', 'carries code that only a known trojan has', '(AsyncMutex_\w{4,}|\bPaste_bin\b|\bHos_ts\b|\bBS_OD\b|\bServersignature\b|\bBDOS\b|DcRatMutex\w*|<Xwormmm>|XWorm V\d|Quasar\.Client\.(?!js)\w+|Quasar\.Common\.(?!js)\w+|NanoCore\.ClientPlugin\w*|Remcos[ _]Mutex\w*|Remcos restarted|VenomRATByVenom|AVE_MARIA|warzone160|#KCMDDC\d+#?|njRAT v?\d|BitRAT \d|RedLine\.Reburn|Umbral\.payload|StormKitty\.\w+|Stealerium\.\w+)', 'CODE-01', 'known-code', 'proof'),
    @('RAT', 'uses a free tunnel or dynamic DNS address', '(\.ngrok\.io|\.ngrok-free\.app|duckdns\.org|portmap\.(io|host)|playit\.gg|\.no-ip\.(org|biz)|hopto\.org|ddns\.net)', 'RAT-01', 'remote-address', 'strong'),
    @('RAT', 'can capture your screen', '(CopyFromScreen|capCreateCaptureWindow)', 'RAT-02', 'screen', 'weak'),
    @('RAT', 'can run hidden commands', '(cmd\.exe /c |powershell(\.exe)? .{0,20}-(w|windowstyle) hidden)', 'RAT-03', 'hidden-commands', 'medium'),
    @('RAT', 'downloads its settings from a paste site', '(pastebin\.com/raw|paste\.ee/r/|rentry\.co/)', 'RAT-04', 'remote-config', 'medium'),
    @('KEY', 'hooks into the keyboard', '(SetWindowsHookEx|GetRawInputData)', 'KEY-01', 'keyboard', 'medium'),
    @('KEY', 'reads key presses', 'GetAsyncKeyState', 'KEY-02', 'keyboard', 'weak'),
    @('LOG', 'saves typed keys to a log', '((?<!(tls|ssl|nss|secrets?|openssl)[ _-])\bkey ?logger\b|(?<!(tls|ssl|nss|secrets?|openssl)[ _-])\bkeylogs?\.(txt|log|dat|html)\b|\bkey ?logs?\.(txt|dat|html)\b|keystrokes? ?(log|captur|record)|log(ged|ging)? ?keystrokes?)', 'LOG-01', 'key-log', 'strong'),
    @('LOG', 'marks special keys in a log', '\[(ENTER|BACKSPACE|CAPSLOCK)\]', 'LOG-02', 'key-log', 'medium'),
    @('EXFIL', 'sends data to a Discord webhook', 'discord(app)?\.com/api/webhooks/', 'SEND-01', 'sends-out', 'medium'),
    @('HOOKURL', 'has a complete Discord webhook address built in', 'api/webhooks/\d{17,20}/[\w-]{40,}', 'SEND-02', 'sends-out', 'strong'),
    @('ENGINE', 'contains a web browser engine', '(third_party/blink|chrome_100_percent|libcef\.dll|Chromium Embedded)', 'CTX-01', 'browser-engine', 'context'),
    @('EXFIL', 'sends data to a Telegram bot', 'api\.telegram\.org/bot', 'SEND-03', 'sends-out', 'medium'),
    @('EXFIL', 'can send email', 'smtp\.(gmail|office365|mail|yandex|outlook)', 'SEND-04', 'sends-out', 'weak'),
    @('STEAL', 'goes after your Roblox login cookie', '\.ROBLOSECURITY', 'STEAL-01', 'roblox-login', 'medium'),
    @('STEAL', 'goes after saved browser passwords', '(password_value|\bLogin Data\b)', 'STEAL-02', 'browser-data', 'medium'),
    @('STEAL', 'reads browser cookies', '(encrypted_value|Network\\Cookies)', 'STEAL-03', 'browser-data', 'medium'),
    @('STEAL', 'goes after Discord login tokens', '(Local Storage\\leveldb|dQw4w9WgXcQ:)', 'STEAL-04', 'discord-login', 'medium'),
    @('STEAL', 'unlocks browser encryption keys', '(encrypted_key|CryptUnprotectData)', 'STEAL-05', 'unlock-keys', 'weak'),
    @('STEAL', 'goes after crypto wallets', '(wallet\.dat|exodus\.wallet|\\Electrum\\wallets|nkbihfbeogaeaoehlefnkodbefgpgknn)', 'STEAL-06', 'wallets', 'medium'),
    @('MINER', 'connects to a mining pool', 'stratum\+(tcp|ssl|tls)://', 'MINE-01', 'mining', 'strong'),
    @('MINER', 'contains miner settings', '(--donate-level|--cpu-max-threads-hint|"donate-level")', 'MINE-02', 'mining', 'medium'),
    @('MINER', 'names a miner or mining pool', '\b(xmrig|moneroocean|supportxmr|nanopool|unmineable|nicehash|c3pool|hashvault)\b', 'MINE-03', 'mining', 'medium'),
    @('LOCK', 'deletes Windows backup copies', '(vssadmin(\.exe)?\s+delete\s+shadows|wbadmin(\.exe)?\s+delete|shadowcopy\s+delete|recoveryenabled\s+no)', 'LOCK-01', 'backup-wipe', 'strong'),
    @('LOCK', 'contains ransom note wording', '(your (important )?files (have been|are) encrypted|to decrypt your files|send .{0,30}bitcoin)', 'LOCK-02', 'ransom-note', 'medium'),
    @('LOCK', 'encrypts files', '(RijndaelManaged|AesCryptoServiceProvider|CryptEncrypt)', 'LOCK-03', 'encryption', 'weak'),
    @('EVADE', 'turns off or weakens Windows Defender', '(Add-MpPreference\s+-Exclusion|-DisableRealtimeMonitoring\s+\$?true|DisableAntiSpyware)', 'EVADE-01', 'defender-off', 'strong'),
    @('EVADE', 'turns off the firewall', 'netsh\s+advfirewall\s+set\s+\w+\s+state\s+off', 'EVADE-02', 'firewall-off', 'medium'),
    @('PERSIST', 'adds itself to startup', '(CurrentVersion\\Run\b|schtasks(\.exe)?\s+/create)', 'START-01', 'startup', 'weak'),
    @('MOD', 'reads or changes another program''s memory', '(WriteProcessMemory|VirtualAllocEx|CreateRemoteThread|NtWriteVirtualMemory)', 'MOD-01', 'injection', 'weak'),
    @('MOD', 'changes Roblox settings files', 'ClientAppSettings\.json', 'MOD-02', 'roblox-settings', 'context'),
    @('SCRAMBLED', 'has its code scrambled so nobody can read it', '(ConfusedByAttribute|ConfuserEx|Themida|VMProtect (begin|end)|\.vmp0)', 'HIDE-01', 'scrambled', 'weak'),
    @('LOADER', 'downloads more files when it runs', '(URLDownloadToFile|DownloadFile(Async|TaskAsync)?\b|DownloadString\b|raw\.githubusercontent\.com/|cdn\.discordapp\.com/attachments/)', 'LOAD-01', 'downloader', 'weak'),
    @('INSTALLER', 'is an installer', '(NullsoftInst|Nullsoft\.NSIS|Inno Setup Setup Data)', 'INST-01', 'installer', 'context')

)) { [pscustomobject]@{ Cat = $r[0]; Label = $r[1]; Pattern = $r[2]; Id = $r[3]; Group = $r[4]; Strength = $r[5] } }
$ruleWords = @{
    'mentions known malware by name' = 'asyncrat|quasar|njrat|dcrat|remcos|nanocore|xworm|venomrat|darkcomet|bitrat|warzone|spynote|hvnc|stormkitty|stealerium|lummac2|redline|umbral|blank grabber|blankgrabber|luna grabber|lunagrabber|phemedrone|rhadamanthys|raccoon|vidar|creal'
    'carries code that only a known trojan has' = 'redline.reburn|umbral.payload|stormkitty.|stealerium.|asyncmutex_|paste_bin|hos_ts|bs_od|serversignature|bdos|dcratmutex|<xwormmm>|xworm v|quasar.c|nanocore.clientplugin|remcos_mutex|remcos mutex|remcos restarted|venomratbyvenom|ave_maria|warzone160|#kcmddc|njrat|bitrat '
    'uses a free tunnel or dynamic DNS address' = '.ngrok.io|.ngrok-free.app|duckdns.org|portmap.io|portmap.host|playit.gg|.no-ip.|hopto.org|ddns.net'
    'can capture your screen' = 'copyfromscreen|capcreatecapturewindow'
    'can run hidden commands' = 'cmd.exe /c |hidden'
    'downloads its settings from a paste site' = 'pastebin.com/raw|paste.ee/r/|rentry.co/'
    'hooks into the keyboard' = 'setwindowshookex|getrawinputdata'
    'reads key presses' = 'getasynckeystate'
    'saves typed keys to a log' = 'keylog|key log|keystroke'
    'marks special keys in a log' = '[enter]|[backspace]|[capslock]'
    'sends data to a Discord webhook' = '.com/api/webhooks/'
    'has a complete Discord webhook address built in' = 'api/webhooks/'
    'contains a web browser engine' = 'third_party/blink|chrome_100_percent|libcef.dll|chromium embedded'
    'sends data to a Telegram bot' = 'api.telegram.org/bot'
    'can send email' = 'smtp.'
    'goes after your Roblox login cookie' = '.roblosecurity'
    'goes after saved browser passwords' = 'password_value|login data'
    'reads browser cookies' = 'encrypted_value|network\cookies'
    'goes after Discord login tokens' = 'local storage\leveldb|dqw4w9wgxcq:'
    'unlocks browser encryption keys' = 'encrypted_key|cryptunprotectdata'
    'goes after crypto wallets' = 'wallet.dat|exodus.wallet|\electrum\wallets|nkbihfbeogaeaoehlefnkodbefgpgknn'
    'connects to a mining pool' = 'stratum+'
    'contains miner settings' = '--donate-level|--cpu-max-threads-hint|"donate-level"'
    'names a miner or mining pool' = 'xmrig|moneroocean|supportxmr|nanopool|unmineable|nicehash|c3pool|hashvault'
    'deletes Windows backup copies' = 'vssadmin|wbadmin|shadowcopy|recoveryenabled'
    'contains ransom note wording' = 'been encrypted|are encrypted|to decrypt your files|bitcoin'
    'encrypts files' = 'rijndaelmanaged|aescryptoserviceprovider|cryptencrypt'
    'turns off or weakens Windows Defender' = 'add-mppreference|-disablerealtimemonitoring|disableantispyware'
    'turns off the firewall' = 'advfirewall'
    'adds itself to startup' = 'currentversion\run|schtasks'
    'reads or changes another program''s memory' = 'writeprocessmemory|virtualallocex|createremotethread|ntwritevirtualmemory'
    'changes Roblox settings files' = 'clientappsettings.json'
    'has its code scrambled so nobody can read it' = 'confusedbyattribute|confuserex|themida|vmprotect|.vmp0'
    'downloads more files when it runs' = 'urldownloadtofile|downloadfile|downloadstring|raw.githubusercontent.com/|cdn.discordapp.com/attachments/'
    'is an installer' = 'nullsoftinst|nullsoft.nsis|inno setup setup data'
}
# how bad it is if it is harmful, why it matters, what would make us surer, what would make us less sure
$ruleInfo = @{
    'NAME-01' = @('high', 'Malware sometimes carries its own name.', 'Code that belongs to that trojan, or stealing or key logging code next to the name.', 'It lists many trojan names, like antivirus tools do, or it is a guide or changelog.')
    'CODE-01' = @('critical', 'This exact text is only found inside that trojan.', 'Any sending, stealing or hiding code around it.', 'The file is an antivirus or research tool that has the text only to detect it.')
    'RAT-01' = @('high', 'Remote access trojans use these addresses so their owner can move without being found.', 'Hidden commands together with key logging, stolen logins or a sending address.', 'It is a game server, a tunnel tool or a developer app you set up.')
    'RAT-02' = @('medium', 'A trojan can use it to watch what you do.', 'Hidden commands and a remote address in the same file.', 'It is a recorder, an overlay, a macro or a chat app.')
    'RAT-03' = @('medium', 'Malware runs commands in a hidden window so you see nothing.', 'A remote address and stolen data in the same file.', 'Installers, launchers and updaters do this too.')
    'RAT-04' = @('medium', 'Malware can fetch new orders from a paste site.', 'Hidden commands and a sending address in the same file.', 'Script hubs and cheats use paste sites for keys and updates.')
    'KEY-01' = @('medium', 'A program that hooks the keyboard can see everything you type.', 'It also saves the keys and sends them somewhere.', 'It is a macro, hotkey, chat or accessibility app.')
    'KEY-02' = @('low', 'It can tell which keys are pressed.', 'It also saves the keys and sends them somewhere.', 'Nearly every game, cheat menu and hotkey app does this.')
    'LOG-01' = @('high', 'Saving typed keys is the main job of a keylogger.', 'A keyboard hook and a place to send the log.', 'The text is about TLS or debug key logs, or it is a macro recorder.')
    'LOG-02' = @('medium', 'Keyloggers write marks like this between the typed letters.', 'A keyboard hook and a place to send the log.', 'It is an app that shows or edits hotkeys.')
    'SEND-01' = @('medium', 'Stealers often send stolen data to a Discord webhook.', 'Saved passwords, login tokens or a key log in the same file.', 'Bots, script hubs and crash reporters use webhooks too.')
    'SEND-02' = @('medium', 'A complete address is ready to receive data.', 'Saved passwords, login tokens or a key log in the same file.', 'It only posts updates or error reports to the maker.')
    'CTX-01' = @('none', 'It only tells us a web browser is built in.', 'Nothing. This is never a sign of malware.', 'It already makes password and cookie text less suspicious, because browsers have it.')
    'SEND-03' = @('medium', 'Stealers and trojans often report to a Telegram bot.', 'Saved passwords, login tokens or a key log in the same file.', 'It is a bot or an app that sends you notifications.')
    'SEND-04' = @('low', 'Older keyloggers send their log by email.', 'A keyboard hook and a key log in the same file.', 'Many normal apps can send email.')
    'STEAL-01' = @('high', 'Anyone with this cookie can use your Roblox account without the password.', 'A sending address, or other logins being taken too.', 'It is an account manager that handles the cookie you gave it.')
    'STEAL-02' = @('high', 'This is the file where browsers keep your saved passwords.', 'A sending address, or more kinds of logins being taken.', 'It is a browser, a password manager, a backup or a cleaning tool.')
    'STEAL-03' = @('high', 'Browser cookies can be used to get into your accounts.', 'A sending address, or more kinds of logins being taken.', 'It is a browser, or a tool that imports your own cookies.')
    'STEAL-04' = @('high', 'This is where Discord keeps your login.', 'A sending address, or more kinds of logins being taken.', 'It is a Discord mod, a backup or a cleaning tool.')
    'STEAL-05' = @('low', 'Stealers need it to read saved passwords.', 'It also opens the password or cookie files and sends them out.', 'Windows apps use it every day to protect their own data.')
    'STEAL-06' = @('high', 'Whoever has these files can take the crypto in them.', 'A sending address, or more kinds of logins being taken.', 'It is a wallet or a backup tool.')
    'MINE-01' = @('medium', 'It can use your PC to earn crypto for someone.', 'It also hides from Defender, or nobody told you it mines.', 'You installed a miner on purpose.')
    'MINE-02' = @('medium', 'These settings only make sense for a miner.', 'It also hides from Defender, or nobody told you it mines.', 'You installed a miner on purpose.')
    'MINE-03' = @('medium', 'The name of a known miner or pool is inside.', 'Mining settings or a pool address, and signs of hiding.', 'It is a miner you installed, or a tool that blocks miners.')
    'LOCK-01' = @('critical', 'Ransomware deletes backups so you can not get your files back.', 'A ransom note, or encryption next to turning off protection.', 'It is a backup, cleaning or system tool.')
    'LOCK-02' = @('critical', 'This is how ransomware asks for money.', 'It also deletes backups or encrypts files.', 'It is a tool or article about ransomware.')
    'LOCK-03' = @('low', 'Ransomware needs encryption to lock files.', 'A ransom note and deleted backups in the same file.', 'Nearly every app that protects data uses it.')
    'EVADE-01' = @('high', 'Malware does this so it is not caught.', 'Mining, stealing or sending code in the same file.', 'It is a Windows tweak tool, or an installer that adds an exclusion for itself.')
    'EVADE-02' = @('medium', 'It can open the way for someone outside.', 'A remote address or hidden commands in the same file.', 'It is a network or tweak tool.')
    'START-01' = @('low', 'Malware wants to come back after a restart.', 'Stealing, key logging or mining code in the same file.', 'Most chat apps, launchers and drivers start with Windows.')
    'MOD-01' = @('low', 'Malware can hide inside another program this way.', 'Stealing, key logging or trojan code in the same file.', 'Cheats, overlays, trainers and debuggers all need it.')
    'MOD-02' = @('none', 'It only tells us it changes Roblox settings.', 'Nothing. This is never a sign of malware.', 'Roblox launchers and FPS unlockers do exactly this.')
    'HIDE-01' = @('low', 'We can not read all of it, so something could be hidden.', 'Harmful behavior seen while it runs, or many trusted scanners agreeing.', 'Paid software and cheats scramble their code so it is not copied.')
    'LOAD-01' = @('low', 'What it downloads could be harmful.', 'The downloaded file has harmful signs. Check it too.', 'Launchers and updaters all download files.')
    'INST-01' = @('none', 'It only tells us it is an installer.', 'Nothing. Check the files it installs.', 'Most Windows software comes in an installer.')
}
# RULES END
$combinedPattern = (@(for ($i = 0; $i -lt $rules.Count; $i++) { "(?<r$i>$($rules[$i].Pattern))" }) -join '|')
$combined = New-Object Regex($combinedPattern, ([Text.RegularExpressions.RegexOptions]'IgnoreCase, Compiled'), [TimeSpan]::FromSeconds(6))
$combinedLong = New-Object Regex($combinedPattern, ([Text.RegularExpressions.RegexOptions]'IgnoreCase, Compiled'), [TimeSpan]::FromSeconds(40))
$script:bigSkipped = 0; $script:slowSkipped = 0
# Fast scanner setup: each rule gets the plain words that must appear for it to match
# Official releases, by SHA-256: 'FINGERPRINT' = 'name and version'
# KNOWN BEGIN
$knownClean = @{
}
# KNOWN END
$scanTime = [Diagnostics.Stopwatch]::StartNew(); $quick = $scanType -ne 'FullScan'; $ready = @{}; $script:leftOver = 0; $script:newLeftOver = 0
$fast = [bool]('Xaded.Scan' -as [type])
if ($fast) { try { [Xaded.Scan]::Setup([string[]]@($rules | ForEach-Object { $_.Pattern }), [string[]]@($rules | ForEach-Object { ([string]$ruleWords[$_.Label]).Replace('|', "`t") })) } catch { $fast = $false } }
$cores = [Math]::Max(1, [Math]::Min(8, [Environment]::ProcessorCount - 1))
# Seconds left before a Quick Check has to be at this point (a Full Check has no limit)
function Get-TimeLeft($mark) { if ($quick) { [Math]::Max(1.0, $mark - $scanTime.Elapsed.TotalSeconds) } else { 86400.0 } }
function Read-Ahead($paths, $from, $to, $label, $mark) {
    if (-not $fast) { return }
    $todo = @($paths | Where-Object { $_ -and -not $ready.ContainsKey($_.ToLower()) -and -not $analyzed.ContainsKey($_.ToLower()) })
    if (-not $todo.Count) { return }
    $job = [Xaded.Scan]::Files([string[]]$todo, [long]$maxRead, (Get-TimeLeft $mark), $cores)
    try { while (-not $job.Finished) { Step ($from + ($to - $from) * $job.Done / $job.Total) "$label ($($job.Done) of $($job.Total)): $($job.Current)"; Start-Sleep -Milliseconds 90 } } finally { $job.Cancel = $true }
    foreach ($p in $job.Hits.Keys) { $ready[$p.ToLower()] = $job.Hits[$p] }
}
$maxRead = if ($scanType -eq 'FullScan') { 64MB } else { 32MB }
$quickCutoff = (Get-Date).AddDays(-30)
$packMarks = New-Object Regex('(UPX0|\.vmp[0-9]|\.themida|\.winlice|\.enigma[0-9]|\.MPRESS)')

function Get-Verdict($path) {
    try { $info = Get-Item -LiteralPath $path -Force -ErrorAction Stop } catch { return $null }
    if ($info.Length -eq 0 -or ($info.Length -gt $maxRead -and -not $ready.ContainsKey($path.ToLower()))) { return $null }
    if ($ready.ContainsKey($path.ToLower())) {
        $rep = $ready[$path.ToLower()]; $hit = ConvertFrom-Report $rep; $packed = $rep.Packed
        return (Get-VerdictFromHits $hit $packed $(if ($info.CreationTime -gt $info.LastWriteTime) { $info.CreationTime } else { $info.LastWriteTime }))
    }
    try { $bytes = [IO.File]::ReadAllBytes($path) } catch { return $null }
    $appeared = if ($info.CreationTime -gt $info.LastWriteTime) { $info.CreationTime } else { $info.LastWriteTime }
    Get-VerdictFromBytes $bytes $appeared $combined
}

# Turns a scanner report into the form the verdict uses: rule number -> the text that was seen
function ConvertFrom-Report($rep) {
    $hit = @{ names = @($rep.Names); code = @($rep.Code); parts = $rep.Parts; hooks = @($rep.Hooks) }
    foreach ($k in $rep.Seen.Keys) { $hit[[int]$k] = [string]$rep.Seen[$k] }
    $hit
}
function Get-VerdictFromBytes($bytes, $appeared, $pattern) {
    if (-not $bytes -or $bytes.Length -eq 0) { return $null }
    if ($fast) { $rep = [Xaded.Scan]::Check($bytes, $bytes.Length, $true); return (Get-VerdictFromHits (ConvertFrom-Report $rep) $rep.Packed $appeared) }
    try { $raw = [Text.Encoding]::GetEncoding(28591).GetString($bytes); $text = $raw.Replace([string][char]0, '') } catch { return $null }
    $bytes = $null; $hit = @{ names = @(); code = @(); parts = 0 }
    if (-not (Find-Hits $text $pattern $hit)) { $script:slowSkipped++; return $null }
    Get-VerdictFromHits $hit ($packMarks.IsMatch($raw.Substring(0, [Math]::Min(2048, $raw.Length)))) $appeared
}
function Find-Hits($text, $pattern, $hit) {
    try {
        $m = $pattern.Match($text); $guard = 0
        while ($m.Success -and $guard -lt 20000) {
            for ($i = 0; $i -lt $rules.Count; $i++) { if ($m.Groups["r$i"].Success) { if (-not $hit[$i]) { $hit[$i] = $m.Value }; if ($i -eq 0 -and $hit.names -notcontains $m.Value) { $hit.names += $m.Value } elseif ($i -eq 1 -and $hit.code -notcontains $m.Value) { $hit.code += $m.Value }; break } }
            $m = $m.NextMatch(); $guard++
        }
        return $true
    } catch [Text.RegularExpressions.RegexMatchTimeoutException] { return $false }
}
# One file of any size, looking inside packed parts too
function Get-VerdictFromStream($path, $appeared, $onProgress) {
    if ($fast) {
        $size = [Math]::Max(1.0, (Get-Item -LiteralPath $path -Force).Length); $job = [Xaded.Scan]::Files([string[]]@($path), [long]::MaxValue, 3600.0, 1, $true)
        try { while (-not $job.Finished) { if ($onProgress) { & $onProgress ([Math]::Min(0.98, $job.Bytes / $size)) }; Start-Sleep -Milliseconds 60 } } finally { $job.Cancel = $true }
        $rep = $job.Hits[$path]; return (Get-VerdictFromHits (ConvertFrom-Report $rep) $rep.Packed $appeared)
    }
    Get-VerdictFromBytes ([IO.File]::ReadAllBytes($path)) $appeared $combined
}

# Trojan family behind a piece of telltale code
function Get-Kind($names) { if (@($names) -match 'Stealer|Grabber|StormKitty|Stealerium|Lumma|Phemedrone|Rhadamanthys') { '(password stealer)' } else { '(RAT)' } }
function Get-Family($text) {
    switch -Regex ($text) { 'RedLine' { return 'RedLine Stealer' } 'Umbral' { return 'Umbral Stealer' } 'StormKitty' { return 'StormKitty' } 'Stealerium' { return 'Stealerium' } 'Async|signature|BDOS' { return 'AsyncRAT' } 'DcRat|_bin|Hos_ts|BS_OD' { return 'DcRAT' } 'worm' { return 'XWorm' } 'Quasar' { return 'Quasar RAT' } 'NanoCore' { return 'NanoCore' } 'Remcos' { return 'Remcos' } 'Venom' { return 'VenomRAT' } 'AVE_MARIA|warzone' { return 'Warzone RAT' } 'KCMDDC|DarkComet' { return 'DarkComet' } 'njRAT' { return 'njRAT' } 'BitRAT' { return 'BitRAT' } 'hVNC' { return 'hVNC (hidden remote desktop)' } default { return [string]$text } }
}
# ---------- The decision. Four verdicts: Clean, Unknown, Suspicious, Malicious ----------
# There are no points and no score. Every rule belongs to a kind of evidence, two hits of the same kind count once,
# and every answer below names the exact kinds that have to be there together.
# Weak rules (injection, hooks, memory changes, scrambled code, startup, screenshots) never decide anything, however many there are.
function Test-Enough($what, $kinds, $rules2) {
    $theft = @('roblox-login', 'browser-data', 'discord-login', 'wallets' | Where-Object { $kinds[$_] }).Count; $sends = [bool]$kinds['sends-out']
    $weak = @($rules2 | Where-Object { $_.Strength -eq 'weak' -and -not $_.Excused } | ForEach-Object { $_.Group }); $ids = @($rules2 | Where-Object { -not $_.Excused } | ForEach-Object { $_.Id })
    switch ($what) {
        # watches the keyboard, keeps what you type, AND sends it, steals logins too, or hides
        # A macro tool that knows key names and posts to a webhook you typed in is not one: then it needs a real key log, or an address that is built in.
        'Keylogger' { return $kinds['keyboard'] -and $kinds['key-log'] -and ($theft -or $kinds['defender-off'] -or $kinds['remote-address'] -or ($sends -and ($ids -contains 'LOG-01' -or $ids -contains 'SEND-02'))) }
        # Opens your logins AND sends them out. Account managers also handle a login and can post to a webhook that you type in, so it needs an address that is built in,
        # or logins from more than one place they do not belong to. Or it takes several kinds of logins and has what it needs to unlock or hide them.
        'Password stealer' { $breaks = @('browser-data', 'discord-login', 'wallets' | Where-Object { $kinds[$_] }).Count; return ($breaks -and $sends -and ($ids -contains 'SEND-02' -or $breaks -ge 2)) -or ($breaks -and $theft -ge 2 -and ($weak -contains 'unlock-keys' -or $kinds['defender-off'] -or $kinds['remote-address'])) }
        # mining is legal software. It is only malware when it also hides from your antivirus or steals. Using a lot of processor never counts.
        'Crypto miner' { return $kinds['mining'] -and ($theft -or ($kinds['defender-off'] -and ($kinds['hidden-commands'] -or $kinds['remote-config'] -or $kinds['firewall-off'] -or $sends))) }
        # deletes your backups AND asks for money, or does one of them while it encrypts and turns off your protection
        'File locker' { return ($kinds['backup-wipe'] -and $kinds['ransom-note']) -or (($kinds['backup-wipe'] -or $kinds['ransom-note']) -and $weak -contains 'encryption' -and ($kinds['defender-off'] -or $kinds['firewall-off'])) }
        # takes hidden commands AND answers to an address that hides its owner, AND does something with your data or your protection
        'Unknown RAT' { return $kinds['hidden-commands'] -and (($kinds['remote-address'] -and ($sends -or $theft -or $kinds['key-log'] -or $kinds['defender-off'])) -or ($sends -and $kinds['key-log'])) }
        # a trojan's name counts only next to stealing or logging code, or two other kinds of evidence
        default { return $theft -or $kinds['key-log'] -or @($kinds.Keys | Where-Object { $_ -ne 'name' }).Count -ge 2 }
    }
}
$harmOrder = @{ none = 0; low = 1; medium = 2; high = 3; critical = 4 }
# How bad it would be IF it is harmful. This says nothing about how sure we are.
function Get-Severity($labels, $rules2) {
    $most = 'low'; foreach ($q in @($rules2 | Where-Object { -not $_.Excused -and $_.Strength -notin 'weak', 'context' })) { if ($harmOrder[[string]$q.Severity] -gt $harmOrder[$most]) { $most = [string]$q.Severity } }
    foreach ($l in @($labels)) { if ($l -match '\(RAT\)|\bRAT\b|stealer|Keylogger|locker' -and $l -notmatch '^Mentions') { $most = 'critical' } }; $most
}
# How sure we are, from how many different kinds of evidence there are. This says nothing about how bad it would be.
function Get-Confidence($verdict, $kinds, $known) {
    if ($verdict -eq 'Malicious') { if ($known) { 'very high' } else { 'high' } } elseif ($verdict -eq 'Suspicious') { if ($kinds.Count -ge 2) { 'medium' } else { 'low' } } elseif ($verdict -eq 'Unknown') { 'low' } else { 'high' }
}
$sureWhy = @{ 'very high' = 'it has code only that trojan has'; high = 'different kinds of evidence fit together'; medium = 'there are different signs, but they do not prove an attack'; low = 'we found only one kind of evidence' }
# Decides what a file is
function Get-VerdictFromHits($hit, $packed, $appeared) {
    $why = @{}; $saw = @{}; $hitIds = @($hit.Keys | Where-Object { $_ -is [int] } | Sort-Object)
    foreach ($i in $hitIds) { $rule = $rules[$i]; $saw[$rule.Label] = [string]$hit[$i]; if ($why.ContainsKey($rule.Cat)) { $why[$rule.Cat] += $rule.Label } else { $why[$rule.Cat] = @($rule.Label) } }
    $strong = @(); $maybe = @(); $cats = @(); $notes = @(); $normal = @(); $excused = @(); $strict = $sensitivity -ge 2
    # a web browser engine holds password and cookie code of its own, so that code proves nothing in a program that has one built in
    if ($why['ENGINE']) { foreach ($l in 'goes after saved browser passwords', 'reads browser cookies', 'unlocks browser encryption keys', 'marks special keys in a log') { if ($saw[$l]) { $excused += $l } }; $notes += 'contains a web browser engine, which explains its password and cookie code' }
    $kinds = @{}; $seen2 = @(foreach ($i in $hitIds) {
        $q = $rules[$i]; $ex = $excused -contains $q.Label; $about = $ruleInfo[[string]$q.Id]; if (-not $ex -and $q.Strength -notin 'weak', 'context') { $kinds[$q.Group] = $true }
        [pscustomobject]@{ Id = $q.Id; Rule = $q.Label; Group = $q.Group; Strength = $q.Strength; Evidence = [string]$hit[$i]; Excused = $ex; Severity = [string]$about[0]; Confidence = $(if ($ex -or $q.Strength -eq 'context') { 'none' } elseif ($q.Strength -eq 'proof') { 'very high' } else { @{ strong = 'medium'; medium = 'low'; weak = 'very low' }[[string]$q.Strength] }); Why = [string]$about[1]; Stronger = [string]$about[2]; Weaker = [string]$about[3] } })
    $has = @{}; foreach ($q in $seen2) { if (-not $q.Excused) { $has[[string]$q.Id] = $true } }; $sends = [bool]$kinds['sends-out']
    # trojans: known code is proof, a name alone is not
    # some of these are settings names other programs could use too, so they only count as a pair
    # the exact upper and lower case matters: "bDOS" is a normal word in other programs
    $solid = @($hit.code | Where-Object { $_ -notmatch '^(Serversignature|BDOS|Paste_bin|Hos_ts|BS_OD)$' })
    if (@($hit.code | Where-Object { $_ -cmatch '^(Serversignature|BDOS)$' }).Count -ge 2) { $solid += 'Serversignature' }; if (@($hit.code | Where-Object { $_ -cmatch '^(Paste_bin|Hos_ts|BS_OD)$' }).Count -ge 2) { $solid += 'Paste_bin' }
    $code = @($solid | ForEach-Object { Get-Family $_ } | Select-Object -Unique); $names = @($hit.names | ForEach-Object { Get-Family $_ } | Select-Object -Unique)
    $all = @($code + $names | Select-Object -Unique); $rat = @('RAT-02', 'RAT-03', 'RAT-04' | Where-Object { $has[$_] }).Count
    if ($all.Count -ge 4 -and $code.Count) { $maybe += "Possible $($code[0]) $(Get-Kind $code[0]), or a tool that detects trojans"; $cats += 'CODE', 'NAME', 'RAT', 'EXFIL' }
    elseif ($all.Count -ge 4) { $notes += "lists $($all.Count) trojan names ($(@($all | Select-Object -First 4) -join ', ')), like antivirus and anti-cheat tools do" }
    elseif ($code.Count) { $strong += "$($code -join ' + ') $(Get-Kind $code)"; $cats += 'CODE', 'RAT', 'EXFIL' }
    elseif ($names.Count -and (Test-Enough 'name' $kinds $seen2)) { $strong += "$($names -join ' + ') $(Get-Kind $names)"; $cats += 'NAME', 'RAT', 'EXFIL' }
    elseif ($names.Count -and ($strict -or $packed -or $why['SCRAMBLED'] -or @($kinds.Keys | Where-Object { $_ -ne 'name' }).Count)) { $maybe += "Mentions $($names -join ', ')"; $cats += 'NAME', 'RAT' }
    elseif ($names.Count) { $notes += "mentions $($names -join ', ') by name, which is not a sign of anything by itself" }
    elseif (Test-Enough 'Unknown RAT' $kinds $seen2) { $strong += 'Unknown RAT'; $cats += 'RAT', 'EXFIL' }
    elseif ($kinds['remote-address'] -and ($rat -or $strict)) { $maybe += 'Possible RAT'; $cats += 'RAT' }
    elseif ($rat -eq 3 -and $sends) { $maybe += 'Possible RAT'; $cats += 'RAT', 'EXFIL' }
    # keyloggers: watching keys AND keeping them AND somewhere for them to go
    if (Test-Enough 'Keylogger' $kinds $seen2) { $strong += 'Keylogger'; $cats += 'KEY', 'LOG', 'EXFIL' }
    elseif ($kinds['key-log'] -and ($has['KEY-01'] -or $has['KEY-02'])) { $maybe += 'Possible keylogger'; $cats += 'KEY', 'LOG' }
    # A stealer has to break into something first (browser, Discord or a wallet). Account managers only handle the Roblox cookie you give them.
    $grabs = $kinds['browser-data'] -or $kinds['discord-login'] -or $kinds['wallets']; $takes = @('STEAL-01', 'STEAL-02', 'STEAL-03', 'STEAL-04', 'STEAL-06' | Where-Object { $has[$_] }).Count
    if ($grabs -and (Test-Enough 'Password stealer' $kinds $seen2)) { $strong += 'Password stealer'; $cats += 'STEAL', 'EXFIL' }
    elseif ($grabs -and ($takes -ge 2 -or $sends -or ($strict -and $has['STEAL-05']))) { $maybe += 'Possible password stealer'; $cats += 'STEAL', 'EXFIL' }
    elseif ($excused.Count -and $sends) { $maybe += 'Possible password stealer, or an app with a built-in browser'; $cats += 'STEAL', 'EXFIL' }
    elseif ($kinds['roblox-login'] -and $sends) { $maybe += 'Possible Roblox cookie logger'; $cats += 'STEAL', 'EXFIL' }
    elseif (@('sends data to a Discord webhook', 'sends data to a Telegram bot' | Where-Object { $saw[$_] -match 'scrambled to hide it' }).Count) { $maybe += 'Possible stealer (hides where it sends data)'; $cats += 'EXFIL' }
    if (Test-Enough 'Crypto miner' $kinds $seen2) { $strong += 'Crypto miner'; $cats += 'MINER', 'EVADE' }
    elseif ($has['MINE-01'] -or ($has['MINE-02'] -and $has['MINE-03']) -or ($strict -and $kinds['mining'])) { $maybe += 'Possible miner, or mining software'; $cats += 'MINER' }
    if (Test-Enough 'File locker' $kinds $seen2) { $strong += 'File locker'; $cats += 'LOCK' }
    elseif ($kinds['backup-wipe'] -or ($kinds['ransom-note'] -and ($strict -or $has['LOCK-03']))) { $maybe += 'Possible file locker, or a backup tool'; $cats += 'LOCK' }
    if ($kinds['defender-off'] -or ($strict -and $kinds['firewall-off'])) { $maybe += $(if ($kinds['defender-off']) { 'Disables antivirus' } else { 'Disables the firewall' }); $cats += 'EVADE' }
    foreach ($l in @($why['MOD'])) { if ($l) { $normal += $l } }
    foreach ($c in 'SCRAMBLED', 'LOADER', 'INSTALLER') { foreach ($l in @($why[$c])) { if ($l) { $notes += $(switch ($c) { 'INSTALLER' { "$l. Files it adds can only be checked after it runs, so take a snapshot with Tools > Before and after first" } 'LOADER' { "$l, and we can only check what is inside it now" } default { "$l, so we could not see everything" } }) } } }
    if ($saw['has its code scrambled so nobody can read it']) { $packed = $true }
    # Relaxed: one kind of evidence is only a note. Nothing here can ever turn a file into Malicious.
    if ($sensitivity -le 0 -and -not $strong.Count -and $maybe.Count -and $kinds.Count -le 1) { $notes += "has one kind of sign ($($maybe -join ', ')). Relaxed detection does not flag that"; $maybe = @(); $quietOne = $true } else { $quietOne = $false }
    if ($strong) { $cats += 'PERSIST' }; if ($cats -contains 'EXFIL') { $cats += 'HOOKURL' }
    $labels = @($strong + $maybe)
    $evidence = @($cats | Select-Object -Unique | ForEach-Object { $why[$_] } | Where-Object { $_ } | Select-Object -Unique)
    $proof = @($evidence | ForEach-Object { if ($_ -match 'webhook' ) { "a Discord webhook address" } elseif ($_ -eq 'mentions known malware by name') { $hit.names | Select-Object -First 3 | ForEach-Object { "`"$_`"" } } elseif ($_ -eq 'carries code that only a known trojan has') { $hit.code | Select-Object -First 3 | ForEach-Object { "`"$_`"" } } elseif ($saw[$_]) { "`"$($saw[$_])`"" } } | Select-Object -Unique | Select-Object -First 6)
    $blind = $packed -or $why['LOADER'] -or $why['INSTALLER'] -or $quietOne
    $verdict = if ($strong) { 'Malicious' } elseif ($labels) { 'Suspicious' } elseif ($blind) { 'Unknown' } else { 'Clean' }
    $list2 = @($kinds.Keys | Sort-Object) -join ', '
    $reason = switch ($verdict) {
        'Malicious' { if ($code.Count) { "Code that only $($code -join ' and ') has." } else { "$($kinds.Count) independent kinds of evidence that fit together: $list2." } }
        'Suspicious' { "Signs of $(if ($list2) { $list2 } else { @($evidence) -join ', ' }), but not enough independent evidence to call it malicious." }
        'Unknown' { "Nothing harmful found, but $(if ($packed) { 'part of the code is hidden' } elseif ($why['LOADER']) { 'it downloads more files when it runs' } elseif ($why['INSTALLER']) { 'it is an installer, so its files can only be checked after it runs' } else { 'it has one lone sign' })." }
        default { 'Read completely, nothing harmful found.' }
    }
    # what would change our mind: taken from the most serious rule that counted
    $main = @($seen2 | Where-Object { -not $_.Excused -and $_.Strength -notin 'weak', 'context' } | Sort-Object { -$harmOrder[$_.Severity] } | Select-Object -First 1); if (-not $main.Count) { $main = @($seen2 | Select-Object -First 1) }
    $more = if ($main.Count) { $main[0].Stronger } else { '' }; if ($sends -and $more -match '^A sending address, or (.)(.*)$') { $more = $Matches[1].ToUpper() + $Matches[2] }   # do not ask for something that is already there
    $severity = if ($labels) { Get-Severity $labels $seen2 } else { 'none' }; $confidence = Get-Confidence $verdict $kinds ([bool]$code.Count)
    [pscustomobject]@{ Labels = $labels; Verdict = $verdict; Severity = $severity; Confidence = $confidence; Reason = $reason; Stronger = $more; Weaker = $(if ($main.Count) { $main[0].Weaker } else { '' }); Rules = $seen2; Kinds = @($kinds.Keys | Sort-Object); Level = $(if ($strong) { 'WARNING' } elseif ($labels) { 'CHECK' } else { '' }); Evidence = $evidence; Proof = $proof; Notes = $notes; Normal = $normal; Parts = [int]$hit.parts; Signs = @($saw.Keys); Hooks = @($hit.hooks | Where-Object { $_ }); Packed = $packed; Appeared = $appeared; TimedOut = 0 }
}
# Plain-English result for one file
function Get-Meaning($v, $path) {
    $did = "It $($v.Evidence -join ', ')."; $saw = if ($v.Proof.Count) { " Exact text found: $($v.Proof -join ', ')." } else { '' }
    $how = if ($v.Confidence -and $sureWhy[[string]$v.Confidence]) { " If harmful: $($v.Severity). Confidence: $($v.Confidence), because $($sureWhy[[string]$v.Confidence])." } else { '' }
    if ($v.Level -eq 'WARNING') { return "This is $(if (@($v.Labels | Where-Object { $_ -match '\(RAT\)|Unknown RAT' -and $_ -notmatch '^(Possible|Mentions)' }).Count) { 'a remote access trojan' } else { 'harmful' }): $($v.Labels -join ' + '). $did$saw$how Do not run it. $path" }
    if (($v.Labels -join ' ') -match 'Mentions') { return "$($v.Labels -join ' + '), but we found no code that belongs to it, so this is NOT proof. $did$saw$how If you do not know why it would, check it on VirusTotal before running it. $path" }
    "$($v.Labels -join ' + '), not proof. $did$saw$how Less worrying if: $($v.Weaker) Check it on VirusTotal if you do not trust where it came from. $path"
}

# Nothing harmful found, but other antivirus apps will likely flag it: cheats, injectors and programs with hidden code
function Get-FalsePositive($v, $path) {
    if (-not $v -or $v.Labels.Count -or (-not $v.Packed -and -not $v.Normal.Count)) { return $null }
    if (-not $v.Normal.Count -and $path -notmatch '\.(exe|scr|com)$') { return $null }   # packed libraries are common and boring
    $why = if ($v.Normal.Count) { "it $($v.Normal[0]), like cheats do" } else { 'its code is hidden, like many executors do' }
    $gets = ($v.Notes -join ' ') -match 'downloads more'
    if ($v.Packed -or $v.TimedOut -or $gets) { return @{ Type = $(if ($v.Packed -or $v.TimedOut) { 'Likely false positive, part hidden' } else { 'Likely false positive, downloads more' }); Text = "NOT SURE. We found nothing harmful in it. Antivirus apps may flag it because $why, and that alone is a false positive. But $(if ($v.Packed -or $v.TimedOut) { 'we could only read part of it' } else { 'it downloads more files when it runs, and we cannot check those yet' }), so look it up on VirusTotal once before you trust it." } }
    @{ Type = 'False positive (cheat or mod)'; Text = "LIKELY SAFE TO USE. We looked inside all of it and found no password theft, key logging, mining or trojan code. Antivirus apps may still flag it because $why. That is a false positive." }
}
function Inspect-File($path) {
    $key = $path.ToLower()
    if ($analyzed.ContainsKey($key)) { return $analyzed[$key] }
    $v = $null
    $size = 0; try { $size = (Get-Item -LiteralPath $path -Force -ErrorAction Stop).Length } catch { }
    if ($size -gt $maxRead -and -not $ready.ContainsKey($key)) { $script:bigSkipped++; $bigPaths[$key] = $true; $analyzed[$key] = $null; return $null }
    if ($ready.ContainsKey($key) -and $ready[$key].Empty) { $analyzed[$key] = $null; return $null }
    if (-not (Test-Self $path)) { $v = Get-Verdict $path }
    elseif (-not (Test-Running $path) -and (Test-OwnName $path)) { if (-not (Test-Identical $path)) { Add-Result 'CHECK' ([IO.Path]::GetFileName($path)) "NOT THE COPY YOU ARE USING. It has this app's name and code, so it is an older version or a fake. Delete it, or check it on the official download page first. It is at: $path" $path 'Another copy of this app' } }
    # A verified publisher clears a file. This slow check only runs when something looked suspicious.
    $v = Use-Signature $v $path
    if ($v -and $v.Labels.Count -and (Test-Identical $path)) { $v = $null }
    if ($v -and ($v.Labels.Count -or $v.Packed -or $v.Normal.Count) -and (Test-Allowed $path $v)) { $v = $null }
    if ($v -and $v.Labels.Count) { Add-Detection $path $v }
    $analyzed[$key] = $v
    if ($v -and $v.Labels.Count) {
        if ($v.Level -eq 'WARNING') { $flagged[$key] = $true }
        foreach ($h in $v.Hooks) { $sync.Hooks += @("$h|$path") }
        $meaning = Get-Meaning $v $path
        if ($v.Appeared -ge (Get-Date).AddDays(-14)) { $meaning = "NEW: it appeared on this PC on $($v.Appeared.ToString('MMM d')). " + $meaning }
        $kind = ($v.Labels -join ' + '); if (($v.Evidence -join ' ') -match 'Roblox') { $kind += ' (Roblox)' }
        Add-Result $v.Level ([IO.Path]::GetFileName($path)) $meaning $path $kind $v.Verdict
    } elseif ($v) {
        if ($v.Packed -and (Test-InExcluded $path)) { $script:packedExcluded++; $script:packedList += $path }
        $fp = Get-FalsePositive $v $path; if ($fp) { Add-Result 'INFO' ([IO.Path]::GetFileName($path)) "$($fp.Text) It is at: $path" $path $fp.Type $(if ($fp.Text -like 'NOT SURE*') { 'Unknown' } else { 'Clean' }) }
    }
    $v
}

function Add-Candidate($file, $hidden) {
    $path = $file.FullName
    if ($file.Name -match '\.(pdf|jpg|jpeg|png|txt|docx?|mp3|mp4)\.(exe|scr|bat|cmd|vbs|js)$') {
        Add-Result 'CHECK' $file.Name "A program pretending to be a normal file, a trick used to spread malware. Do not open it unless you know why it is named like that. $path" $path 'Disguised program'
        return
    }
    if ($path -match '\\node_modules\\') { return }
    $ticks = $(if ($file.CreationTime -gt $file.LastWriteTime) { $file.CreationTime } else { $file.LastWriteTime }).Ticks
    $special = $hidden -or (Test-InExcluded $path)
    if ($file.Extension -eq '.dll' -and -not $special) { $fileLog[$path] = "Sd|$ticks"; return }
    if ($file.Extension -match '^\.(bat|cmd|vbs|js|ps1|hta|py|pyw)$' -and -not ($special -or $path -match '\\(Downloads|Desktop|Temp|Startup)\\')) { $fileLog[$path] = "Ss|$ticks"; return }
    if ($analyzed.ContainsKey($path.ToLower())) { return }
    $when = if ($file.CreationTime -gt $file.LastWriteTime) { $file.CreationTime } else { $file.LastWriteTime }
    if ($scanType -ne 'FullScan' -and -not $special -and $when -lt $quickCutoff) {
        $risky = $path -match '\\(Downloads|Desktop|Temp|Startup|Public)\\' -or $path -match '\\AppData\\(Roaming|Local|LocalLow)\\[^\\]+(\\[^\\]+)?$' -or $path -match '\\ProgramData\\[^\\]+(\\[^\\]+)?$'
        if (-not $risky) { $fileLog[$path] = "So|$ticks"; return }
    }
    [void]$candidates.Add([pscustomobject]@{ Path = $path; When = $when })
}

function Search-Files {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $roots = if ($scanType -eq 'FullScan') { @($env:USERPROFILE, $env:ProgramData, $env:PUBLIC, "$env:SystemRoot\Temp") }
             else { @($env:APPDATA, $env:LOCALAPPDATA, "$env:USERPROFILE\Downloads", $desktop, $env:ProgramData, $env:PUBLIC, "$env:SystemRoot\Temp") }
    $roots = @($roots + $script:excluded | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) } | Select-Object -Unique | Sort-Object Length)
    $final = @()
    $roots = @($roots | Where-Object { -not $ignored.Contains($_.TrimEnd('\').ToLower()) })
    foreach ($r in $roots) {
        $inside = $final | Where-Object { $r.StartsWith($_.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) }
        if (-not $inside) { $final += $r }
    }
    $count = 0; $denied = 0
    $programs = New-Object Regex('^\.(exe|scr|com|dll|bat|cmd|vbs|js|ps1|hta|jar|msi|py|pyw)$', 'IgnoreCase')
    if ($fast) {
        $job = [Xaded.Scan]::Walk([string[]]$final, [string[]]@($ignored), (Get-TimeLeft 85), [Math]::Min(4, $cores))
        try { while (-not $job.Finished) { Step (36 + [Math]::Min(12, $job.Done / 20000)) "Finding programs and scripts: $($job.Current)  ($($job.Done) items)"; Start-Sleep -Milliseconds 90 } } finally { $job.Cancel = $true }
        $denied = $job.Denied; $script:ignoredHit += $job.Ignored; if ($job.OutOfTime) { $script:walkCut = $true }
        $f = $null; while ($job.Files.TryDequeue([ref]$f)) { try { Add-Candidate $f.File $f.Hidden } catch { if ($sync.Cancel) { throw }; $script:skippedFiles++; Write-ScanLog "file $($f.File.FullName)" $_ } }
        $final = @()
    }
    for ($i = 0; $i -lt $final.Count; $i++) {
        $root = $final[$i]
        $percent = 36 + 14 * $i / [Math]::Max(1, $final.Count)
        Step $percent "Finding programs and scripts: $root"
        $stack = New-Object Collections.Stack
        $stack.Push(@((New-Object IO.DirectoryInfo($root)), $false))
        while ($stack.Count) {
            $entry = $stack.Pop(); $dir = $entry[0]; $inHidden = $entry[1]
            try {
                foreach ($it in $dir.EnumerateFileSystemInfos()) {
                    if ((++$count % 2000) -eq 0) { Step $percent "Finding programs and scripts: $($dir.Name)  ($count items)" }
                    $attr = $it.Attributes
                    $isHidden = ($attr -band [IO.FileAttributes]::Hidden) -ne 0
                    if ($it -is [IO.DirectoryInfo]) {
                        if (($attr -band [IO.FileAttributes]::ReparsePoint) -or $it.Name -eq 'node_modules' -or $it.Name -eq '.git') { continue }
                        if ($ignored.Count -and $ignored.Contains($it.FullName.TrimEnd('\').ToLower())) { $script:ignoredHit++; continue }
                        $stack.Push(@($it, ($inHidden -or ($isHidden -and $it.Name -notin 'AppData', 'ProgramData'))))
                    } elseif ($programs.IsMatch($it.Extension)) {
                        try { Add-Candidate $it ($inHidden -or $isHidden) } catch { if ($sync.Cancel) { throw }; $script:skippedFiles++; Write-ScanLog "file $($it.FullName)" $_ }
                    }
                }
            } catch {
                if ($sync.Cancel) { throw }
                $denied++
            }
        }
    }
    $cutoff = (Get-Date).AddDays(-14)
    $recent = @($candidates | Where-Object { $_.When -ge $cutoff } | Sort-Object When -Descending)
    $older = @($candidates | Where-Object { $_.When -lt $cutoff })
    Read-Ahead @($recent | ForEach-Object { $_.Path }) 50 65 'Looking inside new files first' 125
    Read-Ahead @($older | Sort-Object When -Descending | ForEach-Object { $_.Path }) 65 84 'Looking inside older files' 125
    if ($fast) {   # a Quick Check stops on time and says so, instead of dragging on
        $script:newLeftOver += @($recent | Where-Object { -not $ready.ContainsKey($_.Path.ToLower()) -and -not $analyzed.ContainsKey($_.Path.ToLower()) }).Count
        $script:leftOver = @($older | Where-Object { -not $ready.ContainsKey($_.Path.ToLower()) -and -not $analyzed.ContainsKey($_.Path.ToLower()) }).Count
        $unread = @($candidates | Where-Object { $x = $ready[$_.Path.ToLower()]; $x -and $x.Why })
        $script:bigSkipped += @($unread | Where-Object { $ready[$_.Path.ToLower()].Why -eq 'big' }).Count; $script:lockedCount = @($unread | Where-Object { $ready[$_.Path.ToLower()].Why -eq 'locked' }).Count
        $keep = { $ready.ContainsKey($_.Path.ToLower()) -and -not $ready[$_.Path.ToLower()].Empty }
        $recent = @($recent | Where-Object $keep); $older = @($older | Where-Object $keep)
    }
    for ($i = 0; $i -lt $recent.Count; $i++) {
        Step (50 + 15 * $i / [Math]::Max(1, $recent.Count)) "Looking inside new files first ($($i + 1) of $($recent.Count)): $([IO.Path]::GetFileName($recent[$i].Path))"
        try { [void](Inspect-File $recent[$i].Path) } catch { if ($sync.Cancel) { throw }; $script:skippedFiles++; Write-ScanLog "file $($recent[$i].Path)" $_ }
    }
    for ($i = 0; $i -lt $older.Count; $i++) {
        Step (65 + 20 * $i / [Math]::Max(1, $older.Count)) "Looking inside older files ($($i + 1) of $($older.Count)): $([IO.Path]::GetFileName($older[$i].Path))"
        try { [void](Inspect-File $older[$i].Path) } catch { if ($sync.Cancel) { throw }; $script:skippedFiles++; Write-ScanLog "file $($older[$i].Path)" $_ }
    }
    if ($script:bigSkipped -or $script:slowSkipped) { Add-Result 'INFO' 'Some very large files were skipped' "$($script:bigSkipped + $script:slowSkipped) program(s) were too big or too slow to look inside, usually games or installers. You can still drop one on Check a file to look at it." $null }
    if ($script:lockedCount) { Add-Result 'INFO' 'Some files could not be opened' "$($script:lockedCount) program(s) were in use or protected, so we could not look inside. Search their name after the scan to see which." $null }
    if ($script:newLeftOver -or $script:leftOver -or $script:walkCut) { Add-Result 'INFO' 'Quick Check stopped at its time limit' "$($script:newLeftOver + $script:leftOver) file(s) were left out$(if ($script:walkCut) { ', and some folders were not opened' }), newest files were checked first. Run a Full Check to look at everything." $null 'Time limit' }
    if ($script:newLeftOver -or $script:walkCut) { [void]$failed.Add('all new files (out of time)') }
    if ($script:skippedFiles) { Add-Result 'INFO' 'Some files could not be checked'  "$($script:skippedFiles) file(s) or folder(s) caused a problem and were skipped. Details are in $logFile" $null }
    if ($script:ignoredHit) { Add-Result 'INFO' 'Skipped folders you chose' "$($script:ignoredHit) folder(s) were skipped because you added them to Folders to skip in Settings." $null }
    if ($denied) { Add-Result 'INFO' 'Some folders were not searched' "$denied folders could not be read (usually protected system folders)." $null }
}

function Test-StartItem($name, $command) {
    $id = ([Environment]::ExpandEnvironmentVariables([string]$command)).Trim().ToLower()
    if (-not $id -or $startSeen[$id]) { return }
    $startSeen[$id] = $true
    $exe = Get-ExePath $command
    if ($exe) { $startPaths[$exe.ToLower()] = $name }
    if ($command -match 'powershell[^\r\n]*\s-(e|ec|enc|encodedcommand)\s|mshta(\.exe)?\s+(http|vbscript|javascript)|(wscript|cscript)(\.exe)?\s.*\\(AppData|Temp)\\') {
        Add-Result 'CHECK' $name "Runs a hidden or encoded script when Windows starts, a trick malware uses to stay on a PC. $command" $exe 'Hidden startup script'
    }
}

function Test-Startup {
    Step 3 'Checking startup programs...'
    foreach ($key in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce',
                     'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce',
                     'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
        $item = Get-Item -Path $key -ErrorAction SilentlyContinue
        if ($item) { foreach ($n in $item.GetValueNames()) { Test-StartItem $n ([string]$item.GetValue($n)) } }
    }
    Invoke-Check 'startup list' { Get-CimInstance Win32_StartupCommand -ErrorAction Stop | ForEach-Object { Test-StartItem $_.Name $_.Command } }
    Step 7 'Checking scheduled tasks...'
    Invoke-Check 'scheduled tasks' { Get-ScheduledTask -ErrorAction Stop | ForEach-Object { foreach ($a in $_.Actions) { Test-StartItem $_.TaskName "$($a.Execute) $($a.Arguments)" } } }
    Step 11 'Checking services...'
    Invoke-Check 'services' { Get-CimInstance Win32_Service -ErrorAction Stop | ForEach-Object { Test-StartItem $_.Name $_.PathName } }
    Step 15 'Checking deeper hiding spots...'
    Invoke-Check 'hidden WMI triggers' {
        Get-CimInstance -Namespace root\subscription -ClassName CommandLineEventConsumer -ErrorAction Stop |
            ForEach-Object { Add-Result 'CHECK' $_.Name "A hidden Windows trigger runs this command: $($_.CommandLineTemplate)" $null 'Hidden trigger' }
    }
    $logon = Get-ItemProperty 'HKLM:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon' -ErrorAction SilentlyContinue
    if ($logon.Shell -and $logon.Shell.Trim() -ne 'explorer.exe') { Add-Result 'CHECK' 'Login shell was changed' "Windows opens this when you log in: $($logon.Shell). Some custom desktops do this. If you did not set it up, look up the program." $null 'Login change' }
    if ($logon.Userinit -and $logon.Userinit.Trim() -notmatch '^[^,]*\\userinit\.exe,?$') { Add-Result 'CHECK' 'Login startup was changed' "Windows also runs this when you log in: $($logon.Userinit). If you do not know it, look up the program." $null 'Login change' }
    Get-ChildItem 'HKLM:\Software\Microsoft\Windows NT\CurrentVersion\Image File Execution Options' -ErrorAction SilentlyContinue | ForEach-Object {
        $debugger = $_.GetValue('Debugger')
        if ($debugger) { Add-Result 'CHECK' $_.PSChildName "Another program is set to launch instead of this one: $debugger" $null 'Launch hijack' }
    }
    $hosts = @(Get-Content "$env:SystemRoot\System32\drivers\etc\hosts" -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\s*[^#\s]' })
    $blocking = @($hosts | Where-Object { $_ -match '(microsoft|windowsupdate|defender|malwarebytes|virustotal|avast|avg\.com|kaspersky|bitdefender|eset|norton|mcafee|sophos|avira)' })
    foreach ($line in $blocking) { Add-Result 'WARNING' 'Security website blocked' "The hosts file stops this PC reaching a security website, which malware does so you cannot get help or updates. Line: $line" $null 'Blocks security sites' }
    if ($hosts.Count -gt $blocking.Count) { Add-Result 'INFO' 'Custom website redirects' "$($hosts.Count - $blocking.Count) custom lines in the hosts file. Games, cheats and ad blockers often add these." $null }
    if ($isAdmin) { $script:excluded = @((Get-MpPreference -ErrorAction SilentlyContinue).ExclusionPath | Where-Object { $_ }) }
}

function Test-Activity {
    Step 17 'Checking running programs...'
    $procs = @(Get-Process -ErrorAction SilentlyContinue)
    foreach ($p in $procs) { if ($p.Path) { $runningPaths[$p.Path.ToLower()] = $p.Path } }
    $procs | Where-Object { $_.ProcessName -match '^(anydesk|teamviewer|rustdesk|screenconnect.*|ultraviewer|tvnserver|winvnc|vncserver|xmrig|nbminer|lolminer|t-rex|phoenixminer|gminer)$' } | ForEach-Object {
        $miner = $_.ProcessName -match 'xmrig|nbminer|lolminer|t-rex|phoenixminer|gminer'
        $text = if ($miner) { 'A crypto miner is running. If you did not install it, disconnect the internet and get help.' } else { 'A remote control app is running. Fine if you installed it. If not, someone may be able to control this PC.' }
        Add-Result 'CHECK' $_.ProcessName $text $_.Path $(if ($miner) { 'Mining software' } else { 'Remote access tool' })
    }
    $before = @{}; $watch = [Diagnostics.Stopwatch]::StartNew()
    foreach ($p in $procs) { $before[$p.Id] = $p.CPU }
    $ticks = if ($quick) { 14 } else { 40 }
    for ($i = 1; $i -le $ticks; $i++) { Step (18 + 5 * $i / $ticks) 'Watching processor use for a few seconds...'; Start-Sleep -Milliseconds 250 }
    Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Id -ne $PID -and $before.ContainsKey($_.Id) } | ForEach-Object {
        $pct = ($_.CPU - $before[$_.Id]) / $watch.Elapsed.TotalSeconds / [Environment]::ProcessorCount * 100
        if ($pct -ge 25) { $heavy[$_.Path.ToLower()] = [int]$pct }
    }
    Step 24 'Checking internet connections...'
    Get-NetTCPConnection -ErrorAction Stop | Where-Object {
        ($_.State -eq 'Established' -and $_.RemoteAddress -notmatch '^(127\.|::1$)') -or ($_.State -eq 'Listen' -and $_.LocalAddress -notmatch '^(127\.|::1$)')
    } | ForEach-Object {
        $listening = $_.State -eq 'Listen'
        $proc = Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue
        if ($proc.Path) { $netPaths[$proc.Path.ToLower()] = $true }
        [void]$conns.Add([pscustomobject]@{ Name = $proc.ProcessName; Path = $proc.Path; Port = $(if ($listening) { $_.LocalPort } else { $_.RemotePort }); Listening = $listening })
    }
}

function Test-Behavior {
    Step 26 'Looking inside running programs first...'
    $paths = @(@($runningPaths.Keys) + @($netPaths.Keys) + @($heavy.Keys) + @($startPaths.Keys) | Select-Object -Unique)
    Read-Ahead @($paths | ForEach-Object { if ($runningPaths[$_]) { $runningPaths[$_] } else { $_ } } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }) 26 34 'Looking inside running and startup programs' 55
    $n = 0
    foreach ($key in $paths) {
        if ($quick -and $fast -and $runningPaths[$key] -and -not $ready.ContainsKey($key) -and -not $analyzed.ContainsKey($key)) { $script:newLeftOver++; continue }
        if ((++$n % 10) -eq 0) { Step (26 + 9 * $n / [Math]::Max(1, $paths.Count)) "Looking inside running and startup programs ($n of $($paths.Count))..." }
        $path = if ($runningPaths[$key]) { $runningPaths[$key] } else { $key }
        if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Test-Self $path)) { continue }
        [void](Inspect-File $path)
        if ($flagged[$key]) { continue }
        $suspectRat = $startPaths[$key] -and $netPaths[$key]
        $suspectMiner = $heavy[$key] -and ($startPaths[$key] -or $path -match '\\(AppData|Temp|ProgramData)\\')
        if (-not ($suspectRat -or $suspectMiner) -or -not (Test-NotSigned $path)) { continue }
        $leaf = [IO.Path]::GetFileName($path)
        if ($suspectRat) {
            Add-Result 'INFO' $leaf "Starts with Windows and goes online, and has no verified publisher. Many small apps do. We looked inside and found nothing harmful, so this is only good to know. $path" $path 'Unverified app online'
        } else {
            Add-Result 'INFO' $leaf "Used about $($heavy[$key])% of your processor while we looked. Games and updates do that too. We looked inside and found nothing harmful. $path" $path 'Busy app'
        }
    }
}

function Report-Connections {
    Step 89 'Explaining connections...'
    $seen = @{}
    $ratPorts = 4444, 1337, 31337, 5552, 6606, 7707, 8808, 1604, 4782, 2404
    $minerPorts = 3333, 14433, 14444, 45700, 10128, 20128
    foreach ($c in $conns) {
        $key = "$($c.Path)|$($c.Name)|$($c.Port)|$($c.Listening)"
        if ($seen[$key]) { continue }
        $seen[$key] = $true
        $doing = if ($c.Listening) { "Waiting for connections on port $($c.Port)." } else { "Connected using port $($c.Port)." }
        $what = "Connection: $($c.Name) (port $($c.Port))"
        if ($quick -and $scanTime.Elapsed.TotalSeconds -gt 145 -and $c.Path -and -not $sigCache.ContainsKey($c.Path) -and -not $flagged[$c.Path.ToLower()]) { Add-Result 'INFO' $what "$doing Skipped the publisher check to keep this quick." $c.Path; continue }
        $unverified = Test-NotSigned $c.Path
        if ($c.Path -and $flagged[$c.Path.ToLower()]) { Add-Result 'WARNING' $what "$doing This program has harmful signs inside it (see its red row). Disconnect the internet if you can." $c.Path 'Flagged program online'; continue }
        if ($unverified -and $c.Port -in $ratPorts) { $more = $startPaths[([string]$c.Path).ToLower()] -and $c.Path -match '\\(Temp|AppData|ProgramData)\\'; Add-Result $(if ($more) { 'CHECK' } else { 'INFO' }) $what "$doing Some RATs use this port, but so do games and developer tools.$(if ($more) { ' This one also starts with Windows from a hidden folder, so look it up.' })" $c.Path $(if ($more) { 'Possible RAT' } else { 'Unusual port' }); continue }
        if ($unverified -and $c.Port -in $minerPorts) { $more = [bool]$heavy[([string]$c.Path).ToLower()]; Add-Result $(if ($more) { 'CHECK' } else { 'INFO' }) $what "$doing Miners often use this port, but other programs do too.$(if ($more) { ' This one also works your processor hard, so look it up.' })" $c.Path $(if ($more) { 'Possible miner' } else { 'Unusual port' }); continue }
        if ($c.Listening -and $c.Port -in 3389, 5900, 5938) { Add-Result 'CHECK' $what "$doing Remote control is switched on. Fine only if you set that up." $c.Path 'Remote access'; continue }
        if ($unverified) { Add-Result 'INFO' $what "$doing No verified publisher, but nothing harmful was found inside it." $c.Path; continue }
        if (-not $c.Path) {
            $note = if ($isAdmin) { 'A protected program Windows does not let apps inspect. Normal for Windows and antivirus services.' } else { 'Could not check the program. Run as administrator to see more.' }
            Add-Result 'INFO' $what "$doing $note" $null; continue
        }
        Add-Result 'OK' $what "$doing The program has a verified publisher." $c.Path
    }
}

# Looks at Windows Firewall: is it on, and did something harmful give itself a way through?
function Test-Firewall {
    Step 90 'Checking the firewall...'
    $base = 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy'
    $other = @(); try { $other = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName FirewallProduct -ErrorAction Stop | ForEach-Object { $_.displayName }) } catch { }
    $off = @(foreach ($x in @('StandardProfile', 'home and private networks'), @('PublicProfile', 'public Wi-Fi')) {
        $value = $null; foreach ($root in $base, 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsFirewall') { $e = (Get-ItemProperty "$root\$($x[0])" -ErrorAction SilentlyContinue).EnableFirewall; if ($null -ne $e) { $value = $e } }
        if ($null -ne $value -and [int]$value -eq 0) { $x[1] }
    })
    if ($off.Count -and $other.Count) { Add-Result 'INFO' 'Windows Firewall' "Windows Firewall is off because $($other[0]) handles it instead. That is normal." $null 'Firewall' }
    elseif ($off.Count) { Add-Result 'CHECK' 'Windows Firewall is off' "It is off for $($off -join ' and '). This does not mean you have a virus, but turn it on in Windows Security > Firewall & network protection." $null 'Firewall off' }
    $list = @(); $read = $false
    foreach ($root in "$base\FirewallRules", 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsFirewall\FirewallRules') {
        $key = Get-Item $root -ErrorAction SilentlyContinue; if (-not $key) { continue }; $read = $true
        foreach ($n in $key.GetValueNames()) { $list += [string]$key.GetValue($n) }
    }
    if (-not $read) { throw 'Windows did not let us read the firewall rules' }
    $apps = @{}; $count = 0; $bad = 0; $open = @(); $blocked = @{}
    foreach ($line in $list) {
        if ($line -notmatch '\|Active=TRUE\|') { continue }; $count++
        $rule = @{}; foreach ($part in $line -split '\|') { $eq = $part.IndexOf('='); if ($eq -gt 0) { $rule[$part.Substring(0, $eq)] = $part.Substring($eq + 1) } }
        $app = if ($rule.App) { [Environment]::ExpandEnvironmentVariables($rule.App) } else { '' }
        if ($rule.Action -eq 'Block' -and $rule.Dir -eq 'Out' -and $app -match '\\(MsMpEng|MpCmdRun|MsSense|SecurityHealth\w*|mbam\w*|avp|AvastSvc|AVGSvc|ekrn|bdservicehost|MsMpEngCP|NisSrv)\.exe$') { $blocked[$app.ToLower()] = $app }
        elseif ($rule.Action -eq 'Allow' -and $rule.Dir -eq 'In') {
            if ($app -match '^[A-Za-z]:\\' -and $app -notmatch '^[A-Za-z]:\\Windows\\(System32|SysWOW64)\\') { $apps[$app.ToLower()] = $app }
            elseif (-not $app -and -not $rule.Svc -and -not $rule.LPort -and -not $rule.Protocol -and -not $rule.EmbedCtxt -and -not $rule.PFN -and -not $rule.AppPkgId -and -not $rule.LUAuth -and -not $rule.RA4 -and -not $rule.RA6) { $open += [string]$rule.Name }
        }
    }
    foreach ($app in $blocked.Values) { $bad++; Add-Result 'WARNING' 'Firewall blocks your antivirus' "A firewall rule stops $([IO.Path]::GetFileName($app)) from going online, so it cannot get updates. Malware does this. Delete the rule in Windows Defender Firewall > Advanced settings > Outbound Rules. $app" $app 'Antivirus blocked' }
    # look inside every program that was let in
    $seen = 0; $personal = 0; $gone = 0; $late = (Get-Date).AddSeconds($(if ($scanType -eq 'QuickScan') { 12 } else { 120 })); $left = 0
    foreach ($app in $apps.Values) {
        if ($sync.Cancel) { throw 'Stopped' }
        if (-not (Test-Path -LiteralPath $app -PathType Leaf)) { $gone++; continue }
        if ((Get-Date) -gt $late) { $left++; continue }
        $seen++; if ($app -match '\\(AppData|Downloads|Desktop|Temp|Public|ProgramData)\\') { $personal++ }
        [void](Inspect-File $app)
        if ($flagged.ContainsKey($app.ToLower())) { $bad++; Add-Result 'WARNING' "$([IO.Path]::GetFileName($app)) is let through the firewall" "This program has harmful signs (see its own row) AND strangers can connect to it. Remove it, then delete its rule in Windows Defender Firewall > Advanced settings > Inbound Rules. $app" $app 'Harmful program let in' }
    }
    if ($open.Count) { Add-Result 'CHECK' 'Firewall rule that lets everything in' "This rule opens every port to every program: $(@($open | Select-Object -First 3) -join ', '). It is a setting, not a virus. If you did not make it, delete it in Windows Defender Firewall > Advanced settings > Inbound Rules." $null 'Firewall rule' }
    $more = "$(if ($personal) { " $personal of them run from your own folders, which is normal for games, Discord and cheats." })$(if ($gone) { " $gone old rule(s) are for programs that are gone, which is harmless." })$(if ($left) { " $left program(s) were left for the Full Check." })"
    if (-not $bad) { Add-Result $(if ($off.Count -or $open.Count -or $left) { 'INFO' } else { 'OK' }) 'Firewall rules' "We read $count active rules and looked inside the $seen program(s) that are let in. None had harmful signs.$more" $null 'Firewall' }
}
function Report-Exclusions {
    foreach ($e in $script:excluded) {
        $prefix = $e.TrimEnd('\').ToLower() + '\'
        $hits = @($flagged.Keys | Where-Object { $_.StartsWith($prefix) -or $_ -eq $e.ToLower() }).Count
        if ($hits) { Add-Result 'WARNING' $e "Windows Defender skips this folder, and $hits file(s) inside have harmful signs (see the red rows). Remove the exclusion in Windows Security > Virus & threat protection > Exclusions." $e 'Antivirus ignored' }
        else {
            $dark = @($script:packedList | Where-Object { $_.ToLower().StartsWith($prefix) } | ForEach-Object { [IO.Path]::GetFileName($_) }); $what = if ($dark.Count) { "We found nothing harmful in what we could read, but $(@($dark | Select-Object -First 3) -join ', ')$(if ($dark.Count -gt 3) { " and $($dark.Count - 3) more" }) hide$(if ($dark.Count -eq 1) { 's its' } else { ' their' }) code, so nothing on this PC has fully checked $(if ($dark.Count -eq 1) { 'it' } else { 'them' })." } else { 'We looked inside and found nothing harmful.' }
            Add-Result 'INFO' $e "Windows Defender skips this folder. $what Remove the exclusion if you no longer need it." $e 'Antivirus ignored'
        }
    }
    if ($script:packedExcluded) {
        Add-Result 'INFO' "$($script:packedExcluded) packed program(s) in ignored folders" 'These are packed or encrypted, so we could not see inside them. Cheats often do this, but so does malware, so a clean result for these is weaker.' $null 'Could not look inside'
    }
}

function Get-ExtensionName($m, $folder) {
    $name = [string]$m.name
    if ($name -notmatch '^__MSG_(.+)__$') { return $name }
    $key = $Matches[1]
    foreach ($loc in @($m.default_locale, 'en', 'en_US') | Where-Object { $_ }) {
        $file = Join-Path $folder "_locales\$loc\messages.json"
        if (-not (Test-Path -LiteralPath $file)) { continue }
        try { $msgs = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json } catch { continue }
        $prop = $msgs.PSObject.Properties | Where-Object { $_.Name -ieq $key } | Select-Object -First 1
        if ($prop) { return [string]$prop.Value.message }
    }
    'Unnamed extension'
}

function Test-Extensions {
    Step 91 'Checking browser extensions...'
    $browsers = @(@('Chrome', "$env:LOCALAPPDATA\Google\Chrome\User Data"), @('Edge', "$env:LOCALAPPDATA\Microsoft\Edge\User Data"),
                  @('Brave', "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data"), @('Opera GX', "$env:APPDATA\Opera Software\Opera GX Stable"),
                  @('Opera', "$env:APPDATA\Opera Software\Opera Stable"))
    $seen = @{}
    foreach ($b in $browsers) {
        $dirs = if ($b[0] -like 'Opera*') { @(Join-Path $b[1] 'Extensions') }
                else { @(Get-ChildItem -LiteralPath $b[1] -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' } | ForEach-Object { Join-Path $_.FullName 'Extensions' }) }
        foreach ($dir in $dirs) {
            foreach ($ext in @(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[a-p]{32}$' })) {
                if ($seen["$($b[0])|$($ext.Name)"]) { continue }
                $seen["$($b[0])|$($ext.Name)"] = $true
                $version = Get-ChildItem -LiteralPath $ext.FullName -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                if (-not $version) { continue }
                try { $m = Get-Content -LiteralPath (Join-Path $version.FullName 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json } catch { continue }
                $name = Get-ExtensionName $m $version.FullName
                $perms = @($m.permissions) + @($m.host_permissions) + @($m.content_scripts | ForEach-Object { $_.matches }) | Where-Object { $_ -is [string] }
                $allSites = @($perms | Where-Object { $_ -match '^(<all_urls>|\*://\*/\*?|https?://\*/\*?)$' }).Count -gt 0
                $notes = @(); $risk = 0
                if ($allSites) { $notes += 'can read and change every website you visit'; $risk += 2 }
                if ($perms -contains 'cookies') { $notes += 'can read your login cookies'; $risk += 2 }
                if ($perms -contains 'debugger') { $notes += 'can take full control of web pages'; $risk += 3 }
                if ($perms -contains 'nativeMessaging') { $notes += 'can talk to programs on your PC'; $risk += 2 }
                if ($perms -contains 'proxy') { $notes += 'can reroute your internet traffic'; $risk += 3 }
                if ($perms -match '^(webRequest|webRequestBlocking|declarativeNetRequest)$') { $notes += 'can watch or change web traffic'; $risk += 1 }
                if ($perms -contains 'clipboardRead') { $notes += 'can read your clipboard'; $risk += 1 }
                if ($perms -contains 'management') { $notes += 'can turn your other extensions on or off'; $risk += 1 }
                if ($perms -match '^(history|tabs)$') { $notes += 'can see your browsing' }
                if (-not ([string]$m.update_url -match 'google\.com|microsoft\.com|opera\.com|brave\.com')) { $notes += 'was not installed from an official store'; $risk += 2 }
                $level = if ($risk -ge 5 -or (($perms -contains 'cookies') -and $allSites)) { 'High risk' } elseif ($risk -ge 2) { 'Medium risk' } else { 'Low risk' }
                $what = "$($b[0]): $name (v$($m.version))"
                $text = if ($notes) { "It $(@($notes | Select-Object -Unique) -join ', ')." } else { 'It has only basic permissions.' }
                if ($level -ne 'Low risk') { $text += ' Remove it if you do not use it or do not remember adding it.' }
                Add-Result 'EXT' $what $text $version.FullName $level
                $onRoblox = @($perms | Where-Object { $_ -match 'roblox\.com' }).Count -gt 0
                if (($perms -contains 'cookies') -and ($allSites -or $onRoblox)) {
                    Add-Result 'CHECK' $what "This extension can read your Roblox login cookie (.ROBLOSECURITY). Anyone with that cookie can log in as you without your password. Remove it unless you fully trust it." $version.FullName 'Roblox risk'
                } elseif ($onRoblox -and -not ([string]$m.update_url -match 'google\.com|microsoft\.com|opera\.com|brave\.com')) {
                    Add-Result 'CHECK' $what "This extension runs on Roblox pages and was not installed from an official store. Trading and value extensions like this are a common way accounts get stolen." $version.FullName 'Roblox risk'
                }
            }
        }
    }
}

# Roblox safety: sums up everything that could go after a Roblox login
function Test-Roblox {
    Step 97 'Checking Roblox safety...'
    try {
        Get-CimInstance Win32_Process -ErrorAction Stop | Where-Object { $_.CommandLine -match 'ROBLOSECURITY' } | ForEach-Object {
            Add-Result 'CHECK' $_.Name "This running program was started with your Roblox login cookie. Account managers do this, and so do stealers. If you did not start one, close it and change your Roblox password. $($_.ExecutablePath)" $_.ExecutablePath 'Roblox risk'
        }
    } catch { }
    $risks = @($results | Where-Object { $_.Level -in 'WARNING', 'CHECK' -and ($_.Type -match 'Roblox' -or $_.Meaning -match 'Roblox') })
    if ($risks.Count) { Add-Result 'INFO' 'Roblox safety' "$($risks.Count) thing(s) could go after your Roblox login. See the Roblox filter. If you ran any of them, change your Roblox password and log out of all sessions in Roblox settings." $null 'Roblox safety' }
    else { Add-Result 'OK' 'Roblox safety' 'Nothing found going after your Roblox login: no stealer signs in programs, no extensions that can read your Roblox cookie, and no running programs touching it.' $null 'Roblox safety' }
}

function Invoke-Defender {
    $status = Get-MpComputerStatus -ErrorAction Stop
    if (-not $status.RealTimeProtectionEnabled) { Add-Result 'WARNING' 'Virus protection is turned off' 'Open Windows Security and turn on Real-time protection.' $null 'Protection off' }
    $started = Get-Date
    if ($scanType -eq 'FullScan' -and $options -and $options.DefenderScan) {
        $job = Start-MpScan -ScanType QuickScan -AsJob -ErrorAction Stop
        try {
            while ($job.State -eq 'Running') { Step 96 "Double-checking with Windows' built-in scanner ($([int]((Get-Date) - $started).TotalSeconds)s)"; Start-Sleep -Milliseconds 250 }
        } finally { if ($sync.Cancel) { Stop-Job $job -ErrorAction SilentlyContinue } }
        Receive-Job $job -ErrorAction Stop | Out-Null
    } else { Step 96 "Reading Windows' recent detections..." }
    Get-MpThreatDetection -ErrorAction Stop | Where-Object { $_.InitialDetectionTime -ge (Get-Date).AddDays(-30) -or $_.LastThreatStatusChangeTime -ge $started } | ForEach-Object {
        $seen = $_.InitialDetectionTime; $new = $seen -ge $started -or $_.LastThreatStatusChangeTime -ge $started
        if (-not $threatNames) { $threatNames = @{} }; if (-not $threatNames.ContainsKey([string]$_.ThreatID)) { $threatNames[[string]$_.ThreatID] = [string](Get-MpThreat -ThreatID $_.ThreatID -ErrorAction SilentlyContinue | Select-Object -First 1).ThreatName }; $threat = $threatNames[[string]$_.ThreatID]
        $kind = switch -Regex ($threat) {
            'Ransom' { 'File locker'; break }
            'CoinMiner|Miner' { 'Crypto miner'; break }
            'Keylog' { 'Keylogger'; break }
            '^Backdoor|RemoteAccess|\bRAT\b|AsyncRat|Quasar|Remcos|NjRat|DcRat|XWorm' { 'RAT / backdoor'; break }
            '^PWS|^TrojanSpy|Stealer|Spy' { 'Password stealer'; break }
            '^HackTool' { 'Hack tool / cheat'; break }
            '^(PUA|PUADlManager|Program|SoftwareBundler|BrowserModifier)' { 'Unwanted app'; break }
            '^Trojan' { 'Trojan'; break }
            default { 'Other threat' }
        }
        $generic = $threat -match '(!ml|!MTB|!pz|!rfn)$|Wacatac|Wacapew|Sabsik|Kepavll|Bearfoos|Casdet|Tiggre|Ulise|Leonem|Znyonm|Phonzy|Cinjo|Vigorf|Sdum'
        $soft = $kind -in 'Hack tool / cheat', 'Unwanted app'
        $serious = $kind -in 'File locker', 'Crypto miner', 'Keylogger', 'RAT / backdoor', 'Password stealer'
        if ($kind -eq 'RAT / backdoor' -and $threat -match '/(\w+)') { $kind = "$(($Matches[1]) -creplace 'Rat$', 'RAT') (RAT)" }   # name the trojan itself
        $named = if ($threat) { " Defender called it $threat." } else { '' }
        $why = if ($generic) { ' This is a generic or AI-based detection, which is often a false positive for cheats, cracks and unsigned tools.' }
               elseif ($soft) { ' Defender flags tools like this (cheats, cracks, keygens) as unwanted. They are not always harmful, but can come bundled with malware.' }
               else { '' }
        foreach ($res in $_.Resources) {
            $path = ($res -replace '^\w+:_', '' -split '->')[0]
            $isFile = $path -match '^[A-Za-z]:\\'
            if ($isFile -and (Test-OwnName $path)) {
                $name2 = [IO.Path]::GetFileName($path); $wary = "Defender is wary of new, unsigned apps that run PowerShell, and this one does."
                if (Test-Running $path) { Add-Result 'INFO' $name2 "SAFE TO USE. This is the app you are using right now.$named $wary" $null 'False positive (this app)'; continue }
                if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Add-Result 'INFO' $name2 "ALREADY GONE, LIKELY A FALSE ALARM. It has this app's name, so it was probably an older copy.$named $wary The copy you are using now is not affected." 'PAST' 'Past, false positive (older copy)'; continue }
                if (Test-Self $path) { Add-Result $(if (Test-Identical $path) { 'INFO' } else { 'CHECK' }) $name2 "NOT THE COPY YOU ARE USING. It has this app's name and code, so it is an older version or a fake.$named $wary Delete it, or check it on the official download page first." $path 'Another copy of this app'; continue }
            }
            $exists = $isFile -and (Test-Path -LiteralPath $path -PathType Leaf)
            $v = if ($exists) { Get-Verdict $path }
            $guess = ($generic -or $soft) -and -not ($v -and $v.Verdict -eq 'Malicious'); $maybeFalse = ($generic -or $soft) -and -not $serious -and -not ($v -and $v.Labels.Count); $shown = if ($isFile) { [IO.Path]::GetFileName($path) } else { $res -replace '^\w+:_', '' }; $on = if ($seen) { " on $($seen.ToString('MMMM d'))" } else { '' }
            if ($exists) {
                if ($maybeFalse) {
                    $full = $v -and -not $v.Packed -and -not $v.TimedOut -and ($v.Notes -join ' ') -notmatch 'downloads more|could not see|only be checked after'
                    if ($full -and $kind -ne 'Unwanted app') { Add-Result 'INFO' $shown "LIKELY SAFE TO USE. We looked inside all of it and found no password theft, key logging, mining or trojan code.$named That name is $(if ($generic) { 'a guess based on how a file looks, not a known virus' } else { 'used for cheats and cracks in general' }). Use it if you trust where you got it. It is at: $path" $path "Likely a false positive" 'Clean' }
                    else { Add-Result 'CHECK' $shown "NOT SURE. $(if ($kind -eq 'Unwanted app') { 'Defender says it adds things like ads or extra programs.' } elseif ($v) { 'We found nothing harmful in the parts we could read, but not all of it can be read.' } else { 'We could not look inside it.' })$named$why Look it up on VirusTotal before you use it. It is at: $path" $path "Possible false positive ($kind)" 'Unknown' }
                } elseif ($guess) {
                    Add-Result 'CHECK' $shown "Defender flagged this and it is still on this PC.$named That name is a guess, and we found $(if ($v -and $v.Labels.Count) { "some signs too ($($v.Labels -join ', '))" } else { 'nothing harmful ourselves' }), so it is not proven. Do not open it before you look it up on VirusTotal. It is at: $path" $path $(if ($v -and $v.Labels.Count) { $v.Labels -join ' + ' } else { "Possible $($kind.Substring(0, 1).ToLower() + $kind.Substring(1))" }) 'Suspicious'
                } else {
                    Add-Result 'WARNING' $shown "Defender flagged this and it is STILL on this PC.$named$(if ($v -and $v.Labels.Count) { " We found signs of it too: $($v.Labels -join ', ')." }) Do not open it. Remove it in Windows Security > Protection history. It is at: $path" $path $(if ($v -and $v.Labels.Count) { $v.Labels -join ' + ' } else { $kind }) 'Malicious'
                }
            } elseif ($new) {
                Add-Result $(if ($maybeFalse) { 'CHECK' } else { 'WARNING' }) $shown "Found during this check and handled by Defender.$named$why" $null $(if ($maybeFalse) { "Possible false positive ($kind)" } else { $kind })
            } elseif ($serious) {
                if ($res -match '^process:') { Add-Result 'WARNING' "Was running: $(if ($threat) { $threat } else { $kind })" "NOT ON YOUR PC ANYMORE. Defender stopped it$on, but it was already running, so it may have copied passwords.$named If you have not since then, change your passwords from your phone and sign out of Discord and Roblox everywhere." 'PAST' "Past: $kind, it ran" }
                else { Add-Result 'CHECK' $shown "NOT ON YOUR PC ANYMORE. Defender caught it$on.$named Nothing to do, unless you opened it back then. If you did, change your passwords from your phone. It was at: $path" 'PAST' "Past: $kind" }
            } else {
                Add-Result 'INFO' $shown $(if ($maybeFalse) { "ALREADY GONE, LIKELY A FALSE ALARM. Defender caught it$on.$named$why We cannot look inside it anymore, so if you download it again, drop it on Check a file before you open it." } else { "NOT ON YOUR PC ANYMORE. Defender caught it$on.$named$why Nothing to do." }) 'PAST' $(if ($maybeFalse) { "Past, possible false positive" } else { "Past: $kind" })
            }
        }
    }
}

# True when a zip has password-protected entries (read from the zip's own list of files)
function Test-ZipLocked($path) {
    $fs = [IO.File]::OpenRead($path)
    try {
        $size = [int][Math]::Min(66000, $fs.Length); $tail = New-Object byte[] $size; [void]$fs.Seek(-$size, 'End'); [void]$fs.Read($tail, 0, $size)
        for ($i = $size - 22; $i -ge 0; $i--) { if ($tail[$i] -eq 0x50 -and $tail[$i + 1] -eq 0x4B -and $tail[$i + 2] -eq 5 -and $tail[$i + 3] -eq 6) { break } }
        if ($i -lt 0) { return $false }
        $len = [BitConverter]::ToUInt32($tail, $i + 12); $at = [BitConverter]::ToUInt32($tail, $i + 16); if ($len -gt 20MB -or $at + $len -gt $fs.Length) { return $false }
        $dir = New-Object byte[] $len; [void]$fs.Seek($at, 'Begin'); [void]$fs.Read($dir, 0, $dir.Length); $p = 0
        while ($p + 46 -le $dir.Length -and [BitConverter]::ToUInt32($dir, $p) -eq 0x02014b50) {
            if ($dir[$p + 8] -band 1) { return $true }
            $p += 46 + [BitConverter]::ToUInt16($dir, $p + 28) + [BitConverter]::ToUInt16($dir, $p + 30) + [BitConverter]::ToUInt16($dir, $p + 32)
        }
    } catch { } finally { $fs.Dispose() }
    $false
}

# Adds what was found in one file of a zip, rar or 7z to the whole result
function Join-Inner($result, $v, $name) {
    if (-not $v) { return }
    $result.Notes += $v.Notes; $result.Normal += $v.Normal; $result.Parts += $v.Parts; $result.Signs = @(@($result.Signs) + @($v.Signs) | Select-Object -Unique); $result.Hooks += @($v.Hooks)
    $worse = @{ Clean = 0; Unknown = 1; Suspicious = 2; Malicious = 3 }; if (-not $result.Verdict -or $worse[$v.Verdict] -gt $worse[[string]$result.Verdict]) { foreach ($k in 'Verdict', 'Reason', 'Rules', 'Severity', 'Confidence', 'Stronger', 'Weaker') { $result[$k] = $v.$k } }
    if ($v.Labels.Count) { Add-Detection "$($result.Path)\$name" $v 'inside an archive'; $result.Labels += $v.Labels; $result.Evidence += $v.Evidence; $result.Proof += $v.Proof; if ($v.Level -eq 'WARNING' -or -not $result.Level) { $result.Level = $v.Level }; $result.Inner += "${name}: $($v.Labels -join ', ')" }
    elseif ($v.Packed) { $result.Packed = $true; $result.Inner += "${name}: packed, could not see inside" }
}
# .rar, .7z and friends, read with the unpacker built into Windows 10 and 11
function Read-Archive($path, $result) {
    $tool = if ($options.Tar) { $options.Tar } else { Join-Path $env:SystemRoot 'System32\tar.exe' }
    if (-not $fast -or -not (Test-Path -LiteralPath $tool)) { return }
    $names = @([Xaded.Scan]::ArchiveNames($tool, $path)); $err = [Xaded.Scan]::ArchiveError
    if (-not $names.Count) { if ($err -match 'encrypt|passphrase|password') { $result.Locked = $true }; return }
    $programs = @($names | Where-Object { $_ -match '\.(exe|scr|com|dll|bat|cmd|vbs|js|ps1|hta|jar|py|pyw|msi|zip)$' }); $late = (Get-Date).AddSeconds(90); $skipped = 0; $read = 0
    foreach ($name in $programs) {
        if ($sync.Cancel) { throw 'Stopped' }
        if ((Get-Date) -gt $late -or $result.Checked -ge 150) { $skipped++; continue }
        $leaf = ($name -split '[\\/]')[-1]; $result.Checked++; Step (55 + 40 * $result.Checked / $programs.Count) "Looking inside $leaf..."
        if ($leaf -match '\.(pdf|jpg|jpeg|png|txt|docx?|mp3|mp4)\.(exe|scr|bat|cmd|vbs|js)$') { $result.Disguised = $true; $result.Inner += "${name}: disguised program" }
        $bytes = [Xaded.Scan]::ArchiveFile($tool, $path, $name)
        if (-not $bytes.Length) { if ([Xaded.Scan]::ArchiveError -match 'encrypt|passphrase|password') { $result.Locked = $true; return }; $result.Inner += "${name}: could not be opened"; $skipped++; continue }
        $read++; Join-Inner $result (Get-VerdictFromBytes $bytes $result.Added $combined) $name; $bytes = $null
    }
    if ($programs.Count -and -not $read) { return }
    if ($skipped) { $result.Partial = $true }
    $result.Kind = 'zip'
}

function Invoke-FileCheck($path) {
    $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
    if ($item.PSIsContainer) { throw 'That is a folder.' }
    $result = @{ Name = $item.Name; Path = $path; Size = $item.Length; Publisher = ''; Signed = $false; Labels = @(); Evidence = @(); Packed = $false; Level = ''; Proof = @(); Notes = @(); Normal = @(); Parts = 0; Known = ''; Signs = @(); Hooks = @()
                 Disguised = $false; TooBig = $false; Inner = @(); Checked = 0; Hash = ''; Kind = 'file' }
    $result.Added = if ($item.CreationTime -gt $item.LastWriteTime) { $item.CreationTime } else { $item.LastWriteTime }
    Step 15 'Checking who made it...'
    $sig = Get-AuthenticodeSignature -LiteralPath $path -ErrorAction SilentlyContinue
    $result.Signed = $sig.Status -eq 'Valid'
    if ($result.Signed -and $sig.SignerCertificate) { $result.Publisher = $sig.SignerCertificate.Subject -replace '^CN="?([^",]+).*$', '$1' }
    Step 35 'Taking its fingerprint...'
    if ($item.Length -le 512MB) { $result.Hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash }
    $result.Disguised = $item.Name -match '\.(pdf|jpg|jpeg|png|txt|docx?|mp3|mp4)\.(exe|scr|bat|cmd|vbs|js)$'
    Step 55 'Looking inside...'
    if ($item.Extension -eq '.zip') {
        $result.Kind = 'zip'; $result.Locked = Test-ZipLocked $path
        Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($path)
        try {
            foreach ($entry in $zip.Entries) {
                if ($entry.FullName -notmatch '\.(exe|scr|com|dll|bat|cmd|vbs|js|ps1|hta|jar|py|pyw|msi|zip)$') { continue }
                $result.Checked++
                Step (55 + [Math]::Min(40, $result.Checked)) "Looking inside $($entry.Name)..."
                if ($entry.Name -match '\.(pdf|jpg|jpeg|png|txt|docx?|mp3|mp4)\.(exe|scr|bat|cmd|vbs|js)$') { $result.Disguised = $true; $result.Inner += "$($entry.FullName): disguised program" }
                if ($entry.Length -gt 64MB) { $result.Inner += "$($entry.FullName): too big to look inside"; continue }
                try {
                    $buffer = New-Object IO.MemoryStream; $stream = $entry.Open(); $stream.CopyTo($buffer); $stream.Dispose()
                    $v = Get-VerdictFromBytes $buffer.ToArray() $entry.LastWriteTime.DateTime $combined
                    $buffer.Dispose()
                } catch { $result.Inner += "$($entry.FullName): locked or password protected"; continue }
                Join-Inner $result $v $entry.FullName
            }
        } finally { $zip.Dispose() }
    } elseif ($item.Extension -match '^\.(rar|7z|tar|gz|iso|img|cab)$') {
        $result.Kind = 'archive'; Read-Archive $path $result
    } else {
        $sizeMb = [int]($item.Length / 1MB)
        $v = Get-VerdictFromStream $path $result.Added { param($done) Step (55 + 43 * $done) "Looking inside ($([int]($done * 100))% of $sizeMb MB)..." }
        $result.Labels = $v.Labels; $result.Evidence = $v.Evidence; $result.Packed = $v.Packed; $result.Level = $v.Level; $result.Proof = $v.Proof; $result.Notes = $v.Notes; $result.Normal = $v.Normal; $result.Parts = $v.Parts; $result.Signs = $v.Signs; $result.Hooks = $v.Hooks; foreach ($k in 'Verdict', 'Reason', 'Rules', 'Severity', 'Confidence', 'Stronger', 'Weaker') { $result[$k] = $v.$k }; Add-Detection $path $v 'file check'
        if ($v.TimedOut) { $result.Partial = $true }
    }
    $result.Labels = @($result.Labels | Select-Object -Unique)
    foreach ($k in 'Evidence', 'Proof', 'Notes', 'Normal') { $result[$k] = @($result[$k] | Where-Object { $_ } | Select-Object -Unique) }
    if (-not $fast) { $result.Notes = @('was checked in basic mode, so hidden packed parts were not opened') + @($result.Notes) }
    if ($result.Hash -and $knownClean.ContainsKey($result.Hash) -and $result.Level -ne 'WARNING') { $result.Known = $knownClean[$result.Hash] }
    # who made it. A problem with the signature is a reason to look closer, never proof.
    if ($result.Signed -and $result.Kind -eq 'file' -and $result.Labels.Count) { $v2 = Use-Signature ([pscustomobject]@{ Labels = @($result.Labels); Verdict = $result.Verdict; Level = $result.Level; Confidence = $result.Confidence; Reason = $result.Reason; Weaker = $result.Weaker; Packed = $false; Normal = @() }) $path; if ($v2) { foreach ($k in 'Labels', 'Verdict', 'Level', 'Confidence', 'Reason', 'Weaker') { $result[$k] = $v2.$k } } else { $result.Notes = @("has something unusual inside ($($result.Labels -join ', ')), but it is signed by $($result.Publisher) and was not changed") + @($result.Notes); $result.Labels = @(); $result.Level = ''; $result.Verdict = 'Clean'; $result.Evidence = @(); $result.Proof = @() } }
    try { $result.Identity = Get-Identity $path ([bool]($options -and $options.Online)) } catch { $result.Identity = $null }
    if ($result.Identity) { foreach ($p in $result.Identity.Problems) {
        $about = [pscustomobject]@{ Id = $p[0]; Rule = $p[1]; Group = 'signature'; Strength = 'medium'; Evidence = $p[2]; Excused = $false; Severity = $p[3]; Confidence = 'low'; Why = $p[4]; Stronger = $p[5]; Weaker = $p[6] }; $result.Rules = @($result.Rules | Where-Object { $_ }) + $about; $result.Evidence = @($result.Evidence) + $p[1]
        if (-not $result.Level) { $result.Level = 'CHECK'; $result.Verdict = 'Suspicious'; $result.Severity = $p[3]; $result.Confidence = 'low'; $result.Labels = @('Signature problem'); $result.Reason = "It $($p[1]). That needs a look, but it is not proof of malware."; $result.Stronger = $p[5]; $result.Weaker = $p[6]; $result.Proof = @($p[2]); Add-Detection $path ([pscustomobject]$result) 'signature check' } } }
    # one of four verdicts, the same words everywhere
    $result.Allowed = Test-Allowed $path
    if ($result.Kind -ne 'file' -or -not $result.Verdict) { $result.Verdict = if ($result.Level -eq 'WARNING') { 'Malicious' } elseif ($result.Labels.Count) { 'Suspicious' } elseif ($result.Locked -or $result.Kind -eq 'archive' -or $result.Packed -or $result.Partial) { 'Unknown' } else { 'Clean' } }
    if ($result.Disguised -and $result.Verdict -ne 'Malicious') { $result.Verdict = 'Suspicious' }
    if ($result.Verdict -eq 'Unknown' -and ($result.Signed -or $result.Known) -and -not $result.Locked) { $result.Verdict = 'Clean' }
    Step 100 'Done!'
    $sync.FileResult = $result
}

# ---------- What happened to every program file we came across, so results can be searched ----------
# Codes: C clean, V verified publisher, F found something, P packed, B too big, L locked, T trusted, N out of time, S skipped on purpose
$fileLog = New-Object 'Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase); $bigPaths = @{}
function Close-FileLog {
    $found = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase); foreach ($r in $results) { if ($r.Path -and $r.Level -in 'WARNING', 'CHECK') { [void]$found.Add([string]$r.Path) } }
    $code = { param($p)
        $k = $p.ToLower(); if ($found.Contains($p)) { return 'F' }; if ($allowHit[$k]) { return 'T' }; if ($bigPaths[$k]) { return 'B' }
        $rep = $ready[$k]; if ($rep -and $rep.Why -eq 'big') { return 'B' }; if ($rep -and $rep.Why -in 'locked', 'gone') { return 'L' }
        if (-not $rep -and -not $analyzed.ContainsKey($k)) { return 'N' }
        $v = $analyzed[$k]; if ($v -and $v.Packed) { return 'P' }; if ($sigCache[$p] -eq $false) { return 'V' }; 'C' }
    foreach ($c in $candidates) { $fileLog[$c.Path] = "$(& $code $c.Path)|$($c.When.Ticks)" }
    foreach ($k in @($analyzed.Keys)) { $p = if ($runningPaths[$k]) { $runningPaths[$k] } else { $k }; if (-not $fileLog.ContainsKey($p) -or $fileLog[$p][0] -eq 'S') { $t = 0; try { $t = [IO.File]::GetLastWriteTime($p).Ticks } catch { }; $fileLog[$p] = "$(& $code $p)|$t" } }
    $paths = New-Object string[] $fileLog.Count; $vals = New-Object string[] $fileLog.Count; $fileLog.Keys.CopyTo($paths, 0); $fileLog.Values.CopyTo($vals, 0)
    $sync.LogPaths = $paths; $sync.LogVals = $vals
}
# Files you trust are left alone, until one changes
function Get-TrustLine($path) { try { $i = Get-Item -LiteralPath $path -Force -ErrorAction Stop; $h = if ($i.Length -le 1GB) { (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash } else { '' }; "$path|$h|$($i.LastWriteTimeUtc.Ticks)|$($i.Length)|$((Get-Date).ToString('yyyy-MM-dd'))" } catch { '' } }
function Test-TrustList {
    if (-not @($options.Trusted).Count) { return }
    Step 2 'Checking that your trusted files are unchanged...'
    $info = @{}; foreach ($line in @($options.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 5) { $info[$p[0].ToLower()] = $p } }
    foreach ($path in @($options.Trusted)) {
        $path = [string]$path; $old = $info[$path.ToLower()]; if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        if (-not $old) { $line = Get-TrustLine $path; if ($line) { $sync.TrustNew += @($line) }; continue }
        $line = Get-TrustLine $path; if ($line -and $old[1] -and $line.Split('|')[1] -eq $old[1]) { continue }   # the fingerprint decides, dates and sizes can be faked
        $sync.Changed += @($path); $v = Inspect-File $path
        $text = if ($v -and $v.Labels.Count) { 'We looked inside the new version and found something, see its own row.' } else { 'We looked inside the new version and found nothing harmful.' }
        Add-Result 'CHECK' ([IO.Path]::GetFileName($path)) "This file is different from when you trusted it on $($old[4]). Updates do this, but so does malware that swaps a file. $text If you updated it, right-click it and trust it again. $path" $path 'Trusted file changed'
    }
}
# A whole folder: every program, script and archive inside it, looked at like single files
function Invoke-FolderCheck($path) {
    $root = $path.TrimEnd('\'); $res = @{ Kind = 'folder'; Name = (Split-Path $root -Leaf); Path = $root; Rows = @(); Checked = 0; Other = 0; Denied = 0; Cut = $false; Hooks = @() }
    $programs = New-Object 'Collections.Generic.List[string]'; $archives = New-Object 'Collections.Generic.List[string]'
    $stack = New-Object Collections.Stack; $stack.Push((New-Object IO.DirectoryInfo($root))); $n = 0
    while ($stack.Count) {
        $dir = $stack.Pop()
        try {
            foreach ($it in $dir.EnumerateFileSystemInfos()) {
                if ((++$n % 500) -eq 0) { Step 5 "Finding files: $($dir.Name) ($n so far)" }
                if ($it -is [IO.DirectoryInfo]) { if (-not ($it.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $stack.Push($it) } }
                elseif ($it.Extension -match '^\.(exe|scr|com|dll|bat|cmd|vbs|js|ps1|hta|jar|py|pyw|msi|sys)$') { if ($programs.Count -lt 20000) { $programs.Add($it.FullName) } else { $res.Cut = $true } }
                elseif ($it.Extension -match '^\.(zip|rar|7z)$') { if ($archives.Count -lt 60) { $archives.Add($it.FullName) } else { $res.Cut = $true } }
                else { $res.Other++ }
            }
        } catch { if ($sync.Cancel) { throw }; $res.Denied++ }
    }
    $job = $null
    if ($fast -and $programs.Count) {
        $job = [Xaded.Scan]::Files($programs.ToArray(), 1000000000, 86400.0, $cores, $true)
        try { while (-not $job.Finished) { Step (8 + 72 * $job.Done / $job.Total) "Looking inside ($($job.Done) of $($job.Total)): $($job.Current)"; Start-Sleep -Milliseconds 80 } } finally { $job.Cancel = $true }
    }
    $short = { param($p) if ($p.Length -gt $root.Length + 1) { $p.Substring($root.Length + 1) } else { $p } }; $k = 0
    foreach ($p in $programs) {
        $k++; if (($k % 20) -eq 0) { Step (80 + 8 * $k / $programs.Count) 'Judging what we found...' }
        $res.Checked++; $v = $null; $why = ''
        if ($job) { $rep = $job.Hits[$p]; $why = if ($rep) { $rep.Why } else { 'locked' }; if (-not $why -and -not $rep.Empty) { $v = Get-VerdictFromHits (ConvertFrom-Report $rep) $rep.Packed (Get-Date) } } else { try { $v = Get-VerdictFromStream $p (Get-Date) $null } catch { $why = 'locked' } }
        $name = & $short $p; if ($p -match '\.(pdf|jpg|jpeg|png|txt|docx?|mp3|mp4)\.(exe|scr|bat|cmd|vbs|js)$') { $res.Rows += [pscustomobject]@{ Level = 'CHECK'; Name = $name; Path = $p; Text = 'A program pretending to be a normal file. Do not open it unless you named it that way.' }; continue }
        if ($why -in 'big', 'locked', 'gone') { $res.Rows += [pscustomobject]@{ Level = 'UNREAD'; Name = $name; Path = $p; Text = $(if ($why -eq 'big') { 'Too big to look inside.' } else { 'Could not be opened. It may be in use.' }) }; continue }
        if ($v -and ($v.Level -or $v.Packed -or $v.Normal.Count) -and -not (Test-Self $p) -and -not (Test-Allowed $p $v)) {
            $v = Use-Signature $v $p; if (-not $v) { continue }
            if ($v.Level) { Add-Detection $p $v 'folder check'; foreach ($h in $v.Hooks) { $res.Hooks += "$h|$p" }; $res.Rows += [pscustomobject]@{ Level = $v.Level; Name = $name; Path = $p; Text = (Get-Meaning $v '').Trim() } }
            else { $fp = Get-FalsePositive $v $p; if ($fp) { $res.Rows += [pscustomobject]@{ Level = $(if ($fp.Text -like 'NOT SURE*') { 'PACKED' } else { 'FP' }); Name = $name; Path = $p; Text = $fp.Text } } }
        }
    }
    $k = 0
    foreach ($a in $archives) {
        $k++; $res.Checked++
        try { Invoke-FileCheck $a; $f = $sync.FileResult; foreach ($h in $f.Hooks) { $res.Hooks += "$h|$a" }
              if ($f.Level -or $f.Disguised) { $res.Rows += [pscustomobject]@{ Level = $(if ($f.Level) { $f.Level } else { 'CHECK' }); Name = (& $short $a); Path = $a; Text = "Inside this archive: $(@($f.Inner | Select-Object -First 3) -join '; ')" } }
              elseif ($f.Locked -or $f.Kind -eq 'archive') { $res.Rows += [pscustomobject]@{ Level = 'UNREAD'; Name = (& $short $a); Path = $a; Text = 'Locked with a password or could not be unpacked, so nobody can see inside.' } }
              elseif ($f.Packed) { $res.Rows += [pscustomobject]@{ Level = 'PACKED'; Name = (& $short $a); Path = $a; Text = 'Something in this archive is packed, so we could not see everything.' } }
        } catch { if ($sync.Cancel) { throw }; $res.Rows += [pscustomobject]@{ Level = 'UNREAD'; Name = (& $short $a); Path = $a; Text = 'Could not be opened.' } }
        Step (88 + 11 * $k / $archives.Count) "Looking inside archives ($k of $($archives.Count))..."
    }
    Step 100 'Done!'; $sync.FileResult = $res
}
# Two versions of the same program: what can the new one do that the old one could not?
function Invoke-Compare($oldPath, $newPath) {
    $row = { param($tone, $title, $text) [pscustomobject]@{ Tone = $tone; Title = [string]$title; Text = [string]$text; Act = ''; ActText = ''; Data = '' } }
    Invoke-FileCheck $oldPath; $a = $sync.FileResult; Invoke-FileCheck $newPath; $b = $sync.FileResult; $rows = @()
    Step 90 'Comparing web addresses...'
    $la = @(); $lb = @(); if ($fast) { $la = @([Xaded.Scan]::Links($oldPath)); $lb = @([Xaded.Scan]::Links($newPath)) }
    $cat = @{}; foreach ($r in $rules) { $cat[$r.Label] = $r.Cat }; $calm = 'MOD', 'SCRAMBLED', 'LOADER', 'INSTALLER', 'ENGINE', 'KEY'
    $added = @($b.Signs | Where-Object { $_ -and $a.Signs -notcontains $_ }); $gone = @($a.Signs | Where-Object { $_ -and $b.Signs -notcontains $_ })
    $worry = @($added | Where-Object { $cat[$_] -notin $calm }); $newNet = @($lb | Where-Object { $la -notcontains $_ }); $oldNet = @($la | Where-Object { $lb -notcontains $_ })
    $rows += if ($a.Hash -and $a.Hash -eq $b.Hash) { & $row 'ok' 'These two files are exactly the same' 'Not a single byte is different.' }
        elseif ($b.Level -eq 'WARNING') { & $row 'bad' "The new version looks harmful: $($b.Labels -join ', ')" "Exact text found: $(@($b.Proof | Select-Object -First 4) -join ', '). Do not run it." }
        elseif ($worry.Count) { & $row 'warn' "The new version has $($worry.Count) new sign(s) worth checking" 'They are listed below. One sign alone is not proof, but an update should not need to do this without a reason.' }
        elseif ($a.Level -eq 'WARNING') { & $row 'warn' "The OLD version looks harmful: $($a.Labels -join ', ')" 'The new one does not have those signs anymore.' }
        else { & $row 'ok' 'Nothing worrying was added' 'The new version has no harmful signs the old one did not have.' }
    if ($b.Packed -and -not $a.Packed) { $rows += & $row 'warn' 'The new version is packed, the old one was not' 'Its code is hidden now, so we cannot see everything it can do.' }
    foreach ($s in $added) { $rows += & $row $(if ($cat[$s] -in 'CODE', 'HOOKURL') { 'bad' } elseif ($cat[$s] -in $calm) { 'info' } else { 'warn' }) "New: it $s" $(if ($cat[$s] -in $calm) { 'Common in cheats and normal programs.' } else { 'The old version did not have this.' }) }
    foreach ($s in $gone) { $rows += & $row 'info' "Gone: it no longer $s" 'Only the old version had this.' }
    if ($newNet.Count) { $rows += & $row 'info' "$($newNet.Count) new web address(es) inside" (@($newNet | Select-Object -First 14) -join "`n") }
    if ($oldNet.Count) { $rows += & $row 'info' "$($oldNet.Count) web address(es) removed" (@($oldNet | Select-Object -First 8) -join "`n") }
    $who = { param($x) if ($x.Signed) { "signed by $($x.Publisher)" } else { 'not signed' } }; $mb = { param($x) '{0:N1} MB' -f ($x.Size / 1MB) }
    $rows += & $row $(if ($a.Signed -and -not $b.Signed) { 'warn' } else { 'info' }) "Old: $($a.Name)" "$(& $mb $a), $(& $who $a), changed $($a.Added.ToString('MMM d, yyyy')). $(if ($a.Level) { $a.Labels -join ', ' } else { 'Nothing harmful found.' })"
    $rows += & $row $(if ($a.Signed -and -not $b.Signed) { 'warn' } else { 'info' }) "New: $($b.Name)" "$(& $mb $b), $(& $who $b), changed $($b.Added.ToString('MMM d, yyyy')). $(if ($b.Level) { $b.Labels -join ', ' } else { 'Nothing harmful found.' })$(if ($a.Signed -and -not $b.Signed) { ' The old one had a verified publisher and this one does not, which is suspicious for a real update.' })"
    Step 100 'Done!'; $sync.FileResult = @{ Kind = 'compare'; Path = $newPath; Name = $b.Name; Rows = $rows; Hooks = @($b.Hooks) }
}

if ($targetFile) {
    try { if ($options.Compare) { Invoke-Compare $options.Compare $targetFile } elseif (Test-Path -LiteralPath $targetFile -PathType Container) { Invoke-FolderCheck $targetFile } else { Invoke-FileCheck $targetFile } } catch { $sync.FileError = $_.Exception.Message; $sync.FileResult = $null } finally { $sync.Done = $true }
    return
}

try {
    if (-not $isAdmin) { Add-Result 'INFO' 'Limited check' 'Run as administrator for the deepest check. It can then see Defender settings and protected programs.' $null }
    Invoke-Check 'trusted files' { Test-TrustList }
    Invoke-Check 'startup' { Test-Startup }
    Invoke-Check 'running programs' { Test-Activity }
    Invoke-Check 'program behavior' { Test-Behavior }
    Invoke-Check 'file search' { Search-Files }
    Invoke-Check 'connections' { Report-Connections }
    Invoke-Check 'firewall' { Test-Firewall }
    Invoke-Check 'ignored folders' { Report-Exclusions }
    Invoke-Check 'browser extensions' { Test-Extensions }
    Invoke-Check 'Roblox safety' { Test-Roblox }
    Invoke-Check "Windows' scanner" { Invoke-Defender }
    Step 100 'Done!'
} catch {
} finally {
    try { Close-FileLog } catch { Write-ScanLog 'file log' $_ }
    $sync.Steps = @($steps); $sync.Running = $runningPaths.Count; $sync.Connections = $conns.Count
    $sync.Failed = @($failed); $sync.Done = $true
}
'@

# Check history, clean streak and the character's mood after a check
$historyFile = Join-Path $env:APPDATA 'XadedChecker\history.json'
$history = New-Object Collections.ArrayList
try {
    if (Test-Path -LiteralPath $historyFile) {
        $savedHistory = Get-Content -LiteralPath $historyFile -Raw | ConvertFrom-Json
        foreach ($h in $savedHistory) { if ($h -and $h.Kind) { [void]$history.Add($h) } }
    }
} catch { }
function Get-HistoryTime($h) {
    if ($h.When -is [DateTime]) { return $h.When }
    try { [DateTime]::Parse([string]$h.When, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToLocalTime() } catch { Get-Date }
}
function Get-Streak {
    $n = 0
    foreach ($h in $history) {
        if ($h.Stopped -or ([string]$h.Kind) -like 'File:*') { continue }
        if ($h.Clean) { $n++ } else { break }
    }
    $n
}
function Save-History {
    $script:uiVersion++
    if ($script:uninstalled) { return }
    try {
        [void](New-Item -ItemType Directory -Force -Path (Split-Path $historyFile -Parent))
        ConvertTo-Json -InputObject @($history) -Depth 3 | Set-Content -LiteralPath $historyFile -Encoding UTF8
    } catch { }
    $script:streak = Get-Streak
}
function Add-History($kind, $clean, $warnings, $worth, $found, $stopped) {
    [void]$history.Insert(0, [pscustomobject]@{ When = (Get-Date).ToString('o'); Kind = [string]$kind; Clean = [bool]$clean; Warnings = [int]$warnings; Worth = [int]$worth
                                              Found = [string]$found; Stopped = [bool]$stopped; Seconds = [int]$scanClock.Elapsed.TotalSeconds })
    while ($history.Count -gt 100) { $history.RemoveAt($history.Count - 1) }
    Save-History
}
$script:streak = Get-Streak
$script:mood = ''
$moodImages = @{}
foreach ($pair in @(@('clean', 'mood_clean.png'), @('found', 'mood_found.png'), @('blush', 'mood_blush.png'), @('annoyed', 'mood_annoyed.png'))) {
    $file = Join-Path $here $pair[1]
    if (Test-Path -LiteralPath $file) { try { $moodImages[$pair[0]] = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($file)))) } catch { } }
}
function Draw-Heart($g, $brush, $x, $y, $s) {
    $heart = New-Object Drawing.Drawing2D.GraphicsPath
    $heart.AddBezier([single]$x, [single]($y + $s * 0.9), [single]($x - $s), [single]($y + $s * 0.2), [single]($x - $s * 0.5), [single]($y - $s * 0.5), [single]$x, [single]($y + $s * 0.05))
    $heart.AddBezier([single]$x, [single]($y + $s * 0.05), [single]($x + $s * 0.5), [single]($y - $s * 0.5), [single]($x + $s), [single]($y + $s * 0.2), [single]$x, [single]($y + $s * 0.9))
    $g.FillPath($brush, $heart); $heart.Dispose()
}
# Draws the clean (happy) or found (sad) picture in the round frame, with hearts or falling drops
function Draw-Mood($g, $cx, $y, $size) {
    $pic = $moodImages[$script:mood]
    $happy = $script:mood -eq 'clean'; $t = $snow.t
    $hop = if ($happy) { -8 * [Math]::Abs([Math]::Sin($t * 3.2)) } else { 2 * [Math]::Sin($t * 1.1) }
    $x = $cx - $size / 2; $y += $hop
    $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]$x, [single]$y, [single]$size, [single]$size)
    $saved = $g.Save(); $g.SetClip($circle, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'
    $side = [Math]::Min($pic.Width, $pic.Height)
    $g.DrawImage($pic, (New-Object Drawing.Rectangle([int]$x, [int]$y, [int]$size, [int]$size)), [int](($pic.Width - $side) / 2), [int](($pic.Height - $side) / 2), $side, $side, [Drawing.GraphicsUnit]::Pixel)
    $g.Restore($saved)
    $ring = New-Object Drawing.Pen($(if ($happy) { [Drawing.Color]::FromArgb(40, 190, 120) } else { [Drawing.Color]::FromArgb(225, 60, 95) }), 4); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
    Draw-Outfit $g $cx $y $size
    for ($k = 0; $k -lt 6; $k++) {
        if ($happy) {
            $phase = ($t * 0.45 + $k / 6.0) % 1
            $hx = $cx + ($k - 2.5) * ($size / 3.2) + 8 * [Math]::Sin($t * 2 + $k)
            $hy = $y + $size * 0.85 - $phase * ($size * 1.05)
            $alpha = [int](230 * [Math]::Sin([Math]::PI * $phase))
            $brush = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($alpha, $(if ($k % 2) { [Drawing.Color]::FromArgb(255, 105, 180) } else { $theme.Accent })))
            Draw-Heart $g $brush $hx $hy (7 + ($k % 3) * 2); $brush.Dispose()
        } else {
            $phase = ($t * 0.6 + $k / 6.0) % 1
            $dx = $x + $size * 0.12 + $k * ($size * 0.15); $dy = $y - 6 + $phase * ($size * 0.95)
            $drop = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](170 * (1 - $phase)), 110, 160, 255))
            $g.FillEllipse($drop, [single]$dx, [single]$dy, 6, 10); $drop.Dispose()
        }
    }
}
function Start-Check($scanType) {
    if ($script:scanning) { return }
    $script:mood = ''; Clear-Find; $rowTimes.Clear(); $script:logPaths = [string[]]@(); $script:logVals = [string[]]@()
    $all.Clear(); Show-Filter 'ALL'; $script:tally = Get-Tally; $script:checkType = $scanType; $script:stopRequested = $false
    if ($view.page -ne 'check') { $view.checkType = $scanType; Set-Page 'check' }
    Start-Bar; $empty.Visible = $true
    $prog.text = 'Starting...'
    $script:scanning = $true; $scanClock.Restart()
    $script:checkName = if ($scanType -eq 'FullScan') { 'Full Check, more thorough' } else { (L 'Quick Check') }
    Say (L 'Checking your PC. You can minimize this, but keep it running.')
    $script:sync = [hashtable]::Synchronized(@{ Queue = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'; Percent = 0.0; Text = 'Starting...'; Done = $false; Cancel = $false; Failed = @() })
    $self = @($env:XADED_EXE, $env:SELF, (Join-Path $env:LOCALAPPDATA 'XadedChecker')) | Where-Object { $_ }
    $script:scanPs = [powershell]::Create()
    [void]$script:scanPs.AddScript($scannerCode).AddArgument($script:sync).AddArgument($scanType).AddArgument([bool]$isAdmin).AddArgument($self).AddArgument($null).AddArgument((Get-ScanOptions))
    $script:scanHandle = $script:scanPs.BeginInvoke()
}

$tallyRules = [ordered]@{ 'Keyloggers' = 'Keylog'; 'RATs' = '\bRAT\b|\(RAT\)|backdoor|Remote access tool'; 'Crypto miners' = 'miner'; 'Stealers' = 'stealer'; 'Roblox risks' = 'Roblox (stealer|risk)|\(Roblox\)'; 'File lockers' = 'File locker' }
function Test-Counted($r) { $r.Level -in 'WARNING', 'CHECK' -and $r.Path -ne 'PAST' -and $r.Type -notmatch 'false positive|^Possible|^Mentions' }
function Get-Tally {
    $found = @($all | Where-Object { Test-Counted $_ })
    $result = [ordered]@{}
    foreach ($name in $tallyRules.Keys) { $result[$name] = @($found | Where-Object { $_.Type -match $tallyRules[$name] }).Count }
    $result
}

function Update-Scan {
    if (-not $script:scanning) { return }
    $r = $null; $batch = New-Object Collections.ArrayList
    while ($batch.Count -lt 200 -and $script:sync.Queue.TryDequeue([ref]$r)) { [void]$batch.Add($r) }
    if ($batch.Count) { $list.BeginUpdate(); foreach ($x in $batch) { Add-Row $x }; $list.EndUpdate(); $script:tally = Get-Tally }
    $prog.value = $script:sync.Percent; $prog.text = $script:sync.Text
    if (($script:sync.Done -or $script:scanHandle.IsCompleted) -and $script:sync.Queue.IsEmpty) { Complete-Check }
}

function Stop-Check {
    if ($script:scanning) {
        $script:stopRequested = $true; $script:sync.Cancel = $true
        try { [void]$script:scanPs.BeginStop($null, $null) } catch { }
        $prog.text = 'Stopping...'
    }
    if ($script:fileChecking) {
        $script:fileStopped = $true; $script:fileSync.Cancel = $true
        try { [void]$script:filePs.BeginStop($null, $null) } catch { }
    }
}

function Complete-Check {
    try { [void]$script:scanPs.EndInvoke($script:scanHandle) } catch { }
    $script:scanPs.Dispose()
    $script:scanning = $false; $scanClock.Stop()
    $prog.value = 100; $prog.text = 'Done!'
    $failedChecks = @($script:sync.Failed)
    $w = @($all | Where-Object { Test-InView $_ 'WARNING' } | Where-Object Level -eq 'WARNING').Count
    $c = @($all | Where-Object { Test-InView $_ 'WARNING' } | Where-Object Level -eq 'CHECK').Count
    $summary = if ($w) { "$w warning(s) and $c item(s) worth a look, under the Warnings filter." }
        elseif ($c) { "No strong warnings. $c item(s) worth a look, under the Warnings filter." }
        else { (L 'Nothing harmful found by these checks.') }
    if ($failedChecks.Count) {
        if (-not ($w -or $c)) { $summary = 'No findings, but the check was INCOMPLETE.' }
        $summary += " Did not finish: $($failedChecks -join ', ')."
    }
    $script:tally = Get-Tally
    $counts = @($script:tally.Keys | ForEach-Object { $tn = $script:tally[$_]; "$tn $($(if ($tn -eq 1) { $_ -replace 's$', '' } else { $_ }).ToLower() -replace '^rat', 'RAT')" }) -join ', '
    $possible = @($all | Where-Object { $_.Type -match 'false positive' -and $_.Path -ne 'PAST' }).Count
    $tallyLine = if (($script:tally.Values | Measure-Object -Sum).Sum -eq 0) { "0 keyloggers, 0 RATs, 0 crypto miners, 0 stealers and 0 file lockers found." } else { "Found: $counts." }
    if ($possible) { $tallyLine += " $possible possible false positive(s), see the False positives filter." }
    if ($script:stopRequested) { $summary = "Check stopped early, so these are only the results found before stopping. $summary"; $prog.text = "Stopped" }
    $script:summaryText = "$tallyLine`n$summary No scanner catches everything. Extensions have their own filter."
    Say $script:summaryText
    Save-Detections $script:sync.Detections
    if ($script:sync.LogPaths) { $script:logPaths = [string[]]$script:sync.LogPaths; $script:logVals = [string[]]$script:sync.LogVals }
    foreach ($line in @($script:sync.TrustNew)) { if ($line) { $tp = ([string]$line).Split('|')[0]; $settings.TrustInfo = @(@($settings.TrustInfo | Where-Object { $_ -and ([string]$_).Split('|')[0] -ne $tp }) + $line); Save-Settings; Add-Audit 'fingerprint saved for an older entry' $tp ([string]$line).Split('|')[1] } }
    foreach ($h in @($script:sync.Hooks)) { if ($h) { $hp = ([string]$h).Split([char[]]'|', 2); Save-Hooks $hp[0] $hp[1] } }
    $diff = Compare-LastScan; $codes = @{ C = 0; V = 0; F = 0; P = 0; T = 0; B = 0; L = 0; N = 0; S = 0 }; foreach ($val in $script:logVals) { $codes[$val.Substring(0, 1)]++ }
    $newFiles = if ($diff.First) { 0 } else { $had = @{}; foreach ($n in $diff.New) { if ($n.Path) { $had[[string]$n.Path] = 1 } }; @(Find-Log @() $script:prevWhen 100000 | Where-Object { -not $had.ContainsKey($script:logPaths[$_]) }).Count }
    $script:lastScan = @{ Name = $script:checkName; When = (Get-Date); Seconds = $scanClock.Elapsed.TotalSeconds; Steps = @($script:sync.Steps); Log = $codes; New = @($diff.New); Gone = @($diff.Gone); First = $diff.First; Since = $diff.When; NewFiles = $newFiles; NewCount = @($diff.New).Count + $newFiles
                         Running = [int]$script:sync.Running; Findings = $w + $c; Failed = @($failedChecks); Stopped = $script:stopRequested }
    Show-Filter 'ALL'
    Set-Page 'home'
    # only strong signs get the worried face. Smaller things get a calm "worth a look".
    $bad = @($all | Where-Object { (Test-Counted $_) -and $_.Level -eq 'WARNING' }).Count -gt 0; $script:minorCount = $w + $c; $script:ranBefore = @($all | Where-Object { $_.Path -eq 'PAST' -and $_.Level -eq 'WARNING' }).Count
    $found = @($script:tally.Keys | Where-Object { $script:tally[$_] } | ForEach-Object { "$($script:tally[$_]) $($_.ToLower())" }) -join ', '
    $unfinished = $script:stopRequested -or @($failedChecks | Where-Object { $_ -in 'startup', 'running programs', 'file search', 'all new files (out of time)' }).Count
    Add-History $script:checkName (-not $bad) $w $c $found ([bool]$unfinished)
    if ($script:checkType -eq 'FullScan' -and -not $unfinished) { Unlock-Badge 'deep' }
    if ((Get-Date).Hour -lt 5) { Unlock-Badge 'owl' }
    Update-Badges
    $script:mood = if ($bad) { 'found' } elseif ($unfinished) { '' } elseif ($script:minorCount) { 'minor' } else { 'clean' }
    $wn = @($all | Where-Object { (Test-Counted $_) -and $_.Level -eq 'WARNING' }).Count
    if ($bad) { Complete-Bar "$($script:checkName) done. We found $wn harmful thing$(if ($wn -ne 1) { 's' })." 'bad' 6 } elseif ($unfinished) { Complete-Bar $(if ($script:stopRequested) { "$($script:checkName) stopped early." } else { "$($script:checkName) done, but some parts could not be checked." }) 'off' 6 } elseif ($script:minorCount) { Complete-Bar "$($script:checkName) done. Nothing harmful, $($script:minorCount) small thing$(if ($script:minorCount -ne 1) { 's' }) worth a look." 'warn' 6 } else { Complete-Bar "$($script:checkName) done. Nothing harmful found." 'ok' 6 }
    if (-not $unfinished) { Add-XP $(if ($script:checkType -eq 'FullScan') { 50 } else { 20 }) }
    $talk.text = ''
    Play-Sound $(if ($bad) { 'found' } else { 'clean' })
    $looked = "$('{0:N0}' -f $script:logVals.Count) programs and scripts looked at"
    if ($bad) { $worst = @($all | Where-Object { (Test-Counted $_) -and $_.Level -eq 'WARNING' }); Send-Notice $(if ($worst.Count -eq 1) { 'We found something' } else { "We found $($worst.Count) things" }) "$($worst[0].Type): $($worst[0].What)" 'Do not open it. Click to see what to do.' 'found' }
    elseif ($unfinished) { Send-Notice 'Check not finished' $(if ($script:stopRequested) { 'You stopped it early' } else { 'Some parts could not be checked' }) $looked '' }
    elseif ($script:minorCount) { Send-Notice 'Nothing harmful found' "$($script:minorCount) small thing(s) worth a look" $looked 'annoyed' }
    else { Send-Notice 'All clean!' "$($script:checkName) found nothing harmful" $looked 'clean' }
}

$open = {
    $p = if ($list.SelectedItems.Count) { $list.SelectedItems[0].Tag }
    if ($p -eq 'PAST') { Show-Explanation; return }
    if (-not $p) { [void](Show-Message ((L 'Click a row first. Some rows have no file to show.'))); return }
    if (Test-Path -LiteralPath $p) { Start-Process explorer.exe "/select,`"$p`""; return }
    $folder = Split-Path $p -Parent
    [void](Show-Message ("That file is no longer there. It was probably removed or quarantined.`n`n$p"))
    if (Test-Path -LiteralPath $folder) { Start-Process explorer.exe "`"$folder`"" }
}
$list.HideSelection = $false
$show.Add_Click($open); $list.Add_DoubleClick($open)
# Animated start screen
$splash = New-Object Windows.Forms.Form -Property @{ Text='Xaded Unmask V1.4.2'; ClientSize='880,700'; StartPosition='CenterScreen'; BackColor=$theme.Night; FormBorderStyle='FixedSingle'; MaximizeBox=$false; KeyPreview=$true }
$splash.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($splash, $true, $null)
$anim = @{ t = 0.0; go = $false; mx = -999; my = -999; lx = 0.0; ly = 0.0 }
$rand = New-Object Random
$stars = 1..60 | ForEach-Object { ,@($rand.Next(700), $rand.Next(520), $rand.Next(1,4)) }

function Brush($r,$g,$b) { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($r,$g,$b)) }
function Limb($g, $color, $w, $x1, $y1, $x2, $y2) {
    $pen = New-Object Drawing.Pen($color, $w); $pen.StartCap='Round'; $pen.EndCap='Round'
    $g.DrawLine($pen, [single]$x1, [single]$y1, [single]$x2, [single]$y2); $pen.Dispose()
}

# Character GIF: keep it in the same folder as this file
function Load-Character($path) {
    try {
        $image = [Drawing.Image]::FromFile($path)
        $script:dimension = New-Object Drawing.Imaging.FrameDimension($image.FrameDimensionsList[0])
        $script:frames = [Math]::Max(1, $image.GetFrameCount($script:dimension))
        $script:delay = 0.08
        if ($image.PropertyIdList -contains 0x5100) { $script:delay = [Math]::Max([BitConverter]::ToInt32($image.GetPropertyItem(0x5100).Value, 0) / 100, 0.03) }
        $script:gif = $image
        return $true
    } catch { return $false }
}
$gifPath = Join-Path (Split-Path $env:SELF -Parent) 'mialygosa-argentina.gif'
$gif = $null
if (Test-Path -LiteralPath $gifPath) {
    $gif = [Drawing.Image]::FromFile($gifPath)
    $dimension = New-Object Drawing.Imaging.FrameDimension($gif.FrameDimensionsList[0])
    $frames = $gif.GetFrameCount($dimension)
    # GIF frame delay is stored in hundredths of a second
    $delay = 0.08
    if ($gif.PropertyIdList -contains 0x5100) {
        $delay = [Math]::Max([BitConverter]::ToInt32($gif.GetPropertyItem(0x5100).Value, 0) / 100, 0.03)
    }
}
if ($settings.Character -and (Test-Path -LiteralPath $settings.Character)) { [void](Load-Character $settings.Character) }

$animClock = @{ last = 0.0; t = 0.0 }
# Animation time moves at the chosen speed and stands still with Reduce motion on
$frameCache = @{ from = $null; list = @{} }
function Get-GifFrame($time) {
    if (-not [object]::ReferenceEquals($frameCache.from, $gif)) { $frameCache.from = $gif; $frameCache.list = @{} }
    $n = [int][Math]::Floor($time / $delay) % $frames
    if (-not $frameCache.list[$n]) {
        [void]$gif.SelectActiveFrame($dimension, $n)
        $k = [Math]::Min(1.0, 300.0 / [Math]::Max($gif.Width, $gif.Height)); $fw = [int][Math]::Max(1, $gif.Width * $k); $fh = [int][Math]::Max(1, $gif.Height * $k)
        $copy = New-Object Drawing.Bitmap($fw, $fh, [Drawing.Imaging.PixelFormat]::Format32bppPArgb)
        $cg = [Drawing.Graphics]::FromImage($copy); $cg.InterpolationMode = 'HighQualityBicubic'; $cg.DrawImage($gif, 0, 0, $fw, $fh); $cg.Dispose()
        $frameCache.list[$n] = $copy
    }
    $frameCache.list[$n]
}
function Get-AnimTime {
    $now = $clock.Elapsed.TotalSeconds; $dt = [Math]::Max([double]0, [Math]::Min([double]0.1, $now - $animClock.last)); $animClock.last = $now
    if (-not $settings.Calm) { $animClock.t += $dt * @(0.55, 1.0, 1.6)[[Math]::Max([double]0, [Math]::Min(2, [int]$settings.AnimSpeed))] }
    $animClock.t
}

function Draw-Wash($g, $area) {
    if ($fxReady) { [Xaded.Fx]::Wash($g, $area.Width, $area.Height, $theme.PageTop, $theme.PageBottom); return }
    $wash = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.PageTop, $theme.PageBottom, [single]90); $g.FillRectangle($wash, $area); $wash.Dispose()
}
$script:uiVersion = 0
function Get-Rounded($x, $y, $w, $h, $d) {
    if ($fxReady) { return [Xaded.Fx]::Rounded($x, $y, $w, $h, $d) }
    $path = New-Object Drawing.Drawing2D.GraphicsPath
    $path.AddArc($x, $y, $d, $d, 180, 90); $path.AddArc($x+$w-$d, $y, $d, $d, 270, 90)
    $path.AddArc($x+$w-$d, $y+$h-$d, $d, $d, 0, 90); $path.AddArc($x, $y+$h-$d, $d, $d, 90, 90)
    $path.CloseFigure(); $path
}
# Snow shared by every screen
$flakes = 1..150 | ForEach-Object {
    $size = 1.5 + $rand.NextDouble() * 3.5
    ,@($rand.Next(1920), $rand.Next(1000), $size, (10 + $size * 9), $rand.NextDouble() * 6)
}
$snow = @{ t = 0.0 }
$snowWhite = @(1..3 | ForEach-Object { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb((40 + 45 * $_), 255, 255, 255)) })
$snowViolet = @(1..3 | ForEach-Object { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb((25 + 25 * $_), $theme.Accent)) })
# Background effects shared by every screen, compiled so they stay smooth
$drawingParts = @(if ($PSVersionTable.PSVersion.Major -ge 6) { @([Drawing.Bitmap].Assembly.Location, [Drawing.Color].Assembly.Location, 'System.Collections', 'System.Runtime', (Join-Path (Split-Path ([Drawing.Bitmap].Assembly.Location)) 'System.Private.Windows.Core.dll')) } else { 'System.Drawing' })   # keep the @( ): a one-item list would turn into plain text
$drawingParts += [Windows.Forms.Form].Assembly.Location; if ($PSVersionTable.PSVersion.Major -ge 6) { $drawingParts += 'System.ComponentModel.Primitives', 'System.ComponentModel.TypeConverter', 'System.Threading.Thread', 'System.Runtime.InteropServices', 'System.Windows.Forms.Primitives', 'System.Threading' }
$fxReady = $true
try { Add-Type -ReferencedAssemblies $drawingParts -ErrorAction Stop -TypeDefinition @"
using System.Threading;
using System.Diagnostics;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
namespace Xaded {
    // Background effects, compiled so they stay smooth
    public static class Fx {
        static double[] X, Y, S, V, P; static int N;
        static readonly Dictionary<int, SolidBrush> brushes = new Dictionary<int, SolidBrush>();
        static readonly Dictionary<long, Pen> pens = new Dictionary<long, Pen>();
        static readonly Dictionary<string, Bitmap> sprites = new Dictionary<string, Bitmap>();
        static Bitmap aurora, auroraLight; static double auroraTime = -1; static int auroraKey;
        public static void Init(int count, int seed) {
            Random r = new Random(seed); N = count; X = new double[N]; Y = new double[N]; S = new double[N]; V = new double[N]; P = new double[N];
            for (int i = 0; i < N; i++) { X[i] = r.Next(2560); Y[i] = r.Next(1440); S[i] = 1.5 + r.NextDouble() * 3.5; V[i] = 10 + S[i] * 9; P[i] = r.NextDouble() * 6; }
        }
        static SolidBrush B(int a, Color c) {
            if (a < 0) a = 0; if (a > 255) a = 255; a = a / 8 * 8 + (a > 247 ? 7 : 0); int key = Color.FromArgb(a, c).ToArgb(); SolidBrush b;
            if (!brushes.TryGetValue(key, out b)) { if (brushes.Count > 1500) brushes.Clear(); b = new SolidBrush(Color.FromArgb(key)); brushes[key] = b; } return b;
        }
        static Pen Line(int a, Color c, float w) {
            if (a < 0) a = 0; if (a > 255) a = 255; a = a / 8 * 8; long key = ((long)(int)(w * 10) << 32) ^ (uint)Color.FromArgb(a, c).ToArgb(); Pen p;
            if (!pens.TryGetValue(key, out p)) { if (pens.Count > 600) pens.Clear(); p = new Pen(Color.FromArgb(a, c), w); p.StartCap = LineCap.Round; p.EndCap = LineCap.Round; pens[key] = p; } return p;
        }
        static void Dot(Graphics g, Brush b, double x, double y, double r) { g.FillEllipse(b, (float)(x - r), (float)(y - r), (float)(r * 2), (float)(r * 2)); }
        static Color Mix(Color a, Color b, double t) { return Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t)); }
        // grey themes get a cool tint, otherwise the light would just look like a shadow
        static Color Lit(Color c) { return c.GetSaturation() < 0.25f ? Mix(c, Color.FromArgb(96, 112, 245), 0.5) : c; }
        public static void Glow(Graphics g, float x, float y, float w, float h, float r, Color c, int power, int reach) {
            c = Lit(c); for (int i = reach; i > 0; i--) { double f = 1 - (double)(i - 1) / reach; int a = (int)(power * f * f / reach * 2.2); if (a < 1) continue; if (a > 255) a = 255;
                using (GraphicsPath p = Rounded(x - i, y - i, w + 2 * i, h + 2 * i, r + 2 * i)) using (SolidBrush b = new SolidBrush(Color.FromArgb(a, c))) g.FillPath(b, p); }
        }
        public static void GlowButton(Graphics g, float x, float y, float w, float h, Color top, Color bottom, bool hot) {
            Glow(g, x, y + 1.5f, w, h, h, Mix(top, bottom, 0.5), hot ? 150 : 95, hot ? 9 : 7);
            Color a = Mix(top, Color.White, hot ? 0.24 : 0.13), z = Mix(bottom, Color.Black, hot ? 0.02 : 0.09);
            using (GraphicsPath p = Rounded(x, y, w, h, h)) using (LinearGradientBrush b = new LinearGradientBrush(new RectangleF(x, y - 1, w, h + 2), a, z, 90f)) g.FillPath(b, p);
            using (GraphicsPath p = Rounded(x + 0.8f, y + 0.8f, w - 1.6f, h - 1.6f, h - 1.6f)) using (LinearGradientBrush b = new LinearGradientBrush(new RectangleF(x, y - 1, w, h + 2), Color.FromArgb(hot ? 170 : 115, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), 90f)) using (Pen e = new Pen(b, 1.2f)) g.DrawPath(e, p);
        }
        static double Mod(double a, double m) { a %= m; return a < 0 ? a + m : a; }
        static Bitmap Sprite(string kind, Color c) {
            string key = kind + c.ToArgb(); Bitmap b; if (sprites.TryGetValue(key, out b)) return b;
            b = new Bitmap(32, 32, PixelFormat.Format32bppPArgb);
            using (Graphics g = Graphics.FromImage(b)) using (SolidBrush f = new SolidBrush(c)) using (GraphicsPath p = new GraphicsPath()) {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                if (kind == "heart") { p.AddBezier(16f, 28f, 0f, 16f, 8f, 1f, 16f, 9f); p.AddBezier(16f, 9f, 24f, 1f, 32f, 16f, 16f, 28f); g.FillPath(f, p); }
                else if (kind == "petal") { p.AddBezier(16f, 2f, 30f, 8f, 28f, 26f, 16f, 30f); p.AddBezier(16f, 30f, 4f, 26f, 2f, 8f, 13f, 4f); p.AddLine(13f, 4f, 16f, 9f); p.AddLine(16f, 9f, 16f, 2f); g.FillPath(f, p); using (SolidBrush v = new SolidBrush(Color.FromArgb(c.A / 2, Color.White))) g.FillEllipse(v, 12, 12, 6, 10); }
                else { using (Pen r = new Pen(c, 2)) g.DrawEllipse(r, 2, 2, 27, 27); using (SolidBrush i = new SolidBrush(Color.FromArgb(c.A * 18 / 100, c))) g.FillEllipse(i, 2, 2, 27, 27); using (SolidBrush s = new SolidBrush(Color.FromArgb(Math.Min(255, c.A * 14 / 10), Color.White))) g.FillEllipse(s, 8, 7, 7, 5); }
            }
            sprites[key] = b; return b;
        }
        static Bitmap Curtains(double t, bool light, int amount, Color[] c) {
            int key = c[0].ToArgb() ^ c[1].ToArgb() * 3 ^ amount;
            if (aurora == null) { aurora = new Bitmap(160, 90, PixelFormat.Format32bppPArgb); auroraLight = new Bitmap(160, 90, PixelFormat.Format32bppPArgb); }
            if (t != auroraTime || key != auroraKey) {
                auroraTime = t; auroraKey = key; const int w = 160, h = 90;
                for (int m = 0; m < 2; m++) using (Graphics g = Graphics.FromImage(m == 0 ? aurora : auroraLight)) {
                    g.Clear(Color.Transparent); g.SmoothingMode = SmoothingMode.AntiAlias; int alpha = (int)((m == 1 ? 55 : 95) * (amount == 1 ? 0.6 : 1.0));
                    for (int k = 0; k < 3; k++) {
                        PointF[] pts = new PointF[36]; double by = h * (0.12 + 0.13 * k);
                        for (int i = 0; i < 18; i++) { double x = i * 10.0 - 5, y = by + 0.12 * h * Math.Sin(x / 19 + t * 0.45 + k * 1.7) + 0.05 * h * Math.Sin(x / 7 - t * 0.7 + k * 2.3); pts[i] = new PointF((float)x, (float)y); pts[35 - i] = new PointF((float)x, (float)(y + h * 0.38)); }
                        using (LinearGradientBrush b = new LinearGradientBrush(new RectangleF(0, (float)(by - 0.2 * h), w, h * 0.62f), Color.FromArgb(alpha, c[k]), Color.FromArgb(0, c[k]), 90f)) g.FillPolygon(b, pts);
                    }
                }
            }
            return light ? auroraLight : aurora;
        }
        public static GraphicsPath Rounded(float x, float y, float w, float h, float d) {
            GraphicsPath p = new GraphicsPath(); p.AddArc(x, y, d, d, 180, 90); p.AddArc(x + w - d, y, d, d, 270, 90); p.AddArc(x + w - d, y + h - d, d, d, 0, 90); p.AddArc(x, y + h - d, d, d, 90, 90); p.CloseFigure(); return p;
        }
        // page background, painted once per size and theme
        static Bitmap wash; static int washKey;
        public static void Wash(Graphics g, int w, int h, Color a, Color b) {
            if (w < 1 || h < 1) return; int key = a.ToArgb() ^ b.ToArgb() * 7;
            if (wash == null || wash.Width != w || wash.Height != h || washKey != key) {
                if (wash != null) wash.Dispose(); wash = new Bitmap(w, h, PixelFormat.Format32bppPArgb); washKey = key;
                using (Graphics q = Graphics.FromImage(wash)) using (LinearGradientBrush f = new LinearGradientBrush(new Rectangle(0, 0, w, h), a, b, 90f)) q.FillRectangle(f, 0, 0, w, h);
            }
            CompositingMode old = g.CompositingMode; g.CompositingMode = CompositingMode.SourceCopy; g.DrawImageUnscaled(wash, 0, 0); g.CompositingMode = old;
        }
        // colors: 0 glow, 1 accent, 2 accent2
        public static void Draw(Graphics g, int mode, double w, double h, bool light, double off, double t, int amount, Color[] c, bool green) {
            if (amount == 0 || w < 1 || h < 1) return;
            SmoothingMode old = g.SmoothingMode; g.SmoothingMode = SmoothingMode.AntiAlias; InterpolationMode oldI = g.InterpolationMode; g.InterpolationMode = InterpolationMode.Bilinear;
            Color flake = light ? c[1] : Color.White; int every = amount == 1 ? 3 : 1; if (h < 200) every *= 4;   // thin bars need far fewer
            RectangleF clip = g.VisibleClipBounds; double top = clip.Top - 40, bottom = clip.Bottom + 40;
            if (mode == 3) { if (h >= 120) g.DrawImage(Curtains(t, light, amount, c), 0, 0, (int)w, (int)h); }
            else for (int n = 0; n < N; n++) {
                if (X[n] > w + 20) continue; double s = S[n], x = X[n], y, p = P[n];
                switch (mode) {
                    case 1: if (n % (2 * (amount == 1 ? 2 : 1)) != 0) continue; y = Mod(Y[n] + off + t * V[n] * 7, h + 40) - 20; if (y < top || y > bottom) continue; x += 30 - y * 0.22; { double len = 9 + s * 3; g.DrawLine(Line(light ? 60 : 110, flake, 1.2f), (float)x, (float)y, (float)(x - len * 0.22), (float)(y + len)); } break;
                    case 2: if (n % (4 * every) != 0) continue; x += 40 * Math.Sin(t * 0.35 + p) + 14 * Math.Sin(t * 0.9 + p * 2); y = Mod(Y[n] + off * 0.3, h) + 26 * Math.Cos(t * 0.3 + p * 1.3); if (y < top || y > bottom) continue; { double k = 0.5 + 0.5 * Math.Sin(t * 1.6 + p * 3), r = 2 + s * 0.8; Color f = light ? c[1] : Color.FromArgb(255, 214, 110); Dot(g, B((int)(75 * k), f), x, y, r * 2.2); Dot(g, B((int)(250 * k), f), x, y, r / 2); } break;
                    case 4: if (n % (3 * every) != 0) continue; y = Mod(Y[n] + off + t * (14 + s * 5), h + 30) - 15; if (y < top || y > bottom) continue; x += 30 * Math.Sin(t * 0.6 + p) + y * 0.12; { double z = 7 + s * 2.2, f = Math.Abs(Math.Cos(t * 1.3 + p * 2)); bool a = n % 2 == 0; Color pc = light ? (a ? Color.FromArgb(150, 235, 110, 160) : Color.FromArgb(110, 245, 150, 190)) : (a ? Color.FromArgb(200, 255, 180, 210) : Color.FromArgb(160, 255, 140, 190)); g.DrawImage(Sprite("petal", pc), (float)x, (float)y, (float)Math.Max(1.5, z * f), (float)z); } break;
                    case 5: if (n % every != 0) continue; y = Mod(Y[n] + off * 0.5, h); if (y < top || y > bottom) continue; Dot(g, B((int)(50 + 200 * (0.5 + 0.5 * Math.Sin(t * (0.6 + s * 0.25) + p * 5))), flake), x, y, 0.8 + s * 0.45); break;
                    case 6: if (n % (2 * every) != 0) continue; y = h + 10 - Mod(Y[n] + off + t * (18 + s * 8), h + 20); if (y < top || y > bottom) continue; x += 12 * Math.Sin(t * 1.4 + p) + 5 * Math.Sin(t * 3.1 + p * 2); { double k = (0.4 + 0.6 * (0.5 + 0.5 * Math.Sin(t * 6 + p * 4))) * Math.Max(0, Math.Min(1, y / Math.Max(1, h * 0.9))), r = 1 + s * 0.5; Color f = green ? c[2] : light ? Color.FromArgb(230, 110, 40) : Color.FromArgb(255, 150, 60); Dot(g, B((int)(90 * k), f), x, y, r * 2); Dot(g, B((int)(250 * k), f), x, y, r / 2); } break;
                    case 7: if (n % (3 * every) != 0) continue; y = h + 20 - Mod(Y[n] + off + t * (12 + s * 6), h + 40); if (y < top || y > bottom) continue; x += 10 * Math.Sin(t * 1.1 + p); { double z = 6 + s * 3.2, k = 1 + 0.08 * Math.Sin(t * 3 + p); g.DrawImage(Sprite("bubble", light ? Color.FromArgb(140, c[1]) : Color.FromArgb(150, 200, 235, 255)), (float)x, (float)y, (float)(z * k), (float)(z / k)); } break;
                    case 8: if (n % (3 * every) != 0) continue; y = h + 15 - Mod(Y[n] + off + t * (10 + s * 5), h + 30); if (y < top || y > bottom) continue; x += 14 * Math.Sin(t * 0.9 + p); { double z = 7 + s * 2; bool a = n % 2 == 0; Color hc = light ? (a ? Color.FromArgb(130, c[1]) : Color.FromArgb(100, 235, 90, 150)) : (a ? Color.FromArgb(170, 255, 120, 190) : Color.FromArgb(140, 255, 255, 255)); g.DrawImage(Sprite("heart", hc), (float)x, (float)y, (float)z, (float)z); } break;
                    case 10: if (n % (2 * every) != 0) continue; y = Mod(Y[n] + off + t * (26 + s * 9), h + 30) - 15; if (y < top || y > bottom) continue; x += 16 * Math.Sin(t * 1.5 + p); { int k = n / 2 % 5; Color pc = k == 0 ? Color.FromArgb(255, 95, 150) : k == 1 ? Color.FromArgb(255, 205, 70) : k == 2 ? Color.FromArgb(70, 205, 255) : k == 3 ? Color.FromArgb(110, 220, 140) : Color.FromArgb(170, 110, 255); g.FillRectangle(B(200, pc), (float)x, (float)y, (float)((4 + s) * Math.Abs(Math.Cos(t * 3 + p * 3)) + 1), (float)(3 + s)); } break;
                    case 11: if (n % (2 * every) != 0) continue; x += 26 * Math.Sin(t * 0.5 + p); y = h + 10 - Mod(Y[n] + off + t * 9, h + 20); if (y < top || y > bottom) continue; { double k = Math.Pow(Math.Abs(Math.Sin(t * 1.2 + p * 5)), 3), r = 1.5 + s * 1.6 * k; Brush b = B((int)(250 * k), n % 4 == 0 ? c[2] : light ? c[1] : Color.FromArgb(255, 235, 170)); g.FillEllipse(b, (float)(x - r), (float)(y - 0.7), (float)(r * 2), 1.4f); g.FillEllipse(b, (float)(x - 0.7), (float)(y - r), 1.4f, (float)(r * 2)); } break;
                    default: if (n % every != 0) continue; y = Mod(Y[n] + off + t * V[n], h + 10) - 5; if (y < top || y > bottom) continue; x += 10 * Math.Sin(t * 0.8 + p); { int k = Math.Min(3, 1 + (int)((s - 1.5) / 1.2 + 0.5)); g.FillEllipse(B(light ? 25 + 25 * k : 40 + 45 * k, flake), (float)x, (float)y, (float)s, (float)s); } break;
                }
            }
            if (mode == 5 && h >= 120) { double cy = t % 7; if (cy < 0.9) { int seed = (int)Math.Floor(t / 7); double q = cy / 0.9, hx = seed * 397 % 1000 / 1000.0 * w * 0.7 + w * 0.2 - q * 260, hy = seed * 211 % 1000 / 1000.0 * h * 0.4 + q * 120; g.DrawLine(Line((int)(200 * (1 - q)), flake, 2), (float)hx, (float)hy, (float)(hx + 70), (float)(hy - 32)); } }
            g.SmoothingMode = old; g.InterpolationMode = oldI;
        }
    }
}
namespace Xaded {
    // A page that glides when you scroll. It only remembers where it is; the picture is made once and moved.
    public class Page : Panel {
        public double Pos, Target; public int Content; bool drag, swallow; int grab; double lit;
        public Page() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Selectable | ControlStyles.ResizeRedraw, true); }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, string l);
        public static void Cue(Control c, string text) { SendMessage(c.Handle, 0x1501, (IntPtr)1, text); }
        public int ScrollY { get { return -(int)Math.Round(Pos); } }
        int Most { get { return Math.Max(0, Content - ClientSize.Height); } }
        void Go(double y) { Target = Math.Max(0, Math.Min(Most, y)); }
        public void Jump(double y) { Go(y); Pos = Target; Invalidate(); }
        public bool Moving { get { return drag || Math.Abs(Target - Pos) > 0.5; } }
        public bool Step(double dt) {
            Go(Target); lit += ((drag || Moving ? 1 : 0) - lit) * Math.Min(1, dt * 7); double d = Target - Pos;
            if (Math.Abs(d) <= 0.5) { Pos = Target; return false; } Pos += d * (1 - Math.Exp(-dt * 15)); return true;
        }
        Rectangle Thumb() { int h = ClientSize.Height - 12; if (Most == 0) return Rectangle.Empty; int t = Math.Max(44, (int)((double)h * ClientSize.Height / Content)); return new Rectangle(ClientSize.Width - 13, 6 + (int)((h - t) * Pos / Most), 8, t); }
        public void PaintBar(Graphics g, Color c) {
            Rectangle r = Thumb(); if (r.IsEmpty) return; float w = 5 + 3 * (float)lit; float x = r.Right - w;
            using (GraphicsPath p = Fx.Rounded(x, r.Y, w, r.Height, w)) using (SolidBrush b = new SolidBrush(Color.FromArgb(90 + (int)(130 * lit), c))) g.FillPath(b, p);
        }
        protected override void OnMouseWheel(MouseEventArgs e) {
            HandledMouseEventArgs h = e as HandledMouseEventArgs; if (h != null) h.Handled = true; int lines = SystemInformation.MouseWheelScrollLines; if (lines < 1) lines = 8;
            Go(Target - e.Delta / 120.0 * 38 * lines);
        }
        protected override void OnMouseDown(MouseEventArgs e) {
            Focus(); Rectangle r = Thumb(); swallow = false;
            if (!r.IsEmpty && e.Button == MouseButtons.Left && e.X >= ClientSize.Width - 18) { swallow = true; if (e.Y >= r.Top && e.Y <= r.Bottom) { drag = true; grab = e.Y - r.Top; } else Go(Pos + (e.Y < r.Top ? -1 : 1) * ClientSize.Height * 0.85); return; }
            base.OnMouseDown(e);
        }
        protected override void OnMouseMove(MouseEventArgs e) {
            if (drag) { Rectangle r = Thumb(); Go((double)(e.Y - grab - 6) / Math.Max(1, ClientSize.Height - 12 - r.Height) * Most); Pos = Target; return; } base.OnMouseMove(e);
        }
        protected override void OnMouseUp(MouseEventArgs e) { drag = false; if (!swallow) base.OnMouseUp(e); }
        protected override void OnMouseClick(MouseEventArgs e) { if (!swallow) base.OnMouseClick(e); swallow = false; }
        protected override bool IsInputKey(Keys k) { return k == Keys.Up || k == Keys.Down || k == Keys.PageUp || k == Keys.PageDown || k == Keys.Home || k == Keys.End || base.IsInputKey(k); }
        protected override void OnKeyDown(KeyEventArgs e) {
            double page = ClientSize.Height * 0.85; Keys k = e.KeyCode;
            if (k == Keys.Up) Go(Target - 90); else if (k == Keys.Down) Go(Target + 90); else if (k == Keys.PageUp) Go(Target - page); else if (k == Keys.PageDown || k == Keys.Space) Go(Target + page); else if (k == Keys.Home) Go(0); else if (k == Keys.End) Go(Most); else { base.OnKeyDown(e); return; }
            e.Handled = true;
        }
        // Copies the part of the finished picture that is on screen, moved to the exact scroll spot
        public void Show(Graphics g, Bitmap pic, int left, Rectangle hover, double glow, Color c) {
            int y = -ScrollY, h = Math.Min(ClientSize.Height, pic.Height - y); if (h <= 0) return;
            g.DrawImage(pic, new Rectangle(left, 0, pic.Width, h), 0, y, pic.Width, h, GraphicsUnit.Pixel);
            if (!hover.IsEmpty && glow > 0.02) using (GraphicsPath p = Fx.Rounded(hover.X, hover.Y - y, hover.Width, hover.Height, Math.Min(22, Math.Min(hover.Height, hover.Width)))) using (SolidBrush f = new SolidBrush(Color.FromArgb((int)(26 * glow), c))) using (Pen o = new Pen(Color.FromArgb((int)(225 * glow), c), 2)) { g.FillPath(f, p); g.DrawPath(o, p); }
            PaintBar(g, c);
        }
    }
    // Keeps every frame in step with the screen instead of an uneven clock
    public static class Pump {
        [DllImport("dwmapi.dll")] static extern int DwmFlush(); [DllImport("user32.dll")] static extern uint GetQueueStatus(uint flags);
        static volatile bool busy, stop; static int waited;
        public static void Stop() { stop = true; }
        public static void Start(Control form, Action tick) {
            stop = false; MethodInvoker run = delegate { try { if (waited < 6 && (GetQueueStatus(0x20) >> 16 & 0x20) != 0) { waited++; return; } waited = 0; tick(); }   // let everything finish painting first
            finally { busy = false; } };
            Thread t = new Thread(delegate() {
                Stopwatch w = Stopwatch.StartNew(); double last = 0; bool synced = true;
                while (!stop) {
                    double before = w.Elapsed.TotalMilliseconds;
                    if (synced) { try { if (DwmFlush() != 0) synced = false; } catch (Exception) { synced = false; } }
                    double now = w.Elapsed.TotalMilliseconds; if (now - before < 1) Thread.Sleep(2);
                    now = w.Elapsed.TotalMilliseconds; if (busy || now - last < 12) continue; last = now;
                    try { if (form.IsDisposed) return; if (!form.IsHandleCreated) { Thread.Sleep(50); continue; } busy = true; form.BeginInvoke(run); } catch (Exception) { busy = false; Thread.Sleep(50); }
                }
            });
            t.IsBackground = true; t.Name = "frames"; t.Start();
        }
    }
}
"@
[Xaded.Fx]::Init(200, 11) } catch { $fxReady = $false; try { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "effects: $_" } catch { } }
function Draw-Snow($g, $width, $height, $brushes, $offset) {
    if (-not $fxReady -or [int]$settings.Snow -eq 0) { return }
    $mode = Get-EffectMode
    [Xaded.Fx]::Draw($g, $mode, $width, $height, [object]::ReferenceEquals($brushes, $snowViolet), $offset, $snow.t, [int]$settings.Snow, [Drawing.Color[]]@($theme.Glow, $theme.Accent, $theme.Accent2), ($mode -eq 6 -and [int]$settings.Weather -eq 9 -and [string]$settings.Theme -eq 'Toxic'))
}
# Fast file scanner: finds programs and checks them on several cores at once
try { Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
namespace Xaded {
    public class Found { public FileInfo File; public bool Hidden; }
    // What was seen in a file: rule number -> the exact text that matched
    public class Report {
        public Dictionary<int, string> Seen = new Dictionary<int, string>(); public SortedSet<string> Names = new SortedSet<string>(StringComparer.OrdinalIgnoreCase); public SortedSet<string> Code = new SortedSet<string>(StringComparer.OrdinalIgnoreCase);
        public string Why = ""; public List<string> Hooks = new List<string>();   // why a file could not be read, and full webhook addresses
        public bool Packed; public int Parts; public bool Empty { get { return Seen.Count == 0 && !Packed; } }
    }
    public class ScanJob {
        public volatile bool Cancel; public volatile bool OutOfTime; public int Done; public int Total; public int Denied; public int Ignored; public long Bytes; public long AllBytes; public string Current = "";
        public ConcurrentDictionary<string, Report> Hits = new ConcurrentDictionary<string, Report>(StringComparer.OrdinalIgnoreCase);
        public ConcurrentQueue<Found> Files = new ConcurrentQueue<Found>();
        internal int Running; public bool Finished { get { return Thread.VolatileRead(ref Running) == 0; } }
    }
    // Looks for every warning sign in one pass over a file, on several cores at once.
    // A quick word search finds candidates, then the real rule is checked right there.
    public static class Scan {
        static Regex[] rules; static int[] go; static int[][] outRule; static readonly object gate = new object(); static string key;
        static byte Low(byte b) { return b >= 65 && b <= 90 ? (byte)(b + 32) : b; }
        public static void Setup(string[] patterns, string[] words) {
            lock (gate) {
                string k = string.Join("\n", patterns); if (k == key) return;
                Regex[] r = new Regex[patterns.Length]; for (int i = 0; i < r.Length; i++) r[i] = new Regex(patterns[i], RegexOptions.IgnoreCase | RegexOptions.CultureInvariant, TimeSpan.FromSeconds(2));
                List<int[]> next = new List<int[]>(); List<List<int>> outs = new List<List<int>>(); List<int> dep = new List<int>();
                next.Add(new int[256]); outs.Add(new List<int>()); dep.Add(0);
                for (int i = 0; i < words.Length; i++) foreach (string w in words[i].Split('\t')) {
                    int s = 0; foreach (char ch in w.ToLowerInvariant()) { int c = (byte)ch; if (next[s][c] == 0) { next[s][c] = next.Count; next.Add(new int[256]); outs.Add(new List<int>()); dep.Add(dep[s] + 1); } s = next[s][c]; }
                    outs[s].Add(i);
                }
                int[] fail = new int[next.Count]; Queue<int> q = new Queue<int>(); for (int c = 0; c < 256; c++) if (next[0][c] != 0) q.Enqueue(next[0][c]);
                while (q.Count > 0) { int s = q.Dequeue(); foreach (int o in outs[fail[s]]) if (!outs[s].Contains(o)) outs[s].Add(o); for (int c = 0; c < 256; c++) { int n = next[s][c]; if (n != 0) { fail[n] = next[fail[s]][c]; q.Enqueue(n); } else next[s][c] = next[fail[s]][c]; } }
                int[] flat = new int[next.Count * 256]; int[][] ou = new int[next.Count][]; for (int s = 0; s < next.Count; s++) { Array.Copy(next[s], 0, flat, s * 256, 256); ou[s] = outs[s].Count > 0 ? outs[s].ToArray() : null; }
                for (int s = 0; s < next.Count; s++) for (int c = 65; c <= 90; c++) flat[s * 256 + c] = flat[s * 256 + c + 32];
                go = flat; outRule = ou; rules = r; key = k;
            }
        }
        // Real text sits among readable characters. A few matching letters inside compressed data are only chance.
        static bool Readable(byte[] b, int n, int from, int to) {
            int a = Math.Max(0, from - 56), z = Math.Min(n, to + 56), ok = 0;
            for (int i = a; i < z; i++) { byte c = b[i]; if ((c >= 32 && c < 127) || c == 9 || c == 10 || c == 13 || c == 1) ok++; }
            return ok >= (z - a) * 0.62;
        }
        static string Clean(string t) { StringBuilder s = new StringBuilder(); foreach (char ch in t) s.Append(ch >= 32 && ch < 127 ? ch : ' '); string r = s.ToString().Trim(); return r.Length > 48 ? r.Substring(0, 48) + "..." : r; }
        static void Look(byte[] data, int length, Report rep, string hidden) {
            Encoding latin = Encoding.GetEncoding(28591); byte[] buf = new byte[length]; int n = 0; for (int i = 0; i < length; i++) {
                byte b = data[i]; if (b != 0) { buf[n++] = b; continue; }
                // a zero inside wide (UTF-16) text is dropped, any other zero ends a word
                bool wide = i > 0 && i + 1 < length && data[i - 1] != 0 && data[i + 1] != 0 && ((i < 2 || data[i - 2] == 0) || (i + 2 < length && data[i + 2] == 0));
                if (!wide && n > 0 && buf[n - 1] != 1) buf[n++] = 1;
            }
            int[] g = go; int[][] o = outRule; int s = 0;
            for (int i = 0; i < n; i++) {
                s = g[(s << 8) | buf[i]]; int[] here = o[s]; if (here == null) continue;
                foreach (int rule in here) {
                    if (rule > 1 && rep.Seen.ContainsKey(rule)) continue;   // rules 0 and 1 name trojans, so every name counts
                    int a = Math.Max(0, i - 260), z = Math.Min(n, i + 260); string win = latin.GetString(buf, a, z - a); int at = i - a;
                    try {
                        for (Match m = rules[rule].Match(win); m.Success; m = m.NextMatch()) {
                            if (m.Index > at || m.Index + m.Length <= at) continue;
                            if (!Readable(buf, n, a + m.Index, a + m.Index + m.Length)) break;
                            string text = Clean(m.Value); if (m.Length > 60 && m.Value.IndexOf("api/webhooks/", StringComparison.OrdinalIgnoreCase) == 0 && rep.Hooks.Count < 5 && !rep.Hooks.Contains(m.Value)) rep.Hooks.Add(m.Value); if (rule == 0) rep.Names.Add(text); else if (rule == 1) rep.Code.Add(text);
                            if (!rep.Seen.ContainsKey(rule)) rep.Seen[rule] = text + hidden; break;
                        }
                    } catch (RegexMatchTimeoutException) { }
                }
            }
        }
        static int Letter(byte c) { return c >= 65 && c <= 90 ? c - 65 : c >= 97 && c <= 122 ? c - 71 : c >= 48 && c <= 57 ? c + 4 : c == 43 ? 62 : c == 47 ? 63 : -1; }
        // Sneaky programs scramble their webhook or commands (base64) or write them backwards. This turns them back into text and checks that.
        static void Decode(byte[] data, int length, Report rep) {
            byte[] b = new byte[length]; int n = 0; for (int i = 0; i < length; i++) if (data[i] != 0) b[n++] = data[i]; else if (n > 0 && b[n - 1] != 1 && !(i > 0 && i + 1 < length && data[i - 1] != 0 && data[i + 1] != 0)) b[n++] = 1;
            using (MemoryStream all = new MemoryStream()) {
                byte[] gap = Encoding.ASCII.GetBytes(new string(' ', 60));
                for (int i = 0; i < n;) {
                    if (Letter(b[i]) < 0) { i++; continue; }
                    int s = i; while (i < n && Letter(b[i]) >= 0) i++;
                    int len = Math.Min(i - s, 40000000); if (len < 24) continue;
                    byte[] o = new byte[len * 3 / 4 + 3]; int k = 0, acc = 0, bits = 0, good = 0, look = 0;
                    for (int j = s; j < s + len; j++) {
                        acc = ((acc << 6) | Letter(b[j])) & 0xFFFFFF; bits += 6;
                        if (bits >= 8) { bits -= 8; byte v = (byte)(acc >> bits); o[k++] = v; if (look < 48) { look++; if ((v >= 32 && v < 127) || v == 10 || v == 13 || v == 9 || v == 0) good++; } }
                        if (k == 48 && good < 42 && !(o[0] == 77 && o[1] == 90)) break;
                    }
                    if (good < look * 0.9 && !(k > 1 && o[0] == 77 && o[1] == 90)) continue;
                    all.Write(gap, 0, 60); all.Write(o, 0, k); all.Write(gap, 0, 60); if (all.Length > 60000000) break;
                }
                byte[] back = Encoding.ASCII.GetBytes("skoohbew/ipa/moc.");
                for (int i = 0; i + back.Length < n; i++) { if (b[i] != 115 || b[i + 1] != 107) continue; int m = 0; while (m < back.Length && b[i + m] == back[m]) m++; if (m < back.Length) continue; all.Write(gap, 0, 60); for (int j = Math.Min(n - 1, i + 60); j >= Math.Max(0, i - 110); j--) all.WriteByte(b[j]); all.Write(gap, 0, 60); }
                if (all.Length > 0) Look(all.GetBuffer(), (int)all.Length, rep, " (scrambled to hide it)");
            }
        }
        // Programs can carry compressed parts inside themselves. This opens zip and zlib parts and looks in there too.
        static void Unpack(byte[] d, int length, Report rep) {
            DateTime stop = DateTime.UtcNow.AddSeconds(5); long total = 0; byte[] outb = new byte[1 << 16];
            for (int i = 0; i + 34 < length && rep.Parts < 600 && total < 120000000; i++) {
                int start = -1;
                if (d[i] == 0x50 && d[i + 1] == 0x4B && d[i + 2] == 3 && d[i + 3] == 4 && d[i + 8] == 8 && (d[i + 6] & 1) == 0) start = i + 30 + d[i + 26] + d[i + 27] * 256 + d[i + 28] + d[i + 29] * 256;
                else if (d[i] == 0x78 && (d[i + 1] == 0x9C || d[i + 1] == 0xDA || d[i + 1] == 0x01 || d[i + 1] == 0x5E)) start = i + 2;
                else if (d[i] == 0x1F && d[i + 1] == 0x8B && d[i + 2] == 8 && d[i + 3] == 0) start = i + 10;
                if (start < 0 || start >= length) continue;
                if (DateTime.UtcNow > stop) return;
                using (MemoryStream got = new MemoryStream()) {
                    try { using (DeflateStream z = new DeflateStream(new MemoryStream(d, start, length - start, false), CompressionMode.Decompress)) { int r; while (got.Length < 32000000 && (r = z.Read(outb, 0, outb.Length)) > 0) got.Write(outb, 0, r); } } catch (Exception) { if (got.Length < 4096) continue; }
                    if (got.Length < 200) continue;
                    total += got.Length; rep.Parts++; Look(got.GetBuffer(), (int)got.Length, rep, " (in a hidden packed part)"); Decode(got.GetBuffer(), (int)got.Length, rep);
                }
            }
        }
        public static Report Check(byte[] data, int length, bool deep) {
            Report rep = new Report(); Look(data, length, rep, ""); Decode(data, length, rep); rep.Packed = IsPacked(data, length) | Layout(data, length, rep, deep); if (deep) Unpack(data, length, rep); return rep;
        }
        static int I2(byte[] d, int p) { return d[p] | d[p + 1] << 8; }
        static uint I4(byte[] d, int p) { return BitConverter.ToUInt32(d, p); }
        // How random data looks, 0 to 8. Encrypted or squeezed code is close to 8, normal code is around 6.
        static double Entropy(byte[] d, int from, int to) { int[] n = new int[256]; for (int i = from; i < to; i++) n[d[i]]++; double e = 0, all = to - from; foreach (int k in n) if (k > 0) e -= k / all * Math.Log(k / all, 2); return e; }
        // Reads the program's own layout: is its code encrypted, and does it carry files inside itself (.NET)?
        static bool Layout(byte[] d, int length, Report rep, bool deep) {
            try {
                if (length < 512 || d[0] != 77 || d[1] != 90) return false;
                int pe = (int)I4(d, 60); if (pe <= 0 || pe + 264 > length || I4(d, pe) != 0x4550) return false;
                int count = I2(d, pe + 6), opt = pe + 24, table = opt + I2(d, pe + 20), dirs = opt + (I2(d, opt) == 0x20B ? 112 : 96);
                int netAt = -1, resAt = 0, resEnd = 0; uint netRva = I4(d, dirs + 14 * 8);
                Func<uint, int> place = delegate(uint rva) { for (int k = 0; k < count; k++) { int s = table + k * 40; if (s + 40 > length) break; uint va = I4(d, s + 12), raw = I4(d, s + 16); if (rva >= va && rva < va + raw) return (int)(I4(d, s + 20) + rva - va); } return -1; };
                if (netRva != 0) netAt = place(netRva);
                if (netAt > 0 && netAt + 32 < length) { resAt = place(I4(d, netAt + 24)); if (resAt > 0) resEnd = (int)Math.Min((long)length, (long)resAt + I4(d, netAt + 28)); else resAt = 0; }
                if (deep && resAt > 0) {
                    int p = resAt; byte[] part = new byte[1 << 16];
                    while (p + 4 < resEnd && rep.Parts < 600) {
                        long len = I4(d, p); int start = p + 4; if (len <= 0 || start + len > resEnd) break;
                        using (MemoryStream got = new MemoryStream()) {
                            try { using (DeflateStream z = new DeflateStream(new MemoryStream(d, start, (int)len, false), CompressionMode.Decompress)) { int r; while (got.Length < 32000000 && (r = z.Read(part, 0, part.Length)) > 0) got.Write(part, 0, r); } } catch (Exception) { }
                            if (got.Length > 1000) { rep.Parts++; Look(got.GetBuffer(), (int)got.Length, rep, " (in a hidden packed part)"); Decode(got.GetBuffer(), (int)got.Length, rep); }
                        }
                        p = start + (int)len; p = resAt + ((p - resAt + 7) & ~7);
                    }
                }
                for (int k = 0; k < count; k++) {
                    int s = table + k * 40; if (s + 40 > length) break; if ((I4(d, s + 36) & 0x20000000) == 0) continue;
                    long from = I4(d, s + 20), to = Math.Min(length, from + I4(d, s + 16)); if (to - from < 16384 || from < 0) continue;
                    if (resAt > from && resAt < to) { if (resAt - from > 16384 && Entropy(d, (int)from, resAt) > 7.6) return true; if (to - resEnd > 16384 && Entropy(d, resEnd, (int)to) > 7.6) return true; }
                    else if (Entropy(d, (int)from, (int)to) > 7.6) return true;
                }
            } catch (Exception) { }
            return false;
        }
        static bool IsPacked(byte[] data, int length) { return Regex.IsMatch(Encoding.GetEncoding(28591).GetString(data, 0, Math.Min(2048, length)), @"(UPX0|\.vmp[0-9]|\.themida|\.winlice|\.enigma[0-9]|\.MPRESS)"); }
        // Runs Windows' own unpacker (tar.exe) and reads its answer straight from memory, so nothing is ever written to disk
        public static string ArchiveError = "";
        static byte[] Tool(string exe, string args, long max, int seconds) {
            ProcessStartInfo info = new ProcessStartInfo(exe, args); info.UseShellExecute = false; info.CreateNoWindow = true; info.RedirectStandardOutput = true; info.RedirectStandardError = true; info.RedirectStandardInput = true;
            StringBuilder err = new StringBuilder(); MemoryStream got = new MemoryStream();
            using (Process p = Process.Start(info)) {
                p.StandardInput.Close(); p.ErrorDataReceived += delegate(object o, DataReceivedEventArgs e) { if (e.Data != null && err.Length < 2000) lock (err) err.Append(e.Data).Append(' '); }; p.BeginErrorReadLine();
                Timer stop = new Timer(delegate { try { p.Kill(); } catch (Exception) { } }, null, seconds * 1000, Timeout.Infinite);
                byte[] part = new byte[1 << 16]; int r; Stream from = p.StandardOutput.BaseStream;
                while ((r = from.Read(part, 0, part.Length)) > 0) { got.Write(part, 0, r); if (got.Length > max) { try { p.Kill(); } catch (Exception) { } break; } }
                p.WaitForExit(); stop.Dispose();
            }
            ArchiveError = err.ToString(); return got.ToArray();
        }
        static string Arg(string path) { return "\"" + path + "\""; }
        public static string[] ArchiveNames(string tool, string path) { return Encoding.UTF8.GetString(Tool(tool, "-tf " + Arg(path), 4000000, 30)).Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries); }
        public static byte[] ArchiveFile(string tool, string path, string name) {
            StringBuilder safe = new StringBuilder(); foreach (char ch in name) { if (ch == '"') return new byte[0]; safe.Append(ch == '[' || ch == ']' || ch == '*' || ch == '\\' ? '?' : ch); }
            return Tool(tool, "-xOf " + Arg(path) + " -- " + Arg(safe.ToString()), 128000000, 40);
        }
        const int Piece = 48 * 1024 * 1024;
        static Report Read(string path, long size, bool deep, ScanJob job) {
            Report rep = new Report(); bool first = true;
            using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 16, FileOptions.SequentialScan)) {
                byte[] data = new byte[(int)Math.Min(size, Piece)]; int keep = 0;
                while (!job.Cancel) {
                    int got = keep, r; while (got < data.Length && (r = fs.Read(data, got, Math.Min(1 << 20, data.Length - got))) > 0) { got += r; Interlocked.Add(ref job.Bytes, r); if (job.Cancel) return rep; }
                    if (got == keep && !first) break; if (got == 0) break;
                    if (first) { rep.Packed = IsPacked(data, got) | Layout(data, got, rep, deep); first = false; }
                    Look(data, got, rep, ""); Decode(data, got, rep); if (deep) Unpack(data, got, rep);
                    if (got < data.Length || fs.Position >= size) break;
                    keep = 4096; Buffer.BlockCopy(data, got - keep, data, 0, keep);
                }
            }
            return rep;
        }
        static void Run(ScanJob job, int threads, Action body) {
            job.Running = threads;
            for (int i = 0; i < threads; i++) { Thread t = new Thread(delegate() { try { body(); } catch (Exception) { } finally { Interlocked.Decrement(ref job.Running); } }); t.IsBackground = true; t.Priority = ThreadPriority.BelowNormal; t.Start(); }
        }
        public static ScanJob Files(string[] paths, long max, double seconds, int threads) { return Files(paths, max, seconds, threads, false); }
        public static ScanJob Files(string[] paths, long max, double seconds, int threads, bool all) {
            ScanJob job = new ScanJob(); job.Total = paths.Length; int next = -1; DateTime end = DateTime.UtcNow.AddSeconds(seconds);
            Run(job, threads, delegate() {
                int i;
                while (!job.Cancel && (i = Interlocked.Increment(ref next)) < paths.Length) {
                    if (DateTime.UtcNow > end) { job.OutOfTime = true; return; }
                    try {
                        FileInfo f = new FileInfo(paths[i]); job.Current = f.Name;
                        // cheats and their fakes can be big, so files in the usual download spots get a much higher limit
                        bool near = Regex.IsMatch(paths[i], @"[\\/](Downloads|Desktop|Temp|Documents)[\\/]", RegexOptions.IgnoreCase); long cap = near ? Math.Max(max, 300000000) : max;
                        Report rep = new Report();
                        if (!f.Exists) rep.Why = "gone"; else if (f.Length == 0) rep.Why = "empty"; else if (f.Length > cap) rep.Why = "big";
                        else rep = Read(paths[i], f.Length, all || (near && f.Length <= 150000000), job);
                        if (job.Cancel) return;
                        job.Hits[paths[i]] = rep;
                    } catch (Exception) { Report rep = new Report(); rep.Why = "locked"; job.Hits[paths[i]] = rep; }
                    Interlocked.Increment(ref job.Done);
                }
            });
            return job;
        }
        // Search: which entries hold every word, and (with since) are newer than the last scan
        public static int[] Match(string[] paths, string[] vals, string[] words, long since, int max) {
            List<int> hit = new List<int>();
            for (int i = 0; i < paths.Length && hit.Count < max; i++) {
                bool ok = true; foreach (string w in words) if (paths[i].IndexOf(w, StringComparison.OrdinalIgnoreCase) < 0) { ok = false; break; }
                if (ok && since > 0) { int bar = vals[i].IndexOf('|'); long t; ok = bar > 0 && vals[i][0] != 'S' && long.TryParse(vals[i].Substring(bar + 1), out t) && t > since; }
                if (ok) hit.Add(i);
            }
            return hit.ToArray();
        }
        // Web addresses written inside a file, without the ones every program has
        public static string[] Links(string path) {
            SortedSet<string> seen = new SortedSet<string>(StringComparer.OrdinalIgnoreCase); Encoding latin = Encoding.GetEncoding(28591); byte[] data = new byte[8000000];
            Regex web = new Regex(@"(?:https?|wss?)://([\w-]+(?:\.[\w-]+)+)(?::\d{2,5})?(?:/[\w./?=&%~+-]{0,60})?", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
            Regex dull = new Regex(@"(^|\.)(w3\.org|microsoft\.com|windows\.com|digicert\.com|verisign\.com|symantec\.com|symcb\.com|symcd\.com|thawte\.com|globalsign\.(com|net)|sectigo\.com|comodoca\.com|usertrust\.com|entrust\.net|letsencrypt\.org|lencr\.org|xml\.org|xmlsoap\.org|openxmlformats\.org|adobe\.com|purl\.org|python\.org|openssl\.org|apache\.org|mozilla\.org|gnu\.org|oasis-open\.org|example\.com)`$", RegexOptions.IgnoreCase);
            using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
                int r; long total = 0;
                while ((r = fs.Read(data, 0, data.Length)) > 0 && total < 150000000 && seen.Count < 400) {
                    total += r; byte[] b = new byte[r]; int n = 0; for (int i = 0; i < r; i++) { if (data[i] != 0) b[n++] = data[i]; else if (n > 0 && b[n - 1] != 1 && !(i > 0 && i + 1 < r && data[i - 1] != 0 && data[i + 1] != 0 && ((i > 1 && data[i - 2] == 0) || (i + 2 < r && data[i + 2] == 0)))) b[n++] = 1; }
                    for (Match m = web.Match(latin.GetString(b, 0, n)); m.Success && seen.Count < 400; m = m.NextMatch()) if (!dull.IsMatch(m.Groups[1].Value)) seen.Add(m.Value.TrimEnd('.', '/', '?', '&'));
                }
            }
            string[] o = new string[seen.Count]; seen.CopyTo(o); return o;
        }
        public static ScanJob Walk(string[] roots, string[] skip, double seconds, int threads) {
            ScanJob job = new ScanJob(); DateTime end = DateTime.UtcNow.AddSeconds(seconds); SortedSet<string> no = new SortedSet<string>(skip, StringComparer.OrdinalIgnoreCase);
            SortedSet<string> ext = new SortedSet<string>(new string[] { ".exe", ".scr", ".com", ".dll", ".bat", ".cmd", ".vbs", ".js", ".ps1", ".hta", ".jar", ".msi", ".py", ".pyw" }, StringComparer.OrdinalIgnoreCase);
            ConcurrentStack<KeyValuePair<DirectoryInfo, bool>> todo = new ConcurrentStack<KeyValuePair<DirectoryInfo, bool>>(); int open = 0;
            foreach (string r in roots) { todo.Push(new KeyValuePair<DirectoryInfo, bool>(new DirectoryInfo(r), false)); open++; }
            int[] left = new int[] { open };
            Run(job, threads, delegate() {
                KeyValuePair<DirectoryInfo, bool> e;
                while (!job.Cancel && Thread.VolatileRead(ref left[0]) > 0) {
                    if (DateTime.UtcNow > end) { job.OutOfTime = true; return; }
                    if (!todo.TryPop(out e)) { Thread.Sleep(1); continue; }
                    try {
                        job.Current = e.Key.Name;
                        foreach (FileSystemInfo it in e.Key.EnumerateFileSystemInfos()) {
                            Interlocked.Increment(ref job.Done); FileAttributes at = it.Attributes; bool hidden = (at & FileAttributes.Hidden) != 0;
                            if ((at & FileAttributes.Directory) != 0) {
                                if ((at & FileAttributes.ReparsePoint) != 0 || it.Name == "node_modules" || it.Name == ".git") continue;
                                if (no.Count > 0 && no.Contains(it.FullName.TrimEnd('\\'))) { Interlocked.Increment(ref job.Ignored); continue; }
                                Interlocked.Increment(ref left[0]); todo.Push(new KeyValuePair<DirectoryInfo, bool>((DirectoryInfo)it, e.Value || (hidden && it.Name != "AppData" && it.Name != "ProgramData")));
                            } else if (ext.Contains(it.Extension)) { Found f = new Found(); f.File = (FileInfo)it; f.Hidden = e.Value || hidden; job.Files.Enqueue(f); }
                        }
                    } catch (Exception) { Interlocked.Increment(ref job.Denied); }
                    Interlocked.Decrement(ref left[0]);
                }
            });
            return job;
        }
    }
    // Live watch: notes program files that appear or change while a program runs
    public class FolderWatch {
        public ConcurrentQueue<string> Seen = new ConcurrentQueue<string>(); public int Others; List<FileSystemWatcher> all = new List<FileSystemWatcher>();
        static readonly Regex kind = new Regex(@"\.(exe|dll|scr|com|bat|cmd|ps1|vbs|js|hta|sys|lnk|msi|jar)`$", RegexOptions.IgnoreCase);
        void Note(string path, string what) { if (kind.IsMatch(path) || path.IndexOf("\\Startup\\", StringComparison.OrdinalIgnoreCase) >= 0) { if (Seen.Count < 5000) Seen.Enqueue(what + "|" + path); } else Interlocked.Increment(ref Others); }
        public FolderWatch(string[] roots) {
            foreach (string r in roots) {
                try {
                    FileSystemWatcher w = new FileSystemWatcher(r); w.IncludeSubdirectories = true; w.InternalBufferSize = 65536; w.NotifyFilter = NotifyFilters.FileName | NotifyFilters.LastWrite;
                    w.Created += delegate(object o, FileSystemEventArgs e) { Note(e.FullPath, "new"); }; w.Changed += delegate(object o, FileSystemEventArgs e) { Note(e.FullPath, "changed"); }; w.Renamed += delegate(object o, RenamedEventArgs e) { Note(e.FullPath, "new"); };
                    w.EnableRaisingEvents = true; all.Add(w);
                } catch (Exception) { }
            }
        }
        public void Stop() { foreach (FileSystemWatcher w in all) { try { w.EnableRaisingEvents = false; w.Dispose(); } catch (Exception) { } } all.Clear(); }
    }
}
"@ } catch { try { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "scanner: $_" } catch { } }
# Which effect each theme uses when "Match theme" is picked
$themeEffects = @{ 'Violet Night' = 5; 'Sakura' = 4; 'Ocean' = 7; 'Toxic' = 6; 'Blood Moon' = 6; 'Mono' = 0; 'Custom' = 0; 'XADED Secret' = 8 }
function Get-EffectMode {
    if ($season.name) { return $seasons[$season.name].Effect }
    $mode = [int]$settings.Weather
    if ($mode -eq 9) { $mode = if ($themeEffects.ContainsKey([string]$settings.Theme)) { $themeEffects[[string]$settings.Theme] } else { 0 } }
    $mode
}
# Tabs
$iconFamily = $fonts.Families | Where-Object Name -eq 'Xaded Icons' | Select-Object -First 1
$iconMap = @{ 0x1F6E1 = 0xE134; 0x2728 = 0xE135; 0x1F50D = 0xE12F; 0x1F512 = 0xE123; 0x2B50 = 0xE136; 0x1F9F9 = 0xE103; 0x1F680 = 0xE12D; 0x1F527 = 0xE13E; 0x1F525 = 0xE114; 0x1F381 = 0xE119; 0x2705 = 0xE109; 0x1F9E9 = 0xE12C; 0x1F4CA = 0xE106; 0x1F4C2 = 0xE115; 0x1F441 = 0xE10F; 0x1F198 = 0xE120; 0x2B06 = 0xE100; 0x26A1 = 0xE13F; 0x26A0 = 0xE139; 0x2699 = 0xE131; 0x2696 = 0xE12E; 0x21A9 = 0xE13A; 0x1F989 = 0xE127; 0x1F92B = 0xE11E; 0x1F608 = 0xE118; 0x1F5D1 = 0xE138; 0x1F552 = 0xE11C; 0x1F551 = 0xE11C; 0x1F517 = 0xE122; 0x1F514 = 0xE101; 0x1F510 = 0xE11E; 0x1F4F8 = 0xE105; 0x1F4F7 = 0xE105; 0x1F4E5 = 0xE10E; 0x1F4E3 = 0xE124; 0x1F4DD = 0xE112; 0x1F4D6 = 0xE102; 0x1F4CC = 0xE12A; 0x1F4CB = 0xE10A; 0x1F4C5 = 0xE104; 0x1F4AF = 0xE117; 0x1F4AC = 0xE125; 0x1F4A1 = 0xE121; 0x1F496 = 0xE11B; 0x1F440 = 0xE10F; 0x1F3E0 = 0xE11D; 0x1F3C1 = 0xE113; 0x1F3B5 = 0xE128; 0x1F3AF = 0xE137; 0x1F3A8 = 0xE129; 0x1F3A5 = 0xE13D; 0x1F319 = 0xE127; 0x1F310 = 0xE11A; 0x1F30A = 0xE13C; 'check' = 0xE107; 'send' = 0xE130; 'copy' = 0xE10C; 'keyboard' = 0xE11F; 'monitor' = 0xE126; 'cpu' = 0xE10D; 'key-round' = 0xE11E; 'gamepad-2' = 0xE116; 'file-lock' = 0xE110; 'play' = 0xE12B; 'share-2' = 0xE132; 'file-text' = 0xE112; 'chevron-right' = 0xE108; 'file-search' = 0xE111; 'compass' = 0xE10B; 'shield-alert' = 0xE133 }
function Icon($code) { if ($iconFamily -and $iconMap.ContainsKey($code)) { [string][char]$iconMap[$code] } elseif ($code -is [string]) { '' } else { [char]::ConvertFromUtf32($code) } }
$tabIcons = (Icon 0x1F3E0), (Icon 0x1F50D), (Icon 0x1F6E1), (Icon 0x2728), (Icon 0x1F4D6)
$tabLabels = 'Home', (L 'What will this scan?'), (L 'What this detects!'), (L 'Credits'), (L 'READ BEFORE CONTINUING')
if ($iconFamily) { $emojiFont = New-Object Drawing.Font($iconFamily, [single]12.5); $emojiBig = New-Object Drawing.Font($iconFamily, [single]19) } else { $emojiFont = New-Object Drawing.Font('Segoe UI Emoji', 10); $emojiBig = New-Object Drawing.Font('Segoe UI Emoji', 18) }
$iconMid = New-Object Drawing.StringFormat; $iconMid.Alignment = 'Center'; $iconMid.LineAlignment = 'Center'; $iconMid.FormatFlags = 'NoWrap, NoClip'
$measure = [Drawing.Graphics]::FromImage((New-Object Drawing.Bitmap(1,1)))
$measure.TextRenderingHint = 'AntiAlias'
foreach ($size in 10.5, 10, 9.5, 9) {
    $tabFont = New-Font $size; $tabFontBold = New-Font $size -Bold
    $widths = @(for ($n = 0; $n -lt $tabLabels.Count; $n++) { [int]$measure.MeasureString($tabLabels[$n], $tabFontBold).Width + 44 })
    $total = ($widths | Measure-Object -Sum).Sum + 6 * ($tabLabels.Count - 1)
    if ($total -le 864) { break }
}
$x = [int]((880 - $total) / 2)
$tabAreas = @(for ($n = 0; $n -lt $tabLabels.Count; $n++) { New-Object Drawing.Rectangle($x, 14, $widths[$n], 34); $x += $widths[$n] + 6 })

$pages = @{
    1 = @{ Title = (L 'What will this scan?'); Sub = (L 'Everything a check looks at'); Accent = @(80,230,255); Note = ''
           Items = @(
             @((L 'Inside unverified programs'), (L 'Looks inside programs without a verified publisher for signs of RATs, keyloggers, stealers, crypto miners and file lockers.')),
             @((L 'Hidden folders and disguised files'), (L 'Searches hidden places and catches tricks like photo.jpg.exe.')),
             @((L 'Startup'), (L 'Registry entries, scheduled tasks, services, hidden triggers, login settings and launch hijacks.')),
             @((L 'Running programs and connections'), (L 'What is running right now, how hard it works your processor, and what it connects to.')),
             @((L 'Browser extensions'), (L 'Every Chrome, Edge, Brave and Opera extension, and what each one is allowed to do.'))) }
    2 = @{ Title = (L 'What this detects!'); Sub = (L 'Warning signs it looks for'); Accent = @(165,125,255)
           Note = 'Xaded Unmask finds these itself. These are warning signs, not proof, and no scanner catches everything. This app never deletes or quarantines anything unless you press the button.'
           Items = @(
             @((L 'Remote access tools (RATs)'), (L 'Known RAT names, free tunnel addresses, RAT ports, and unverified programs that start with Windows and go online.')),
             @((L 'Keyloggers and stealers'), (L 'Keyboard watching paired with key logs or sending data out, and programs that go after passwords, cookies, Discord tokens and Roblox logins.')),
             @((L 'Crypto miners'), (L 'Mining pool addresses, miner settings, known miners and heavy processor use.')),
             @((L 'File lockers (ransomware)'), (L 'Commands that delete Windows backups, and ransom note wording.'))) }
    3 = @{ Title = 'Info'; Sub = 'How the checker decides what to flag. Click a question.'; Accent = @(80,230,255); Note = ''
           Items = @(
             @('How do you spot remote access tools (RATs)?', "A RAT lets a stranger control your PC from somewhere else, so it always needs a way to talk over the internet. We check every connection and listening port and which program owns it. Ports like 4444 or 1337 are hacker favorites, and 3389 or 5900 mean remote desktop is on. We also look inside unverified programs for known RAT names and free tunnel addresses like ngrok or DuckDNS, and flag unverified programs that start with Windows and go online."),
             @('Do you check the firewall?', "Yes. We check that Windows Firewall is on, look for rules that block your antivirus, and look inside every program that is allowed to receive connections. A program being allowed is normal, so we only warn you if the program itself has harmful signs."),
             @('How do I know a file was really checked?', "After a scan, press Search this scan and type its name. You see if it was checked and clean, only partly readable, or not checked and why. Files in Downloads and on your Desktop are checked up to 300 MB, others up to 32 MB in a Quick Check and 64 MB in a Full Check. Anything else can be dropped on Check a file."),
             @('Are false positives safe to use?', "It depends on what we could check, so every row says it. Every file gets one of four verdicts. MALICIOUS needs known trojan code, or at least two different kinds of proof. SUSPICIOUS has some signs, but not enough to be sure. We say how bad it would be and how sure we are separately. Using a lot of processor, being unsigned, or sitting in AppData or Temp never makes anything malicious. UNKNOWN means we found nothing harmful, but part of it is hidden, so look it up on VirusTotal once. CLEAN means we read the whole file and found nothing harmful. The False positives tab shows clean and unknown files that antivirus apps will flag anyway. REMOVED means it is already gone and nobody can check it now. If you download it again, drop it on Check a file before you open it."),
             @('Why was my cheat not flagged?', "Because we found nothing harmful in it. Reading game memory, injecting and watching hotkeys are normal for cheats, so we do not warn about those alone. We warn when it steals logins, records typing, mines, locks files or carries trojan code. When you check a single file we list both kinds separately, and if it is packed or encrypted we say we could not see everything. No scanner catches all malware."),
             @('How do you spot keyloggers?', "A keylogger records what you type to steal passwords. It hooks into the keyboard, saves the keys, then sends them somewhere, often a Discord webhook or a Telegram bot. Games and cheat menus read keys too, for hotkeys, so reading key presses alone is never enough. A red warning needs all of it together: watching keys, saving them, and usually somewhere to send them. Anything less is only marked as possible."),
             @('How do you spot password stealers?', "Stealers grab saved browser passwords, cookies, Discord tokens, crypto wallets and your Roblox login cookie, then send them to the attacker. We flag a file when it goes after several of these, or goes after one and also sends data out through a Discord webhook or Telegram bot."),
             @('How do you spot crypto miners?', "A miner secretly uses your processor or graphics card to earn money for someone else, making your PC hot, loud and slow. We look inside files for mining pool addresses (stratum+tcp://), miner settings and known miners like XMRig, and watch for unverified programs in hidden app folders working your processor hard."),
             @('How do you spot file lockers (ransomware)?', "Ransomware locks your files and demands payment to unlock them. Before it strikes, it usually deletes Windows' backup copies so you cannot restore anything. We look inside unverified programs for those backup-deleting commands and for ransom note wording."),
             @('What about cheats and folders Defender ignores?', "Cheats often ask you to add a Defender exclusion, which is exactly what malware wants too. We look inside everything in those folders for all the signs above, plus switching Defender off. A folder stays grey when nothing harmful is inside and turns red when something is. Packed or encrypted cheats can hide what they do, so we count them in one grey row and a clean result for those means less."),
             @('How are browser extensions rated?', "Under the Extensions filter, every Chrome, Edge, Brave and Opera extension is rated by what it is allowed to do. Reading every website, reading your cookies or rerouting your traffic raises the risk, and so does coming from outside an official store. High risk is not proof of harm, but remove anything you do not use or do not remember adding."),
             @('What do the results mean?', "A file is only flagged when several warning signs line up, and files with nothing relevant are not listed at all. Red means strong signs, so act on these first. Yellow is worth a look but often harmless. Grey is good to know, and green means verified with nothing found. No scanner catches everything, so treat a clean result as good news, not a guarantee.")) }
    4 = @{ Title = (L 'READ BEFORE CONTINUING'); Sub = (L 'Two things to know first'); Accent = @(255,190,70); Note = ''
           Items = @(
             @((L 'Flagged does not mean malware'), (L 'Some legitimate apps add startup entries or run unsigned from AppData. Look up the name before deleting anything.')),
             @((L 'A clean result is not a guarantee'), 'If you think something got in, run a full scan in Windows Security, then change your passwords from a different device and sign out of all sessions.')) }
}
$acc = @{ open = 0; f = 1.0; hover = -1; rects = @{} }

# Fonts and brushes made once, not every frame
$titleFont = New-Font 38 -Bold
$headFont = New-Font 22 -Bold; $subFont = New-Font 11.5
$itemHead = New-Font 12.5 -Bold; $itemBody = New-Font 11; $introNoteFont = New-Font 10.5
$introStartFont = New-Font 17 -Bold; $footFont = New-Font 10
$taglineFont = New-Font 11; foreach ($try in 10.5, 10, 9.5, 9) { if ($measure.MeasureString((L 'Cheats, executors, random downloads: we look inside to see if they''re actually dangerous or just a false positive.'), $taglineFont).Width -le 770) { break }; $taglineFont = New-Font $try }; $taglineInk = Brush 205 195 245
$taglineEmoji = $taglineFont; $devil = ''
$nameFont = New-Font 18 -Bold; $roleFont = New-Font 12; $badgeFont = New-Font 11 -Bold
$typo = [Drawing.StringFormat]::GenericTypographic
$center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
$titleText = 'Xaded Unmask uWu'; $versionFont = New-Font 13 -Bold
$letterWidths = @($titleText.ToCharArray() | ForEach-Object { if ($_ -eq ' ') { 16 } else { $measure.MeasureString([string]$_, $titleFont, 200, $typo).Width + 1 } })
$introWidth = ($letterWidths | Measure-Object -Sum).Sum
$skyArea = New-Object Drawing.Rectangle(0, 0, 880, 700)
$sky = New-Object Drawing.Drawing2D.LinearGradientBrush($skyArea, $theme.Night, $theme.Deep, 90)
$glowPath = New-Object Drawing.Drawing2D.GraphicsPath; $glowPath.AddEllipse(160, 70, 560, 480)
$glow = New-Object Drawing.Drawing2D.PathGradientBrush($glowPath)
$glow.CenterColor = [Drawing.Color]::FromArgb(70, $theme.Accent); $glow.SurroundColors = @([Drawing.Color]::FromArgb(0, $theme.Accent))
$white = [Drawing.Brushes]::White
$softText = Brush 215 208 240; $dimText = Brush 170 160 210; $shadow = (New-Object Drawing.SolidBrush($theme.Accent))
$cardFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(18,255,255,255))
$cardLine = New-Object Drawing.Pen([Drawing.Color]::FromArgb(40,255,255,255), 1)
$wearyPath = Join-Path $here 'weary.png'
$weary = if (Test-Path -LiteralPath $wearyPath) { [Drawing.Image]::FromFile($wearyPath) }

# Thorny vines for the start button: the shape is built once, then only swayed and spun each frame
$vineInk = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(215, 255, 250, 255))   # soft white, so they glow on the button
$flowerCore = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, 255, 70, 140))
function Get-CurvePoint($p, $u) {
    $v = 1 - $u
    $x = $v*$v*$v*$p[0] + 3*$v*$v*$u*$p[2] + 3*$v*$u*$u*$p[4] + $u*$u*$u*$p[6]
    $y = $v*$v*$v*$p[1] + 3*$v*$v*$u*$p[3] + 3*$v*$u*$u*$p[5] + $u*$u*$u*$p[7]
    $dx = 3*$v*$v*($p[2]-$p[0]) + 6*$v*$u*($p[4]-$p[2]) + 3*$u*$u*($p[6]-$p[4])
    $dy = 3*$v*$v*($p[3]-$p[1]) + 6*$v*$u*($p[5]-$p[3]) + 3*$u*$u*($p[7]-$p[5])
    @($x, $y, [Math]::Atan2($dy, $dx))
}
function Add-Tapered($path, $pts, [double]$w0, [double]$w1) {
    $n = $pts.Count; $left = New-Object 'Collections.Generic.List[Drawing.PointF]'; $right = New-Object 'Collections.Generic.List[Drawing.PointF]'
    for ($i = 0; $i -lt $n; $i++) {
        $a = $pts[[Math]::Max([double]0, $i - 1)]; $b = $pts[[Math]::Min($n - 1, $i + 1)]
        $ang = [Math]::Atan2($b[1] - $a[1], $b[0] - $a[0]); $hw = ($w0 + ($w1 - $w0) * $i / ($n - 1)) / 2
        $nx = -[Math]::Sin($ang) * $hw; $ny = [Math]::Cos($ang) * $hw
        $left.Add((New-Object Drawing.PointF(($pts[$i][0] + $nx), ($pts[$i][1] + $ny))))
        $right.Add((New-Object Drawing.PointF(($pts[$i][0] - $nx), ($pts[$i][1] - $ny))))
    }
    $right.Reverse(); $left.AddRange($right); $path.AddPolygon($left.ToArray())
}
function Add-Stem($path, $p, [double]$w0, [double]$w1) { Add-Tapered $path @(for ($i = 0; $i -le 30; $i++) { $c = Get-CurvePoint $p ($i / 30); ,@($c[0], $c[1]) }) $w0 $w1 }
function Add-Spiral($path, [double]$cx, [double]$cy, [double]$r, [double]$start, [double]$turns, [double]$sign, [double]$w0, [double]$w1) {
    Add-Tapered $path @(for ($i = 0; $i -le 40; $i++) { $f = $i / 40; $a = $start + $sign * $f * $turns * 2 * [Math]::PI; $rr = $r * (1 - $f * 0.85); ,@(($cx + [Math]::Cos($a) * $rr), ($cy + [Math]::Sin($a) * $rr)) }) $w0 $w1
}
function Add-Blade($path, [double]$x, [double]$y, [double]$ang, [double]$len, [double]$wid) {
    $c = [Math]::Cos($ang); $s = [Math]::Sin($ang); $pts = New-Object 'Collections.Generic.List[Drawing.PointF]'
    foreach ($half in 1, -1) {
        $range = if ($half -eq 1) { 0..20 } else { 20..0 }
        foreach ($i in $range) {
            $f = $i / 20; $px = $f * $len; $py = -$half * $wid * $(if ($half -eq 1) { 1 } else { 0.55 }) * [Math]::Pow([Math]::Sin([Math]::PI * $f), 0.8) * (1 - 0.3 * $f)
            $pts.Add((New-Object Drawing.PointF(($x + $px * $c - $py * $s), ($y + $px * $s + $py * $c))))
        }
    }
    $path.AddPolygon($pts.ToArray())
}
function Add-Thorn($path, [double]$x, [double]$y, [double]$ang, [double]$len) {
    $bc = [Math]::Cos($ang + [Math]::PI / 2) * 1.4; $bs = [Math]::Sin($ang + [Math]::PI / 2) * 1.4
    $path.AddPolygon([Drawing.PointF[]]@((New-Object Drawing.PointF(($x + $bc), ($y + $bs))), (New-Object Drawing.PointF(($x - $bc), ($y - $bs))), (New-Object Drawing.PointF(($x + [Math]::Cos($ang) * $len), ($y + [Math]::Sin($ang) * $len)))))
}
function New-VineShape($h) {
    $path = New-Object Drawing.Drawing2D.GraphicsPath([Drawing.Drawing2D.FillMode]::Winding)
    $main = @(-4, ($h + 6), 16, ($h - 10), 26, 14, 62, 10)
    Add-Stem $path $main 3.2 0.9
    $end = Get-CurvePoint $main 1.0; Add-Spiral $path ($end[0] + 4) ($end[1] + 5) 6 ($end[2] - [Math]::PI / 2 - 0.3) 1.3 1 1.0 0.3
    $low = @(4, $h, 30, ($h + 2), 50, ($h - 6), 84, ($h - 15))
    Add-Stem $path $low 2.0 0.5
    $end = Get-CurvePoint $low 1.0; Add-Spiral $path ($end[0] - 3) ($end[1] + 5) 5 ($end[2] + [Math]::PI / 2) 1.2 (-1) 0.8 0.25
    $twig = @(22, 20, 30, 6, 44, 2, 52, 12); Add-Stem $path $twig 1.6 0.4
    Add-Spiral $path 30 ($h - 12) 4.5 0.5 1.3 1 0.9 0.25
    foreach ($spec in @(@(0.18, 1), @(0.32, -1), @(0.48, 1), @(0.62, -1), @(0.8, 1))) { $c = Get-CurvePoint $main $spec[0]; Add-Thorn $path $c[0] $c[1] ($c[2] + $spec[1] * 0.9) 4.2 }
    foreach ($spec in @(@(0.26, 0.95, 13), @(0.38, -0.9, 16), @(0.55, 0.95, 14), @(0.72, -0.85, 12), @(0.88, 0.9, 9))) { $c = Get-CurvePoint $main $spec[0]; Add-Blade $path $c[0] $c[1] ($c[2] + $spec[1]) $spec[2] ($spec[2] * 0.28) }
    foreach ($spec in @(@(0.22, 1.0, 10), @(0.3, -1.0, 12), @(0.5, 1.0, 11), @(0.68, -0.95, 10), @(0.85, 0.9, 8))) { $c = Get-CurvePoint $low $spec[0]; Add-Blade $path $c[0] $c[1] ($c[2] + $spec[1]) $spec[2] ($spec[2] * 0.28) }
    foreach ($u in 0.4, 0.7) { $c = Get-CurvePoint $low $u; Add-Thorn $path $c[0] $c[1] ($c[2] - 0.9) 3.2 }
    foreach ($spec in @(@(0.4, -1.0, 8), @(0.7, 1.0, 7))) { $c = Get-CurvePoint $twig $spec[0]; Add-Blade $path $c[0] $c[1] ($c[2] + $spec[1]) $spec[2] ($spec[2] * 0.28) }
    foreach ($dot in @(@(36, ($h - 4), 0.9), @(58, 6, 0.7), @(8, 10, 0.8), @(70, ($h - 4), 0.6))) { $path.AddEllipse([single]($dot[0] - $dot[2]), [single]($dot[1] - $dot[2]), [single]($dot[2] * 2), [single]($dot[2] * 2)) }
    $tip = Get-CurvePoint $twig 1.0
    @{ Path = $path; Flowers = @(@($tip[0], $tip[1], 11, 12), @(12, ($h * 0.42), 8, -15)) }
}
$flowerShape = New-Object Drawing.Drawing2D.GraphicsPath([Drawing.Drawing2D.FillMode]::Winding)
for ($k = 0; $k -lt 6; $k++) { Add-Blade $flowerShape 0 0 ($k * [Math]::PI / 3) 1.0 0.32 }
$vineShape = New-VineShape 54

function Draw-VineSide($g, $t) {
    $sway = 1.6 * [Math]::Sin($t * 1.4)
    $g.TranslateTransform(0, 54); $g.RotateTransform([single]$sway); $g.TranslateTransform(0, -54)
    $g.FillPath($vineInk, $vineShape.Path)
    foreach ($f in $vineShape.Flowers) {
        $state = $g.Save()
        $g.TranslateTransform([single]$f[0], [single]$f[1]); $g.RotateTransform([single]($t * $f[3])); $g.ScaleTransform([single]$f[2], [single]$f[2])
        $g.FillPath($vineInk, $flowerShape)
        $g.Restore($state)
        $g.FillEllipse($flowerCore, [single]($f[0] - $f[2] * 0.18), [single]($f[1] - $f[2] * 0.18), [single]($f[2] * 0.36), [single]($f[2] * 0.36))
    }
}
function Draw-Vines($g, $x, $y, $w, $h, $t, $clip) {
    foreach ($mirror in $false, $true) {
        $state = $g.Save()
        $g.SetClip($clip, [Drawing.Drawing2D.CombineMode]::Intersect)
        if ($mirror) { $g.TranslateTransform([single]($x + $w), [single]$y); $g.ScaleTransform([single]-1, [single]($h / 54)) }
        else { $g.TranslateTransform([single]$x, [single]$y); $g.ScaleTransform([single]1, [single]($h / 54)) }
        Draw-VineSide $g $(if ($mirror) { $t + 1.3 } else { $t })
        $g.Restore($state)
    }
}

# A pill button with a soft light around it. $second gives it a second color toward the bottom.
function Draw-GlowPill($g, $x, $y, $w, $h, $color, $hot, $second = $null) {
    if (-not $second) { $second = $color }
    try { [Xaded.Fx]::GlowButton($g, [single]$x, [single]$y, [single]$w, [single]$h, $color, $second, [bool]$hot) } catch { $pill = Get-Rounded $x $y $w $h $h; $b = New-Object Drawing.SolidBrush($color); $g.FillPath($b, $pill); $b.Dispose(); $pill.Dispose() }
}
function Draw-Glow($g, $x, $y, $w, $h, $round, $color, $power = 95, $reach = 7) { try { [Xaded.Fx]::Glow($g, [single]$x, [single]$y, [single]$w, [single]$h, [single]$round, $color, [int]$power, [int]$reach) } catch { } }
function Draw-Pill($g, $x, $y, $w, $h, $hot) {
    $shape = Get-Rounded $x $y $w $h $h
    $area = New-Object Drawing.Rectangle([int]$x, [int]$y, [int]$w, [int]$h)
    $fill = if ($hot) { New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Accent2, $theme.Accent, 0) }
            else { New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Light, $theme.Strong, 90) }
    $g.FillPath($fill, $shape); $fill.Dispose(); $shape
}

$splash.Add_Paint({
    $g = $_.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $t = $anim.t
    $g.FillRectangle($sky, $skyArea)
    $g.FillPath($glow, $glowPath)
    Draw-Snow $g 880 700 $snowWhite 0

    # Tab bar
    for ($n = 0; $n -lt $tabLabels.Count; $n++) {
        $r = $tabAreas[$n]; $on = $anim.tab -eq $n
        if ($on) {
            $shape = Draw-Pill $g $r.X $r.Y $r.Width $r.Height $false
            $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(160, $theme.Glow), 1.5); $g.DrawPath($edge, $shape); $edge.Dispose()
        } else {
            $shape = Get-Rounded $r.X $r.Y $r.Width $r.Height $r.Height
            $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($anim.hoverTab -eq $n) { 40 } else { 16 }), 255, 255, 255))
            $g.FillPath($fill, $shape); $g.DrawPath($cardLine, $shape); $fill.Dispose()
        }
        $shape.Dispose()
        $g.DrawString($tabIcons[$n], $emojiFont, $white, (New-Object Drawing.RectangleF(($r.X + 6), $r.Y, 28, ($r.Height + 1))), $iconMid)
        $label = New-Object Drawing.RectangleF(($r.X + 32), $r.Y, ($r.Width - 22), $r.Height)
        $left = New-Object Drawing.StringFormat; $left.LineAlignment = 'Center'; $left.FormatFlags = 'NoWrap'
        $g.DrawString($tabLabels[$n], $(if ($on) { $tabFontBold } else { $tabFont }), $(if ($on) { $white } else { $softText }), $label, $left)
    }

    Draw-NowPlaying $g
    $g.TranslateTransform(50, 10)
    if ($anim.tab -eq 0) {
        # Bouncing title
        $x = (780 - $introWidth) / 2; $n = 0
        foreach ($letter in $titleText.ToCharArray()) {
            $y = 41 + 4 * [Math]::Sin($t * 3 - $n * 0.45)
            $near = [Math]::Abs($anim.mx - 50 - $x - 14); if ($near -lt 90 -and [Math]::Abs($anim.my - 88) -lt 80 -and -not $settings.Calm) { $y -= 14 * (1 - $near / 90) }
            if ($letter -ne ' ') {
                $g.DrawString([string]$letter, $titleFont, $shadow, [single]($x + 3), [single]($y + 4), $typo)
                $g.DrawString([string]$letter, $titleFont, $white, [single]$x, [single]$y, $typo)
            }
            $x += $letterWidths[$n]; $n++
        }
        # the mask and the version sit together under the name
        $vw = $g.MeasureString('V1.4.2', $versionFont).Width; $mx0 = 390 - ($vw + 62) / 2; $maskInk = New-Object Drawing.SolidBrush([Drawing.Color]::White); Draw-Mask $g ($mx0 + 24) 116 44 $maskInk $theme.Accent; $maskInk.Dispose()
        $g.DrawString('V1.4.2', $versionFont, $softText, (New-Object Drawing.RectangleF(($mx0 + 58), 105, ($vw + 8), 24)), $center)
        # Character card, leaning a little toward the mouse
        $goX = 0.0; $goY = 0.0; if ($anim.mx -gt -900 -and -not $settings.Calm) { $goX = ($anim.mx - 440) / 440.0 * 10; $goY = ($anim.my - 283) / 350.0 * 6 }
        $anim.lx += ($goX - $anim.lx) * 0.12; $anim.ly += ($goY - $anim.ly) * 0.12; $g.TranslateTransform([single]$anim.lx, [single]$anim.ly)
        $since = $clock.Elapsed.TotalSeconds - $hello.start; $react = if ($since -lt 2.6) { $moodImages[$hello.kind] }
        $cy = 142 + 3 * [Math]::Sin($t * 2)
        $haloShape = Get-Rounded 237 ($cy - 8) 306 306 52
        $halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](55 + 25 * [Math]::Sin($t * 3)), $theme.Accent))
        $g.FillPath($halo, $haloShape); $halo.Dispose(); $haloShape.Dispose()
        $frame = Get-Rounded 245 $cy 290 290 44
        if ($react) { $saved = $g.Save(); $g.SetClip($frame, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($react, 245, [int]$cy, 290, 290); $g.Restore($saved) }
        elseif ($gif) {
            $now = Get-GifFrame $t
            $saved = $g.Save(); $g.SetClip($frame); $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'
            $edges = New-Object Drawing.Imaging.ImageAttributes; $edges.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY)
            $g.DrawImage($now, (New-Object Drawing.Rectangle(245, [int]$cy, 290, 290)), 0, 0, $now.Width, $now.Height, [Drawing.GraphicsUnit]::Pixel, $edges)
            $g.Restore($saved); $edges.Dispose()
        } else { $g.FillPath($cardFill, $frame) }
        $ring = New-Object Drawing.Pen([Drawing.Color]::FromArgb(220, $theme.Glow), 3); $g.DrawPath($ring, $frame); $ring.Dispose(); $frame.Dispose()
        if ($react) {
            $size = $g.MeasureString($hello.text, $taglineFont, 190); $bub = Get-Rounded 548 ($cy + 60) ($size.Width + 26) ($size.Height + 18) 20
            $g.FillPath([Drawing.Brushes]::White, $bub); $bub.Dispose(); $g.FillPolygon([Drawing.Brushes]::White, [Drawing.PointF[]]@((New-Object Drawing.PointF(550, ($cy + 72))), (New-Object Drawing.PointF(534, ($cy + 84))), (New-Object Drawing.PointF(550, ($cy + 88)))))
            $say = New-Object Drawing.SolidBrush($theme.Ink); $g.DrawString($hello.text, $taglineFont, $say, (New-Object Drawing.RectangleF(561, ($cy + 69), ($size.Width + 4), ($size.Height + 4)))); $say.Dispose()
        }
        $g.TranslateTransform([single](-$anim.lx), [single](-$anim.ly))
        # Start button: soft glow, rich color, a passing shine, white vines and a beating heart
        $grow = 1.5 * [Math]::Sin($t * 3) + $(if ($anim.hover) { 4 } else { 0 }); $bx = 230 - $grow; $by = 450 - $grow / 2; $bw = 320 + 2 * $grow; $bh = 54 + $grow
        $pill = Get-Rounded $bx $by $bw $bh $bh; $pulse = 0.5 + 0.5 * [Math]::Sin($t * 3)
        foreach ($ring in @(18, 10), @(11, 16), @(5, 26)) { $gp = New-Object Drawing.Pen([Drawing.Color]::FromArgb([int]($ring[1] * (0.7 + 0.5 * $pulse) * $(if ($anim.hover) { 1.6 } else { 1 })), $theme.Glow), $ring[0]); $g.DrawPath($gp, $pill); $gp.Dispose() }
        $area = New-Object Drawing.RectangleF(($bx - 1), ($by - 1), ($bw + 2), ($bh + 2)); $deep = [Drawing.Color]::FromArgb([int]($theme.Strong.R * 0.72), [int]($theme.Strong.G * 0.72), [int]($theme.Strong.B * 0.78))
        $fill = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $(if ($anim.hover) { $theme.Accent2 } else { $theme.Accent }), $deep, [single]90); $g.FillPath($fill, $pill); $fill.Dispose()
        $saved = $g.Save(); $g.SetClip($pill, [Drawing.Drawing2D.CombineMode]::Intersect)
        $gloss = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF($bx, ($by - 1), $bw, ($bh * 0.52))), [Drawing.Color]::FromArgb(95, 255, 255, 255), [Drawing.Color]::FromArgb(12, 255, 255, 255), [single]90); $g.FillRectangle($gloss, [single]$bx, [single]$by, [single]$bw, [single]($bh * 0.48)); $gloss.Dispose()
        $sx = $bx - 90 + (($t * 0.32) % 1) * ($bw + 420); $sw = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(46, 255, 255, 255)); $g.FillPolygon($sw, [Drawing.PointF[]]@((New-Object Drawing.PointF($sx, ($by + $bh))), (New-Object Drawing.PointF(($sx + 26), $by)), (New-Object Drawing.PointF(($sx + 66), $by)), (New-Object Drawing.PointF(($sx + 40), ($by + $bh))))); $sw.Dispose(); $g.Restore($saved)
        Draw-Vines $g $bx $by $bw $bh $t $pill
        $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(235, 255, 255, 255), 2); $g.DrawPath($edge, $pill); $edge.Dispose(); $pill.Dispose()
        $label = (L 'click to start ').Trim(); $lw = $g.MeasureString($label, $introStartFont, 400, $typo).Width; $lx = 390 - ($lw + 32) / 2; $ly = $by + $bh / 2 - $introStartFont.GetHeight($g) / 2
        $labelShadow = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(130, 10, 4, 28)); $g.DrawString($label, $introStartFont, $labelShadow, [single]($lx + 1), [single]($ly + 2), $typo); $labelShadow.Dispose()
        $g.DrawString($label, $introStartFont, $white, [single]$lx, [single]$ly, $typo)
        $beat = 1 + 0.16 * [Math]::Pow([Math]::Abs([Math]::Sin($t * 2.6)), 6); $saved = $g.Save(); $g.TranslateTransform([single]($lx + $lw + 20), [single]($by + $bh / 2 + 1)); $g.ScaleTransform([single]$beat, [single]$beat)
        $heart2 = New-Object Drawing.Drawing2D.GraphicsPath; $heart2.AddBezier([single]0, [single]9, [single](-15), [single](-1), [single](-8), [single](-13), [single]0, [single](-5)); $heart2.AddBezier([single]0, [single](-5), [single]8, [single](-13), [single]15, [single](-1), [single]0, [single]9)
        $hb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(255, 255, 85, 145)); $g.FillPath($hb, $heart2); $hb.Dispose(); $hp = New-Object Drawing.Pen([Drawing.Color]::White, 1.6); $g.DrawPath($hp, $heart2); $hp.Dispose(); $heart2.Dispose(); $g.Restore($saved)
        $madeW = $g.MeasureString('made by xadedd', $footFont).Width; $supW = [int]$g.MeasureString('Support', $footFont).Width + 38; $rowX = 390 - ($madeW + 10 + $supW) / 2
        $g.DrawString('made by xadedd', $footFont, $dimText, [single]$rowX, [single]515); $supX = [int]($rowX + $madeW + 10); $anim.supportRect = New-Object Drawing.Rectangle($supX, 511, $supW, 26)
        $pinkC = [Drawing.Color]::FromArgb(255, 120, 170); $sp = Get-Rounded $supX 511 $supW 26 26; if ($anim.supportHover) { $sf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(230, 70, 125)); $g.FillPath($sf, $sp); $sf.Dispose() } else { $sf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(26, 255, 255, 255)); $g.FillPath($sf, $sp); $sf.Dispose() }
        $se = New-Object Drawing.Pen($pinkC, 1.3); $g.DrawPath($se, $sp); $se.Dispose(); $sp.Dispose(); $si = New-Object Drawing.SolidBrush($(if ($anim.supportHover) { [Drawing.Color]::White } else { $pinkC })); $hx = $supX + 17; $hp2 = New-Object Drawing.Drawing2D.GraphicsPath
        $hp2.AddBezier([single]$hx, [single]530, [single]($hx - 9), [single]524, [single]($hx - 5), [single]516, [single]$hx, [single]521); $hp2.AddBezier([single]$hx, [single]521, [single]($hx + 5), [single]516, [single]($hx + 9), [single]524, [single]$hx, [single]530); $g.FillPath($si, $hp2); $hp2.Dispose()
        $g.DrawString('Support', $footFont, $si, [single]($supX + 26), [single]515); $si.Dispose()
        $g.DrawString((L 'Cheats, executors, random downloads: we look inside to see if they''re actually dangerous or just a false positive.'), $taglineFont, $taglineInk, (New-Object Drawing.RectangleF(0, 538, 780, 22)), $center)
        $line2 = (L 'Your antivirus says it''s a virus? We look to see if it really is.')
        $line2Width = $g.MeasureString($line2, $taglineFont, 780, $typo).Width
        $emojiWidth = $g.MeasureString($devil, $taglineEmoji).Width
        $line2X = (780 - $line2Width - $emojiWidth - 2) / 2
        $g.DrawString($line2, $taglineFont, $taglineInk, [single]$line2X, [single]563, $typo)
        $g.DrawString($devil, $taglineEmoji, $taglineInk, [single]($line2X + $line2Width + 2), [single]558)
        return
    }

    # Page title
    $g.DrawString($tabIcons[$anim.tab], $emojiBig, $white, [single]52, [single]70)
    $page = if ($anim.tab -eq 3) { @{ Title = (L 'Credits'); Sub = (L 'The people behind Xaded Unmask'); Accent = @(80,230,255) } } else { $pages[$anim.tab] }
    $accent = [Drawing.Color]::FromArgb($page.Accent[0], $page.Accent[1], $page.Accent[2])
    $accentBrush = New-Object Drawing.SolidBrush($accent)
    $g.DrawString($page.Title, $headFont, $white, [single]92, [single]70)
    $g.DrawString($page.Sub, $subFont, $accentBrush, [single]94, [single]106)

    if ($anim.tab -eq 3) {
        $people = @(@('xadedd', '.NET', $gif, 'OWNER', 'Lead researcher and developer'), @('weary', (L 'UI Library'), $weary, 'UI', 'Made the UI library behind the look and feel of the app.'))
        for ($k = 0; $k -lt 2; $k++) {
            $left = 110 + 300 * $k; $top0 = 160 + 5 * [Math]::Sin($t * 2 - $k)
            $card = Get-Rounded $left $top0 260 366 34
            $g.FillPath($cardFill, $card); $g.DrawPath($cardLine, $card); $card.Dispose()
            $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]($left + 65), [single]($top0 + 30), 130, 130)
            $g.FillPath((Brush 45 28 90), $circle)
            $saved = $g.Save(); $g.SetClip($circle); $g.InterpolationMode = 'HighQualityBicubic'
            $picture = $people[$k][2]
            if ($picture -and $k -eq 0) {
                $now = Get-GifFrame $t
                $g.DrawImage($now, [single]($left + 65), [single]($top0 + 30), 130, 130)
            } elseif ($picture) { $g.DrawImage($picture, [single]($left + 78), [single]($top0 + 43), 104, 104) }
            $g.Restore($saved)
            $ring = New-Object Drawing.Pen([Drawing.Color]::FromArgb([int](170 + 60 * [Math]::Sin($t * 3 + $k)), $theme.Glow), 3)
            $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
            $g.DrawString($people[$k][0], $nameFont, $white, (New-Object Drawing.RectangleF($left, ($top0 + 176), 260, 36)), $center)
# name tag, owner gets a crown and a slow shine
            $tag = $people[$k][3]; $owner = $k -eq 0; $tagWidth = [int]$g.MeasureString($tag, $badgeFont).Width + $(if ($owner) { 46 } else { 28 }); $tx = $left + (260 - $tagWidth) / 2; $ty = $top0 + 218
            $tagArea = New-Object Drawing.RectangleF($tx, $ty, $tagWidth, 26); $tagShape = Get-Rounded $tx $ty $tagWidth 26 26
            $tagFill = if ($owner) { New-Object Drawing.Drawing2D.LinearGradientBrush($tagArea, [Drawing.Color]::FromArgb(255, 200, 70), [Drawing.Color]::FromArgb(255, 125, 90), [single]0) } else { New-Object Drawing.Drawing2D.LinearGradientBrush($tagArea, $theme.Accent, $theme.Accent2, [single]0) }
            $g.FillPath($tagFill, $tagShape); $tagFill.Dispose()
            if ($owner) {
                $saved = $g.Save(); $g.SetClip($tagShape, [Drawing.Drawing2D.CombineMode]::Intersect); $sx = $tx - 30 + (($t * 60) % ($tagWidth + 120)); $shine = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(95, 255, 255, 255))
                $g.FillPolygon($shine, [Drawing.PointF[]]@((New-Object Drawing.PointF($sx, ($ty + 26))), (New-Object Drawing.PointF(($sx + 12), $ty)), (New-Object Drawing.PointF(($sx + 24), $ty)), (New-Object Drawing.PointF(($sx + 12), ($ty + 26))))); $shine.Dispose(); $g.Restore($saved)
                $kx = $tx + 12; $g.FillPolygon([Drawing.Brushes]::White, [Drawing.PointF[]]@((New-Object Drawing.PointF($kx, ($ty + 18))), (New-Object Drawing.PointF(($kx - 1), ($ty + 8))), (New-Object Drawing.PointF(($kx + 4), ($ty + 12))), (New-Object Drawing.PointF(($kx + 8), ($ty + 6))), (New-Object Drawing.PointF(($kx + 12), ($ty + 12))), (New-Object Drawing.PointF(($kx + 17), ($ty + 8))), (New-Object Drawing.PointF(($kx + 16), ($ty + 18)))))
            }
            $tagShape.Dispose(); $g.DrawString($tag, $badgeFont, $white, (New-Object Drawing.RectangleF(($tx + $(if ($owner) { 20 } else { 0 })), $ty, ($tagWidth - $(if ($owner) { 20 } else { 0 })), 27)), $center)
            $g.DrawString($people[$k][1], $roleFont, $accentBrush, (New-Object Drawing.RectangleF($left, ($top0 + 248), 260, 28)), $center)
            $g.DrawString($people[$k][4], $itemBody, $softText, (New-Object Drawing.RectangleF(($left + 16), ($top0 + 276), 228, 84)), $center)
        }
        $accentBrush.Dispose()
        return
    }

    if ($anim.tab -eq 99) {
      try {
        $y = 138
        $ease = 1 - [Math]::Pow(1 - $acc.f, 3)
        for ($k = 0; $k -lt $page.Items.Count; $k++) {
            $item = $page.Items[$k]; $isOpen = $acc.open -eq $k
            $bodyHeight = if ($isOpen) { $g.MeasureString($item[1], $itemBody, 610).Height + 16 } else { 0 }
            $h = 38 + $bodyHeight * $ease
            $card = Get-Rounded 50 $y 680 $h 20
            $alpha = if ($isOpen) { 30 } elseif ($acc.hover -eq $k) { 26 } else { 16 }
            $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($alpha, 255, 255, 255))
            $g.FillPath($fill, $card); $fill.Dispose()
            if ($isOpen) { $line = New-Object Drawing.Pen([Drawing.Color]::FromArgb(150, $accent), 1.5); $g.DrawPath($line, $card); $line.Dispose() }
            else { $g.DrawPath($cardLine, $card) }
            $g.FillEllipse($accentBrush, 64, ($y + 6), 26, 26)
            $g.DrawString([string]($k + 1), $badgeFont, (Brush 20 12 40), (New-Object Drawing.RectangleF(64, ($y + 6), 26, 26)), $center)
            $g.DrawString($item[0], $itemHead, $white, [single]102, [single]($y + 8))
            $arrow = New-Object Drawing.Pen($accent, 2.5); $arrow.StartCap = 'Round'; $arrow.EndCap = 'Round'; $arrow.LineJoin = 'Round'
            $ay = $y + 19; $flip = if ($isOpen) { -1 } else { 1 }
            $g.DrawLines($arrow, [Drawing.PointF[]]@((New-Object Drawing.PointF(696, ($ay - 3 * $flip))), (New-Object Drawing.PointF(703, ($ay + 4 * $flip))), (New-Object Drawing.PointF(710, ($ay - 3 * $flip)))))
            $arrow.Dispose()
            if ($isOpen -and $ease -gt 0.05) {
                $ink = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](255 * $ease), 215, 208, 240))
                $g.DrawString([string]$item[1], $itemBody, $ink, (New-Object Drawing.RectangleF(102, ($y + 38), 610, ([single]($bodyHeight * $ease)))))
                $ink.Dispose()
            }
            $card.Dispose()
            $acc.rects[$k] = New-Object Drawing.Rectangle(100, ([int]$y + 10), 680, 38)
            $y += $h + 6
        }
      } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) info tab: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }
        $accentBrush.Dispose()
        return
    }

    # Item cards
    $y = 148
    for ($k = 0; $k -lt $page.Items.Count; $k++) {
        $item = $page.Items[$k]
        $bodyHeight = $g.MeasureString($item[1], $itemBody, 600).Height
        $h = [Math]::Max(66, 44 + $bodyHeight)
        $card = Get-Rounded 50 $y 680 $h 26
        $g.FillPath($cardFill, $card); $g.DrawPath($cardLine, $card); $card.Dispose()
        $g.FillEllipse($accentBrush, 66, ($y + 15), 30, 30)
        $g.DrawString([string]($k + 1), $badgeFont, (Brush 20 12 40), (New-Object Drawing.RectangleF(66, ($y + 15), 30, 30)), $center)
        $g.DrawString($item[0], $itemHead, $white, [single]110, [single]($y + 12))
        $g.DrawString($item[1], $itemBody, $softText, (New-Object Drawing.RectangleF(110, ($y + 38), 600, ($bodyHeight + 4))))
        $y += $h + 12
    }
    if ($page.Note) { $g.DrawString($page.Note, $introNoteFont, $dimText, (New-Object Drawing.RectangleF(58, ($y + 4), 664, 60))) }
    $accentBrush.Dispose()
})

$clock = [Diagnostics.Stopwatch]::StartNew()
$timer = New-Object Windows.Forms.Timer -Property @{ Interval = 15 }
$timer.Add_Tick({ Update-Leaving; $anim.t = Get-AnimTime; $snow.t = $anim.t; if ($acc.f -lt 1) { $acc.f = [Math]::Min([double]1, [double]$acc.f + 0.07) }; $splash.Invalidate() })
$startArea = New-Object Drawing.Rectangle(280, 460, 320, 54)
$anim.tab = 0; $anim.hoverTab = -1
$splash.Add_MouseDown({
    if ($_.Button -ne 'Left') { return }
    $hit = Get-PlayerHit $_.Location
    if ($hit -eq 'volume') { $music.dragging = $true; Set-MusicVolume (($_.X - $music.volumeX) / $music.volumeW) }
    elseif ($hit -eq 'seek' -and $music.media -and $music.media.NaturalDuration.HasTimeSpan) {
        $r = $music.rects['seek']; $fraction = [Math]::Max([double]0, [Math]::Min([double]1, ($_.X - $r.X) / $r.Width))
        $music.media.Position = [TimeSpan]::FromSeconds($music.media.NaturalDuration.TimeSpan.TotalSeconds * $fraction)
    }
})
$splash.Add_MouseUp({ if ($music.dragging) { $music.dragging = $false; Save-Settings } })
$cardArea = New-Object Drawing.Rectangle(295, 152, 290, 290)
$hello = @{ times = @(); kind = ''; start = -9.0; text = '' }
# The mask from the website, drawn as a shape so it is sharp at any size. x and y are the middle.
function Draw-Mask($g, $x, $y, $w, $body, $ribbon) {
    $saved = $g.Save(); $g.TranslateTransform([single]$x, [single]$y); $k = $w / 148.0; $g.ScaleTransform([single]$k, [single]$k); $g.TranslateTransform([single](-80), [single](-44))
    $rp = New-Object Drawing.Pen($ribbon, 5); $rp.StartCap = 'Round'; $rp.EndCap = 'Round'; $g.DrawBezier($rp, [single]9, [single]34, [single](-4), [single]28, [single](-12), [single]34, [single](-26), [single]24); $g.DrawBezier($rp, [single]151, [single]34, [single]164, [single]28, [single]172, [single]34, [single]186, [single]24); $rp.Dispose()
    $m = New-Object Drawing.Drawing2D.GraphicsPath; $m.FillMode = 'Alternate'
    foreach ($c in @(6, 36, 6, 10, 46, 2, 80, 20), @(80, 20, 114, 2, 154, 10, 154, 36), @(154, 36, 154, 72, 124, 84, 102, 74), @(102, 74, 90, 68, 87, 57, 80, 57), @(80, 57, 73, 57, 70, 68, 58, 74), @(58, 74, 36, 84, 6, 72, 6, 36)) { $m.AddBezier([single]$c[0], [single]$c[1], [single]$c[2], [single]$c[3], [single]$c[4], [single]$c[5], [single]$c[6], [single]$c[7]) }
    $m.CloseFigure()
    foreach ($eye in @(@(28, 42, 38, 28, 56, 30, 66, 46), @(66, 46, 54, 56, 38, 55, 28, 42)), @(@(132, 42, 122, 28, 104, 30, 94, 46), @(94, 46, 106, 56, 122, 55, 132, 42))) { $m.StartFigure(); foreach ($c in $eye) { $m.AddBezier([single]$c[0], [single]$c[1], [single]$c[2], [single]$c[3], [single]$c[4], [single]$c[5], [single]$c[6], [single]$c[7]) }; $m.CloseFigure() }
    $g.FillPath($body, $m); $m.Dispose(); $g.Restore($saved)
}
$splash.Add_MouseLeave({ $anim.mx = -999; $anim.my = -999 })
function Test-SupportHit($p) { $anim.tab -eq 0 -and $anim.supportRect -and $anim.supportRect.Contains((New-Object Drawing.Point(($p.X - $startArea.X + 230), ($p.Y - $startArea.Y + 450)))) }
$splash.Add_MouseMove({
    $anim.mx = $_.X; $anim.my = $_.Y
    if ($music.dragging) { Set-MusicVolume (($_.X - $music.volumeX) / $music.volumeW); return }
    $music.hover = Get-PlayerHit $_.Location
    $anim.hover = $anim.tab -eq 0 -and $startArea.Contains($_.Location); $anim.supportHover = Test-SupportHit $_.Location
    $anim.hoverTab = -1
    for ($n = 0; $n -lt $tabAreas.Count; $n++) { if ($tabAreas[$n].Contains($_.Location)) { $anim.hoverTab = $n } }
    $acc.hover = -1
    if ($anim.tab -eq 99) { foreach ($k in @($acc.rects.Keys)) { if ($acc.rects[$k].Contains($_.Location)) { $acc.hover = $k } } }
})
$splash.Add_MouseClick({
    if ($_.Button -ne 'Left' -or $leave.active) { return }
    $playerHit = Get-PlayerHit $_.Location
    if ($playerHit -eq 'play') { Switch-Music; return }
    if ($playerHit -eq 'back') { Move-Music -10; return }
    if ($playerHit -eq 'fwd') { Move-Music 10; return }
    if ($playerHit -in 'volume', 'seek') { return }
    for ($n = 0; $n -lt $tabAreas.Count; $n++) {
        if ($tabAreas[$n].Contains($_.Location)) { if ($anim.tab -ne $n) { Play-Sound 'tab' }; $anim.tab = $n; $anim.hover = $false; $acc.rects = @{}; $splash.Invalidate(); return }
    }
    if ($anim.tab -eq 99) {
        foreach ($k in @($acc.rects.Keys)) {
            if ($acc.rects[$k].Contains($_.Location)) { if ($acc.open -eq $k) { $acc.open = -1 } else { $acc.open = $k; $acc.f = [double]0 }; return }
        }
    }
    if (Test-SupportHit $_.Location) { Play-Sound 'tab'; Show-SupportBox $splash; $anim.supportHover = $false; return }
    if ($anim.tab -eq 0 -and $startArea.Contains($_.Location)) { Start-Leaving $_.Location; return }
    if ($anim.tab -eq 0 -and $cardArea.Contains($_.Location)) { $now = $clock.Elapsed.TotalSeconds; $hello.times = @(@($hello.times | Where-Object { $now - $_ -lt 6 }) + $now); $hello.kind = if ($hello.times.Count -ge 5) { 'annoyed' } elseif ($hello.times.Count -ge 3) { 'clean' } else { 'blush' }; $hello.start = $now; $hello.text = @{ annoyed = @('please stop poking me', '...', 'just click start already'); clean = @('hehe, that tickles!', 'okay okay!', 'wah!'); blush = @('h-hi...', 'oh! you found me', 'um... click start?') }[$hello.kind] | Get-Random; Play-Sound 'tab' }
})
# Easter egg: type xaded on the start screen to unlock a secret theme
$secret = @{ typed = ''; until = 0.0 }
$secretFont = New-Font 22 -Bold
$secretWords = [ordered]@{
    xaded = @('XADED Secret', 'secret theme unlocked', 'XADED Secret is now in Settings'); mm2 = @('Godly', 'godly theme unlocked!', 'Shiny. Find it in Settings'); faraway = @('Far Away', 'be quiet and drive', 'The Far Away theme is now in Settings')
    meow = @('', 'nya~  cat ears unlocked', 'Wear them in Tools > Level and unlocks'); uwu = @('', 'uWu', 'she likes you')
}
function Unlock-Secret($word) {
    $w = $secretWords[$word]; $secret.lines = $w; $secret.until = $clock.Elapsed.TotalSeconds + 3.2; if ($season.name) { $settings.SeasonSkip = "$($season.name) $((Get-Date).AddDays(-5).Year)"; $season.name = '' }
    if ($word -ne 'xaded') {
        if ($word -eq 'meow') { if (@($settings.Codes) -notcontains 'Cat ears') { $settings.Codes = @(@($settings.Codes) + 'Cat ears' | Where-Object { $_ }) }; $settings.Outfit = 2 }
        elseif ($word -eq 'uwu') { $settings.Weather = 8; $settings.Snow = [Math]::Max(1, [int]$settings.Snow) }
        else { if (@($settings.Codes) -notcontains $w[0]) { $settings.Codes = @(@($settings.Codes) + $w[0] | Where-Object { $_ }) }; $themes[$w[0]] = $codeThemes[$w[0]]; $settings.Theme = $w[0] }
    }
    if ($word -eq 'xaded') {
    $settings.SecretUnlocked = $true
    if (@($settings.Badges) -notcontains 'secret') { $settings.Badges = @(@($settings.Badges) + 'secret' | Where-Object { $_ }) }
    $script:themes['XADED Secret'] = $secretTheme
    $settings.Theme = 'XADED Secret' }
    $script:theme = $themes[[string]$settings.Theme]; Save-Settings
    $script:sky = New-Object Drawing.Drawing2D.LinearGradientBrush($skyArea, $theme.Night, $theme.Deep, 90)
    $script:glow = New-Object Drawing.Drawing2D.PathGradientBrush($glowPath)
    $script:glow.CenterColor = [Drawing.Color]::FromArgb(70, $theme.Accent); $script:glow.SurroundColors = @([Drawing.Color]::FromArgb(0, $theme.Accent))
    $script:shadow = New-Object Drawing.SolidBrush($theme.Accent)
    $script:snowViolet = @(1..3 | ForEach-Object { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb((25 + 25 * $_), $theme.Accent)) })
    $secret.until = $clock.Elapsed.TotalSeconds + 3.2
    Play-Sound 'clean'
}
$splash.Add_KeyPress({
    $secret.typed = ($secret.typed + [string]$_.KeyChar).ToLower()
    if ($secret.typed.Length -gt 12) { $secret.typed = $secret.typed.Substring($secret.typed.Length - 12) }
    foreach ($word in $secretWords.Keys) { if ($secret.typed.EndsWith($word)) { $secret.typed = ''; Unlock-Secret $word; break } }
})
$splash.Add_Paint({
    $left = $secret.until - $clock.Elapsed.TotalSeconds
    if ($left -le 0) { return }
    $g = $_.Graphics; $g.ResetTransform(); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
    $a = [Math]::Max([double]0, [Math]::Min([double]1, [Math]::Min($left / 0.6, (3.2 - $left) / 0.3)))
    $box = Get-Rounded 200 290 480 96 40
    $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](225 * $a), 10, 2, 12)); $g.FillPath($fill, $box); $fill.Dispose()
    $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb([int](255 * $a), $theme.Accent2), 2.5); $g.DrawPath($edge, $box); $edge.Dispose(); $box.Dispose()
    $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
    $ink = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](255 * $a), $theme.Accent2))
    $g.DrawString($secret.lines[1], $secretFont, $ink, (New-Object Drawing.RectangleF(200, 292, 480, 58)), $mid)
    $small = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](220 * $a), 255, 255, 255))
    $g.DrawString($secret.lines[2], $footFont, $small, (New-Object Drawing.RectangleF(200, 342, 480, 30)), $mid)
    $ink.Dispose(); $small.Dispose()
})
# Window icon and title bar colors
$bmp = New-Object Drawing.Bitmap(64,64)
$ig = [Drawing.Graphics]::FromImage($bmp); $ig.SmoothingMode = 'AntiAlias'
$ig.FillEllipse((Brush 22 16 40), 1, 1, 62, 62)
$ringPen = New-Object Drawing.Pen($theme.Glow, 5)
$ig.DrawEllipse($ringPen, 4, 4, 56, 56)
$pink = [Drawing.Color]::FromArgb(255,105,190)
Limb $ig $pink 10 20 20 44 44
Limb $ig $pink 10 44 20 20 44
if ($gif) {
    [void]$gif.SelectActiveFrame($dimension, 0)
    $circle = New-Object Drawing.Drawing2D.GraphicsPath
    $circle.AddEllipse(4, 4, 56, 56)
    $ig.SetClip($circle)
    $ig.DrawImage($gif, 4, 4, 56, 56)
    $ig.ResetClip(); $circle.Dispose()
    $ig.DrawEllipse($ringPen, 4, 4, 56, 56)
}
$ig.Dispose(); $ringPen.Dispose()
$icon = [Drawing.Icon]::FromHandle($bmp.GetHicon())
$appIconFile = Join-Path $here 'app.ico'
if (Test-Path -LiteralPath $appIconFile) { $icon = New-Object Drawing.Icon($appIconFile) }

Add-Type -Namespace Xaded -Name Win -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);'
$paintBar = {
    param($sender, $e)
    # 20 = dark mode, 34 = border, 35 = bar, 36 = text. Colors are 0x00BBGGRR.
    $bgr = { param($c) [int]($c.R) + ([int]($c.G) * 256) + ([int]($c.B) * 65536) }
    foreach ($pair in @(@(20,1), @(34,(& $bgr $theme.Accent)), @(35,(& $bgr $theme.Night)), @(36,0x00FFFFFF))) {
        $value = [int]$pair[1]
        [void][Xaded.Win]::DwmSetWindowAttribute($sender.Handle, $pair[0], [ref]$value, 4)
    }
}
foreach ($window in $splash, $form) { $window.Icon = $icon; $window.Add_Shown($paintBar) }
# Taskbar name: tell Windows this window is Xaded Unmask (not PowerShell), so the right-click menu
# shows the app's name and "Pin to taskbar" pins XadedUnmask.exe
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace Xaded {
    public static class TaskbarInfo {
        [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IPropertyStore {
            int GetCount(out uint count);
            int GetAt(uint index, out PropertyKey key);
            int GetValue(ref PropertyKey key, out PropVariant value);
            int SetValue(ref PropertyKey key, ref PropVariant value);
            int Commit();
        }
        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        struct PropertyKey { public Guid Format; public uint Id; public PropertyKey(Guid format, uint id) { Format = format; Id = id; } }
        [StructLayout(LayoutKind.Explicit)]
        struct PropVariant { [FieldOffset(0)] public ushort Type; [FieldOffset(8)] public IntPtr Text; }
        [DllImport("shell32.dll")]
        static extern int SHGetPropertyStoreForWindow(IntPtr window, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore store);
        static readonly Guid AppModel = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
        static void Put(IPropertyStore store, uint id, string text) {
            PropertyKey key = new PropertyKey(AppModel, id);
            PropVariant value = new PropVariant();
            value.Type = 31; // text
            value.Text = Marshal.StringToCoTaskMemUni(text);
            try { store.SetValue(ref key, ref value); } finally { Marshal.FreeCoTaskMem(value.Text); }
        }
        public static void Apply(IntPtr window, string appId, string name, string command, string icon) {
            Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
            IPropertyStore store;
            if (SHGetPropertyStoreForWindow(window, ref iid, out store) != 0 || store == null) return;
            try {
                Put(store, 5, appId);
                if (!string.IsNullOrEmpty(command)) {
                    Put(store, 2, command);   // what pinning launches
                    Put(store, 3, icon);      // icon for the pinned item
                    Put(store, 4, name);      // name shown in the taskbar menu
                }
                store.Commit();
            } finally { Marshal.ReleaseComObject(store); }
        }
    }
}
"@
$taskbarName = {
    param($sender, $e)
    try {
        $exe = if ($env:XADED_EXE -and (Test-Path -LiteralPath $env:XADED_EXE)) { $env:XADED_EXE } else { '' }
        [Xaded.TaskbarInfo]::Apply($sender.Handle, 'xadedd.XadedUnmask', 'Xaded Unmask', $(if ($exe) { "`"$exe`"" } else { '' }), $(if ($exe) { "$exe,0" } else { '' }))
    } catch { }
}
foreach ($window in $splash, $form) { $window.Add_HandleCreated($taskbarName); $window.Add_Shown($taskbarName); if ($window.IsHandleCreated) { & $taskbarName $window $null } }

# Hide the black console window behind the app
Add-Type -Namespace Xaded -Name Console -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hwnd, int cmd);'
[void][Xaded.Console]::ShowWindow([Xaded.Console]::GetConsoleWindow(), 0)
# Custom pointer: clicks exactly at its tip, sized for the screen's scaling
Add-Type -Namespace Xaded -Name Pointer -MemberDefinition @"
[StructLayout(LayoutKind.Sequential)] public struct IconInfo { public bool fIcon; public int xHotspot; public int yHotspot; public IntPtr hbmMask; public IntPtr hbmColor; }
[DllImport("user32.dll")] public static extern bool GetIconInfo(IntPtr hIcon, out IconInfo info);
[DllImport("user32.dll")] public static extern IntPtr CreateIconIndirect(ref IconInfo info);
"@
$screenGraphics = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $dpi = $screenGraphics.DpiX / 96.0; $screenGraphics.Dispose()
$size = [int][Math]::Round(32 * [Math]::Max([double]1, $dpi))
$cur = New-Object Drawing.Bitmap($size, $size)
$cg = [Drawing.Graphics]::FromImage($cur); $cg.SmoothingMode = 'AntiAlias'; $cg.ScaleTransform([single]($size / 32.0), [single]($size / 32.0))
$arrow = New-Object Drawing.Drawing2D.GraphicsPath
$arrow.AddPolygon([Drawing.PointF[]]@((New-Object Drawing.PointF(1.5, 1.5)), (New-Object Drawing.PointF(1.5, 21)), (New-Object Drawing.PointF(6.5, 16.5)), (New-Object Drawing.PointF(10, 24.5)), (New-Object Drawing.PointF(13.5, 23)), (New-Object Drawing.PointF(10, 15.5)), (New-Object Drawing.PointF(16.5, 15.5))))
$shade = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(70, 0, 0, 0)); $cg.TranslateTransform(1.2, 1.2); $cg.FillPath($shade, $arrow); $cg.TranslateTransform(-1.2, -1.2); $shade.Dispose()
$arrowFill = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF(0, 0, 18, 26)), $theme.Light, $theme.Accent2, [single]60)
$cg.FillPath($arrowFill, $arrow); $arrowFill.Dispose()
$outline = New-Object Drawing.Pen([Drawing.Color]::White, 1.6); $outline.LineJoin = 'Round'; $cg.DrawPath($outline, $arrow); $outline.Dispose()
$tinyHeart = New-Object Drawing.Drawing2D.GraphicsPath
$tinyHeart.AddBezier(21.0, 24.0, 17.0, 20.5, 18.5, 17.0, 21.0, 19.0); $tinyHeart.AddBezier(21.0, 19.0, 23.5, 17.0, 25.0, 20.5, 21.0, 24.0)
$cg.FillPath((Brush 255 105 190), $tinyHeart)
$cg.Dispose()
$info = New-Object 'Xaded.Pointer+IconInfo'
[void][Xaded.Pointer]::GetIconInfo($cur.GetHicon(), [ref]$info)
$info.fIcon = $false; $info.xHotspot = [int][Math]::Round(1.5 * $size / 32.0); $info.yHotspot = $info.xHotspot
$heart = New-Object Windows.Forms.Cursor([Xaded.Pointer]::CreateIconIndirect([ref]$info))
function Set-AppCursor($control) { $control.Cursor = $heart; foreach ($child in $control.Controls) { Set-AppCursor $child } }
Set-AppCursor $splash


# Themed pop-ups that match the rest of the app
function Show-FancyDialog($caption, $title, $body, $buttons, $owner, $extra = 0, $titleColor = $null, $groups = @(), $sure = $null, $link = '') {
    $drop = if ($sure) { 44 } else { 0 }; $foot = if ($link) { 30 } else { 0 }
    $rows = New-Object Collections.ArrayList; $groupTop = 0
    if ($groups.Count) {   # findings, sorted into coloured groups under the text
        $small2 = New-Font 10.5; $head2 = New-Font 11 -Bold; $y = 188 + $drop; $groupTop = [int]$measure.MeasureString([string]$body, $small2, 412).Height + 4; $y += $groupTop
        foreach ($grp in $groups) {
            [void]$rows.Add(@{ head = $true; text = $grp[0]; color = $grp[1]; y = $y; h = 22 }); $y += 23
            foreach ($t in $grp[2]) { $t = [string]$t; if (-not $t) { continue }; if ($grp[0] -ne 'Inside it') { $t = $t.Substring(0, 1).ToUpper() + $t.Substring(1) }; $h = [int]$measure.MeasureString($t, $small2, 380).Height + 1; [void]$rows.Add(@{ head = $false; text = $t; color = $grp[1]; y = $y; h = $h }); $y += $h }
            $y += 7
        }
        $extra = [Math]::Min(430, [Math]::Max(110, $y - $drop - 178 - 66 + 2))
    }
    $box = New-Object Windows.Forms.Form -Property @{ Text=$caption; ClientSize=(New-Object Drawing.Size(480, (350 + $extra + $drop + $foot))); FormBorderStyle='FixedDialog'; MaximizeBox=$false; MinimizeBox=$false; Icon=$icon; Cursor=$heart; BackColor=$theme.Night }
    $box.StartPosition = if ($owner) { 'CenterParent' } else { 'CenterScreen' }
    $box.ShowInTaskbar = -not $owner
    $box.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($box, $true, $null)
    $box.Add_Shown($paintBar)
    $look = @{ t = 0.0 }
    $boxArea = New-Object Drawing.Rectangle(0, 0, 480, (350 + $extra + $drop + $foot))
    $paintBack = {
        param($g)
        $back = New-Object Drawing.Drawing2D.LinearGradientBrush($boxArea, $theme.Night, $theme.Deep, [single]90)
        $g.FillRectangle($back, $boxArea); $back.Dispose()
        $glowRing = New-Object Drawing.Drawing2D.GraphicsPath; $glowRing.AddEllipse(90, 0, 300, 260)
        $glowFill = New-Object Drawing.Drawing2D.PathGradientBrush($glowRing)
        $glowFill.CenterColor = [Drawing.Color]::FromArgb(70, $theme.Accent); $glowFill.SurroundColors = [Drawing.Color[]]@([Drawing.Color]::FromArgb(0, $theme.Accent))
        $g.FillPath($glowFill, $glowRing); $glowFill.Dispose(); $glowRing.Dispose()
        Draw-Snow $g 480 (350 + $extra + $drop + $foot) $snowWhite 0
    }
    $titleSize = 21; $titleFont = New-Font 21 -Bold
    while ($titleSize -gt 11 -and $measure.MeasureString([string]$title, $titleFont).Width -gt 456) { $titleSize -= 1; $titleFont = New-Font $titleSize -Bold }
    $bodyFont = New-Font 12; $labelFont = New-Font 12.5 -Bold; $smallFont = New-Font 10.5
    $box.Add_Paint({
        $g = $_.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
        & $paintBack $g
        $pulse = [Math]::Sin($look.t * 3)
        $halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](60 + 30 * $pulse), $theme.Glow))
        $g.FillEllipse($halo, [single](184 - 4 * $pulse), [single](16 - 4 * $pulse), [single](112 + 8 * $pulse), [single](112 + 8 * $pulse)); $halo.Dispose()
        $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse(190, 22, 100, 100)
        if ($gif) {
            $now = Get-GifFrame $look.t
            $saved = $g.Save(); $g.SetClip($circle); $g.InterpolationMode = 'Bilinear'; $g.DrawImage($now, 190, 22, 100, 100); $g.Restore($saved)
        }
        $ring = New-Object Drawing.Pen([Drawing.Color]::FromArgb(230, $theme.Glow), 3); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
        $shadow = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(110, 10, 5, 30))
        $g.DrawString($title, $titleFont, $shadow, (New-Object Drawing.RectangleF(0, 136, 480, 40)), $mid)
        $titleInk = if ($titleColor) { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($titleColor[0], $titleColor[1], $titleColor[2])) } else { New-Object Drawing.SolidBrush([Drawing.Color]::White) }
        $g.DrawString($title, $titleFont, $titleInk, (New-Object Drawing.RectangleF(0, 134, 480, 40)), $mid); $titleInk.Dispose()
        if ($sure) { Draw-Sure $g $sure 176 480 }
        $panel = Get-Rounded 24 (178 + $drop) 432 (66 + $extra) 18
        $panelFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(110, 18, 10, 42))
        $g.FillPath($panelFill, $panel); $panelFill.Dispose(); $panel.Dispose()
        $mid.LineAlignment = 'Center'
        $g.TextRenderingHint = 'ClearTypeGridFit'
        if ($rows.Count) {
            $mid.LineAlignment = 'Near'; $g.DrawString($body, $small2, (Brush 214 206 245), (New-Object Drawing.RectangleF(34, (186 + $drop), 412, $groupTop)), $mid)
            $g.SetClip((New-Object Drawing.Rectangle(24, (178 + $drop), 432, (66 + $extra))))
            foreach ($row in $rows) {
                $ink = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($row.color[0], $row.color[1], $row.color[2]))
                if ($row.head) { $g.DrawString($row.text, $head2, $ink, 38, $row.y) } else { $g.FillEllipse($ink, 46, ($row.y + 7), 5, 5); $g.DrawString($row.text, $small2, (Brush 228 222 250), (New-Object Drawing.RectangleF(58, $row.y, 384, ($row.h + 4)))) }
                $ink.Dispose()
            }
            $g.ResetClip()
        } else { $g.DrawString($body, $(if ($extra) { $smallFont } else { $bodyFont }), (Brush 214 206 245), (New-Object Drawing.RectangleF(30, (178 + $drop), 420, (66 + $extra))), $mid) }
        $shadow.Dispose()
    })
    $buttonWidth = if (@($buttons).Count -gt 2) { 138 } else { 200 }
    $x = [int]((480 - @($buttons).Count * $buttonWidth - (@($buttons).Count - 1) * 12) / 2)
    foreach ($spec in $buttons) {
        $b = New-Object Windows.Forms.Button -Property @{ Location=(New-Object Drawing.Point($x, (262 + $extra + $drop))); Size=(New-Object Drawing.Size($buttonWidth, 64)); DialogResult=$spec.Result; FlatStyle='Flat'; Cursor=$heart; Tag=$spec; Text='' }
        $b.FlatAppearance.BorderSize = 0
        $b.Add_MouseEnter({ $this.Invalidate() }); $b.Add_MouseLeave({ $this.Invalidate() })
        $b.Add_Paint({
            param($sender, $e)
            $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
            $g.TranslateTransform(-$sender.Left, -$sender.Top); & $paintBack $g; $g.ResetTransform()
            $spec = $sender.Tag
            $hot = $sender.ClientRectangle.Contains($sender.PointToClient([Windows.Forms.Cursor]::Position))
            $shape = Get-Rounded 2 2 ($sender.Width - 5) ($sender.Height - 5) 28
            $area = New-Object Drawing.Rectangle(0, 0, $sender.Width, $sender.Height)
            $lift = if ($hot) { 35 } else { 0 }
            $from = [Drawing.Color]::FromArgb([Math]::Min(255, $spec.From[0] + $lift), [Math]::Min(255, $spec.From[1] + $lift), [Math]::Min(255, $spec.From[2] + $lift))
            $to = [Drawing.Color]::FromArgb([Math]::Min(255, $spec.To[0] + $lift), [Math]::Min(255, $spec.To[1] + $lift), [Math]::Min(255, $spec.To[2] + $lift))
            $fill = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $from, $to, [single]0)
            $g.FillPath($fill, $shape); $fill.Dispose()
            $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb($(if ($hot) { 200 } else { 90 }), 255, 255, 255), 1.5); $g.DrawPath($edge, $shape); $edge.Dispose(); $shape.Dispose()
            $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
            $g.DrawString($spec.Text, $labelFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(0, 10, $sender.Width, 26)), $mid)
            $noteShadow = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(80, 20, 10, 50))
            $g.DrawString($spec.Note, $smallFont, $noteShadow, (New-Object Drawing.RectangleF(1, 36, $sender.Width, 22)), $mid); $noteShadow.Dispose()
            $g.DrawString($spec.Note, $smallFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(0, 35, $sender.Width, 22)), $mid)
        })
        $box.Controls.Add($b)
        if ($spec.Safe) { $box.AcceptButton = $b; $box.CancelButton = $b }
        $x += $buttonWidth + 12
    }
    if ($link) {
        $l = New-Object Windows.Forms.Button -Property @{ Location=(New-Object Drawing.Point(90, (330 + $extra + $drop))); Size=(New-Object Drawing.Size(300, 30)); DialogResult='Abort'; FlatStyle='Flat'; Cursor=$heart; Text=''; TabStop=$false }
        $l.FlatAppearance.BorderSize = 0
        $l.Add_Paint({
            param($sender, $e)
            $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $g.TranslateTransform(-$sender.Left, -$sender.Top); & $paintBack $g; $g.ResetTransform()
            $hot = $sender.ClientRectangle.Contains($sender.PointToClient([Windows.Forms.Cursor]::Position)); $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
            $lb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($hot) { 255 } else { 170 }), 255, 255, 255)); $g.DrawString($link, $smallFont, $lb, (New-Object Drawing.RectangleF(0, 0, 300, 28)), $mid)
            $lw = $g.MeasureString($link, $smallFont).Width - 6; $lp = New-Object Drawing.Pen($lb.Color, 1); if ($hot) { $g.DrawLine($lp, [single](150 - $lw / 2), 24, [single](150 + $lw / 2), 24) }; $lp.Dispose(); $lb.Dispose()
        })
        $box.Controls.Add($l)
    }
    $tick = New-Object Windows.Forms.Timer -Property @{ Interval = 15 }
    $tick.Add_Tick({ $look.t = Get-AnimTime; $snow.t = $look.t; $box.Invalidate($true) })
    $tick.Start()
    $answer = if ($owner) { $box.ShowDialog($owner) } else { $box.ShowDialog() }
    $tick.Stop(); $tick.Dispose(); $box.Dispose()
    return $answer
}

# Small themed pop-up used everywhere instead of the plain Windows one.
# Returns 'Yes' or 'No' for questions, or the typed text when -Ask is given.
function Show-Message($text, $title = '', [switch]$Question, $Ask = $null, $yes = 'Yes', $no = 'No') {
    $asking = $null -ne $Ask; $text = [string]$text
    if (-not $title -or $title -eq 'Xaded Unmask') { $title = if ($Question) { 'Are you sure?' } elseif ($text -match "^Couldn|couldn't|^No se pudo|deu para") { 'Oops...' } elseif ($text -match 'wait|Espera|Espere') { 'Hold on a sec!' } elseif ($text -match 'All cleaned') { 'Bye for now!' } else { 'Heads up!' } }
    $face = if ($title -eq 'Oops...') { 'found' } elseif ($title -eq 'Hold on a sec!') { 'annoyed' } elseif ($title -eq 'Bye for now!') { 'clean' } else { 'blush' }
    $m = @{ hover = ''; born = $clock.Elapsed.TotalSeconds; answer = 'No'; drag = $null; title = $title; text = $text; pic = $moodImages[$face]; head = (New-Font 17 -Bold); body = (New-Font 11.5); btn = (New-Font 12 -Bold) }
    $size = $measure.MeasureString($text, $m.body, 300); $bodyHeight = [Math]::Max(44, [int]$size.Height + 6)
    $w = 470; $h = 74 + $bodyHeight + $(if ($asking) { 48 } else { 0 }) + 76; $h = [int][Math]::Max(190, $h); $m.w = $w; $m.h = $h; $m.bodyHeight = $bodyHeight
    $box = New-Object Windows.Forms.Form -Property @{ FormBorderStyle = 'None'; ShowInTaskbar = $false; StartPosition = 'Manual'; ClientSize = (New-Object Drawing.Size($w, $h)); BackColor = $theme.Night; KeyPreview = $true; Text = 'Xaded Unmask'; Icon = $icon; Cursor = $heart; TopMost = $true }
    $box.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($box, $true, $null)
    $round = Get-Rounded 0 0 $w $h 36; $box.Region = New-Object Drawing.Region($round); $round.Dispose()
    $owner = @($form, $splash) | Where-Object { $_ -and -not $_.IsDisposed -and $_.Visible -and $_.WindowState -ne 'Minimized' } | Select-Object -First 1
    $home0 = if ($owner) { $owner.Bounds } else { [Windows.Forms.Screen]::PrimaryScreen.WorkingArea }
    $m.x = [int]($home0.X + ($home0.Width - $w) / 2); $m.y = [int]($home0.Y + ($home0.Height - $h) / 2); $box.Location = New-Object Drawing.Point($m.x, ($m.y + 26))
    $by = $h - 62
    $m.buttons = @(if ($Question) { @(@{ id = 'Yes'; text = $yes; rect = (New-Object Drawing.Rectangle(($w - 262), $by, 114, 42)); main = $true }, @{ id = 'No'; text = $no; rect = (New-Object Drawing.Rectangle(($w - 138), $by, 114, 42)); main = $false }) } else { @(@{ id = 'OK'; text = $(if ($asking) { 'Done' } else { 'Got it' }); rect = (New-Object Drawing.Rectangle(($w - 158), $by, 134, 42)); main = $true }) })
    if ($asking) {
        $field = New-Object Windows.Forms.TextBox -Property @{ Location = (New-Object Drawing.Point(142, (72 + $bodyHeight))); Width = 304; Text = [string]$Ask; Font = (New-Font 12); BackColor = $theme.PageTop; ForeColor = $theme.Ink; BorderStyle = 'FixedSingle' }
        $box.Controls.Add($field); $m.field = $field; $box.ActiveControl = $field
        $box.Add_Shown({ $this.Activate(); [void]$this.Tag.field.Focus(); $this.Tag.field.SelectAll() })
    }
    $box.Tag = $m
    $box.Add_Paint({
        param($sender, $e)
        $m = $sender.Tag; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $t = $snow.t
        $all = New-Object Drawing.Rectangle(0, 0, $m.w, $m.h); $bg = New-Object Drawing.Drawing2D.LinearGradientBrush($all, $theme.Night, $theme.Deep, [single]50); $g.FillRectangle($bg, $all); $bg.Dispose()
        Draw-Snow $g $m.w $m.h $snowWhite 0
        $rim = New-Object Drawing.Pen([Drawing.Color]::FromArgb(190, $theme.Accent), 3); $line = Get-Rounded 1 1 ($m.w - 3) ($m.h - 3) 35; $g.DrawPath($rim, $line); $rim.Dispose(); $line.Dispose()
        $cy = ($m.h - 96) / 2 - 6 + 3 * [Math]::Sin($t * 2.4)
        $halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](60 + 30 * [Math]::Sin($t * 3)), $theme.Accent)); $g.FillEllipse($halo, 18, [single]($cy - 7), 110, 110); $halo.Dispose()
        $pic = if ($m.pic) { $m.pic } elseif ($gif) { Get-GifFrame $t }
        if ($pic) { $c = New-Object Drawing.Drawing2D.GraphicsPath; $c.AddEllipse(25, [single]$cy, 96, 96); $saved = $g.Save(); $g.SetClip($c, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'; $side = [Math]::Min($pic.Width, $pic.Height); $g.DrawImage($pic, (New-Object Drawing.Rectangle(25, [int]$cy, 96, 97)), [int](($pic.Width - $side) / 2), [int](($pic.Height - $side) / 2), $side, $side, [Drawing.GraphicsUnit]::Pixel); $g.Restore($saved); $ring = New-Object Drawing.Pen($theme.Glow, 3); $g.DrawPath($ring, $c); $ring.Dispose(); $c.Dispose() }
        $glowInk = New-Object Drawing.SolidBrush($theme.Glow); $g.DrawString($m.title, $m.head, $glowInk, 139, 26); $glowInk.Dispose()
        $soft = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(232, 226, 248)); $g.DrawString($m.text, $m.body, $soft, (New-Object Drawing.RectangleF(141, 64, 306, ($m.bodyHeight + 6)))); $soft.Dispose()
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
        foreach ($b in $m.buttons) {
            $r = $b.rect; $hot = $m.hover -eq $b.id; $pill = Get-Rounded $r.X ($r.Y - $(if ($hot) { 2 } else { 0 })) $r.Width $r.Height $r.Height
            $fill = if ($b.main) { New-Object Drawing.Drawing2D.LinearGradientBrush($r, $(if ($hot) { $theme.Accent2 } else { $theme.Light }), $(if ($hot) { $theme.Accent } else { $theme.Strong }), [single]0) } else { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($hot) { 80 } else { 38 }), 255, 255, 255)) }
            $g.FillPath($fill, $pill); $fill.Dispose(); $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(110, 255, 255, 255), 1.3); $g.DrawPath($edge, $pill); $edge.Dispose(); $pill.Dispose()
            $g.DrawString($b.text, $m.btn, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($r.X, ($r.Y - $(if ($hot) { 2 } else { 0 })), $r.Width, $r.Height)), $mid)
        }
    })
    $box.Add_MouseMove({ $m = $this.Tag; if ($m.drag -and $_.Button -eq 'Left') { $this.Location = New-Object Drawing.Point(($this.Left + $_.X - $m.drag.X), ($this.Top + $_.Y - $m.drag.Y)); return }; $m.hover = ''; foreach ($b in $m.buttons) { if ($b.rect.Contains($_.Location)) { $m.hover = $b.id } } })
    $box.Add_MouseDown({ $m = $this.Tag; if (-not $m.hover) { $m.drag = $_.Location; $m.born = -9 } })
    $box.Add_MouseUp({ $this.Tag.drag = $null })
    $box.Add_MouseClick({ $m = $this.Tag; foreach ($b in $m.buttons) { if ($b.rect.Contains($_.Location)) { $m.answer = $b.id; Play-Sound 'tab'; $this.Close(); return } } })
    $box.Add_KeyDown({ $m = $this.Tag; if ($_.KeyCode -eq 'Return') { $m.answer = $m.buttons[0].id; $_.SuppressKeyPress = $true; $this.Close() } elseif ($_.KeyCode -eq 'Escape') { $m.answer = 'No'; $this.Close() } })
    $pulse = New-Object Windows.Forms.Timer -Property @{ Interval = 15 }; $pulse.Tag = $box
    $pulse.Add_Tick({ $b = $this.Tag; $m = $b.Tag; $snow.t = Get-AnimTime; $p = ($clock.Elapsed.TotalSeconds - $m.born) / 0.28; if ($m.born -ge 0) { $q = [Math]::Min([double]1, $p) - 1; $b.Top = $m.y + [int](26 * (1 - (1 + 2.7 * $q * $q * $q + 1.7 * $q * $q))); if ($p -ge 1) { $m.born = -9 } }; $b.Invalidate() })
    $pulse.Start()
    if ($owner) { [void]$box.ShowDialog($owner) } else { [void]$box.ShowDialog() }
    $pulse.Stop(); $pulse.Dispose(); $typed = if ($asking -and $m.answer -eq 'OK') { $field.Text } else { $null }; $box.Dispose()
    if ($asking) { return $typed }
    if ($Question) { return $m.answer }
}

function Show-AdminDialog {
    Show-FancyDialog 'Xaded Unmask V1.4.2' (L 'Run as administrator?') (L "This lets the checker look deeper.`nWindows will ask first. Skip for a limited check.") @(
        @{ Text = (L 'YES, RESTART'); Note = (L 'Deeper check'); Result = 'Yes'; From = @(0,190,240); To = @(124,77,255) },
        @{ Text = 'SKIP'; Note = (L 'Limited check'); Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $null
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
$autoRun = $env:XADED_AUTO -eq 'quick'
$quietStart = $autoRun -or [bool]$env:XADED_FILE
$clock = [Diagnostics.Stopwatch]::StartNew()
if (-not $isAdmin -and $settings.AskAdmin -and -not $quietStart -and (Show-AdminDialog) -eq 'Yes') {
    try { if ($env:XADED_EXE) { Start-Process -FilePath $env:XADED_EXE -Verb RunAs -ErrorAction Stop; return }; Start-Process -FilePath $env:ComSpec -ArgumentList "/c `"`"$env:SELF`"`"" -Verb RunAs -WindowStyle Hidden -ErrorAction Stop; return }
    catch { [void](Show-Message ((L 'Not restarted. Continuing with a limited check.'))) }
}

$status.Font = New-Font 11.5; $statusBig = New-Font 13 -Bold; $statusTip = New-Font 9 -Bold
$list.Font = New-Object Drawing.Font('Segoe UI', [single](10.5 * $textScale))

$timer.Start()
# Start screen music player: your cover song by default, or a song picked in Settings
$music = @{ media = $null; wav = $null; playing = $false; title = ''; artist = ''; cover = $null; dragging = $false; hover = ''; rects = @{} }
function Read-Id3Text($tag, $start, $len) {
    $encoding = switch ($tag[$start]) { 0 { [Text.Encoding]::GetEncoding(28591) } 1 { [Text.Encoding]::Unicode } 2 { [Text.Encoding]::BigEndianUnicode } default { [Text.Encoding]::UTF8 } }
    $encoding.GetString($tag, $start + 1, $len - 1).Trim([char]0xFEFF, [char]0xFFFE, [char]0).Trim()
}
function Get-SongTags($path) {
    $info = @{ Title = ''; Artist = ''; Cover = $null }
    try {
        $fs = [IO.File]::OpenRead($path)
        try {
            $head = New-Object byte[] 10; [void]$fs.Read($head, 0, 10)
            if ([Text.Encoding]::ASCII.GetString($head, 0, 3) -ne 'ID3') { return $info }
            $size = ($head[6] -band 0x7f) * 2097152 + ($head[7] -band 0x7f) * 16384 + ($head[8] -band 0x7f) * 128 + ($head[9] -band 0x7f)
            $tag = New-Object byte[] $size; [void]$fs.Read($tag, 0, $size)
        } finally { $fs.Dispose() }
        $i = 0
        while ($i + 10 -le $tag.Length) {
            $id = [Text.Encoding]::ASCII.GetString($tag, $i, 4)
            if ($id -notmatch '^[A-Z0-9]{4}$') { break }
            $len = if ($head[3] -ge 4) { ($tag[$i+4] -band 0x7f) * 2097152 + ($tag[$i+5] -band 0x7f) * 16384 + ($tag[$i+6] -band 0x7f) * 128 + ($tag[$i+7] -band 0x7f) } else { $tag[$i+4] * 16777216 + $tag[$i+5] * 65536 + $tag[$i+6] * 256 + $tag[$i+7] }
            $start = $i + 10
            if ($len -le 1 -or $start + $len -gt $tag.Length) { break }
            if ($id -eq 'TIT2') { $info.Title = Read-Id3Text $tag $start $len }
            elseif ($id -eq 'TPE1') { $info.Artist = Read-Id3Text $tag $start $len }
            elseif ($id -eq 'APIC' -and -not $info.Cover) {
                $enc = $tag[$start]; $p = $start + 1; $end = $start + $len
                while ($p -lt $end -and $tag[$p] -ne 0) { $p++ }; $p += 2
                if ($enc -eq 1 -or $enc -eq 2) { while ($p + 1 -lt $end -and -not ($tag[$p] -eq 0 -and $tag[$p + 1] -eq 0)) { $p += 2 }; $p += 2 }
                else { while ($p -lt $end -and $tag[$p] -ne 0) { $p++ }; $p++ }
                if ($p -lt $end) { $info.Cover = [Drawing.Image]::FromStream((New-Object IO.MemoryStream($tag, $p, ($end - $p)))) }
            }
            $i = $start + $len
        }
    } catch { }
    $info
}
function Get-SongFile {
    if ($settings.Song -and (Test-Path -LiteralPath $settings.Song)) { return $settings.Song }
    foreach ($name in 'start_song.mp3', 'song_star.mp3') { $file = Join-Path $here $name; if (Test-Path -LiteralPath $file) { return $file } }
    $null
}
function Update-SongInfo {
    $file = Get-SongFile
    $tags = if ($file) { Get-SongTags $file } else { @{ Title = ''; Artist = ''; Cover = $null } }
    $own = [bool]($settings.Song -and (Test-Path -LiteralPath $settings.Song))
    $music.title = if ($own -and $settings.SongTitle) { $settings.SongTitle } elseif ($tags.Title) { $tags.Title } elseif ($own) { [IO.Path]::GetFileNameWithoutExtension($file) } elseif ($file -like '*start_song.mp3') { 'Start song' } else { 'Starlight' }
    $music.artist = if ($own -and $settings.SongArtist) { $settings.SongArtist } elseif ($tags.Artist) { $tags.Artist } elseif ($own) { '' } elseif ($file -like '*start_song.mp3') { '' } else { 'xadedd' }
    $music.cover = $null
    if ($settings.SongCover -and (Test-Path -LiteralPath $settings.SongCover)) { try { $music.cover = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($settings.SongCover)))) } catch { } }
    if (-not $music.cover -and $tags.Cover) { $music.cover = $tags.Cover }
    $defaultCover = Join-Path $here 'song_cover.png'
    if (-not $music.cover -and (Test-Path -LiteralPath $defaultCover)) { try { $music.cover = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($defaultCover)))) } catch { } }
}
function Start-Music {
    if ($music.media -or $music.wav) { return }
    Update-SongInfo
    Set-MusicVolume 0.10
    $file = Get-SongFile
    if (-not $file) { return }
    try {
        Add-Type -AssemblyName PresentationCore
        $mp = New-Object System.Windows.Media.MediaPlayer
        $mp.Volume = [double]$settings.MusicVolume
        $mp.Open([Uri]$file)
        $mp.Add_MediaEnded({ $music.media.Position = [TimeSpan]::Zero; $music.media.Play() })
        $music.media = $mp
        if ($settings.Music) { $mp.Play(); $music.playing = $true }
    } catch {
        if ($file -like '*.wav' -and $settings.Music) { try { $music.wav = New-Object Media.SoundPlayer($file); $music.wav.PlayLooping(); $music.playing = $true } catch { } }
    }
}
function Stop-Music {
    try {
        if ($music.media) { $music.media.Stop(); $music.media.Close(); $music.media = $null }
        if ($music.wav) { $music.wav.Stop(); $music.wav.Dispose(); $music.wav = $null }
    } catch { }
    $music.playing = $false
}
function Switch-Music {
    if ($music.media) {
        if ($music.playing) { $music.media.Pause(); $music.playing = $false } else { $music.media.Play(); $music.playing = $true }
    } elseif ($music.wav) { Stop-Music } else { $settings.Music = $true; Start-Music }
    $settings.Music = $music.playing; Save-Settings
}
function Move-Music($seconds) {
    if (-not $music.media -or -not $music.media.NaturalDuration.HasTimeSpan) { return }
    $length = $music.media.NaturalDuration.TimeSpan.TotalSeconds
    $music.media.Position = [TimeSpan]::FromSeconds([Math]::Max([double]0, [Math]::Min($length - 0.5, $music.media.Position.TotalSeconds + $seconds)))
}
function Set-MusicVolume($value) {
    $value = [Math]::Max([double]0, [Math]::Min([double]1, [double]$value))
    $settings.MusicVolume = [Math]::Round($value, 2)
    if ($music.media) { $music.media.Volume = $value }
}
function Format-Time($seconds) { '{0}:{1:00}' -f [int][Math]::Floor($seconds / 60), [int][Math]::Floor($seconds % 60) }
$npTitle = New-Font 12.5 -Bold; $npSmall = New-Font 10; $npLabel = New-Font 9 -Bold
function Draw-NowPlaying($g) {
    $x = 40; $y = 626; $w = 800; $h = 62
    $card = Get-Rounded $x $y $w $h 22
    $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(150, 10, 6, 24)); $g.FillPath($fill, $card); $fill.Dispose()
    $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(60, 255, 255, 255), 1); $g.DrawPath($edge, $card); $edge.Dispose(); $card.Dispose()
    $music.rects = @{}
    # cover
    $coverShape = Get-Rounded ($x + 8) ($y + 8) 46 46 12
    if ($music.cover) { $state = $g.Save(); $g.SetClip($coverShape, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($music.cover, [single]($x + 8), [single]($y + 8), 46, 46); $g.Restore($state) }
    else { $g.FillPath((New-Object Drawing.SolidBrush($theme.Accent)), $coverShape) }
    $coverShape.Dispose()
    # equalizer bars while playing
    $accent = New-Object Drawing.SolidBrush($theme.Glow)
    $g.DrawString((L 'NOW PLAYING'), $npLabel, $accent, [single]($x + 64), [single]($y + 7))
    if ($music.playing) {
        for ($k = 0; $k -lt 3; $k++) { $bh = 3 + 6 * [Math]::Abs([Math]::Sin($anim.t * (5 + $k * 1.7) + $k)); $g.FillRectangle($accent, [single]($x + 150 + $k * 5), [single]($y + 17 - $bh), 3, [single]$bh) }
    }
    $nameArea = New-Object Drawing.RectangleF(($x + 64), ($y + $(if ($music.artist) { 20 } else { 27 })), 250, 22)
    $clip = New-Object Drawing.StringFormat; $clip.Trimming = 'EllipsisCharacter'; $clip.FormatFlags = 'NoWrap'
    $g.DrawString($music.title, $npTitle, [Drawing.Brushes]::White, $nameArea, $clip)
    if ($music.artist) { $g.DrawString($music.artist, $npSmall, (New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(190, 205, 195, 245))), (New-Object Drawing.RectangleF(($x + 64), ($y + 41), 250, 18)), $clip) }
    # controls
    $cx = $x + 370; $cy = $y + 31
    foreach ($b in @(@('back', ($cx - 44), 15), @('play', $cx, 19), @('fwd', ($cx + 44), 15))) {
        $hot = $music.hover -eq $b[0]; $r = $b[2]
        $circle = New-Object Drawing.SolidBrush($(if ($b[0] -eq 'play') { $(if ($hot) { $theme.Accent2 } else { $theme.Accent }) } else { [Drawing.Color]::FromArgb($(if ($hot) { 70 } else { 30 }), 255, 255, 255) }))
        $g.FillEllipse($circle, [single]($b[1] - $r), [single]($cy - $r), [single]($r * 2), [single]($r * 2)); $circle.Dispose()
        $music.rects[$b[0]] = New-Object Drawing.Rectangle([int]($b[1] - $r), [int]($cy - $r), [int]($r * 2), [int]($r * 2))
    }
    if ($music.playing) { $g.FillRectangle([Drawing.Brushes]::White, [single]($cx - 6), [single]($cy - 7), 4, 14); $g.FillRectangle([Drawing.Brushes]::White, [single]($cx + 2), [single]($cy - 7), 4, 14) }
    else { $g.FillPolygon([Drawing.Brushes]::White, [Drawing.PointF[]]@((New-Object Drawing.PointF(($cx - 4), ($cy - 8))), (New-Object Drawing.PointF(($cx - 4), ($cy + 8))), (New-Object Drawing.PointF(($cx + 8), $cy)))) }
    $arrowPen = New-Object Drawing.Pen([Drawing.Color]::White, 2); $arrowPen.StartCap = 'Round'; $arrowPen.EndCap = 'Round'
    $ten = New-Object Drawing.StringFormat; $ten.Alignment = 'Center'; $ten.LineAlignment = 'Center'
    foreach ($side in -1, 1) {
        $bx = $cx + 44 * $side
        $g.DrawArc($arrowPen, [single]($bx - 8), [single]($cy - 8), 16, 16, $(if ($side -lt 0) { 200 } else { -20 }), $(if ($side -lt 0) { 220 } else { -220 }))
        $g.DrawString('10', $npLabel, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(($bx - 10), ($cy - 7), 20, 15)), $ten)
    }
    $arrowPen.Dispose()
    # progress
    $pos = 0.0; $len = 0.0
    if ($music.media -and $music.media.NaturalDuration.HasTimeSpan) { $len = $music.media.NaturalDuration.TimeSpan.TotalSeconds; $pos = $music.media.Position.TotalSeconds }
    $px = $x + 440; $pw = 180; $py = $y + 29
    $g.DrawString((Format-Time $pos), $npSmall, $accent, [single]($px - 2), [single]($py + 8))
    $g.DrawString((Format-Time $len), $npSmall, $accent, [single]($px + $pw - 28), [single]($py + 8))
    $track = Get-Rounded $px $py $pw 5 5; $g.FillPath((New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(60, 255, 255, 255))), $track); $track.Dispose()
    if ($len -gt 0) {
        $done = [Math]::Max(5, $pw * $pos / $len)
        $bar = Get-Rounded $px $py $done 5 5; $g.FillPath((New-Object Drawing.SolidBrush($theme.Accent2)), $bar); $bar.Dispose()
        $g.FillEllipse([Drawing.Brushes]::White, [single]($px + $done - 5), [single]($py - 3), 11, 11)
    }
    $music.rects['seek'] = New-Object Drawing.Rectangle([int]$px, [int]($py - 6), $pw, 17)
    # volume
    $vx = $x + 660; $vy = $y + 31; $vol = [double]$settings.MusicVolume
    $g.FillPolygon([Drawing.Brushes]::White, [Drawing.PointF[]]@((New-Object Drawing.PointF($vx, ($vy - 4))), (New-Object Drawing.PointF(($vx + 4), ($vy - 4))), (New-Object Drawing.PointF(($vx + 9), ($vy - 9))), (New-Object Drawing.PointF(($vx + 9), ($vy + 9))), (New-Object Drawing.PointF(($vx + 4), ($vy + 4))), (New-Object Drawing.PointF($vx, ($vy + 4)))))
    $wave = New-Object Drawing.Pen([Drawing.Color]::White, 1.6)
    if ($vol -gt 0.01) { $g.DrawArc($wave, [single]($vx + 7), [single]($vy - 5), 8, 10, -55, 110) }
    if ($vol -gt 0.4) { $g.DrawArc($wave, [single]($vx + 7), [single]($vy - 9), 14, 18, -55, 110) }
    $wave.Dispose()
    $sx = $vx + 24; $sw = 68
    $vtrack = Get-Rounded $sx ($vy - 3) $sw 6 6; $g.FillPath((New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(60, 255, 255, 255))), $vtrack); $vtrack.Dispose()
    $level = [Math]::Max(6, $sw * $vol)
    $vfill = Get-Rounded $sx ($vy - 3) $level 6 6; $g.FillPath((New-Object Drawing.SolidBrush($theme.Accent)), $vfill); $vfill.Dispose()
    $knob = if ($music.hover -eq 'volume' -or $music.dragging) { 14 } else { 11 }
    $g.FillEllipse([Drawing.Brushes]::White, [single]($sx + $sw * $vol - $knob / 2), [single]($vy - $knob / 2), [single]$knob, [single]$knob)
    $g.DrawString("$([int]($vol * 100))%", $npSmall, $accent, [single]($sx + $sw + 8), [single]($vy - 8))
    $music.rects['volume'] = New-Object Drawing.Rectangle([int]($sx - 6), [int]($vy - 12), ($sw + 12), 24)
    $music.volumeX = $sx; $music.volumeW = $sw
    $accent.Dispose()
}
function Get-PlayerHit($point) { foreach ($key in @($music.rects.Keys)) { if ($music.rects[$key].Contains($point)) { return $key } }; '' }
# Leaving the start screen: a circle sweeps out from the click, she waits in the middle while the
# checker loads, then the circle opens again from her. No fading.
$leave = @{ active = $false; start = 0.0; volume = 0.1 }
$curtain = @{ form = $null; mode = ''; start = 0.0; x = 0; y = 0; far = 1.0; r = 0.0; load = 0.0; title = (New-Font 24 -Bold); small = (New-Font 12) }
try { Add-Type -Namespace Xaded -Name Ghost -MemberDefinition '[DllImport("user32.dll")] public static extern void DisableProcessWindowsGhosting();'; [Xaded.Ghost]::DisableProcessWindowsGhosting() } catch { }
function Start-Leaving($point) {
    if ($leave.active) { return }
    $leave.active = $true; $leave.start = $clock.Elapsed.TotalSeconds
    $leave.volume = if ($music.media) { $music.media.Volume } else { 0 }
    $area = [Windows.Forms.Screen]::FromControl($splash).WorkingArea
    $c = New-Object Windows.Forms.Form -Property @{ FormBorderStyle = 'None'; ShowInTaskbar = $false; TopMost = $true; StartPosition = 'Manual'; Bounds = $area; BackColor = $theme.Night; Icon = $icon }
    $c.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($c, $true, $null)
    $at = $splash.PointToScreen($point); $curtain.x = $at.X - $area.X; $curtain.y = $at.Y - $area.Y; $curtain.w = $area.Width; $curtain.h = $area.Height
    $curtain.pic = if ($gif) { Get-GifFrame $anim.t }
    $c.Add_Paint({
        $g = $_.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $w = $curtain.w; $h = $curtain.h; $mx = $w / 2; $my = $h / 2 - 30
        $all = New-Object Drawing.Rectangle(0, 0, $w, $h); $bg = New-Object Drawing.Drawing2D.LinearGradientBrush($all, $theme.Night, $theme.Deep, [single]90); $g.FillRectangle($bg, $all); $bg.Dispose()
        if ($curtain.pic) { $path = New-Object Drawing.Drawing2D.GraphicsPath; $path.AddEllipse([single]($mx - 75), [single]($my - 75), 150, 150); $saved = $g.Save(); $g.SetClip($path, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($curtain.pic, [single]($mx - 75), [single]($my - 75), 150, 150); $g.Restore($saved); $path.Dispose() }
        $track = New-Object Drawing.Pen([Drawing.Color]::FromArgb(50, 255, 255, 255), 5); $g.DrawEllipse($track, [single]($mx - 86), [single]($my - 86), 172, 172); $track.Dispose()
        if ($curtain.load -gt 0) { $arc = New-Object Drawing.Pen($theme.Glow, 5); $arc.StartCap = 'Round'; $arc.EndCap = 'Round'; $g.DrawArc($arc, [single]($mx - 86), [single]($my - 86), 172, 172, -90, [single](360 * $curtain.load)); $arc.Dispose() }
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $g.DrawString('Xaded Unmask', $curtain.title, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(0, ($my + 104), $w, 44)), $mid)
        if ($curtain.r -gt 0) {   # bright rim along the edge of the circle
            $soft = New-Object Drawing.Pen([Drawing.Color]::FromArgb(110, $theme.Accent), 26); $rim = New-Object Drawing.Pen($theme.Glow, 7); $r = $curtain.r
            $g.DrawEllipse($soft, [single]($curtain.x - $r), [single]($curtain.y - $r), [single](2 * $r), [single](2 * $r)); $g.DrawEllipse($rim, [single]($curtain.x - $r), [single]($curtain.y - $r), [single](2 * $r), [single](2 * $r)); $soft.Dispose(); $rim.Dispose()
        }
    })
    $curtain.form = $c; Set-CurtainFar
    if ($settings.Calm) { $c.Show(); $c.Update(); $anim.go = $true; $splash.Close(); return }
    $curtain.mode = 'cover'; $curtain.start = $clock.Elapsed.TotalSeconds; Set-CurtainHole 2
    $c.Show(); Play-Sound 'transition'
}
function Set-CurtainFar { $dx = [Math]::Max($curtain.x, $curtain.w - $curtain.x); $dy = [Math]::Max($curtain.y, $curtain.h - $curtain.y); $curtain.far = [Math]::Sqrt($dx * $dx + $dy * $dy) + 40 }
# cover: only the inside of the circle shows. open: only the outside does.
function Set-CurtainHole($r) {
    $curtain.r = $r; $path = New-Object Drawing.Drawing2D.GraphicsPath; $path.AddEllipse([single]($curtain.x - $r), [single]($curtain.y - $r), [single](2 * $r), [single](2 * $r))
    if ($curtain.mode -eq 'open') { $path.AddRectangle((New-Object Drawing.Rectangle(0, 0, $curtain.w, $curtain.h))) }
    $old = $curtain.form.Region; $curtain.form.Region = New-Object Drawing.Region($path); if ($old) { $old.Dispose() }; $path.Dispose(); $curtain.form.Invalidate()
}
function Update-Leaving {
    if (-not $leave.active -or $curtain.mode -ne 'cover') { return }
    $e = $clock.Elapsed.TotalSeconds - $curtain.start; $p = [Math]::Min([double]1, $e / 0.7)
    if ($music.media) { $music.media.Volume = $leave.volume * (1 - $p) }
    $ease = if ($p -lt 0.5) { 4 * $p * $p * $p } else { 1 - [Math]::Pow(-2 * $p + 2, 3) / 2 }
    if ($p -lt 1) { Set-CurtainHole ([Math]::Max([double]2, $curtain.far * $ease)); return }
    $curtain.mode = 'wait'; $curtain.r = 0.0; $curtain.form.Region = $null; $curtain.form.Refresh()
    $anim.go = $true; $splash.Close()
}
# Fills the ring while the checker is being built
function Step-Curtain($part) { if ($curtain.form) { $curtain.load = $part; try { $curtain.form.Refresh() } catch { } } }
function Open-Curtain {
    if (-not $curtain.form) { return }
    Step-Curtain 1
    if ($settings.Calm) { $curtain.form.Close(); $curtain.form = $null; return }
    $curtain.x = $curtain.w / 2; $curtain.y = $curtain.h / 2 - 30; Set-CurtainFar; $curtain.mode = 'open'; $curtain.start = -1
    $openTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 10 }
    $openTimer.Add_Tick({
        if ($curtain.start -lt 0) { $curtain.start = $clock.Elapsed.TotalSeconds + 0.12 }
        $p = [Math]::Max([double]0, [Math]::Min([double]1, ($clock.Elapsed.TotalSeconds - $curtain.start) / 0.75))
        if ($p -le 0) { return }
        if ($p -ge 1) { $this.Stop(); $curtain.form.Close(); $curtain.form.Dispose(); $curtain.form = $null; $form.Activate(); return }
        $ease = if ($p -lt 0.5) { 4 * $p * $p * $p } else { 1 - [Math]::Pow(-2 * $p + 2, 3) / 2 }
        Set-CurtainHole ([Math]::Max([double]2, $curtain.far * $ease))
    })
    $openTimer.Start()
}
$rgb = { param($r, $g, $b) [Drawing.Color]::FromArgb($r, $g, $b) }
$qrEth = '11111110001100100001001111111/10000010001000010100101000001/10111010110110000011001011101/10111010111011010110101011101/10111010110010111001001011101/10000010100110010000001000001/11111110101010101010101111111/00000000100100110010100000000/10111110011011011110001111100/00011101110100100000101011001/11110011011010111010000111010/11001000101000111001111010010/00111011010001011110010101111/00001100001011100001101010101/01100010010100010110010101010/11011000010000101010111011010/10000111011001010110010100011/11011001110010111000101010001/10001010101001111110100111000/10010000110100011011011110010/10001110000000111110111111110/00000000100110000001100010001/11111110010000111101101011010/10000010100100001010100010011/10111010101100011100111111111/10111010101011000011010100011/10111010101100010000001011010/10000010011001110000100111010/11111110110011001111000110100'
$coins = @(
    @{ Id = 'sol'; Name = 'Solana'; Tick = 'SOL'; Net = 'SOL'; Only = 'Send only SOL on the Solana network.'; C1 = (& $rgb 153 69 255); C2 = (& $rgb 20 200 140); Address = 'HaABMr9dRgmoS5FYGmME4EGCNqyTtnnrgYiMcwG3fzPY'; Qr = '111111100110000010101111101111111/100000100001000100100100001000001/101110101010101110001101101011101/101110101000000100100100101011101/101110101010011110001100101011101/100000101110111000010110001000001/111111101010101010101010101111111/000000001001100010011110100000000/101111100111011010011111001111100/100010001001110011110000001000110/100010111110111101001010010001110/111001001110010111101001011111111/101001100111001110001111000100110/011010000010100100100100011000001/010001111000011111001010110011110/000101001111100100000100100001100/001001101101100110000110110010001/001011001001011110101111010100101/010100111010010110101100000111110/000111000111100100001110011101101/101010110010011000110101010010100/110100000001001110001010001000000/100010110001000001110100100011110/100101000001001010011111101101100/100111100101110010010111111110111/000000001110101011101000100010111/111111100000100111001011101010010/100000101010010101101001100011101/101110101100010110011110111110111/101110101011101101100101010011001/101110101111011111001011101001100/100000100111101100100111010001100/111111101001011111000011101010010' },
    @{ Id = 'btc'; Name = 'Bitcoin'; Tick = 'BTC'; Net = 'BTC'; Only = 'Send only BTC on the Bitcoin network.'; C1 = (& $rgb 247 147 26); C2 = (& $rgb 230 105 10); Address = 'bc1qaxf6yh5uq6whsw7l4mhcprsktz3wrt360xum9l'; Qr = '11111110000010100111101111111/10000010001000010010101000001/10111010100010001010101011101/10111010101111111101001011101/10111010101101100011101011101/10000010100110011110001000001/11111110101010101010101111111/00000000101010000000100000000/10111110001011111100101111100/00010100100100100001001110001/00000110010110110010010111000/00100001110000111010100111000/10000110001001111101010100110/10111101011101001001101110001/01001011011100110110100111010/01111001100010100011111111001/00100011000101011100100101110/10101000010101101001001010111/10000010101000011110100010000/10111000010010101001101001011/10011110110001111100111110110/00000000110101001111100011011/11111110000110111111101010100/10000010111100000001100010011/10111010111000011100111111111/10111010110110000001100001011/10111010111111110000011110110/10000010010001000011111111010/11111110111010101101010001100' },
    @{ Id = 'eth'; Name = 'Ethereum'; Tick = 'ETH'; Net = 'ETH'; Only = 'Send only ETH on the Ethereum network.'; C1 = (& $rgb 98 126 234); C2 = (& $rgb 70 90 190); Address = '0x859A11e5316265a3DfD3641226e875F50B01596D'; Qr = $qrEth },
    @{ Id = 'usdt'; Name = 'Tether'; Tick = 'USDT'; Net = 'USDT on Ethereum (ERC-20)'; Only = 'Send only USDT on Ethereum (ERC-20). Not Tron, not Solana.'; C1 = (& $rgb 38 161 123); C2 = (& $rgb 20 125 95); Address = '0x859A11e5316265a3DfD3641226e875F50B01596D'; Qr = $qrEth })
$tip = @{ k = 0; copied = 0.0; pics = @{}; checked = $false; text = '' }
$coinFont = New-Font 10 -Bold; $coinSmall = New-Font 8.5 -Bold; try { $addressFont = New-Object Drawing.Font('Consolas', [single](13 * $textScale), [Drawing.FontStyle]::Bold) } catch { $addressFont = New-Font 13 -Bold }
function Get-CoinQr($coin) {
    if ($tip.pics[$coin.Id]) { return $tip.pics[$coin.Id] }
    $lines = $coin.Qr.Split('/'); $n = $lines.Count; $cell = [int][Math]::Floor(232 / $n); $size = $cell * $n
    $pic = New-Object Drawing.Bitmap($size, $size); $qg = [Drawing.Graphics]::FromImage($pic); $qg.Clear([Drawing.Color]::White); $dark = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(24, 18, 48))
    for ($r = 0; $r -lt $n; $r++) { $run = 0; for ($c = 0; $c -le $n; $c++) { if ($c -lt $n -and $lines[$r][$c] -eq [char]'1') { $run++ } elseif ($run) { $qg.FillRectangle($dark, (($c - $run) * $cell), ($r * $cell), ($run * $cell), $cell); $run = 0 } } }
    $dark.Dispose(); $qg.Dispose(); $tip.pics[$coin.Id] = $pic; $pic
}
$coinPics = @{}; foreach ($c in 'sol', 'btc', 'eth', 'usdt') { $file = Join-Path $here "coin_$c.png"; if (Test-Path -LiteralPath $file) { try { $coinPics[$c] = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($file)))) } catch { } } }
function Draw-Coin($g, $coin, $x, $y, $size) {
    if ($coinPics[$coin.Id]) { $was = $g.InterpolationMode; $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($coinPics[$coin.Id], [single]$x, [single]$y, [single]$size, [single]$size); $g.InterpolationMode = $was; return }
    $spot = New-Object Drawing.RectangleF(($x - 1), ($y - 1), ($size + 2), ($size + 2)); $fill = New-Object Drawing.Drawing2D.LinearGradientBrush($spot, $coin.C1, $coin.C2, [single]45); $g.FillEllipse($fill, [single]$x, [single]$y, $size, $size); $fill.Dispose()
    $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $mid.FormatFlags = 'NoWrap, NoClip'
    $g.DrawString($coin.Tick, $(if ($coin.Tick.Length -gt 3) { $coinSmall } else { $coinFont }), [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(($x - 6), $y, ($size + 13), ($size + 1))), $mid)
}
# After copying, look once more: some malware swaps crypto addresses the moment you copy one
$tipTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 1300 }
$tipTimer.Add_Tick({
    $this.Stop(); $now = ''; try { $now = [Windows.Forms.Clipboard]::GetText().Trim() } catch { }; $want = $coins[$tip.was].Address
    if ($now -ceq $want) { $tip.text = 'We checked: nothing on this PC swapped it.' }
    elseif ($now -match '^(0x[0-9a-fA-F]{40}|bc1[0-9a-z]{20,}|ltc1[0-9a-z]{20,}|[1-9A-HJ-NP-Za-km-z]{25,44})$') { $tip.copied = 0.0; [void](Show-Message "Do not send anything! Something changed the address you copied. That is what clipboard malware does. Run a Full Check now.`n`nWe copied: $want`nIt became: $now" 'Stop!') }
    $script:uiVersion++
})
# Support on the start screen: a small window over it, so you stay where you are. The main page has its own full page.
function Copy-CoinAddress {
    try { [Windows.Forms.Clipboard]::SetText($coins[$tip.k].Address); $tip.was = $tip.k; $tip.copied = $clock.Elapsed.TotalSeconds; $tip.text = ''; $tipTimer.Stop(); $tipTimer.Start() } catch { [void](Show-Message "Couldn't copy it. Try once more.") }
}
function Show-SupportBox($owner) {
    $sb = @{ rects = @{}; hover = '' }; $sbW = 460; $sbH = 640; $tip.copied = 0.0; $tip.text = ''
    $box = New-Object Windows.Forms.Form -Property @{ Text = 'Support Xaded Unmask'; ClientSize = (New-Object Drawing.Size($sbW, $sbH)); FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; MinimizeBox = $false; ShowInTaskbar = $false; StartPosition = 'CenterParent'; Icon = $icon; Cursor = $heart; BackColor = $theme.Night; KeyPreview = $true }
    $box.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($box, $true, $null); $box.Add_Shown($paintBar)
    $sbTitle = New-Font 19 -Bold; $sbText = New-Font 11; $sbBold = New-Font 12 -Bold; $sbSmall = New-Font 9.5 -Bold
    $box.Add_Paint({
        $g = $_.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $coin = $coins[$tip.k]; $sb.rects = @{}
        $area = New-Object Drawing.Rectangle(0, 0, $sbW, $sbH); $back = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Night, $theme.Deep, [single]90); $g.FillRectangle($back, $area); $back.Dispose(); Draw-Snow $g $sbW $sbH $snowWhite 0
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $pale = Brush 214 206 245
        $g.DrawString('Support Xaded Unmask', $sbTitle, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(0, 18, $sbW, 36)), $mid)
        $g.DrawString('Every check stays free. Tips are optional.', $sbText, $pale, (New-Object Drawing.RectangleF(20, 52, ($sbW - 40), 26)), $mid)
        for ($k = 0; $k -lt $coins.Count; $k++) {
            $c = $coins[$k]; $x = 22 + $k * 105; $on = $k -eq $tip.k; $hot = $sb.hover -eq "coin:$k"; $card = Get-Rounded $x 92 101 84 16
            $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($on) { 60 } elseif ($hot) { 40 } else { 20 }), 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose()
            $edge = New-Object Drawing.Pen($(if ($on) { $theme.Glow } else { [Drawing.Color]::FromArgb(50, 255, 255, 255) }), $(if ($on) { 2 } else { 1 })); $g.DrawPath($edge, $card); $edge.Dispose(); $card.Dispose()
            Draw-Coin $g $c ($x + 32) 101 36; $g.DrawString($c.Tick, $sbSmall, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($x, 142, 101, 26)), $mid); $sb.rects["coin:$k"] = New-Object Drawing.Rectangle($x, 92, 101, 84)
        }
        $pic = Get-CoinQr $coin; $q = $pic.Width; $qx = [int](($sbW - $q) / 2); $qy = 206; $frame = Get-Rounded ($qx - 14) ($qy - 14) ($q + 28) ($q + 28) 22; $g.FillPath([Drawing.Brushes]::White, $frame); $frame.Dispose()
        $saved = $g.Save(); $g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'; $g.DrawImage($pic, $qx, $qy, $q, $q); $g.Restore($saved)
        # the colored letters are the ones to compare
        $a = $coin.Address; $half = [int][Math]::Ceiling($a.Length / 2); $exact = [Drawing.StringFormat]::GenericTypographic; $tint = New-Object Drawing.SolidBrush($theme.Glow); $ay = 456
        $step = [Math]::Max($g.MeasureString('0000000000', $addressFont, 900, $exact).Width, $g.MeasureString('MMMMMMMMMM', $addressFont, 900, $exact).Width) / 10
        foreach ($row in @(@($a.Substring(0, $half), 0), @($a.Substring($half), $half))) { $ax = $sbW / 2 - $row[0].Length * $step / 2; for ($i = 0; $i -lt $row[0].Length; $i++) { $at = $row[1] + $i; $g.DrawString([string]$row[0][$i], $addressFont, $(if ($at -lt 6 -or $at -ge $a.Length - 6) { $tint } else { $pale }), [single]($ax + $i * $step), [single]$ay, $exact) }; $ay += 23 }; $tint.Dispose()
        $fresh = $tip.copied -and $clock.Elapsed.TotalSeconds -lt $tip.copied + 6; $bw = 236; $bx = [int](($sbW - $bw) / 2)
        Draw-GlowPill $g $bx 514 $bw 44 $(if ($fresh) { [Drawing.Color]::FromArgb(35, 165, 105) } else { $theme.Accent }) ($sb.hover -eq 'copy'); $g.DrawString($(if ($fresh) { 'Copied' } else { "Copy $($coin.Tick) address" }), $sbBold, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($bx, 514, $bw, 44)), $mid); $sb.rects['copy'] = New-Object Drawing.Rectangle($bx, 514, $bw, 44)
        $g.DrawString("$(if ($fresh -and $tip.text) { $tip.text } else { $coin.Only })`nCheck the colored letters. Crypto can't be sent back.", $sbText, $pale, (New-Object Drawing.RectangleF(16, 566, ($sbW - 32), 58)), $mid); $pale.Dispose()
    })
    $box.Add_MouseMove({ $was = $sb.hover; $sb.hover = ''; foreach ($k in @($sb.rects.Keys)) { if ($sb.rects[$k].Contains($_.Location)) { $sb.hover = $k } }; if ($was -ne $sb.hover) { $this.Cursor = if ($sb.hover) { [Windows.Forms.Cursors]::Hand } else { $heart }; $this.Invalidate() } })
    $box.Add_MouseClick({ $hit = $sb.hover; if (-not $hit) { return }; Play-Sound 'tab'; if ($hit -like 'coin:*') { $tip.k = [int]$hit.Substring(5); $tip.copied = 0.0; $tip.text = '' } else { Copy-CoinAddress }; $this.Invalidate() })
    $box.Add_KeyDown({ if ($_.KeyCode -eq 'Escape') { $this.Close() } })
    $spin = New-Object Windows.Forms.Timer -Property @{ Interval = 50 }; $spin.Add_Tick({ $box.Invalidate() }); $spin.Start()
    try { [void]$box.ShowDialog($owner) } finally { $spin.Stop(); $spin.Dispose(); $box.Dispose(); $tip.copied = 0.0 }
}
# Back to the start screen from the home page. Pressing start brings the checker back just as it was.
function Show-StartScreen {
    if ($splash.IsDisposed -or $splash.Visible -or $script:scanning) { return }
    $leave.active = $false; $anim.go = $false; $curtain.mode = ''; $curtain.load = 0.0; $curtain.r = 0.0; $splash.BackColor = $theme.Night
    Play-Sound 'tab'; Stop-Background; $form.Hide()
    try { Start-Music; $timer.Start(); [void]$splash.ShowDialog() } finally { $timer.Stop(); Stop-Music; if ($script:goSupport) { $script:goSupport = $false; Set-Page 'support' }; $form.Show(); $form.Refresh(); Open-Curtain; $form.Activate(); Start-Background }
}
if (-not $settings.TrustMoved) { foreach ($line in @($settings.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 5 -and $p[1]) { Add-Audit 'kept from an older version' $p[0] $p[1] } }; $settings.TrustMoved = $true; Save-Settings }
$cameFromStart = $settings.ShowStart -and -not $quietStart
if ($cameFromStart) { Start-Music; [void]$splash.ShowDialog(); Stop-Music } else { $anim.go = $true }
$timer.Stop()
if (-not $anim.go) { return }
Step-Curtain 0.10
# Theme, logo and snow
$night = $theme.Night
$panelColor = $theme.Night
$form.BackColor = $night
$header = New-Object Windows.Forms.Panel -Property @{ Dock='Top'; Height=80; BackColor=$night }
$form.Controls.Add($header)
$top.BackColor = $panelColor
$status.BackColor = $night; $status.ForeColor = [Drawing.Color]::Gainsboro
$list.BorderStyle = 'None'; $list.BackColor = $theme.PageTop; $list.ForeColor = $theme.Ink; $list.OwnerDraw = $true
$listHead = New-Font 11 -Bold
$list.Add_DrawColumnHeader({
    $g = $_.Graphics; $b = New-Object Drawing.SolidBrush($theme.Panel); $g.FillRectangle($b, $_.Bounds); $b.Dispose(); $g.TextRenderingHint = 'AntiAlias'
    $fmt = New-Object Drawing.StringFormat; $fmt.LineAlignment = 'Center'; $fmt.FormatFlags = 'NoWrap'
    $g.DrawString($_.Header.Text, $listHead, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(($_.Bounds.X + 6), $_.Bounds.Y, $_.Bounds.Width, $_.Bounds.Height)), $fmt)
})
$list.Add_DrawItem({ $_.DrawDefault = $this.View -ne 'Details' })   # each cell is drawn below
$list.Add_DrawSubItem({
    if ($_.ColumnIndex -ne 4) { $_.DrawDefault = $true; return }
    $on = $_.Item.Selected -and $this.Focused; $b = New-Object Drawing.SolidBrush($(if ($on) { [Drawing.SystemColors]::Highlight } else { $_.Item.BackColor })); $_.Graphics.FillRectangle($b, $_.Bounds); $b.Dispose()
    $sure = $_.SubItem.Tag; if (-not $sure) { return }
    $c = if ($sure.Bad) { if ($sure.Level -ge 4) { 208, 36, 74 } else { 196, 118, 0 } } elseif ($sure.Level -ge 3) { 18, 136, 84 } else { 196, 118, 0 }
    $full = New-Object Drawing.SolidBrush($(if ($on) { [Drawing.Color]::White } else { [Drawing.Color]::FromArgb($c[0], $c[1], $c[2]) })); $rest = New-Object Drawing.SolidBrush($(if ($on) { [Drawing.Color]::FromArgb(90, 255, 255, 255) } else { [Drawing.Color]::FromArgb(38, 20, 10, 60) }))
    for ($i = 0; $i -lt 5; $i++) { $_.Graphics.FillRectangle($(if ($i -lt $sure.Level) { $full } else { $rest }), ($_.Bounds.X + 7 + $i * 21), ($_.Bounds.Y + [int](($_.Bounds.Height - 7) / 2)), 18, 7) }
    $full.Dispose(); $rest.Dispose()
})
$rowGap = New-Object Windows.Forms.ImageList; $rowGap.ImageSize = New-Object Drawing.Size(1, 30); $list.SmallImageList = $rowGap   # taller rows

$buttonFont = New-Font 12 -Bold
$noteFont = New-Font 10.5
$sizer = [Drawing.Graphics]::FromImage((New-Object Drawing.Bitmap(1,1)))
$buttonTitles = @{ 'Full Check (more thorough)' = 'Full Check'; 'Show file in folder' = 'Open folder' }
# Main button icons, drawn as simple lines so they match every theme
function Draw-NavIcon($g, $key, $x, $y, $color) {
    $p = New-Object Drawing.Pen($color, 2.2); $p.StartCap = 'Round'; $p.EndCap = 'Round'; $p.LineJoin = 'Round'; $b = New-Object Drawing.SolidBrush($color)
    $saved = $g.Save(); $g.TranslateTransform([single]$x, [single]$y)
    $at = { param($n) $o = New-Object 'Collections.Generic.List[Drawing.PointF]'; for ($i = 0; $i -lt $n.Count; $i += 2) { $o.Add((New-Object Drawing.PointF($n[$i], $n[$i + 1]))) }; , $o.ToArray() }
    switch ($key) {
        'Home' { $g.DrawLines($p, (& $at @(-9, 0, 0, -8, 9, 0))); $g.DrawLines($p, (& $at @(-6, -2, -6, 8, 6, 8, 6, -2))); $g.DrawLine($p, 0, 8, 0, 3) }
        'Quick Check' { $g.FillPolygon($b, (& $at @(2, -10, -7, 2, -1, 2, -3, 10, 7, -3, 1, -3))) }
        'Full Check (more thorough)' { $g.DrawEllipse($p, -9, -9, 13, 13); $g.DrawLine($p, 3, 3, 9, 9); $g.DrawLine($p, -2.5, -5.5, -2.5, 0.5); $g.DrawLine($p, -5.5, -2.5, 0.5, -2.5) }
        'Check a file' { $g.DrawLines($p, (& $at @(2, -9, -7, -9, -7, 9, 7, 9, 7, -4, 2, -9, 2, -4, 7, -4))); $g.DrawLines($p, (& $at @(-3, 3, -0.5, 5.5, 3.5, 0.5))) }
        'Tools' { $s = Get-Rounded (-9) (-3) 18 11 5; $g.DrawPath($p, $s); $s.Dispose(); $g.DrawLines($p, (& $at @(-4, -3, -4, -8, 4, -8, 4, -3))); $g.DrawLine($p, -9, 2, 9, 2); $g.DrawLine($p, 0, 0.5, 0, 4) }
        'Show file in folder' { $g.DrawLines($p, (& $at @(-9, 7, -9, -7, -3, -7, -1, -4, 8, -4, 8, -1))); $g.DrawLines($p, (& $at @(-9, 7, -6, -1, 10, -1, 7, 7, -9, 7))) }
        'Startup apps' { $g.DrawArc($p, -8, -7, 16, 16, -55, 290); $g.DrawLine($p, 0, -10, 0, 0) }
        'Info' { $g.DrawEllipse($p, -9, -9, 18, 18); $g.FillEllipse($b, -1.6, -5.6, 3.2, 3.2); $g.DrawLine($p, 0, 0, 0, 5) }
        'Settings' { $g.DrawEllipse($p, -6.5, -6.5, 13, 13); $g.FillEllipse($b, -2.2, -2.2, 4.4, 4.4); for ($k = 0; $k -lt 8; $k++) { $a = $k * [Math]::PI / 4; $g.DrawLine($p, [single](7.5 * [Math]::Cos($a)), [single](7.5 * [Math]::Sin($a)), [single](9.6 * [Math]::Cos($a)), [single](9.6 * [Math]::Sin($a))) } }
    }
    $g.Restore($saved); $p.Dispose(); $b.Dispose()
}
$navFit = @{ mode = 0; full = @{}; small = @{}; chipFull = @{}; chipSmall = @{}; chips = 0; tip = (New-Object Windows.Forms.ToolTip) }
foreach ($button in $homeButton,$quick,$full,$fileButton,$toolsButton,$show,$startupButton,$infoButton,$settingsButton) {
    $titleWidth = $sizer.MeasureString((L $(if ($buttonTitles[$button.Text]) { $buttonTitles[$button.Text] } else { $button.Text })), $buttonFont).Width
    $noteWidth = if ($buttonNotes[$button.Text]) { $sizer.MeasureString((L $buttonNotes[$button.Text]), $noteFont).Width } else { 0 }
    $button.Width = [int]([Math]::Max($titleWidth, $noteWidth) + 68); $button.Height = 66
    if ($settings.Compact) { $button.Height = 44 }
    $navFit.full[$button.Text] = $button.Width; $navFit.small[$button.Text] = [int]($titleWidth + 54)
}
foreach ($button in $homeButton,$quick,$full,$fileButton,$toolsButton,$show,$startupButton,$infoButton,$settingsButton) {
    $button.Tag = $button.Text; $button.Text = ''
    $button.FlatStyle = 'Flat'; $button.FlatAppearance.BorderSize = 0
    $button.BackColor = $panelColor; $button.Margin = '3,2,3,2'
    $button.FlatAppearance.MouseOverBackColor = $panelColor; $button.FlatAppearance.MouseDownBackColor = $panelColor
    $button.Add_MouseEnter({ $this.Invalidate() }); $button.Add_MouseLeave({ $this.Invalidate() })
    $button.Add_Paint({
        param($sender, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
        $g.Clear($theme.Night); $w = $sender.Width; $h = $sender.Height; $key = [string]$sender.Tag
        $on = switch ($key) { 'Home' { $view.page -eq 'home' } 'Quick Check' { $view.page -eq 'check' -and $view.checkType -eq 'QuickScan' } 'Full Check (more thorough)' { $view.page -eq 'check' -and $view.checkType -eq 'FullScan' } 'Check a file' { $view.page -eq 'file' } 'Startup apps' { $view.page -eq 'startup' } 'Tools' { $view.page -eq 'tools' } 'Info' { $view.page -eq 'info' } 'Settings' { $view.page -eq 'settings' } default { $false } }
        $hot = $sender.ClientRectangle.Contains($sender.PointToClient([Windows.Forms.Cursor]::Position)); $lift = if ($hot -and -not $on) { 2 } else { 0 }
        $area = New-Object Drawing.Rectangle(0, 0, $w, $h); $shape = Get-Rounded 1 (3 - $lift) ($w - 3) ($h - 7) 26
        $fill = if ($on) { New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Accent, $theme.Strong, [single]20) } else { New-Object Drawing.Drawing2D.LinearGradientBrush($area, [Drawing.Color]::FromArgb($(if ($hot) { 60 } else { 30 }), 255, 255, 255), [Drawing.Color]::FromArgb($(if ($hot) { 26 } else { 10 }), 255, 255, 255), [single]90) }
        $g.FillPath($fill, $shape); $fill.Dispose()
        if ($on) { $saved = $g.Save(); $g.SetClip($shape, [Drawing.Drawing2D.CombineMode]::Intersect); $shine = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(34, 255, 255, 255)); $g.FillEllipse($shine, -20, [single](-$h * 0.75), ($w + 40), [single]($h * 1.15)); $shine.Dispose(); $g.Restore($saved) }
        $edge = New-Object Drawing.Pen($(if ($on) { [Drawing.Color]::FromArgb(200, 255, 255, 255) } elseif ($hot) { $theme.Accent2 } else { [Drawing.Color]::FromArgb(46, 255, 255, 255) }), $(if ($on -or $hot) { 1.8 } else { 1.2 })); $g.DrawPath($edge, $shape); $edge.Dispose(); $shape.Dispose()
        # icon in its own little tile
        $size = [Math]::Min(38, $h - 18); $ix = if ($navFit.mode -eq 3) { -200 } else { 10 }; $iy = ($h - $size) / 2 - 0.5 - $lift; $tile = Get-Rounded $ix $iy $size $size 18
        $tf = if ($on) { New-Object Drawing.SolidBrush([Drawing.Color]::White) } else { New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF($ix, ($iy - 1), ($size + 1), ($size + 2))), $theme.Light, $theme.Strong, [single]60) }
        Draw-Glow $g $ix $iy $size $size 18 $theme.Accent $(if ($on) { 260 } elseif ($hot) { 230 } else { 130 }) 8
        $g.FillPath($tf, $tile); $tf.Dispose(); $tile.Dispose()
        Draw-NavIcon $g $key ($ix + $size / 2) ($iy + $size / 2) $(if ($on) { $theme.Accent } else { [Drawing.Color]::White })
        $line = New-Object Drawing.StringFormat; $line.FormatFlags = 'NoWrap, NoClip'; $line.LineAlignment = 'Center'
        $title = L $(if ($buttonTitles[$key]) { $buttonTitles[$key] } else { $key }); $note = if ($navFit.mode) { '' } else { [string]$buttonNotes[$key] }; if ($navFit.mode -eq 2) { return }; if ($note) { $note = L $note }; $tx = if ($navFit.mode -eq 3) { 11 } else { $ix + $size + 9 }
        $g.DrawString($title, $buttonFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($tx, ($(if ($note) { $h * 0.35 - 14 } else { $h / 2 - 15 }) - $lift), $w, 28)), $line)
        if ($note) { $ni = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($on) { 240 } else { 185 }), 236, 240, 255)); $g.DrawString($note, $noteFont, $ni, (New-Object Drawing.RectangleF($tx, ($h * 0.67 - 14 - $lift), $w, 26)), $line); $ni.Dispose() }
    })
}

$paintSnow = {
    param($sender, $e)
    Draw-Snow $e.Graphics $sender.Width $sender.Height $snowWhite ($sender.Top * 3)
}
$headerArt = @{ w = @{} }
# Calm background music inside the checker, with a mute button in the top bar
$bgm = @{ media = $null; rect = $null; hover = $false; from = 0.0; level = 0.22; fade = 4.0; part = ''; prev = $null; next = $null; name = $null; slide = 0.0; way = 1 }
$bgmSongs = @(@('calm_loop.mp3', 'Calm Sky'), @('song_rain.mp3', 'Rainy Day'), @('song_star.mp3', 'Starlight'))
$bgmFont = New-Font 11.5 -Bold
function Get-BgSong { $k = [int]$settings.BgSong; if ($k -lt 0 -or $k -ge $bgmSongs.Count) { 0 } else { $k } }
function Start-Background {
    if ($bgm.media -or -not $settings.Background -or $form.WindowState -eq 'Minimized') { return }
    $file = Join-Path $here $bgmSongs[(Get-BgSong)][0]; if (-not (Test-Path -LiteralPath $file)) { return }
    try {
        Add-Type -AssemblyName PresentationCore
        $mp = New-Object System.Windows.Media.MediaPlayer; $mp.Volume = 0; $mp.Open([Uri]$file)
        $mp.Add_MediaEnded({ if ($bgm.media) { $bgm.media.Position = [TimeSpan]::Zero; $bgm.media.Play() } })
        $mp.Play(); $bgm.media = $mp; $bgm.from = $clock.Elapsed.TotalSeconds
    } catch { $bgm.media = $null }
}
function Stop-Background { if ($bgm.media) { try { $bgm.media.Stop(); $bgm.media.Close() } catch { }; $bgm.media = $null } }
function Switch-Background { $settings.Background = -not $settings.Background; Save-Settings; $bgm.fade = 2.0; if ($settings.Background) { Start-Background } else { Stop-Background }; $header.Invalidate() }
# picking a song also turns the music on, since that is why you picked it
function Set-BgSong($k, $way = 1) { $settings.BgSong = ($k + $bgmSongs.Count) % $bgmSongs.Count; $settings.Background = $true; Save-Settings; $bgm.fade = 1.2; $bgm.slide = $clock.Elapsed.TotalSeconds; $bgm.way = $way; Stop-Background; Start-Background; $header.Invalidate() }
function Get-BgPart($point) { foreach ($p in 'prev', 'next', 'name', 'rect', 'find') { if ($bgm[$p] -and $bgm[$p].Contains($point)) { return $p } }; '' }
$header.Add_MouseMove({ $was = $bgm.part; $bgm.part = Get-BgPart $_.Location; $bgm.hover = $bgm.part -eq 'rect'; if ($was -ne $bgm.part) { $this.Cursor = if ($bgm.part) { [Windows.Forms.Cursors]::Hand } else { $heart }; $header.Invalidate() } })
$header.Add_MouseLeave({ $bgm.hover = $false; $bgm.part = '' })
$header.Add_MouseClick({ if ($_.Button -eq 'Left') { switch (Get-BgPart $_.Location) { 'rect' { Switch-Background } 'prev' { Set-BgSong ((Get-BgSong) - 1) (-1) } 'next' { Set-BgSong ((Get-BgSong) + 1) 1 } 'name' { Set-BgSong ((Get-BgSong) + 1) 1 } 'find' { Play-Sound 'tab'; Show-Finder } } } })
# Song switcher: arrows on both sides, the name slides when it changes, little bars move while it plays
# ---------- Find a feature: one search box in the top bar for every page, tool and setting ----------
$finder = @{ list = $null; form = $null; rows = @(); pick = 0; top = 0; rects = @{} }
# name, what it does, icon, extra words people may type, what to open, id
function Get-Features {
    if ($finder.list) { return $finder.list }
    $out = New-Object Collections.ArrayList; $add = { param($name, $sub, $icon2, $words, $go, $id, $star) [void]$out.Add(@{ Name = $name; Sub = $sub; Icon = $icon2; Words = $words; Go = $go; Id = $id; Star = [int]$star }) }
    & $add 'Check a file' 'Look inside one program before you open it' 0x1F50D 'scan exe zip drop virus test download open' 'page' 'file' 1
    & $add 'Quick Check' 'New and risky files, about a minute' 0x26A1 'scan fast virus malware start' 'check' 'QuickScan' 2
    & $add 'Full Check' 'The whole PC, takes longer' 0x1F6E1 'scan deep everything complete virus malware' 'check' 'FullScan' 0
    foreach ($t in $toolList) {
        $words = @{ folder = 'scan directory many files'; compare = 'version difference update old new'; live = 'watch behavior run process monitor'; real = 'fake fingerprint sha hash official'; trust = 'allow whitelist allowlist exclude ignore safe'; lock = 'hacked password logout session stolen account'; hook = 'webhook discord stealer report delete'; score = 'grade rating health safe'; guide = 'help hacked infected virus stolen what now'; link = 'url scam phishing website site'; discord = 'injection client modified token'; snap = 'snapshot installer changes'; camera = 'spy microphone recording privacy'; browser = 'homepage proxy search hijack chrome'; clip = 'crypto address clipboard copy paste swap'; skip = 'exclusions defender ignored'; undo = 'revert restore back'; bundle = 'extra programs adware installer'; junk = 'clean temp space storage delete'; left = 'uninstalled remains registry startup'; recap = 'week stats picture share'; level = 'xp avatar outfit hat reward character unlock'; maker = 'custom color colour theme create'; uninstall = 'remove delete app'; behave = 'monitor realtime process network persistence rat keylogger miner events live protection'; id = 'signature certificate publisher version hash sha256 reputation virustotal who made'; vault = 'restore locked removed put back isolate' }[[string]$t[0]]
        & $add $t[1] $t[2] $t[3] $words 'tool' $t[0] $(switch ($t[0]) { 'guide' { 3 } 'link' { 4 } 'junk' { 6 } 'level' { 8 } default { 0 } })
    }
    & $add 'Startup apps' 'What opens with Windows, and turn it off' 0x1F680 'boot slow autostart disable login' 'page' 'startup' 5
    & $add 'History' 'Your last checks' 0x1F552 'past old results previous' 'page' 'history' 0
    & $add 'Search a scan' 'Find any file from the last check' 0x1F50D 'find result file looked' 'find' '' 0
    & $add 'Why was it flagged?' 'The record of every detection, with the reason' 0x1F4DD 'log evidence reason rule false positive confidence severity' 'log' '' 0
    & $add 'False positives' 'Files other antivirus apps flag for no good reason' 0x2705 'false alarm safe cheat wrong' 'filter' 'FP' 0
    & $add 'Save a report' 'Saves the results as a text file' 0x1F4DD 'export download text share' 'report' '' 0
    & $add 'Info' 'How it decides, and what each word means' 0x1F4D6 'help explain verdict malicious suspicious unknown clean' 'page' 'info' 0
    & $add "What's new" 'Everything that changed' 0x2728 'update changelog version features' 'page' 'news' 0
    & $add 'Take the tour' 'A 30 second look around' 0x1F4A1 'help guide tutorial how to use' 'tour' '' 0
    & $add 'Mini mode' 'A small window that stays out of the way' 0x1F4CC 'small tiny compact pin' 'mini' '' 0
    & $add 'Community' 'Our Discord server' 0x1F4AC 'discord server help chat join' 'community' '' 0
    & $add 'Support the app' 'Leave a tip in crypto, always optional' 0x1F496 'donate tip money bitcoin ethereum solana usdt' 'page' 'support' 0
    & $add 'Start screen' 'Back to the first screen' 0x1F3E0 'menu beginning intro' 'start' '' 0
    & $add 'Themes' 'Colors for the whole app' 0x1F3A8 'color colour dark light look appearance skin' 'set' '' 7
    foreach ($o in @(@('Falling effects', 'Snow, petals, rain and more', 0x2728, 'snow weather particles sakura', 'seg:Weather:0'), @('Detection sensitivity', 'Relaxed, Balanced or Strict', 0x2696, 'strict false positives flags settings', 'seg:Sensitivity:0'), @('Text size', 'Make the words bigger', 0x1F50D, 'font large zoom read small', 'seg:TextSize:0'), @('Language', 'Change the language of the app', 0x1F310, 'english spanish translate', 'seg:Language:0'), @('Sound effects', 'Chimes and alerts', 0x1F514, 'sound mute audio noise volume', 'opt:Sounds'), @('Notifications', 'A pop-up when a check finishes', 0x1F514, 'popup notify toast alert', 'opt:Notify'), @('Background music', 'Pick a song or turn it off', 0x1F3B5, 'song mute audio calm rainy starlight', 'seg:BgSong:0'), @('Start screen music', 'Play or mute it', 0x1F3B5, 'song mute intro', 'opt:Music'),
                         @('Show the start screen', 'Skip it when the app opens', 0x1F3E0, 'intro skip', 'opt:ShowStart'), @('Run as administrator', 'Ask for a deeper check', 0x1F512, 'admin uac permission', 'opt:AskAdmin'), @('Keep running when you close it', 'Hide it next to the clock instead', 0x1F4CC, 'system tray background minimize close hide', 'opt:CloseToTray'), @('Check on startup', 'Quick Check every time the app opens', 0x26A1, 'automatic auto scan', 'opt:AutoQuick'), @('Reduce motion', 'Stops the moving effects', 0x1F319, 'lag slow fps animation performance calm', 'opt:Calm'), @('Seasonal looks', 'Christmas, Halloween and more', 0x1F381, 'hat holiday christmas halloween santa', 'opt:Seasonal'), @('Compact mode', 'Smaller buttons for laptops', 0x1F4CC, 'small laptop screen', 'opt:Compact'), @('Download guard', 'Checks new downloads by itself', 0x1F4E5, 'realtime automatic protect downloads', 'opt:WatchDownloads'), @('Startup guard', 'Tells you when a program adds itself to startup', 0x1F680, 'boot autostart protect', 'opt:StartupGuard'), @('Right-click check', 'Check a file from its right-click menu', 0x1F50D, 'context menu explorer', 'opt:ContextMenu'), @('Scheduled check', 'Every day or every Sunday', 0x1F4C5, 'schedule automatic daily weekly', 'seg:Schedule:0'), @('Check for updates', 'Tells you about a newer version', 0x2B06, 'update version new', 'opt:CheckUpdates'), @('Offline mode', 'Nothing is ever asked online', 0x1F310, 'internet private privacy network', 'opt:Offline'), @('Ask others about a fingerprint', 'Look up known files, never sends the file', 0x1F310, 'reputation virustotal hash lookup online', 'opt:Reputation'))) { & $add $o[0] $o[1] $o[2] $o[3] 'set' $o[4] 0 }
    $finder.list = @($out); $finder.list
}
# every word has to match somewhere. A match at the start of the name comes first.
function Find-Features([string]$text) {
    $words = @($text.ToLower().Trim() -split '\s+' | Where-Object { $_ }); $all2 = @(Get-Features)
    if (-not $words.Count) { return @($all2 | Where-Object { $_.Star } | Sort-Object { $_.Star }) }
    $hits2 = foreach ($f in $all2) {
        $name = $f.Name.ToLower(); $rest = "$($f.Sub) $($f.Words)".ToLower(); $place = 0; $ok = $true
        foreach ($w in $words) { if ($name.StartsWith($w)) { } elseif ($name.Contains($w)) { $place += 1 } elseif ($rest -match "(^|[^a-z])$([regex]::Escape($w))") { $place += 3 } elseif ($rest.Contains($w) -and $w.Length -gt 2) { $place += 5 } else { $ok = $false; break } }
        if ($ok) { [pscustomobject]@{ Place = $place; Item = $f } }
    }
    @($hits2 | Sort-Object Place, { $_.Item.Name } | ForEach-Object { $_.Item } | Select-Object -First 40)
}
function Open-Feature($f) {
    if ($finder.form) { $finder.form.Close() }; Play-Sound 'tab'
    switch ($f.Go) {
        'page' { Set-Page $f.Id } 'check' { if ($script:scanning) { Set-Page 'check' } else { Start-Check $f.Id } } 'tool' { Set-Page 'tools'; Open-Tool $f.Id } 'find' { Show-Filter 'ALL'; Set-Page 'results'; if ($findBox) { [void]$findBox.Focus() } }
        'log' { Open-DetectionLog } 'filter' { Show-Filter $f.Id; Set-Page 'results' } 'report' { Save-Report } 'tour' { Start-Tour } 'mini' { Open-Mini } 'community' { Show-Community } 'start' { Show-StartScreen }
        'set' { Set-Page 'settings'; $settingsPanel.Refresh(); $spot = $settingsUi.rects[[string]$f.Id]; $settingsPanel.Jump($(if ($spot) { [Math]::Max(0, $spot.Y - 90) } else { 0 })); if ($spot) { $settingsUi.hover = [string]$f.Id } }
    }
}
function Show-Finder {
    if ($finder.form) { return }
    $w = 470; $rowH = 54; $at = $header.PointToScreen((New-Object Drawing.Point([int]($bgm.find.X + $bgm.find.Width / 2 - $w / 2), 14))); $edgeR = $form.PointToScreen((New-Object Drawing.Point($form.ClientSize.Width, 0))).X - $w - 10; $at.X = [Math]::Max($form.PointToScreen((New-Object Drawing.Point(10, 0))).X, [Math]::Min($at.X, $edgeR))
    $finder.w = $w; $finder.rowH = $rowH; $room = [Math]::Max(3, [Math]::Min(8, [int][Math]::Floor(($form.ClientSize.Height - 160) / $rowH))); $h = 96 + $room * $rowH + 10; $finder.h = $h; $finder.room = $room; $finder.rows = @(Find-Features ''); $finder.pick = 0; $finder.top = 0; $finder.asked = ''
    $f = New-Object Windows.Forms.Form -Property @{ Text = 'Find a feature'; FormBorderStyle = 'None'; StartPosition = 'Manual'; Location = $at; ClientSize = (New-Object Drawing.Size($w, $h)); ShowInTaskbar = $false; BackColor = $theme.Panel; KeyPreview = $true; Cursor = $heart }
    $f.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($f, $true, $null); $shape = Get-Rounded 0 0 $w $h 26; $f.Region = New-Object Drawing.Region($shape); $shape.Dispose()
    $box = New-Object Windows.Forms.TextBox -Property @{ BorderStyle = 'None'; BackColor = $theme.Panel; ForeColor = [Drawing.Color]::White; Font = (New-Font 14); Location = '54,19'; Width = ($w - 110); MaxLength = 60 }; $f.Controls.Add($box); $f.Add_Shown({ [Xaded.Page]::Cue($finder.box, 'Search features and settings'); [void]$finder.box.Focus() })
    $finder.form = $f; $finder.box = $box; $finder.head = New-Font 10.5 -Bold; $finder.big = New-Font 12 -Bold; $finder.tiny = New-Font 10
    $f.Add_Paint({
        $g = $_.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $finder.rects = @{}; $pale = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(165, 255, 255, 255))
        $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(120, $theme.Glow), 2); $line = Get-Rounded 1 1 ($finder.w - 3) ($finder.h - 3) 26; $g.DrawPath($edge, $line); $edge.Dispose(); $line.Dispose()
        $g.DrawString((Icon 0x1F50D), $emojiFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(16, 13, 32, 37)), $iconMid); $rule = New-Object Drawing.Pen([Drawing.Color]::FromArgb(45, 255, 255, 255)); $g.DrawLine($rule, 18, 58, ($finder.w - 18), 58); $rule.Dispose()
        $g.DrawString($(if (-not $finder.asked) { 'Popular' } elseif ($finder.rows.Count) { "$($finder.rows.Count) found" } else { 'Nothing matches that' }), $finder.head, $pale, 20, 67)
        if (-not $finder.rows.Count) { $g.DrawString('Try a simpler word, like "startup", "music" or "webhook".', $finder.tiny, $pale, 20, 96) }
        for ($i = 0; $i -lt $finder.room -and $i + $finder.top -lt $finder.rows.Count; $i++) {
            $n = $i + $finder.top; $q = $finder.rows[$n]; $y = 92 + $i * $finder.rowH
            if ($n -eq $finder.pick) { $sel = Get-Rounded 10 $y ($finder.w - 20) ($finder.rowH - 4) 16; $sf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(95, $theme.Accent)); $g.FillPath($sf, $sel); $sf.Dispose(); $sel.Dispose() }
            $chip2 = Get-Rounded 18 ($y + 7) 36 36 12; $cf = New-Object Drawing.SolidBrush($theme.Accent); $g.FillPath($cf, $chip2); $cf.Dispose(); $chip2.Dispose(); $g.DrawString((Icon $q.Icon), $emojiFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(20, ($y + 7), 34, 38)), $iconMid)
            $cut2 = New-Object Drawing.StringFormat; $cut2.Trimming = 'EllipsisCharacter'; $cut2.FormatFlags = 'NoWrap'; $g.DrawString($q.Name, $finder.big, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(64, ($y + 4), ($finder.w - 190), 24)), $cut2); $g.DrawString($q.Sub, $finder.tiny, $pale, (New-Object Drawing.RectangleF(64, ($y + 26), ($finder.w - 90), 21)), $cut2)
            $where = switch ($q.Go) { 'tool' { 'Tools' } 'set' { 'Settings' } 'check' { 'Check' } default { '' } }; if ($where) { $rt = New-Object Drawing.StringFormat; $rt.Alignment = 'Far'; $g.DrawString($where, $finder.tiny, $pale, (New-Object Drawing.RectangleF(($finder.w - 130), ($y + 6), 106, 20)), $rt) }
            $finder.rects[$n] = New-Object Drawing.Rectangle(10, $y, ($finder.w - 20), ($finder.rowH - 4))
        }
        if ($finder.rows.Count -gt $finder.room) { $th = ($finder.room * $finder.rowH) * $finder.room / $finder.rows.Count; $ty = 92 + ($finder.room * $finder.rowH - $th) * $finder.top / ($finder.rows.Count - $finder.room); $tb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(80, 255, 255, 255)); $g.FillRectangle($tb, [single]($finder.w - 8), [single]$ty, 3, [single]$th); $tb.Dispose() }
        $pale.Dispose()
    })
    $finder.move = { param($by) if ($finder.rows.Count) { $finder.pick = [Math]::Max(0, [Math]::Min($finder.rows.Count - 1, $finder.pick + $by)); if ($finder.pick -lt $finder.top) { $finder.top = $finder.pick } elseif ($finder.pick -ge $finder.top + $finder.room) { $finder.top = $finder.pick - $finder.room + 1 }; $finder.form.Invalidate() } }
    $box.Add_TextChanged({ $finder.asked = $finder.box.Text.Trim(); $finder.rows = @(Find-Features $finder.box.Text); $finder.pick = 0; $finder.top = 0; $finder.form.Invalidate() })
    $f.Add_KeyDown({ if ($_.KeyCode -eq 'Escape') { $_.SuppressKeyPress = $true; $finder.form.Close() } elseif ($_.KeyCode -eq 'Down') { $_.Handled = $true; & $finder.move 1 } elseif ($_.KeyCode -eq 'Up') { $_.Handled = $true; & $finder.move (-1) } elseif ($_.KeyCode -eq 'Enter') { $_.SuppressKeyPress = $true; if ($finder.rows.Count) { $finder.go = $finder.rows[$finder.pick]; $finder.form.Close() } } })
    $f.Add_MouseWheel({ if ($finder.rows.Count -gt $finder.room) { $finder.top = [Math]::Max(0, [Math]::Min($finder.rows.Count - $finder.room, $finder.top - [Math]::Sign($_.Delta))); $finder.form.Invalidate() } })
    $f.Add_MouseMove({ foreach ($k in @($finder.rects.Keys)) { if ($finder.rects[$k].Contains($_.Location) -and $finder.pick -ne $k) { $finder.pick = $k; $finder.form.Invalidate() } } })
    $f.Add_MouseClick({ foreach ($k in @($finder.rects.Keys)) { if ($finder.rects[$k].Contains($_.Location)) { $finder.go = $finder.rows[$k]; $finder.form.Close(); return } } })
    $f.Add_Deactivate({ if ($finder.form) { $finder.form.Close() } })
    $f.Add_FormClosed({ $finder.form = $null; $header.Invalidate(); if ($finder.go) { $openFeature.Start() } })
    $finder.go = $null; $f.Show($form); $header.Invalidate()
}
# opens the pick once the search window is really gone, so a new window never lands behind it
$openFeature = New-Object Windows.Forms.Timer -Property @{ Interval = 60 }
$openFeature.Add_Tick({ $this.Stop(); $go = $finder.go; $finder.go = $null; if ($go) { try { Open-Feature $go } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) feature: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } } })
# the search box itself, drawn in the top bar
function Draw-FindBox($g, $right, $width) {
    $from = 700; $room = $right - $from
    if ($room -ge 220) { $w = [Math]::Min(400, $room - 10); $x = [int]($from + ($room - $w) / 2) } elseif ($width -ge 560 -and $right - 340 -ge 46) { $w = 38; $x = $right - 46 } else { $bgm.find = $null; return }
    $y = 20; $hot = $bgm.part -eq 'find' -or $finder.form; $bgm.find = New-Object Drawing.Rectangle($x, $y, [int]$w, 38); $body = Get-Rounded $x $y $w 38 38
    $fill = New-Object Drawing.SolidBrush($(if ($w -eq 38) { $theme.Night } else { [Drawing.Color]::FromArgb($(if ($hot) { 48 } else { 28 }), 255, 255, 255) })); $g.FillPath($fill, $body); $fill.Dispose(); $edge = New-Object Drawing.Pen($(if ($hot) { $theme.Glow } else { [Drawing.Color]::FromArgb(75, 255, 255, 255) }), 1.3); $g.DrawPath($edge, $body); $edge.Dispose(); $body.Dispose()
    $g.DrawString((Icon 0x1F50D), $emojiFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(($x + 3), $y, 33, 40)), $iconMid)
    if ($w -gt 38) { $mid = New-Object Drawing.StringFormat; $mid.LineAlignment = 'Center'; $mid.FormatFlags = 'NoWrap'; $ink = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($hot) { 230 } else { 165 }), 255, 255, 255)); $g.DrawString('Search features and settings', $bgmFont, $ink, (New-Object Drawing.RectangleF(($x + 40), $y, ($w - 48), 39)), $mid); $ink.Dispose() }
}
function Draw-SongPicker($g, $right, $y) {
    $w = 214; $x = $right - $w; $on = [bool]$settings.Background; $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $mid.FormatFlags = 'NoWrap'
    $body = Get-Rounded $x $y $w 38 38; $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(28, 255, 255, 255)); $g.FillPath($fill, $body); $fill.Dispose(); $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(75, 255, 255, 255), 1.3); $g.DrawPath($edge, $body); $edge.Dispose()
    foreach ($a in @('prev', $x, -1), @('next', ($x + $w - 38), 1)) {
        $bgm[$a[0]] = New-Object Drawing.Rectangle([int]$a[1], $y, 38, 38); $hot = $bgm.part -eq $a[0]
        if ($hot) { $hb = New-Object Drawing.SolidBrush($theme.Accent); $g.FillEllipse($hb, [single]($a[1] + 4), [single]($y + 4), 30, 30); $hb.Dispose() }
        $ap = New-Object Drawing.Pen([Drawing.Color]::FromArgb($(if ($hot) { 255 } else { 190 }), 255, 255, 255), 2.2); $ap.StartCap = 'Round'; $ap.EndCap = 'Round'; $ap.LineJoin = 'Round'; $ax = $a[1] + 19; $ay = $y + 19
        $g.DrawLines($ap, [Drawing.PointF[]]@((New-Object Drawing.PointF(($ax - 2.5 * $a[2]), ($ay - 5))), (New-Object Drawing.PointF(($ax + 2.5 * $a[2]), $ay)), (New-Object Drawing.PointF(($ax - 2.5 * $a[2]), ($ay + 5))))); $ap.Dispose()
    }
    $bgm.name = New-Object Drawing.Rectangle(($x + 38), $y, ($w - 76), 38); $saved = $g.Save(); $g.SetClip($bgm.name, [Drawing.Drawing2D.CombineMode]::Intersect)
    $p = [Math]::Min([double]1, ($clock.Elapsed.TotalSeconds - $bgm.slide) / 0.3); $ease = 1 - [Math]::Pow(1 - $p, 3); $shift = $bgm.way * 46 * (1 - $ease); $alpha = [int]($(if ($on) { 255 } else { 140 }) * $ease)
    $name = $bgmSongs[(Get-BgSong)][1]; $tw = $g.MeasureString($name, $bgmFont).Width; $cx = $x + $w / 2 + $shift; $tx = $cx - ($tw + 18) / 2; $ink = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($alpha, 255, 255, 255)); $bars = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($alpha, $theme.Glow))
    for ($k = 0; $k -lt 3; $k++) { $bh = if ($on) { 5 + 9 * [Math]::Abs([Math]::Sin($snow.t * (2.6 + $k * 0.7) + $k * 1.3)) } else { 4 }; $g.FillRectangle($bars, [single]($tx + $k * 5), [single]($y + 26 - $bh), 3, [single]$bh) }
    $g.DrawString($name, $bgmFont, $ink, [single]($tx + 17), [single]($y + 19 - $g.MeasureString($name, $bgmFont).Height / 2)); $ink.Dispose(); $bars.Dispose(); $g.Restore($saved); $body.Dispose()
}
$header.Add_Paint({
    param($sender, $e)
    & $paintSnow $sender $e
    $g = $e.Graphics
    # Logo: glowing ring with an X
    $pink = [Drawing.Color]::FromArgb(255,105,190)
    $cyan = $theme.Glow
    $glow = 4 + 3 * [Math]::Sin($snow.t * 2)
    $halo = New-Object Drawing.Pen([Drawing.Color]::FromArgb(70, $theme.Glow), [single]$glow)
    $ring = New-Object Drawing.Pen($cyan, 3)
    $g.DrawEllipse($halo, 16, 12, 56, 56); $g.DrawEllipse($ring, 16, 12, 56, 56)
    if ($gif) {
        $now = Get-GifFrame $snow.t
        $circle = New-Object Drawing.Drawing2D.GraphicsPath
        $circle.AddEllipse(17, 13, 54, 54)
        $saved = $g.Save()
        $g.SetClip($circle)
        $g.InterpolationMode = 'Bilinear'
        $g.DrawImage($now, 17, 13, 54, 54)
        $g.Restore($saved); $circle.Dispose()
        $g.DrawEllipse($ring, 16, 12, 56, 56)
    } else {
        Limb $g $pink 8 31 27 57 53
        Limb $g $pink 8 57 27 31 53
    }
    $g.TextRenderingHint = 'AntiAlias'
    if (-not $headerArt.title) { $headerArt.small = New-Font 10.5; $headerArt.title = New-Font 24 -Bold; foreach ($letter in 'Xaded Unmask'.ToCharArray()) { $headerArt.w[$letter] = if ($letter -eq ' ') { 12 } else { $g.MeasureString([string]$letter, $headerArt.title, 100, [Drawing.StringFormat]::GenericTypographic).Width + 1 } } }
    $small = $headerArt.small; $title = $headerArt.title; $x = 88; $n = 0
    $ink = Brush 255 255 255; $shade = (New-Object Drawing.SolidBrush($theme.Accent))
    foreach ($letter in 'Xaded Unmask'.ToCharArray()) {
        $y = 9; $g.DrawString([string]$letter, $title, $shade, [single]($x + 1.5), [single]($y + 2), [Drawing.StringFormat]::GenericTypographic)
        $g.DrawString([string]$letter, $title, $ink, [single]$x, [single]$y, [Drawing.StringFormat]::GenericTypographic)
        $x += $headerArt.w[$letter]
        $n++
    }
    $ink.Dispose(); $shade.Dispose()
    $g.DrawString((L 'rat, keylogger, crypto miner detection  |  never deletes without asking  |  made by xadedd'), $small, ((New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(175, 255, 255, 255)))), [single]91, [single]52)
    $halo.Dispose(); $ring.Dispose()
    # music button, top right
    if ($bgm.media -and $snow.t) { $v = $bgm.level * [Math]::Min([double]1, ($clock.Elapsed.TotalSeconds - $bgm.from) / $bgm.fade); if ([Math]::Abs($bgm.media.Volume - $v) -gt 0.001) { $bgm.media.Volume = $v } }
    $on = $settings.Background; $words = L $(if ($on) { 'Music on' } else { 'Music off' }); $bw = 128; $bx = $sender.Width - $bw - 16; $by = 20; $bgm.rect = New-Object Drawing.Rectangle($bx, $by, $bw, 38); $g.SmoothingMode = 'AntiAlias'; if ($sender.Width -ge 1050) { Draw-SongPicker $g ($bx - 10) $by } else { $bgm.prev = $null; $bgm.next = $null; $bgm.name = $null }
    Draw-FindBox $g $(if ($sender.Width -ge 1050) { $bx - 10 - 214 } else { $bx }) $sender.Width
    $pill = Get-Rounded $bx $by $bw 38 38; $area = New-Object Drawing.Rectangle(($bx - 1), $by, ($bw + 2), 38)
    $fill = if ($on) { New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Accent, $theme.Strong, [single]0) } else { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(30, 255, 255, 255)) }
    $g.SmoothingMode = 'AntiAlias'; if ($on) { Draw-Glow $g $bx $by $bw 38 38 $theme.Accent $(if ($bgm.hover) { 230 } else { 150 }) 9 }; $g.FillPath($fill, $pill); $fill.Dispose(); $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb($(if ($bgm.hover) { 235 } else { 110 }), 255, 255, 255), 1.6); $g.DrawPath($edge, $pill); $edge.Dispose(); $pill.Dispose()
    $white = [Drawing.Brushes]::White; $sy = $by + 19; $sx = $bx + 14
    $g.FillPolygon($white, [Drawing.PointF[]]@((New-Object Drawing.PointF($sx, ($sy - 3))), (New-Object Drawing.PointF(($sx + 4), ($sy - 3))), (New-Object Drawing.PointF(($sx + 10), ($sy - 8))), (New-Object Drawing.PointF(($sx + 10), ($sy + 8))), (New-Object Drawing.PointF(($sx + 4), ($sy + 3))), (New-Object Drawing.PointF($sx, ($sy + 3)))))
    $wp = New-Object Drawing.Pen([Drawing.Color]::White, 2); $wp.StartCap = 'Round'; $wp.EndCap = 'Round'
    if ($on) { $g.DrawArc($wp, ($sx + 8), ($sy - 5), 9, 10, -55, 110); $g.DrawArc($wp, ($sx + 7), ($sy - 9), 16, 18, -55, 110) } else { $g.DrawLine($wp, ($sx + 14), ($sy - 4), ($sx + 22), ($sy + 4)); $g.DrawLine($wp, ($sx + 22), ($sy - 4), ($sx + 14), ($sy + 4)) }
    $wp.Dispose(); $side = New-Object Drawing.StringFormat; $side.LineAlignment = 'Center'; $g.DrawString($words, $small, $white, (New-Object Drawing.RectangleF(($sx + 28), $by, 90, 38)), $side)
})

$top.Add_Paint($paintSnow)
$fitStatus = {
    $measure = $status.CreateGraphics()
    $two = ([string]$status.Text).Split([char[]]@([char]10), 2); $room = [Math]::Max(100, $status.Width - 250); $needed = $measure.MeasureString($two[0], $statusBig, $room).Height + $(if ($two.Count -gt 1) { $measure.MeasureString($two[1], $status.Font, $room).Height + 4 } else { 0 })
    $measure.Dispose()
    $want = [int][Math]::Min(150, [Math]::Max(48, $needed + 22))
    $want = [Math]::Min($want, [Math]::Max(62, [int]($form.ClientSize.Height * 0.115)))   # never let words push the page away
    if ($status.Height -ne $want) { $status.Height = $want }
    $status.Invalidate()
}
$status.Add_TextChanged($fitStatus)
$explain = @{ rect = $null; hover = $false }
$status.Add_MouseMove({ $explain.hover = [bool]($explain.rect -and $explain.rect.Contains($_.Location)) })
$status.Add_MouseLeave({ $explain.hover = $false })
$status.Add_MouseClick({ if ($explain.rect -and $explain.rect.Contains($_.Location)) { Play-Sound 'tab'; if ($list.SelectedItems.Count -and $list.SelectedItems[0].Name -eq 'log') { Start-FileCheck ([string]$list.SelectedItems[0].Tag) } else { Show-Explanation } } })
$form.Add_Resize($fitStatus)
$status.Add_Paint({
    param($sender, $e)
    & $paintSnow $sender $e
    $g = $e.Graphics; $g.TextRenderingHint = 'AntiAlias'; $g.SmoothingMode = 'AntiAlias'; $h = $sender.Height
    $explain.rect = $null; $room = $sender.Width - 44
    if ($view.page -eq 'results' -and $list.SelectedItems.Count) {
        $room -= 200; $r = New-Object Drawing.Rectangle(($sender.Width - 196), [int](($h - 40) / 2), 182, 40); Draw-GlowPill $g $r.X $r.Y 182 40 $theme.Accent $explain.hover
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $g.DrawString($(if ($list.SelectedItems[0].Name -eq 'log') { 'Check this file' } else { 'Explain it simply' }), $cardTitle, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($r.X, $r.Y, 182, 40)), $mid); $explain.rect = $r
    }
    # a colored edge, a bold first line, and the rest underneath
    $bar = Get-Rounded 12 12 5 ($h - 24) 5; $bf = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle(11, 10, 8, ($h - 20))), $theme.Glow, $theme.Accent, [single]90); $g.FillPath($bf, $bar); $bf.Dispose(); $bar.Dispose()
    $parts = ([string]$sender.Text).Split([char[]]@([char]10), 2); $first = $parts[0].Trim(); $rest = if ($parts.Count -gt 1) { $parts[1].Trim() } else { '' }
    $top1 = [int]$g.MeasureString($first, $statusBig, [int]$room).Height; $g.DrawString($first, $statusBig, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(27, 9, $room, ($h - 14))))
    if ($rest) {
        $tx = 28; if ($rest -match '^Tip: ?') { $rest = $rest.Substring($Matches[0].Length); $rest = $rest.Substring(0, 1).ToUpper() + $rest.Substring(1); $chip = Get-Rounded 29 ($top1 + 13) 40 21 21; $cf = New-Object Drawing.SolidBrush($theme.Accent); $g.FillPath($cf, $chip); $cf.Dispose(); $chip.Dispose(); $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $g.DrawString('TIP', $statusTip, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(25, ($top1 + 14), 49, 21)), $mid); $tx = 74 }
        $pale = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(222, 216, 245)); $g.DrawString($rest, $status.Font, $pale, (New-Object Drawing.RectangleF($tx, ($top1 + 12), ($room - $tx + 28), ($h - $top1 - 12)))); $pale.Dispose()
    }
})
foreach ($c in $header,$top,$status) {
    $c.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($c, $true, $null)
}
$frame = @{ n = 0; last = 0.0 }
$frameTick = {
    Update-Scan
    Update-FileCheck
    Update-Tool; Update-Talk
    if ($form.WindowState -eq 'Minimized' -or -not $form.Visible) { return }
    $now = $clock.Elapsed.TotalSeconds; $dt = [Math]::Min([double]0.1, $now - $frame.last); $frame.last = $now; $frame.n++; $pace = $dt * 60
    $snow.t = Get-AnimTime
    $prog.shown += ($prog.value - $prog.shown) * [Math]::Min([double]1, 0.12 * $pace)
    $page = switch ($view.page) { 'settings' { $settingsPanel } 'history' { $historyPanel } 'startup' { $startupPanel } 'tools' { $toolsPanel } 'info' { $infoPanel } 'summary' { $summaryPanel } 'news' { $newsPanel } 'support' { $supportPanel } 'home' { $empty } 'file' { $filePanel } 'check' { $checkPanel } default { if ($empty.Visible) { $empty } } }
    $gliding = $false; if ($page -is [Xaded.Page]) { [void]$page.Step($dt); $gliding = $page.Moving }
    if ($infoAcc.f -lt 1) { $infoAcc.f = [Math]::Min([double]1, [double]$infoAcc.f + 0.07 * $pace); if ($infoAcc.f -ge 1) { $script:uiVersion++ } }
    if ($view.page -in 'startup', 'tools') { Update-StartupLoad }
    if ($page) { $page.Invalidate() }
    # while a page glides, everything around it takes fewer turns so the page gets the time
    $turn = $frame.n % $(if ($gliding) { 6 } else { 2 })
    if ($turn -eq 0) { $header.Invalidate(); $status.Invalidate() } elseif ($turn -eq 1) { $top.Invalidate(); $discordPanel.Invalidate() }
    Update-Bar $now; if ($bar.Visible) { $bar.Invalidate() }
}
$snowTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 15 }; $snowTimer.Add_Tick($frameTick)
$form.Add_Shown({ try { [Xaded.Pump]::Start($form, [Action]$frameTick) } catch { $snowTimer.Start() }; if (-not $fxReady) { [void](Show-Message "Part of the app could not start, so some pages will be empty. Please send xaded59 this file: $(Join-Path $env:TEMP 'xaded_ui_errors.log')") } })

# Click a row to read the whole explanation; moving bar while scanning
$list.Add_SelectedIndexChanged({
    if ($list.SelectedItems.Count) {
        $row = $list.SelectedItems[0]
        $status.Text = "$($row.Text)  |  $($row.SubItems[2].Text)`n$($row.SubItems[3].Text)"
    }
})
$list.HotTracking = $false

$form.Controls.Add($bar)
$bar.Add_MouseMove({ $barStop.hover = [bool]($barStop.rect -and $barStop.rect.Contains($_.Location)) })
$bar.Add_MouseLeave({ $barStop.hover = $false })
$bar.Add_MouseClick({ if ($barStop.rect -and $barStop.rect.Contains($_.Location)) { Stop-Check } })

$filters = New-Object Windows.Forms.FlowLayoutPanel -Property @{ Dock='Top'; AutoSize=$true; AutoSizeMode='GrowAndShrink'; Padding='10,6,8,6'; BackColor=$theme.Night }
$filters.Add_Paint({ $g = $_.Graphics; $line = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Rectangle(0, 0, [Math]::Max(1, $filters.Width), 3)), $theme.Accent, $theme.Accent2, [single]0); $g.FillRectangle($line, 0, ($filters.Height - 2), $filters.Width, 2); $line.Dispose() })
$chipNames = @{ ALL='All'; WARNING='Warnings'; FP=(L 'False positives'); ROBLOX='Roblox'; INFO='Info'; OK='OK'; EXT='Extensions'; PAST='Removed' }
$chipColors = @{ ALL='Lavender'; WARNING='MistyRose'; FP='LightYellow'; ROBLOX='MistyRose'; INFO='WhiteSmoke'; OK='Honeydew'; EXT='AliceBlue' }
$chipAccent = @{ ALL=@(124,77,255); WARNING=@(225,60,95); FP=@(215,150,20); ROBLOX=@(230,40,60); INFO=@(120,120,145); OK=@(35,165,105); EXT=@(0,150,200); PAST=@(105,125,190) }
$chipTarget = @{}; $chipShown = @{}; $chipBump = @{}; $chipHover = @{}
foreach ($name in $chipOrder) { $chipTarget[$name] = 0; $chipShown[$name] = 0; $chipBump[$name] = 0.0 }
$chipFont = New-Font 12 -Bold
$countFont = New-Font 11 -Bold
$chipSizer = [Drawing.Graphics]::FromImage((New-Object Drawing.Bitmap(1,1)))
$chips = foreach ($name in $chipOrder) {
    $chip = New-Object Windows.Forms.Panel -Property @{ Tag=$name; Size='150,42'; Margin='0,4,5,0' }
    $chip.Width = [int]($chipSizer.MeasureString((L $chipNames[$name]), $chipFont).Width + 86)
    $navFit.chipFull[$name] = $chip.Width; $navFit.chipSmall[$name] = $chip.Width - 27
    $chip.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($chip, $true, $null)
    $chip.Add_Paint({
        param($sender, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
        $name = $sender.Tag; $on = $view.filter -eq $name -and $view.page -eq 'results'; $rgb = $chipAccent[$name]; $hot = $chipHover[$name]; $some = $chipTarget[$name] -gt 0
        $accent = if ($name -eq 'ALL') { $theme.Accent } else { [Drawing.Color]::FromArgb($rgb[0], $rgb[1], $rgb[2]) }
        $g.Clear($theme.Night); $w = $sender.Width; $h = $sender.Height; $lift = if ($hot -and -not $on) { 1 } else { 0 }
        $body = Get-Rounded 5 (6 - $lift) ($w - 11) ($h - 12) ($h - 12); if ($on -or $some -or $hot) { Draw-Glow $g 5 (6 - $lift) ($w - 11) ($h - 12) ($h - 12) $accent $(if ($on) { 230 } elseif ($hot) { 200 } else { 120 }) 6 }; $area = New-Object Drawing.Rectangle(0, 0, $w, $h)
        # glass tab: lit up in its own color when picked, tinted when it has something in it
        $dark = [Drawing.Color]::FromArgb([int]($accent.R * 0.55), [int]($accent.G * 0.55), [int]($accent.B * 0.6))
        $fill = if ($on) { New-Object Drawing.Drawing2D.LinearGradientBrush($area, $accent, $dark, [single]25) } else { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($hot) { 95 } elseif ($some) { 62 } else { 30 }), $(if ($some -or $hot) { $accent } else { [Drawing.Color]::White }))) }
        $g.FillPath($fill, $body); $fill.Dispose()
        $edge = New-Object Drawing.Pen($(if ($on) { [Drawing.Color]::FromArgb(230, 255, 255, 255) } else { [Drawing.Color]::FromArgb($(if ($hot) { 255 } elseif ($some) { 190 } else { 70 }), $accent) }), $(if ($on) { 1.8 } else { 1.4 })); $g.DrawPath($edge, $body); $edge.Dispose()
        if ($on) { $shine = Get-Rounded 16 (8 - $lift) ($w - 33) 10 10; $sb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(38, 255, 255, 255)); $g.FillPath($sb, $shine); $sb.Dispose(); $shine.Dispose() }
        $body.Dispose()
        # little drawn icon in a round badge
        $ix = if ($navFit.chips) { -200 } else { 12 }; $iy = ($h - 24) / 2 - $lift; $ib = New-Object Drawing.SolidBrush($(if ($on) { [Drawing.Color]::White } else { $accent })); $g.FillEllipse($ib, $ix, [single]$iy, 24, 24); $ib.Dispose()
        $pen = New-Object Drawing.Pen($(if ($on) { $accent } else { [Drawing.Color]::White }), 2.4); $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'; $cx = $ix + 12; $cy = $iy + 12; $db = New-Object Drawing.SolidBrush($pen.Color)
        switch ($name) {
            'ALL' { foreach ($k in -4, 0, 4) { $g.DrawLine($pen, [single]($cx - 5), [single]($cy + $k), [single]($cx + 5), [single]($cy + $k)) } }
            'WARNING' { $g.DrawLine($pen, [single]$cx, [single]($cy - 6), [single]$cx, [single]($cy + 1)); $g.FillEllipse($db, [single]($cx - 1.6), [single]($cy + 4), 3.2, 3.2) }
            'FP' { $g.DrawArc($pen, [single]($cx - 4), [single]($cy - 7), 8, 7.5, 170, 235); $g.DrawLine($pen, [single]$cx, [single]$cy, [single]$cx, [single]($cy + 1.5)); $g.FillEllipse($db, [single]($cx - 1.6), [single]($cy + 4.4), 3.2, 3.2) }
            'ROBLOX' { $g.DrawLines($pen, [Drawing.PointF[]]@((New-Object Drawing.PointF(($cx - 5), ($cy - 4))), (New-Object Drawing.PointF($cx, ($cy - 6))), (New-Object Drawing.PointF(($cx + 5), ($cy - 4))), (New-Object Drawing.PointF(($cx + 4), ($cy + 2))), (New-Object Drawing.PointF($cx, ($cy + 6))), (New-Object Drawing.PointF(($cx - 4), ($cy + 2))), (New-Object Drawing.PointF(($cx - 5), ($cy - 4))))) }
            'INFO' { $g.FillEllipse($db, [single]($cx - 1.7), [single]($cy - 7), 3.4, 3.4); $g.DrawLine($pen, [single]$cx, [single]($cy - 1), [single]$cx, [single]($cy + 6)) }
            'OK' { $g.DrawLines($pen, [Drawing.PointF[]]@((New-Object Drawing.PointF(($cx - 5), ($cy + 0.5))), (New-Object Drawing.PointF(($cx - 1.5), ($cy + 4))), (New-Object Drawing.PointF(($cx + 5), ($cy - 4))))) }
            'PAST' { $g.DrawArc($pen, [single]($cx - 6.5), [single]($cy - 6.5), 13, 13, 215, 300); $g.DrawLines($pen, [Drawing.PointF[]]@((New-Object Drawing.PointF($cx, ($cy - 3.5))), (New-Object Drawing.PointF($cx, ($cy + 0.5))), (New-Object Drawing.PointF(($cx + 3), ($cy + 2))))) }
            default { $g.DrawRectangle($pen, [single]($cx - 5), [single]($cy - 2), 7, 7); $g.DrawArc($pen, [single]($cx - 4), [single]($cy - 7), 5, 5, 180, 180); $g.DrawArc($pen, [single]($cx + 0.5), [single]($cy - 1), 5, 5, 270, 180) }
        }
        $pen.Dispose(); $db.Dispose()
        $left = New-Object Drawing.StringFormat; $left.LineAlignment = 'Center'; $left.FormatFlags = 'NoWrap'
        $ink = New-Object Drawing.SolidBrush($(if ($on -or $some -or $hot) { [Drawing.Color]::White } else { [Drawing.Color]::FromArgb(185, 255, 255, 255) })); $g.DrawString((L $chipNames[$name]), $chipFont, $ink, (New-Object Drawing.RectangleF($(if ($navFit.chips) { 17 } else { 41 }), (-$lift), ($w - $(if ($navFit.chips) { 47 } else { 74 })), $h)), $left); $ink.Dispose()
        # count, hops a little each time it climbs
        $text = [string]$chipShown[$name]; $bw = [Math]::Max(26, 12 + 9 * $text.Length); $up = 3 * $chipBump[$name] + $lift; $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
        $pill = Get-Rounded ($w - $bw - 13) (($h - 22) / 2 - $up) $bw 22 22; $pb = New-Object Drawing.SolidBrush($(if ($on) { [Drawing.Color]::White } elseif ($some) { $accent } else { [Drawing.Color]::FromArgb(45, 255, 255, 255) })); $g.FillPath($pb, $pill); $pb.Dispose(); $pill.Dispose()
        $nb = New-Object Drawing.SolidBrush($(if ($on) { $dark } else { [Drawing.Color]::White })); $g.DrawString($text, $countFont, $nb, (New-Object Drawing.RectangleF(($w - $bw - 13), (($h - 22) / 2 - $up), $bw, 23)), $mid); $nb.Dispose()
    })
    $chip.Add_Click({ Play-Sound 'tab'; Show-Filter $this.Tag; Set-Page 'results' })
    $chip.Add_MouseEnter({ $chipHover[$this.Tag] = $true; $this.Invalidate() })
    $chip.Add_MouseLeave({ $chipHover[$this.Tag] = $false; $this.Invalidate() })
    $filters.Controls.Add($chip); $chip
}
# Counts climb toward the real number instead of jumping
$chipTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 15 }
$chipTimer.Add_Tick({
    if ($form.WindowState -eq 'Minimized') { return }
    foreach ($chip in $chips) {
        $name = $chip.Tag; $gap = $chipTarget[$name] - $chipShown[$name]
        if ($gap -ne 0) {
            $chipShown[$name] += [Math]::Sign($gap) * [Math]::Max(1, [int][Math]::Ceiling([Math]::Abs($gap) * 0.12))
            $chipBump[$name] = 1.0; $chip.Invalidate()
        } elseif ($chipBump[$name] -gt 0) {
            $chipBump[$name] = [Math]::Max([double]0, [double]$chipBump[$name] - 0.1); $chip.Invalidate()
        }
    }
})
$chipTimer.Start()
Step-Curtain 0.21
$form.Controls.Add($filters)
# Discord pill: part of the filter row, pushed to the right when there is room, wraps to the next line when not
$discord = @{ name = 'xaded59'; hover = $false; copiedUntil = 0.0; server = $false }
$serverUrl = ''   # your Discord invite, like https://discord.gg/abc123. While it is empty, the Community button says the server is not open yet.
$pillPair = 394   # the Community pill, a gap, and the name pill
$discordFont = New-Font 12 -Bold
$discordLogo = $null; $discordAvatar = $null
foreach ($pair in @(@('discord_logo.png', 'logo'), @('discord_avatar.png', 'avatar'))) {
    $file = Join-Path $here $pair[0]
    if (Test-Path -LiteralPath $file) { if ($pair[1] -eq 'logo') { $discordLogo = [Drawing.Image]::FromFile($file) } else { $discordAvatar = [Drawing.Image]::FromFile($file) } }
}
$pillWidth = 240; $tagFont = New-Font 8.5 -Bold; $discordSmall = New-Font 9.5
$discordPanel = New-Object Windows.Forms.Panel -Property @{ Size=(New-Object Drawing.Size($pillWidth, 50)); Margin='0,0,0,0'; BackColor=$theme.Night }
$discordPanel.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($discordPanel, $true, $null)
$communityIcon = $emojiFont
function Test-Server { $serverUrl -match '^https://(discord\.gg|discord\.com/invite)/[A-Za-z0-9-]+$' }
$discordPanel.Add_Paint({
    param($sender, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $g.Clear($theme.Night)
    $h = $sender.Height
    if ($sender.Width -gt $pillWidth) {
        $on = $discord.server; $c1 = Get-Rounded 1 3 143 ($h - 6) ($h - 6); $f1 = New-Object Drawing.SolidBrush($(if ($on) { [Drawing.Color]::FromArgb(70, 88, 101, 242) } else { [Drawing.Color]::FromArgb(24, 255, 255, 255) })); $g.FillPath($f1, $c1); $f1.Dispose()
        $p1 = New-Object Drawing.Pen($(if ($on) { [Drawing.Color]::FromArgb(230, 130, 142, 255) } else { [Drawing.Color]::FromArgb(62, 255, 255, 255) }), 1.3); $g.DrawPath($p1, $c1); $p1.Dispose(); $c1.Dispose()
        $b1 = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(88, 101, 242)); $g.FillEllipse($b1, 9, [single](($h - 32) / 2), 32, 32); $b1.Dispose()
        $m1 = New-Object Drawing.StringFormat; $m1.Alignment = 'Center'; $m1.LineAlignment = 'Center'; $m1.FormatFlags = 'NoWrap, NoClip'; $g.DrawString((Icon 0x1F4AC), $communityIcon, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(5, (($h - 40) / 2 + 1), 40, 40)), $m1)
        $m1.Alignment = 'Near'; $g.DrawString('Community', $discordFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(47, ($h * 0.36 - 12), 96, 24)), $m1); $s1 = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(170, 255, 255, 255)); $g.DrawString($(if (Test-Server) { 'Join us' } else { 'Coming soon' }), $discordSmall, $s1, (New-Object Drawing.RectangleF(47, ($h * 0.68 - 11), 96, 22)), $m1); $s1.Dispose()
        $g.TranslateTransform([single]($sender.Width - $pillWidth), [single]0)
    }
    $copied = $clock.Elapsed.TotalSeconds -lt $discord.copiedUntil; $w = $pillWidth; $hot = $discord.hover
    $blurple = [Drawing.Color]::FromArgb(88, 101, 242); $shape = Get-Rounded 1 3 ($w - 3) ($h - 6) ($h - 6)
    $fill = New-Object Drawing.SolidBrush($(if ($hot) { [Drawing.Color]::FromArgb(70, $blurple) } else { [Drawing.Color]::FromArgb(24, 255, 255, 255) })); $g.FillPath($fill, $shape); $fill.Dispose()
    $edge = New-Object Drawing.Pen($(if ($hot) { [Drawing.Color]::FromArgb(230, 130, 142, 255) } else { [Drawing.Color]::FromArgb(62, 255, 255, 255) }), 1.3); $g.DrawPath($edge, $shape); $edge.Dispose(); $shape.Dispose()
    $g.InterpolationMode = 'HighQualityBicubic'; $as = 32; $ay = ($h - $as) / 2; $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse(9, [single]$ay, $as, $as)
    if ($discordAvatar) { $saved = $g.Save(); $g.SetClip($circle, [Drawing.Drawing2D.CombineMode]::Intersect); $g.DrawImage($discordAvatar, 9, [int]$ay, $as, $as); $g.Restore($saved) } else { $g.FillPath([Drawing.Brushes]::White, $circle) }
    $ring = New-Object Drawing.Pen([Drawing.Color]::FromArgb(90, 255, 255, 255), 1.2); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
    # right side: the Discord mark, or a tick once the name is copied
    $bx = $w - 41; $badge = New-Object Drawing.SolidBrush($(if ($copied) { [Drawing.Color]::FromArgb(35, 165, 90) } else { $blurple })); Draw-Glow $g $bx $ay 32 32 32 $badge.Color $(if ($hot) { 230 } else { 130 }) 6; $g.FillEllipse($badge, [single]$bx, [single]$ay, 32, 32); $badge.Dispose()
    if ($copied) { $tick = New-Object Drawing.Pen([Drawing.Color]::White, 2.4); $tick.StartCap = 'Round'; $tick.EndCap = 'Round'; $tick.LineJoin = 'Round'; $g.DrawLines($tick, [Drawing.PointF[]]@((New-Object Drawing.PointF(($bx + 10), ($ay + 16.5))), (New-Object Drawing.PointF(($bx + 14.5), ($ay + 21))), (New-Object Drawing.PointF(($bx + 22), ($ay + 12))))); $tick.Dispose() }
    elseif ($discordLogo) { $lw = 19; $lh = [int]($lw * $discordLogo.Height / $discordLogo.Width); $g.DrawImage($discordLogo, (New-Object Drawing.Rectangle([int]($bx + (32 - $lw) / 2), [int]($ay + (32 - $lh) / 2), $lw, $lh))) }
    $line = New-Object Drawing.StringFormat; $line.FormatFlags = 'NoWrap, NoClip'; $line.LineAlignment = 'Center'
    $g.DrawString($discord.name, $discordFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(48, ($h * 0.36 - 12), 110, 24)), $line)
    $nameW = $g.MeasureString($discord.name, $discordFont).Width; $tx = 48 + $nameW + 2; $tw = $g.MeasureString('Developer', $tagFont).Width + 8; $ty = $h * 0.36 - 9
    $tag = Get-Rounded $tx $ty $tw 17 8; $tagFill = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF(($tx - 1), $ty, ($tw + 2), 18)), $theme.Accent, $theme.Accent2, [single]0); $g.FillPath($tagFill, $tag); $tagFill.Dispose(); $tag.Dispose()
    $tagMid = New-Object Drawing.StringFormat; $tagMid.Alignment = 'Center'; $tagMid.LineAlignment = 'Center'; $tagMid.FormatFlags = 'NoWrap, NoClip'; $g.DrawString('Developer', $tagFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($tx, $ty, $tw, 18)), $tagMid)
    $sub = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(170, 255, 255, 255)); $g.DrawString($(if ($copied) { 'Copied' } elseif ($hot) { 'Copy username' } else { 'Discord' }), $discordSmall, $sub, (New-Object Drawing.RectangleF(48, ($h * 0.68 - 11), 120, 22)), $line); $sub.Dispose()
})
$discordPanel.Add_MouseMove({ $gap = $this.Width - $pillWidth; $discord.server = $gap -gt 0 -and $_.X -lt ($gap - 8); $discord.hover = $_.X -ge $gap; $this.Cursor = if ($discord.server -or $discord.hover) { [Windows.Forms.Cursors]::Hand } else { [Windows.Forms.Cursors]::Default } })
$discordPanel.Add_MouseLeave({ $discord.hover = $false; $discord.server = $false })
function Show-Community {
    $open = Test-Server
    $answer = Show-FancyDialog 'Community' $(if ($open) { 'Join our Discord' } else { 'Our Discord is almost ready' }) $(if ($open) { 'This opens the invite in your browser. We never ask for your password there.' } else { "The server is not open yet. Until then, message $($discord.name) on Discord." }) $(if ($open) { @(@{ Text = 'JOIN'; Note = 'Open the invite'; Result = 'Yes'; From = @(88,101,242); To = @(124,77,255) }, @{ Text = 'CLOSE'; Note = 'Not now'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) } else { @(@{ Text = 'COPY NAME'; Note = $discord.name; Result = 'Retry'; From = @(88,101,242); To = @(124,77,255) }, @{ Text = 'CLOSE'; Note = 'Not now'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) }) $form 0 $null @(,@('What it is for', @(130,200,255), @('Get help with a result you do not understand', 'Report a false alarm or share an idea', 'Hear about new versions first')))
    if ($answer -eq 'Yes') { try { Start-Process $serverUrl } catch { [void](Show-Message "Couldn't open it. The invite is $serverUrl") } } elseif ($answer -eq 'Retry') { try { [Windows.Forms.Clipboard]::SetText($discord.name); Say "Copied. Message $($discord.name) on Discord." } catch { } }
}
$discordPanel.Add_Click({ if ($discord.server) { Play-Sound 'tab'; Show-Community; return }; if (-not $discord.hover) { return }; try { [Windows.Forms.Clipboard]::SetText($discord.name) } catch { }; $discord.copiedUntil = $clock.Elapsed.TotalSeconds + 1.8 })
$filters.Controls.Add($discordPanel)
# Small windows: tabs and filters shrink so each stays on one row
$navButtons = @($homeButton, $quick, $full, $fileButton, $toolsButton, $show, $startupButton, $infoButton, $settingsButton)
$fitTop = {
    if ($form.WindowState -eq 'Minimized' -or $navFit.busy) { return }
    $w = $form.ClientSize.Width; $sumFull = 20; $sumSmall = 20; foreach ($b in $navButtons) { $sumFull += $navFit.full[[string]$b.Tag] + 6; $sumSmall += $navFit.small[[string]$b.Tag] + 6 }
    $mode = if ($sumFull -le $w -and $form.ClientSize.Height -ge 800) { 0 } elseif ($sumSmall -le $w) { 1 } elseif ($sumSmall - 9 * 26 -le $w) { 3 } else { 2 }
    $chipsFull = 24; $chipsSmall = 24; foreach ($c in $chips) { $chipsFull += $navFit.chipFull[$c.Tag] + 5; $chipsSmall += $navFit.chipSmall[$c.Tag] + 5 }
    $small = if ($chipsFull + $pillPair -le $w) { 0 } else { 1 }; $rest = $w - $(if ($small) { $chipsSmall } else { $chipsFull }); $withDiscord = $rest -ge $pillWidth; $pillsNow = if ($rest -ge $pillPair) { $pillPair } else { $pillWidth }
    $key = "$mode|$small|$withDiscord|$pillsNow"; if ($navFit.key -eq $key) { return }
    $navFit.busy = $true; $navFit.key = $key; $navFit.mode = $mode; $navFit.chips = $small
    try {
        $top.SuspendLayout(); $filters.SuspendLayout()
        foreach ($b in $navButtons) {
            $tag = [string]$b.Tag; $b.Width = if ($mode -eq 0) { $navFit.full[$tag] } elseif ($mode -eq 1) { $navFit.small[$tag] } elseif ($mode -eq 3) { $navFit.small[$tag] - 26 } else { 46 }; $b.Height = if ($mode -or $settings.Compact) { 44 } else { 66 }
            $navFit.tip.SetToolTip($b, $(if ($mode -eq 2) { L $(if ($buttonTitles[$tag]) { $buttonTitles[$tag] } else { $tag }) } else { '' })); $b.Invalidate()
        }
        foreach ($c in $chips) { $c.Width = if ($small) { $navFit.chipSmall[$c.Tag] } else { $navFit.chipFull[$c.Tag] }; $c.Invalidate() }
        $discordPanel.Width = $pillsNow; $discordPanel.Visible = $withDiscord
    } finally { $filters.ResumeLayout($true); $top.ResumeLayout($true); $navFit.busy = $false }
    & $placeDiscord
}
$placeDiscord = {
    $used = $filters.Padding.Left + $filters.Padding.Right + 4
    foreach ($chip in $chips) { $used += $chip.Width + $chip.Margin.Horizontal }
    $room = $filters.ClientSize.Width - $used - $discordPanel.Width
    $leftGap = if ($room -ge 0) { $room } else { 0 }
    if ($discordPanel.Margin.Left -ne $leftGap) { $discordPanel.Margin = New-Object Windows.Forms.Padding($leftGap, 0, 0, 0) }
}
$filters.Add_Resize($placeDiscord); $filters.Add_Resize({ $filters.Invalidate() })
$form.Add_Shown($placeDiscord); $form.Add_Resize($fitTop); $form.Add_Shown($fitTop)
$form.Controls.SetChildIndex($filters, 1)
Update-Chips
$status.Height = 62
$empty = New-Object Windows.Forms.Panel -Property @{ Dock='Fill'; BackColor=[Drawing.Color]::FromArgb(247,244,255) }
$empty.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($empty, $true, $null)
$homeArt = @{}
# ---------- Home: one card with the result, one strip with what we look for, and quiet links below ----------
$homeLayer = @{ key = ''; pic = $null; ox = 0.0; oy = 0.0; k = 1.0; face = $null }
$homeFont = @{ meta = (New-Font 11.5 -Bold); head = (New-Font 26 -Bold); body = (New-Font 12.5); btn = (New-Font 12.5 -Bold); num = (New-Font 22 -Bold); label = (New-Font 11); name = (New-Font 11.5 -Bold); link = (New-Font 12 -Bold); tiny = (New-Font 10) }
if ($iconFamily) { $homeFont.icon = New-Object Drawing.Font($iconFamily, [single]15); $homeFont.iconSmall = New-Object Drawing.Font($iconFamily, [single]12.5) } else { $homeFont.icon = $emojiFont; $homeFont.iconSmall = $emojiFont }
$threatArt = @{ 'Keyloggers' = 'keyboard'; 'RATs' = 'monitor'; 'Crypto miners' = 'cpu'; 'Stealers' = 'key-round'; 'Roblox risks' = 'gamepad-2'; 'File lockers' = 'file-lock' }
function Get-HomeState {
    $list2 = @($all | Where-Object { Test-Counted $_ }); $worst = @($list2 | Where-Object { $_.Level -eq 'WARNING' })
    $red = [Drawing.Color]::FromArgb(214, 48, 86); $amber = [Drawing.Color]::FromArgb(200, 130, 16); $green = [Drawing.Color]::FromArgb(24, 145, 92)
    $s = @{ color = $theme.Accent; head = 'Ready when you are!'; text = 'Quick Check looks at new and risky files. Full Check looks at everything and takes longer.'; buttons = @(@('quick', (L 'Quick Check'), 'play', 1), @('fullgo', 'Full Check', 'file-search', 0)); meta = $(if ($script:streak -gt 0) { "$($script:streak) $(L $(if ($script:streak -eq 1) { 'clean check in a row' } else { 'clean checks in a row' }))" } else { 'No check yet today' }) }
    if ($script:scanning) { $s.head = L 'Scanning your PC now!'; $s.text = 'You can keep using your PC. Results show up in the tabs above as we find them.'; $s.buttons = @(); $s.meta = $script:checkName; return $s }
    if (-not $all.Count) { return $s }
    $s.meta = $script:checkName; if ($script:lastScan -and $script:lastScan.When) { $long = [TimeSpan]::FromSeconds([double]$script:lastScan.Seconds); $s.meta += " at $(([DateTime]$script:lastScan.When).ToString('h:mm tt')), took $(if ($long.TotalMinutes -ge 1) { "$([int][Math]::Floor($long.TotalMinutes)) min $($long.Seconds) sec" } else { "$([Math]::Max(1, $long.Seconds)) sec" })" }
    $save = @(@('report', 'Save', 'file-text', 0), @('share', 'Share', 'share-2', 0))
    switch ($script:mood) {
        'found' {
            $s.color = $red; $s.head = L 'Uh oh... we found something.'; $n = $worst.Count
            $s.text = if ($n) { "$($worst[0].What) looks harmful: $((([string]$worst[0].Type) -replace ' \(Roblox\)$', '' -split ' \+ ' | Select-Object -First 2) -join ' and ').$(if ($n -gt 1) { " $($n - 1) more like it." }) Don't open $(if ($n -gt 1) { 'them' } else { 'it' })." } else { 'Open your warnings to see what it is.' }
            $s.buttons = @(@('warn', 'See what it is', 'shield-alert', 1), @('guide', 'What do I do now?', 0x1F198, 0)) + $save
        }
        'minor' { if ($script:ranBefore) { $s.color = $amber; $s.head = 'Clean now, but something ran before.'; $s.text = 'Windows Defender removed it. Change your passwords from your phone if you have not since then.'; $s.buttons = @(@('warn', 'See what it was', 'shield-alert', 1), @('guide', 'What do I do now?', 0x1F198, 0)) + $save }
                  else { $s.color = $amber; $s.head = 'Nothing harmful found.'; $s.text = "$($script:minorCount) small thing$(if ($script:minorCount -ne 1) { 's are' } else { ' is' }) worth a look, but none of it is proof of a virus."; $s.buttons = @(,@('warn', 'Take a look', 'file-search', 1)) + $save } }
        'clean' { $s.color = $green; $s.head = L 'All clear! Your PC looks clean.'; $s.text = 'Nothing we checked steals passwords, logs your keys, mines or locks files.'; $s.buttons = @(,@('summary', 'See what we checked', 0x1F4CA, 1)) + $save }
        default { $s.head = 'This check did not finish.'; $s.text = 'These are only the results from before it stopped. Run it again to be sure.'; $s.buttons = @(,@('quick', 'Check again', 'play', 1)) + $save }
    }
    $s
}
function Draw-HomeLayer($W0, $H0) {
    $s = Get-HomeState; $homeTop.rects = @{}; $homeCards.Clear(); $homeReport.rect = $null; $homeShare.rect = $null; $hover = $homeTop.hover
    # room for everything, bigger on big screens
    $need = if ($H0 -lt 430) { 398.0 } else { 486.0 }; $k = [Math]::Max(0.62, [Math]::Min(1.2, ($H0 - 70) / $need)); if (($W0 - 44) / $k -lt 860) { $k = [Math]::Max(0.62, ($W0 - 44) / 860.0) }
    $dw = [Math]::Min(1200.0, ($W0 - 44) / $k); $wide = $dw -ge 1020; $used = $need * $k; $ox = ($W0 - $dw * $k) / 2; $oy = $(if ($H0 -lt 430) { 50 } else { 56 }) + [Math]::Max(0.0, ($H0 - 70 - $used) * 0.42)
    $homeLayer.ox = $ox; $homeLayer.oy = $oy; $homeLayer.k = $k; $homeLayer.face = @(134.0, 132.0, 148.0)
    if ($homeLayer.pic) { $homeLayer.pic.Dispose() }; $homeLayer.pic = New-Object Drawing.Bitmap($W0, $H0, [Drawing.Imaging.PixelFormat]::Format32bppPArgb)
    $g = [Drawing.Graphics]::FromImage($homeLayer.pic); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $white = [Drawing.Brushes]::White
    $spot = { param($x, $y, $w, $h) New-Object Drawing.Rectangle([int]($ox + $x * $k), [int]($oy + $y * $k), [int]($w * $k), [int]($h * $k)) }
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft); $tone = New-Object Drawing.SolidBrush($s.color); $accent = New-Object Drawing.SolidBrush($theme.Accent)
    $mid = $iconMid; $left = New-Object Drawing.StringFormat; $left.LineAlignment = 'Center'; $left.FormatFlags = 'NoWrap'; $left.Trimming = 'EllipsisCharacter'
    # top right: start screen and support. Top left: only when there is an update.
    if (-not $script:scanning) {
        $bx = $W0 - 16; $items = @(,@('start', (L 'Start screen'), 0x21A9)); if ($script:mood -ne 'found') { $items += ,@('support', 'Support', 0x1F496) }
        foreach ($it in $items) {
            $tw = [int]$g.MeasureString($it[1], $homeFont.name).Width + 44; $bx -= $tw; $hot = $hover -eq $it[0]; $pill = Get-Rounded $bx 13 $tw 32 32; $col = if ($it[0] -eq 'support') { [Drawing.Color]::FromArgb(220, 62, 118) } else { $theme.Accent }
            $fill = New-Object Drawing.SolidBrush($(if ($hot) { $col } else { [Drawing.Color]::FromArgb(215, 255, 255, 255) })); $g.FillPath($fill, $pill); $fill.Dispose(); $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(70, $col), 1.2); $g.DrawPath($edge, $pill); $edge.Dispose(); $pill.Dispose()
            $ib = New-Object Drawing.SolidBrush($(if ($hot) { [Drawing.Color]::White } else { $col })); $g.DrawString((Icon $it[2]), $emojiFont, $ib, (New-Object Drawing.RectangleF(($bx + 6), 13, 28, 33)), $mid); $g.DrawString($it[1], $homeFont.name, $ib, (New-Object Drawing.RectangleF(($bx + 32), 13, $tw, 32)), $left); $ib.Dispose()
            $homeTop.rects[$it[0]] = New-Object Drawing.Rectangle($bx, 13, $tw, 32); $bx -= 8
        }
        if ($update.newest) { $t2 = if ($update.jobHandle) { "Updating $([Math]::Max(0, $update.shown))%" } else { L 'Update available' }; $tw = [int]$g.MeasureString($t2, $homeFont.name).Width + 46; Draw-GlowPill $g 16 13 $tw 32 ([Drawing.Color]::FromArgb(28,150,96)) ($hover -eq 'update'); $g.DrawString((Icon 0x2B06), $emojiFont, $white, (New-Object Drawing.RectangleF(22, 13, 28, 33)), $mid); $g.DrawString($t2, $homeFont.name, $white, (New-Object Drawing.RectangleF(48, 13, $tw, 32)), $left); $homeTop.rects['update'] = New-Object Drawing.Rectangle(16, 13, $tw, 32) }
    }
    $g.TranslateTransform([single]$ox, [single]$oy); $g.ScaleTransform([single]$k, [single]$k)

    # --- the result
    $hh = 264; for ($i = 7; $i -gt 0; $i--) { $sh = Get-Rounded (-$i) (4 - $i + 3) ($dw + 2 * $i) ($hh + 2 * $i) (28 + 2 * $i); $sb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(4, 30, 25, 60)); $g.FillPath($sb, $sh); $sb.Dispose(); $sh.Dispose() }
    $card = Get-Rounded 0 0 $dw $hh 28; $g.FillPath($white, $card); $saved = $g.Save(); $g.SetClip($card, [Drawing.Drawing2D.CombineMode]::Intersect)
    $wash = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF(-1, -1, ($dw * 0.62), ($hh + 2))), [Drawing.Color]::FromArgb(46, $s.color), [Drawing.Color]::FromArgb(0, $s.color), [single]0); $g.FillRectangle($wash, 0, 0, [single]($dw * 0.62 - 2), $hh); $wash.Dispose(); $g.Restore($saved)
    $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(60, $s.color), 1.2); $g.DrawPath($edge, $card); $edge.Dispose(); $card.Dispose()
    $tx = 252.0; $sx = if ($wide) { $dw - 252 } else { $dw }; $room = $sx - $tx - 26
    $g.DrawString($s.meta, $homeFont.meta, $tone, (New-Object Drawing.RectangleF($tx, 34, $room, 24)), $left)
    $hf = $homeFont.head; if ($g.MeasureString($s.head, $hf).Width -gt $room) { $hf = $homeFont.num }; $g.DrawString($s.head, $hf, $ink, (New-Object Drawing.RectangleF(($tx - 3), 58, ($room + 6), 46)), $left)
    if ($script:scanning) {
        $track = Get-Rounded $tx 176 $room 14 14; $tb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(34, $theme.Accent)); $g.FillPath($tb, $track); $tb.Dispose(); $track.Dispose()
        $fw = [Math]::Max(14.0, $room * $prog.shown / 100); $bar4 = Get-Rounded $tx 176 $fw 14 14; $fb = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF(($tx - 1), 175, ($fw + 2), 16)), $theme.Light, $theme.Accent, [single]0); $g.FillPath($fb, $bar4); $fb.Dispose(); $bar4.Dispose()
        $pc = "$([int][Math]::Round($prog.shown))%"; $g.DrawString($pc, $homeFont.btn, $accent, [single]$tx, [single]198); $pw = $g.MeasureString($pc, $homeFont.btn).Width; $g.DrawString($prog.text, $homeFont.body, $soft, (New-Object Drawing.RectangleF(($tx + $pw + 6), 197, ($room - $pw - 6), 26)), $left)
    } else {
        $bx = $tx; $by = 186
        foreach ($b in $s.buttons) {
            if (-not $wide -and $b[0] -in 'report', 'share') { $bw = 44 } else { $bw = [int]$g.MeasureString($b[1], $homeFont.btn).Width + $(if ($b[3]) { 56 } else { 50 }) }
            if ($bx + $bw -gt $sx - 16) { break }; $hot = $hover -eq $b[0]
            if ($b[3]) { Draw-GlowPill $g $bx $by $bw 44 $s.color $hot; $cb = $white } else { $pill = Get-Rounded $bx $by $bw 44 44; $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($hot) { 40 } else { 17 }), $s.color)); $g.FillPath($fill, $pill); $fill.Dispose(); $pill.Dispose(); $cb = $tone }
            $g.DrawString((Icon $b[2]), $homeFont.iconSmall, $cb, (New-Object Drawing.RectangleF($(if ($bw -eq 44) { $bx + 9 } else { $bx + 15 }), $by, 26, 45)), $mid); if ($bw -ne 44) { $g.DrawString($b[1], $homeFont.btn, $cb, (New-Object Drawing.RectangleF(($bx + 41), $by, $bw, 44)), $left) }
            $homeTop.rects[$b[0]] = & $spot $bx $by $bw 44; $bx += $bw + 10
        }
    }
    # three numbers on the right
    if ($wide) {
        $rule = New-Object Drawing.Pen([Drawing.Color]::FromArgb(26, 30, 25, 60), 1); $g.DrawLine($rule, [single]$sx, 34, [single]$sx, ($hh - 34)); $dash = '0'; $scan = $script:lastScan -and $script:lastScan.Log
        $looked = if ($script:logVals.Count) { '{0:N0}' -f $script:logVals.Count } else { $dash }; $n1 = if ($all.Count) { [string]$chipTarget['WARNING'] } else { $dash }; $n2 = if ($all.Count) { [string]$chipTarget['PAST'] } else { $dash }
        $first = if ($script:scanning) { @(('{0:m\:ss}' -f $scanClock.Elapsed), 'so far', '') } else { @($looked, 'files looked at', '') }
        $rowY = 36; foreach ($r in $first, @($n1, 'worth a look', 'warn'), @($n2, 'already removed', 'past')) {
            $on = $r[2] -and $r[0] -ne '0'; $hot = $on -and $hover -eq "stat-$($r[2])"; $g.DrawString($r[0], $homeFont.num, $(if ($hot) { $tone } else { $ink }), (New-Object Drawing.RectangleF(($sx + 24), $rowY, 200, 36)), $left); $g.DrawString($r[1], $homeFont.label, $(if ($hot) { $tone } else { $soft }), [single]($sx + 26), [single]($rowY + 35))
            if ($on) { $g.DrawString((Icon 'chevron-right'), $homeFont.iconSmall, $(if ($hot) { $tone } else { $soft }), (New-Object Drawing.RectangleF(($dw - 56), ($rowY + 10), 30, 34)), $mid); $homeTop.rects["stat-$($r[2])"] = & $spot ($sx + 12) ($rowY - 4) 228 60 }
            $rowY += 66
        }
        $rule.Dispose()
    }

    # --- what we look for: one strip, six kinds
    $y = $hh + 18; $sh2 = 112; Draw-Card $g 0 $y $dw $sh2 $theme.Accent; $names = @($tallyRules.Keys); $cw = $dw / $names.Count; $known = $script:tally -and ($all.Count -or $script:scanning); $half = $known -and -not $script:scanning -and -not $script:mood
    for ($i = 0; $i -lt $names.Count; $i++) {
        $n = if ($known) { [int]$script:tally[$names[$i]] } else { 0 }; $cx = $i * $cw; $hit = $n -and -not $script:scanning; $hot = $hit -and $homeHover.name -eq $names[$i]
        if ($i) { $rule = New-Object Drawing.Pen([Drawing.Color]::FromArgb(22, 30, 25, 60), 1); $g.DrawLine($rule, [single]$cx, [single]($y + 22), [single]$cx, [single]($y + $sh2 - 22)); $rule.Dispose() }
        $c = if ($n) { if ($script:mood -eq 'minor') { [Drawing.Color]::FromArgb(200, 130, 16) } else { [Drawing.Color]::FromArgb(214, 48, 86) } } else { $theme.Accent }
        if ($hit) { $bg = Get-Rounded ($cx + 8) ($y + 8) ($cw - 16) ($sh2 - 16) 16; $bb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($hot) { 40 } else { 20 }), $c)); $g.FillPath($bb, $bg); $bb.Dispose(); $bg.Dispose(); $homeCards[$names[$i]] = & $spot $cx $y $cw $sh2 }
        $cb = New-Object Drawing.SolidBrush($c); $g.DrawString((Icon $threatArt[$names[$i]]), $homeFont.icon, $cb, (New-Object Drawing.RectangleF(($cx + 18), ($y + 18), 30, 32)), $mid)
        if ($known) { $nb = New-Object Drawing.SolidBrush($(if ($n) { $c } else { [Drawing.Color]::FromArgb(24, 145, 92) })); $far = New-Object Drawing.StringFormat; $far.Alignment = 'Far'; $far.LineAlignment = 'Center'; if ($n -or $script:scanning) { $g.DrawString([string]$n, $homeFont.num, $nb, (New-Object Drawing.RectangleF(($cx + $cw - 92), ($y + 15), 74, 38)), $far) } elseif (-not $half) { $g.DrawString((Icon 0x2705), $homeFont.icon, $nb, (New-Object Drawing.RectangleF(($cx + $cw - 50), ($y + 18), 30, 32)), $mid) }; $nb.Dispose() }
        $g.DrawString((L $names[$i]), $homeFont.name, $ink, (New-Object Drawing.RectangleF(($cx + 18), ($y + 55), ($cw - 24), 22)), $left)
        $g.DrawString($(if ($hit) { L 'View list' } elseif ($script:scanning) { L 'so far' } elseif ($half) { 'not fully checked' } elseif ($known) { L 'none found' } else { 'not checked yet' }), $homeFont.label, $(if ($hit) { $cb } else { $soft }), [single]($cx + 18), [single]($y + 77)); $cb.Dispose()
    }

    # --- quiet links
    $y += $sh2 + 18; $links = @(); if ($script:lastScan) { $links += ,@('find', 'Search this scan', 'Find any file', 0x1F50D); $links += ,@('summary', 'Scan summary', 'What was checked', 0x1F4CA) } else { $links += ,@('file', 'Check a file', 'Before you open it', 'file-search'); $links += ,@('tour', 'Show me around', 'A 30 second tour', 'compass') }
    $links += ,@('history', (L 'History'), 'Your last checks', 0x1F552); $links += ,@('level', "Level $(Get-Level $settings.XP)", 'Outfits and themes', 0x2B50); $links += ,@('mini', (L 'Mini mode'), 'A small window', 0x1F4CC); $links += ,@('news', "What's new", 'Latest changes', 0x2728)
    if (-not $script:scanning -and $oy + ($y + 60) * $k -lt $H0 + 8) {
        $gap = 12; $lw = ($dw - $gap * ($links.Count - 1)) / $links.Count; $i = 0
        foreach ($l in $links) {
            $x = $i * ($lw + $gap); $hot = $hover -eq $l[0]; $tile = Get-Rounded $x $y $lw 74 18; $fill = New-Object Drawing.SolidBrush($(if ($hot) { [Drawing.Color]::White } else { [Drawing.Color]::FromArgb(170, 255, 255, 255) })); $g.FillPath($fill, $tile); $fill.Dispose()
            $edge = New-Object Drawing.Pen($(if ($hot) { $theme.Accent } else { [Drawing.Color]::FromArgb(26, 30, 25, 60) }), $(if ($hot) { 1.6 } else { 1 })); $g.DrawPath($edge, $tile); $edge.Dispose(); $tile.Dispose()
            $g.DrawString((Icon $l[3]), $homeFont.icon, $accent, (New-Object Drawing.RectangleF(($x + 13), $y, 30, 75)), $mid)
            $g.DrawString($l[1], $homeFont.link, $ink, (New-Object Drawing.RectangleF(($x + 50), ($y + 15), ($lw - 54), 22)), $left); $g.DrawString($l[2], $homeFont.tiny, $soft, (New-Object Drawing.RectangleF(($x + 50), ($y + 38), ($lw - 54), 20)), $left)
            $homeTop.rects[$l[0]] = & $spot $x $y $lw 74; $i++
        }
    }
    $homeLayer.tip = $oy + ($y + 74) * $k; foreach ($b in $ink, $soft, $tone, $accent) { $b.Dispose() }; $g.Dispose()
    $homeLayer.text = $s.text; $homeLayer.room = $room; $homeLayer.color = $s.color
}
function Draw-Home($g, $W0, $H0) {
    $key = "$W0|$H0|$($script:uiVersion)|$($homeTop.hover)|$($homeHover.name)|$($script:mood)|$($script:scanning)|$($all.Count)|$($chipTarget['WARNING'])|$($chipTarget['PAST'])|$($update.newest)|$($theme.Accent.ToArgb())|$($script:streak)|$(if ($script:scanning) { "$([int]($prog.shown * 3))|$($prog.text)" })"
    if ($homeLayer.key -ne $key) { Draw-HomeLayer $W0 $H0; $homeLayer.key = $key }
    $g.DrawImageUnscaled($homeLayer.pic, 0, 0)
    # only the picture and the words beside it change every frame
    $k = $homeLayer.k; $saved = $g.Save(); $g.TranslateTransform([single]$homeLayer.ox, [single]$homeLayer.oy); $g.ScaleTransform([single]$k, [single]$k)
    $cx = $homeLayer.face[0]; $cy = $homeLayer.face[1]; $size = $homeLayer.face[2]; $bob = 3 * [Math]::Sin($snow.t * 1.8); $top = $cy - $size / 2 + $bob + $(if ([int]$settings.Outfit -or $season.name) { 14 } else { 0 })
    if ($script:scanning) { $cx += 6 * [Math]::Sin($snow.t * 1.6) }
    $halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(34, $homeLayer.color)); $g.FillEllipse($halo, [single]($cx - $size / 2 - 11), [single]($top - 11), ($size + 22), ($size + 22)); $halo.Dispose()
    if (Get-Poke) { $py = Draw-Poke $g $cx $top $size; Draw-Outfit $g $cx $py $size }
    elseif (-not $script:scanning -and $script:mood -and $moodImages[$script:mood]) { Draw-Mood $g $cx $top $size }
    elseif ($gif) {
        $now = Get-GifFrame $snow.t; $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]($cx - $size / 2), [single]$top, [single]$size, [single]$size)
        $keep = $g.Save(); $g.SetClip($circle, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'Bilinear'; $g.DrawImage($now, [single]($cx - $size / 2), [single]$top, [single]$size, [single]$size); $g.Restore($keep)
        $ring = New-Object Drawing.Pen($homeLayer.color, 4); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose(); Draw-Outfit $g $cx $top $size
    }
    if ($script:scanning) {
        if (-not (Get-Poke)) { Draw-Searching $g $cx ($top + $size / 2) ($size * 0.55) }
        $spin = New-Object Drawing.Pen($theme.Accent2, 5); $spin.StartCap = 'Round'; $spin.EndCap = 'Round'; $g.DrawArc($spin, [single]($cx - $size / 2 - 8), [single]($top - 8), ($size + 16), ($size + 16), [single](($snow.t * 240) % 360), 80); $spin.Dispose()
    }
    # when she talks, her words take the place of the text
    if ($talk.text -and $talk.until -gt $clock.Elapsed.TotalSeconds) { Draw-Bubble $g 262 138 ([Math]::Min(420, $homeLayer.room)) }
    else { $sb = New-Object Drawing.SolidBrush($theme.Soft); $g.DrawString($homeLayer.text, $homeFont.body, $sb, (New-Object Drawing.RectangleF(252, 110, [single]$homeLayer.room, 58))); $sb.Dispose() }
    $g.Restore($saved)
    $poke.rect = New-Object Drawing.Rectangle([int]($homeLayer.ox + ($homeLayer.face[0] - $size / 2) * $k), [int]($homeLayer.oy + ($homeLayer.face[1] - $size / 2) * $k), [int]($size * $k), [int]($size * $k))
    if (-not $script:scanning -and $H0 - $homeLayer.tip -gt 40) { $sb = New-Object Drawing.SolidBrush($theme.Soft); $g.DrawString("Tip of the day: $tipToday", $homeFont.label, $sb, (New-Object Drawing.RectangleF(0, [single]($homeLayer.tip + 6), $W0, 30)), $iconMid); $sb.Dispose() }
}
$empty.Add_Paint({
    param($sender, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
    $area = New-Object Drawing.Rectangle(0, 0, [Math]::Max(1, $sender.Width), [Math]::Max(1, $sender.Height))
    Draw-Wash $g $area
    Draw-Snow $g $sender.Width $sender.Height $snowViolet 0
    if ($view.page -eq 'home') { try { Draw-Home $g ([Math]::Max(400, $sender.Width)) ([Math]::Max(200, $sender.Height)) } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) home: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }; return }
    $homeTop.rects = @{}

    $cx = $sender.Width / 2
    $hat = if ([int]$settings.Outfit -or $season.name) { 34 } else { 0 }
    $scale = [Math]::Min([Math]::Min([double]1, ($sender.Height - 12) / [double](400 + $hat)), ($sender.Width - 20) / [double]1010)
    if ($scale -lt 1) {
        $g.TranslateTransform([single]($cx * (1 - $scale)), [single]6); $g.ScaleTransform([single]$scale, [single]$scale); $top0 = 8 + $hat
    } else { $top0 = ($sender.Height - 396 - $hat) / 2 + $hat }
    $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
    $ink = (New-Object Drawing.SolidBrush($theme.Ink)); $soft = (New-Object Drawing.SolidBrush($theme.Soft)); $violet = (New-Object Drawing.SolidBrush($theme.Accent))
    $card = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235, 255, 255, 255))
    $bob = 6 * [Math]::Sin($snow.t * 2)
    $halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](40 + 25 * [Math]::Sin($snow.t * 3)), $theme.Accent))
    $g.FillEllipse($halo, [single]($cx - 76), [single]($top0 - 6 + $bob), 152, 152); $halo.Dispose()
    $gx = $cx + $(if ($script:scanning) { 12 * [Math]::Sin($snow.t * 1.6) } else { 0 })
    if (Get-Poke) { $py = Draw-Poke $g $cx ($top0 + 5 + $bob) 130; Draw-Outfit $g $cx $py 130 }
    elseif (-not $script:scanning -and $view.page -eq 'home' -and $script:mood -and $moodImages[$script:mood]) { Draw-Mood $g $cx ($top0 + 5 + $bob) 130 }
    elseif ($gif) {
        $now = Get-GifFrame $snow.t
        $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]($gx - 65), [single]($top0 + 5 + $bob), 130, 130)
        $saved = $g.Save(); $g.SetClip($circle); $g.InterpolationMode = 'Bilinear'
        $g.DrawImage($now, [single]($gx - 65), [single]($top0 + 5 + $bob), 130, 130); $g.Restore($saved)
        $ring = New-Object Drawing.Pen($theme.Accent, 4); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
        Draw-Outfit $g $gx ($top0 + 5 + $bob) 130
    }
    if ($script:scanning -and -not (Get-Poke)) { Draw-Searching $g $gx ($top0 + 70 + $bob) 72 }
    Draw-Bubble $g ($cx + 98) ($top0 + 58 + $bob)
    $poke.rect = New-Object Drawing.Rectangle([int]($cx - 65 * $scale), [int]($(if ($scale -lt 1) { ($top0 + 5) * $scale + 6 } else { $top0 + 5 })), [int](130 * $scale), [int](130 * $scale))
    if ($script:scanning) {
        $spin = New-Object Drawing.Pen($theme.Accent2, 5); $spin.StartCap = 'Round'; $spin.EndCap = 'Round'
        $g.DrawArc($spin, [single]($cx - 73), [single]($top0 - 3 + $bob), 146, 146, [single](($snow.t * 240) % 360), 80); $spin.Dispose()
    }
    $head = if ($view.page -eq 'home') {
                if ($script:scanning) { L 'Scanning your PC now!' } elseif ($script:mood -eq 'clean') { L 'All clear! Your PC looks clean.' } elseif ($script:mood -eq 'found') { L 'Uh oh... we found something.' } elseif ($script:mood -eq 'minor' -and $script:ranBefore) { 'Nothing harmful now, but something ran before.' } elseif ($script:mood -eq 'minor') { "Looking good! Just $($script:minorCount) thing$(if ($script:minorCount -ne 1) { 's' }) to look at." } elseif ($all.Count) { L 'All done! Here is what we found.' } else { L 'Ready when you are!' }
            } elseif ($script:scanning) { (L 'Looking around...') } elseif ($find.words.Count) { "Nothing called `"$($find.words -join ' ')`" in this scan" } elseif ($find.newOnly) { 'Nothing new here since last time' } else { (L 'Nothing in this group!') }
    if (-not $homeArt.big) { $homeArt.big = New-Font 22 -Bold; $homeArt.small = New-Font 11.5; $homeArt.bold = New-Font 12 -Bold; $homeArt.mode = New-Font 12.5 -Bold; $homeArt.number = New-Font 26 -Bold }
    $big = $homeArt.big; $small = $homeArt.small; $smallBold = $homeArt.bold
    $g.DrawString($head, $big, $ink, [single]$cx, [single]($top0 + 150), $mid)
    $line = if ($view.page -eq 'home' -and $script:scanning) { "$([int][Math]::Round($prog.shown))%  |  $($prog.text)" }
            elseif ($view.page -eq 'home' -and $chipTarget['PAST']) { "$($chipTarget['PAST']) older detection$(if ($chipTarget['PAST'] -ne 1) { 's are' } else { ' is' }) already gone from this PC. See the Removed tab." }
            elseif ($view.page -eq 'home' -and $all.Count) { (L 'Pick a filter above to see every result. Start with Warnings.') } elseif ($view.page -eq 'results' -and $find.words.Count) { $(if ($script:logPaths.Count) { 'Try part of the name, or pick the All filter. To look inside any file right now, use Check a file.' } else { 'Run a Quick Check first, then you can search every file it looked at.' }) } else { '' }
    if ($view.page -eq 'home' -and $script:checkName -and ($script:scanning -or $all.Count)) {
        $modeFont = $homeArt.mode
        $g.DrawString("($($script:checkName))", $modeFont, $violet, [single]$cx, [single]($top0 + 188), $mid)
    }
    if ($line) { $g.DrawString($line, $small, $soft, [single]$cx, [single]($top0 + 212), $mid) }
    $homeCards.Clear()
    if ($script:tally -and $view.page -eq 'home') {
        $k = 0
        foreach ($name in $script:tally.Keys) {
            $n = $script:tally[$name]; $left = [int]($cx - (166 * $script:tally.Count - 16) / 2 + 166 * $k)
            $lift = 0
            $clickable = $n -and -not $script:scanning
            $hovered = $clickable -and $homeHover.name -eq $name
            $shape = Get-Rounded $left ($top0 + 236 + $lift) 150 112 30
            $g.FillPath($card, $shape)
            if ($hovered) { $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(225,60,95), 2); $g.DrawPath($edge, $shape); $edge.Dispose() }
            $shape.Dispose()
            if ($clickable) {
                $homeCards[$name] = if ($scale -lt 1) { New-Object Drawing.Rectangle([int]($left * $scale + $cx * (1 - $scale)), [int](($top0 + 236) * $scale + 6), [int](150 * $scale), [int](112 * $scale)) }
                                    else { New-Object Drawing.Rectangle([int]$left, [int]($top0 + 236), 150, 112) }
            }
            $tone = if ($n -and $script:mood -eq 'minor') { Brush 225 145 20 } elseif ($n) { Brush 225 60 95 } else { Brush 35 165 105 }
            $numberFont = $homeArt.number
            $g.DrawString([string]$n, $numberFont, $tone, [single]($left + 75), [single]($top0 + 245 + $lift), $mid)
            $g.DrawString((L $name), $smallBold, $ink, [single]($left + 75), [single]($top0 + 291 + $lift), $mid)
            if ($clickable) {
                Draw-GlowPill $g ($left + 27) ($top0 + 312 + $lift) 96 26 $(if ($hovered) { [Drawing.Color]::FromArgb(225,60,95) } else { $theme.Accent }) $hovered
                $g.DrawString((L 'View list'), $smallBold, [Drawing.Brushes]::White, [single]($left + 75), [single]($top0 + 315 + $lift), $mid)
            } else {
                $caption = if ($script:scanning) { (L 'so far') } else { (L 'none found') }
                $g.DrawString($caption, $small, $soft, [single]($left + 75), [single]($top0 + 315 + $lift), $mid)
            }
            $tone.Dispose(); $k++
        }
        $steps = @()
    } else {
        $steps = @(('1', (L 'Pick a check'), (L 'Quick, or Full for more')), ('2', (L 'Wait a bit'), (L 'Watch the bar fill up')), ('3', (L 'Read results'), (L 'Red rows first')))
    }
    for ($k = 0; $k -lt $steps.Count; $k++) {
        $left = [int]($cx - 330 + 230 * $k)
        $lift = 0
        $shape = Get-Rounded $left ($top0 + 236 + $lift) 200 112 32
        $g.FillPath($card, $shape); $shape.Dispose()
        $g.FillEllipse($violet, [single]($left + 84), [single]($top0 + 248 + $lift), 32, 32)
        $g.DrawString($steps[$k][0], $smallBold, [Drawing.Brushes]::White, [single]($left + 100), [single]($top0 + 253 + $lift), $mid)
        $g.DrawString($steps[$k][1], $smallBold, $ink, [single]($left + 100), [single]($top0 + 287 + $lift), $mid)
        $g.DrawString($steps[$k][2], $small, $soft, [single]($left + 100), [single]($top0 + 313 + $lift), $mid)
    }
    $homeReport.rect = $null; $homeShare.rect = $null
    if ($view.page -eq 'home' -and -not $script:scanning -and $all.Count) {
        $rx = $cx - 200; $ry = $top0 + 360
        Draw-GlowPill $g $rx $ry 190 36 $theme.Accent $homeReport.hover
        $g.DrawString((L 'Save a report'), $smallBold, [Drawing.Brushes]::White, [single]($rx + 95), [single]($ry + 7), $mid)
        $sx = $cx + 10
        Draw-GlowPill $g $sx $ry 190 36 ([Drawing.Color]::FromArgb(250,90,165)) $homeShare.hover ([Drawing.Color]::FromArgb(205,70,170))
        $g.DrawString((L 'Share result'), $smallBold, [Drawing.Brushes]::White, [single]($sx + 95), [single]($ry + 7), $mid)
        $homeShare.rect = if ($scale -lt 1) { New-Object Drawing.Rectangle([int]($sx * $scale + $cx * (1 - $scale)), [int]($ry * $scale + 6), [int](190 * $scale), [int](36 * $scale)) } else { New-Object Drawing.Rectangle([int]$sx, [int]$ry, 190, 36) }
        $homeReport.rect = if ($scale -lt 1) { New-Object Drawing.Rectangle([int]($rx * $scale + $cx * (1 - $scale)), [int]($ry * $scale + 6), [int](190 * $scale), [int](36 * $scale)) } else { New-Object Drawing.Rectangle([int]$rx, [int]$ry, 190, 36) }
    }
    $tip = if ($script:scanning) { (L 'You can keep using your PC. Results also appear in the filters as they are found.') } else { "Tip of the day: $tipToday" }
    if (-not $homeReport.rect) { $g.DrawString($tip, $small, $soft, [single]$cx, [single]($top0 + 371), $mid) }
    foreach ($item in $ink, $soft, $violet, $card) { $item.Dispose() }
})
$content.Controls.Add($empty); $empty.BringToFront()
$homeCards = @{}; $homeHover = @{ name = '' }
$empty.Add_MouseMove({
    $homeTop.hover = ''; foreach ($k in @($homeTop.rects.Keys)) { if ($homeTop.rects[$k].Contains($_.Location)) { $homeTop.hover = $k } }
    $homeShare.hover = [bool]($homeShare.rect -and $homeShare.rect.Contains($_.Location))
    $homeReport.hover = [bool]($homeReport.rect -and $homeReport.rect.Contains($_.Location))
    $homeHover.name = ''
    foreach ($name in @($homeCards.Keys)) { if ($homeCards[$name].Contains($_.Location)) { $homeHover.name = $name } }
})
$empty.Add_MouseLeave({ $homeHover.name = ''; $homeReport.hover = $false })
$homeReport = @{ rect = $null; hover = $false }
$homeTop = @{ rects = @{}; hover = '' }
$homeShare = @{ rect = $null; hover = $false }
$empty.Add_MouseClick({
    foreach ($k in @($homeTop.rects.Keys)) {
        if (-not $homeTop.rects[$k].Contains($_.Location)) { continue }
        Play-Sound 'tab'
        switch ($k) { 'quick' { Start-Check 'QuickScan' } 'fullgo' { Start-Check 'FullScan' } { $_ -in 'warn', 'stat-warn' } { Show-Filter 'WARNING'; Set-Page 'results' } 'stat-past' { Show-Filter 'PAST'; Set-Page 'results' } 'report' { Save-Report } 'share' { Save-ShareCard } 'file' { Set-Page 'file' } 'tour' { Start-Tour } 'history' { Set-Page 'history' } 'find' { Open-Search } 'summary' { Set-Page 'summary' } 'news' { Set-Page 'news' } 'level' { Open-Tool 'level'; Set-Page 'tools' } 'support' { Set-Page 'support' } 'guide' { Open-Tool 'guide'; Set-Page 'tools' } 'mini' { Open-Mini } 'start' { Show-StartScreen } 'update' { if (-not $update.jobHandle) { Show-UpdateOffer -Now } } }
        return
    }
    if ($homeShare.rect -and $homeShare.rect.Contains($_.Location)) { Play-Sound 'tab'; Save-ShareCard; return }
    if ($poke.rect -and $poke.rect.Contains($_.Location)) { Invoke-Poke; return }
    if ($homeReport.rect -and $homeReport.rect.Contains($_.Location)) { Save-Report; return }
    foreach ($name in @($homeCards.Keys)) {
        if ($homeCards[$name].Contains($_.Location)) {
            Show-Filter "TYPE:$name"; Set-Page 'results'
            Say "Showing only $($name.ToLower()) ($($script:tally[$name])). Click All above to see everything.`n$($script:summaryText.Split([char]10)[0])"
            return
        }
    }
})

Step-Curtain 0.32
# Shared pieces that give the pages their look
$zoneTitle = New-Font 15 -Bold; $zoneSmall = New-Font 11.5; $zoneTiny = New-Font 10.5; $pageHead = New-Font 22 -Bold
function Draw-Card($g, $x, $y, $w, $h, $color) {
    $shadow = Get-Rounded $x ($y + 2) $w $h 18; $sb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(14, 30, 25, 60)); $g.FillPath($sb, $shadow); $sb.Dispose(); $shadow.Dispose()
    $card = Get-Rounded $x $y $w $h 18; $g.FillPath([Drawing.Brushes]::White, $card); $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(26, 30, 25, 60), 1); $g.DrawPath($edge, $card); $edge.Dispose(); $card.Dispose()
}
function Draw-Tile($g, $x, $y, $size, $c1, $c2, $glyph, [switch]$Text) {
    $tile = Get-Rounded $x $y $size $size 16; $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(26, $c1)); $g.FillPath($fill, $tile); $fill.Dispose(); $tile.Dispose()
    $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $mid.FormatFlags = 'NoWrap, NoClip'; $ti = New-Object Drawing.SolidBrush($c1)
    $g.DrawString($glyph, $(if ($Text) { $tileFont } else { $emojiBig }), $ti, (New-Object Drawing.RectangleF(($x - 10), ($y + 1), ($size + 21), $size)), $mid); $ti.Dispose()
}
# Thin line icons for the kinds of malware we look for, drawn around the middle point
function Draw-ThreatIcon($g, $kind, $x, $y, $color) {
    $p = New-Object Drawing.Pen($color, 1.8); $p.StartCap = 'Round'; $p.EndCap = 'Round'; $p.LineJoin = 'Round'; $saved = $g.Save(); $g.TranslateTransform([single]$x, [single]$y)
    switch ($kind) {
        'rat' { $b = Get-Rounded (-11) (-9) 22 14 4; $g.DrawPath($p, $b); $b.Dispose(); $g.DrawLine($p, 0, 5, 0, 9); $g.DrawLine($p, -5, 9, 5, 9); $g.DrawLine($p, -4, -4, -1, -2); $g.DrawLine($p, -1, -2, -4, 0); $g.DrawLine($p, 1, 0, 4, 0) }
        'key' { $g.DrawEllipse($p, -10, -4, 9, 9); $g.DrawLine($p, -1, 0, 10, 0); $g.DrawLine($p, 10, 0, 10, 4); $g.DrawLine($p, 6, 0, 6, 3) }
        'board' { $b = Get-Rounded (-12) (-7) 24 15 4; $g.DrawPath($p, $b); $b.Dispose(); foreach ($i in -7, -2, 3, 7) { $g.DrawLine($p, [single]$i, [single](-3), [single]($i + 0.4), [single](-3)) }; $g.DrawLine($p, -5, 3, 5, 3) }
        'chip' { $b = Get-Rounded (-7) (-7) 14 14 4; $g.DrawPath($p, $b); $b.Dispose(); $g.DrawRectangle($p, -2.5, -2.5, 5, 5); foreach ($i in -3, 3) { $g.DrawLine($p, $i, -10, $i, -7); $g.DrawLine($p, $i, 7, $i, 10); $g.DrawLine($p, -10, $i, -7, $i); $g.DrawLine($p, 7, $i, 10, $i) } }
        'lock' { $b = Get-Rounded (-8) (-2) 16 12 4; $g.DrawPath($p, $b); $b.Dispose(); $g.DrawArc($p, -5, -10, 10, 12, 180, 180); $g.DrawLine($p, 0, 3, 0, 5) }
    }
    $g.Restore($saved); $p.Dispose()
}
function Draw-Hero($g, $x, $y, $w, $title, $text) {
    $shape = Get-Rounded $x $y $w 130 22; $area = New-Object Drawing.RectangleF(($x - 1), ($y - 1), ($w + 2), 132)
    $fill = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Strong, $theme.Accent, [single]0); $g.FillPath($fill, $shape); $fill.Dispose()
    $saved = $g.Save(); $g.SetClip($shape, [Drawing.Drawing2D.CombineMode]::Intersect)
    if ($gif) { $ring = New-Object Drawing.Drawing2D.GraphicsPath; $ring.AddEllipse([single]($x + $w - 130), [single]($y + 15), 100, 100); $g.SetClip($ring, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage((Get-GifFrame 0), [single]($x + $w - 130), [single]($y + 15), 100, 100); $g.Restore($saved); $rp = New-Object Drawing.Pen([Drawing.Color]::White, 3); $g.DrawPath($rp, $ring); $rp.Dispose(); $ring.Dispose() } else { $g.Restore($saved) }
    $shape.Dispose(); $white = [Drawing.Brushes]::White; $pale = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235, 255, 255, 255))
    $g.DrawString($title, $pageHead, $white, [single]($x + 26), [single]($y + 20)); $g.DrawString($text, $zoneSmall, $pale, (New-Object Drawing.RectangleF(($x + 28), ($y + 60), ($w - 190), 62))); $pale.Dispose()
}
$rgb = { param($r, $g, $b) [Drawing.Color]::FromArgb($r, $g, $b) }
$namePalette = @(@((& $rgb 124 77 255), (& $rgb 170 130 255)), @((& $rgb 230 60 120), (& $rgb 255 130 170)), @((& $rgb 20 140 230), (& $rgb 90 200 255)), @((& $rgb 235 120 20), (& $rgb 255 185 70)), @((& $rgb 15 160 120), (& $rgb 80 215 170)))
$tileFont = New-Font 17 -Bold; $rowFont = New-Font 11.5 -Bold; $appPictures = @{}
function Get-AppPicture($exe) {
    if (-not $exe) { return $null }; if ($appPictures.ContainsKey($exe)) { return $appPictures[$exe] }
    $pic = $null; try { if ($exe -match '^[A-Za-z]:\\' -and (Test-Path -LiteralPath $exe -PathType Leaf)) { $ic = [Drawing.Icon]::ExtractAssociatedIcon($exe); if ($ic) { $pic = $ic.ToBitmap(); $ic.Dispose() } } } catch { $pic = $null }
    $appPictures[$exe] = $pic; $pic
}
# Scrolling pages. The whole page is painted once into a tall picture; scrolling only moves that picture.
function New-ScrollPage($ui, $paint) {
    $panel = New-Object Xaded.Page; $panel.Dock = 'Fill'; $panel.Visible = $false; $panel.BackColor = $theme.PageTop
    $panel.Tag = @{ ui = $ui; paint = $paint; key = ''; pic = $null; glow = 0.0; last = '' }
    $panel.Add_Paint({
        param($sender, $e)
        try {
            $g = $e.Graphics; $tag = $sender.Tag; $ui = $tag.ui; $cw = $sender.ClientSize.Width; $ch = $sender.ClientSize.Height; if ($cw -lt 50 -or $ch -lt 20) { return }
            $width = [Math]::Min($(if ($ui.width) { $ui.width } else { 760 }), $cw - 40); $x0 = [int](($cw - $width) / 2); $left = $x0 - 20; $pw = $width + 40
            $key = "$cw|$($script:uiVersion)|$($theme.Accent.ToArgb())$($theme.PageTop.ToArgb())"
            if ($tag.key -ne $key -or ($ui.moving -and (& $ui.moving))) {
                $tag.ui.rects = @{}; $hover = $ui.hover; $ui.hover = ''; $needed = 0
                for ($try = 0; $try -lt 2; $try++) {
                    $ph = [Math]::Min(16000, [Math]::Max([Math]::Max($sender.Content, $ch), $needed))
                    if (-not $tag.pic -or $tag.pic.Width -ne $pw -or $tag.pic.Height -lt $ph) { if ($tag.pic) { $tag.pic.Dispose() }; $tag.pic = New-Object Drawing.Bitmap($pw, $ph, [Drawing.Imaging.PixelFormat]::Format32bppPArgb) }
                    $lg = [Drawing.Graphics]::FromImage($tag.pic); $lg.Clear([Drawing.Color]::Transparent); $lg.SmoothingMode = 'AntiAlias'; $lg.TextRenderingHint = 'AntiAlias'; $lg.TranslateTransform(-$left, 0)
                    $needed = [int](@(& $tag.paint $lg $x0 $width)[-1]); $lg.Dispose(); if ($needed -le $tag.pic.Height) { break }
                }
                $ui.hover = $hover; $sender.Content = $needed; $tag.key = $key; [void]$sender.Step(0)
            }
            $area = New-Object Drawing.Rectangle(0, 0, $cw, $ch); Draw-Wash $g $area; Draw-Snow $g $cw $ch $snowViolet 0
            if ($ui.hover) { $tag.last = $ui.hover; $tag.glow += (1 - $tag.glow) * 0.3 } else { $tag.glow *= 0.72 }
            $spot = if ($tag.last -and $ui.rects.ContainsKey($tag.last)) { $ui.rects[$tag.last] } else { [Drawing.Rectangle]::Empty }
            $g.SmoothingMode = 'AntiAlias'; $sender.Show($g, $tag.pic, $left, $spot, $tag.glow, $theme.Accent)
        } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) page: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }
    })
    $panel.Add_MouseMove({ $this.Tag.ui.hover = Get-PageHit $this $_.Location })
    $panel.Add_MouseLeave({ $this.Tag.ui.hover = '' })
    $panel.Add_MouseEnter({ if ($form.ContainsFocus) { [void]$this.Focus() } })
    $panel.Add_MouseUp({ $script:uiVersion++ })
    $content.Controls.Add($panel)
    $panel
}
function Get-PageHit($panel, $location) {
    $point = New-Object Drawing.Point($location.X, ($location.Y - $panel.ScrollY)); $rects = $panel.Tag.ui.rects
    foreach ($key in @($rects.Keys)) { if ($rects[$key].Contains($point)) { return $key } }
    ''
}
# Info page: click-to-open questions
$infoAcc = @{ open = 0; f = 1.0; rects = @{}; hover = ''; width = 860; moving = { $infoAcc.f -lt 1 } }
$infoItems = $pages[3].Items
$infoHeadFont = New-Font 12.5 -Bold; $infoBodyFont = New-Font 11.5; $infoBadgeFont = New-Font 12 -Bold; $infoHeights = @{}
$infoPanel = New-ScrollPage $infoAcc {
    param($g, $x0, $width)
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft); $y = 20
    Draw-Hero $g $x0 $y $width 'How we decide' 'What gets a red warning, what is normal for cheats, and what this app can''t see. Click a question to open it.'; $y += 150
    $ease = 1 - [Math]::Pow(1 - [Math]::Min([double]1, $infoAcc.f), 3); $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
    for ($k = 0; $k -lt $infoItems.Count; $k++) {
        $isOpen = $infoAcc.open -eq $k; $pal = $namePalette[$k % $namePalette.Count]
        $full = if ($isOpen) { $g.MeasureString([string]$infoItems[$k][1], $infoBodyFont, [int]($width - 90)).Height + 24 } else { 0 }; $h = 54 + $full * $ease
        Draw-Card $g $x0 $y $width $h $pal[0]
        $badge = Get-Rounded ($x0 + 12) ($y + 11) 32 32 12; $bf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(26, $theme.Accent)); $g.FillPath($bf, $badge); $bf.Dispose(); $badge.Dispose(); $bi = New-Object Drawing.SolidBrush($theme.Accent)
        $g.DrawString([string]($k + 1), $infoBadgeFont, $bi, (New-Object Drawing.RectangleF(($x0 + 8), ($y + 11), 41, 33)), $mid); $bi.Dispose()
        $g.DrawString([string]$infoItems[$k][0], $infoHeadFont, $ink, [single]($x0 + 58), [single]($y + 15))
        $arrow = New-Object Drawing.Pen($theme.Accent, 2); $arrow.StartCap = 'Round'; $arrow.EndCap = 'Round'; $arrow.LineJoin = 'Round'; $ax = $x0 + $width - 32; $ay = $y + 27; $flip = if ($isOpen) { -1 } else { 1 }
        $g.DrawLines($arrow, [Drawing.PointF[]]@((New-Object Drawing.PointF(($ax - 7), ($ay - 3 * $flip))), (New-Object Drawing.PointF($ax, ($ay + 4 * $flip))), (New-Object Drawing.PointF(($ax + 7), ($ay - 3 * $flip))))); $arrow.Dispose()
        if ($isOpen -and $ease -gt 0.05) { $text = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](255 * $ease), $theme.Soft)); $g.DrawString([string]$infoItems[$k][1], $infoBodyFont, $text, (New-Object Drawing.RectangleF(($x0 + 58), ($y + 58), ($width - 90), ([single]($full * $ease))))); $text.Dispose() }
        $infoAcc.rects["q:$k"] = New-Object Drawing.Rectangle([int]$x0, [int]$y, [int]$width, 54)
        $y += $h + 10
    }
    $ink.Dispose(); $soft.Dispose(); $y + 20
}
$infoPanel.Add_MouseClick({
    $hit = Get-PageHit $infoPanel $_.Location; if (-not $hit) { return }; Play-Sound 'tab'; $k = [int]$hit.Substring(2)
    if ($infoAcc.open -eq $k) { $infoAcc.open = -1 } else { $infoAcc.open = $k; $infoAcc.f = [double]0 }; $script:uiVersion++
})
$infoButton.Add_Click({ Set-Page 'info' })
$homeButton.Add_Click({ Set-Page 'home' })
foreach ($navButton in $homeButton, $quick, $full, $fileButton, $startupButton, $toolsButton, $infoButton, $settingsButton) { $navButton.Add_Click({ Play-Sound 'tab' }) }
$rowMenu = New-Object Windows.Forms.ContextMenuStrip
$rowMenu.Font = New-Object Drawing.Font('Segoe UI', [single](10 * $textScale))
$menuCheck = $rowMenu.Items.Add('Check this file')
$menuPin = $rowMenu.Items.Add('Pin to the top')
[void]$rowMenu.Items.Add('-')
$menuCheck.Add_Click({ if ($list.SelectedItems.Count) { Start-FileCheck ([string]$list.SelectedItems[0].Tag) } })
$menuPin.Add_Click({ if ($list.SelectedItems.Count) { $row = $list.SelectedItems[0]; Switch-Pin (Get-PinKey ($row.SubItems[2].Text -replace "^$([char]0x2605) ", '') ([string]$row.Tag)) } })
$menuExplain = $rowMenu.Items.Add('Explain this simply')
$menuExplain.Add_Click({ Show-Explanation })
$menuWrong = $rowMenu.Items.Add('Did we get this wrong? Tell us')
$menuWrong.Add_Click({ New-RowReport })
$menuShow = $rowMenu.Items.Add((L 'Show file in folder'))
$menuTrust = $rowMenu.Items.Add((L 'Trust this file (hide it from results)'))
$menuCopy = $rowMenu.Items.Add((L 'Copy file path'))
[void]$rowMenu.Items.Add('-')
$menuQuarantine = $rowMenu.Items.Add((L 'Quarantine this file (lock it away)'))
$menuTotal = $rowMenu.Items.Add((L 'Look it up on VirusTotal'))
$menuIdentity = $rowMenu.Items.Add('File identity (who made it)')
[void]$rowMenu.Items.Add('-')
$menuReport = $rowMenu.Items.Add((L 'Save a report of all results...'))
$menuQuarantine.Add_Click({ if ($list.SelectedItems.Count) { Move-ToQuarantine ([string]$list.SelectedItems[0].Tag) } })
$menuIdentity.Add_Click({ if ($list.SelectedItems.Count) { Open-Identity ([string]$list.SelectedItems[0].Tag) } })
$menuTotal.Add_Click({ if ($list.SelectedItems.Count) { Open-VirusTotal ([string]$list.SelectedItems[0].Tag) } })
$rowMenu.Add_Opening({
    $p = if ($list.SelectedItems.Count) { [string]$list.SelectedItems[0].Tag } else { '' }
    $real = $p -and $p -ne 'PAST'
    $any = $list.SelectedItems.Count -gt 0; $menuPin.Enabled = $any; $menuExplain.Enabled = $any -and $list.SelectedItems[0].Name -ne 'log'; $menuCheck.Enabled = $real -and (Test-Path -LiteralPath $p -PathType Leaf)
    if ($any) { $menuPin.Text = if (Test-Pinned (Get-PinKey ($list.SelectedItems[0].SubItems[2].Text -replace "^$([char]0x2605) ", '') $p)) { 'Unpin' } else { 'Pin to the top' } }
    $menuWrong.Enabled = $any -and $list.SelectedItems[0].Name -in 'WARNING', 'CHECK', 'NOT SURE', 'LIKELY SAFE'
    $menuShow.Enabled = $real; $menuTrust.Enabled = $real; $menuCopy.Enabled = $real; $menuQuarantine.Enabled = $real; $menuTotal.Enabled = $real; $menuIdentity.Enabled = $real
})
$menuShow.Add_Click($open)
$menuCopy.Add_Click({ try { [Windows.Forms.Clipboard]::SetText([string]$list.SelectedItems[0].Tag) } catch { } })
$menuTrust.Add_Click({ if ($list.SelectedItems.Count) { Add-Trusted ([string]$list.SelectedItems[0].Tag) } })
$menuReport.Add_Click({ Save-Report })
$list.ContextMenuStrip = $rowMenu

# ---------- Search, sort, pins and "new since last scan" on the results page ----------
$find = @{ words = @(); newOnly = $false; hover = ''; rects = @{}; more = '' }
$rowTimes = @{}; $script:logPaths = [string[]]@(); $script:logVals = [string[]]@(); $script:prevWhen = [long]0; $script:lastScan = $null
$logText = @{ C = @('CLEAN', 'Checked', 'We looked inside it and found nothing harmful.'); V = @('CLEAN', 'Verified publisher', 'It is signed by a verified publisher and nobody changed it since.'); T = @('TRUSTED', 'You trust it', 'Skipped because you marked it as trusted. You can undo that in Tools > Trust list.')
              P = @('UNKNOWN', 'Part of it is hidden', 'We found nothing harmful. Its code is hidden, so we could only read part of it, and that part was fine. Executors often hide code so people cannot copy them, but malware does it too. Not sure? Right-click it and look it up on VirusTotal.'); B = @('NOT CHECKED', 'Too big', 'It was too big for this scan. Right-click it and choose Check this file to look inside.')
              L = @('NOT CHECKED', 'Could not open', 'It was in use or protected when we tried. Close the program and check the file by itself.'); N = @('NOT CHECKED', 'Ran out of time', 'The Quick Check stopped before it got here. Run a Full Check, or check just this file.')
              Sd = @('NOT CHECKED', 'Skipped', 'A normal .dll file outside the places malware hides. Check it by itself if you are unsure.'); Ss = @('NOT CHECKED', 'Skipped', 'A script outside Downloads, Desktop and Temp. Check it by itself if you are unsure.'); So = @('NOT CHECKED', 'Skipped', 'An older program in a low-risk spot. A Quick Check skips these, a Full Check does not.'); F = @('CHECK', 'Has its own row', 'See its own row in the results.') }
function Get-PinKey($what, $path) { if ($path -and $path -ne 'PAST') { [string]$path } else { [string]$what } }
function Test-Pinned($key) { @($settings.Pinned) -contains $key }
function Test-Words($r) { if (-not $find.words.Count) { return $true }; $text = "$($r.Level) $($r.Type) $($r.What) $($r.Path)"; foreach ($w in $find.words) { if ($text.IndexOf($w, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false } }; $true }
function Get-RowTime($path) { if (-not $path -or $path -eq 'PAST') { return [long]0 }; if (-not $rowTimes.ContainsKey($path)) { $t = [long]0; try { $a = [IO.File]::GetLastWriteTime($path).Ticks; $b = [IO.File]::GetCreationTime($path).Ticks; $t = [Math]::Max($a, $b) } catch { }; $rowTimes[$path] = $t }; $rowTimes[$path] }
function New-LogRow($path, $val) {
    $t = $logText[$val.Split('|')[0]]; if (-not $t) { $t = $logText.C }
    $star = if (Test-Pinned $path) { "$([char]0x2605) " } else { '' }
    $item = New-Object Windows.Forms.ListViewItem($t[0]); $item.Name = 'log'; foreach ($x in $t[1], "$star$([IO.Path]::GetFileName($path))", "$($t[2]) $path") { [void]$item.SubItems.Add([string]$x) }
    $item.Tag = $path; $item.ToolTipText = $path; $item.BackColor = switch ($t[0]) { 'CLEAN' { 'Honeydew' } 'UNKNOWN' { [Drawing.Color]::FromArgb(236, 234, 246) } default { 'White' } }
    $sure = switch ($t[0]) { 'CLEAN' { New-Sure $false 4 } 'UNKNOWN' { New-Sure $false 2 } default { $null } }; $cell = $item.SubItems.Add($(if ($sure) { [string]$sure.Text } else { '' })); $cell.Tag = $sure; Set-RowColor $item; $item
}
function Find-Log($words, $since, $max) {
    if (-not $script:logPaths.Count) { return @() }
    if ('Xaded.Scan' -as [type]) { return @([Xaded.Scan]::Match($script:logPaths, $script:logVals, [string[]]@($words), [long]$since, $max)) }
    $hit = @(); for ($i = 0; $i -lt $script:logPaths.Count -and $hit.Count -lt $max; $i++) { $ok = $true; foreach ($w in $words) { if ($script:logPaths[$i].IndexOf($w, [StringComparison]::OrdinalIgnoreCase) -lt 0) { $ok = $false; break } }; if ($ok -and $since -gt 0) { $ok = $script:logVals[$i][0] -ne 'S' -and [long]$script:logVals[$i].Split('|')[1] -gt $since }; if ($ok) { $hit += $i } }; $hit
}
function Show-Filter($name) {
    $view.filter = $name
    $list.BeginUpdate(); $list.Items.Clear(); $shown = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $rows = @($all | Where-Object { (Test-InView $_ $name) -and (-not $find.newOnly -or $_.New) -and (Test-Words $_) })
    $pinFirst = @{ Expression = { -not (Test-Pinned (Get-PinKey $_.What $_.Path)) } }
    $rows = switch ([int]$settings.SortBy) {
        1 { @($rows | Sort-Object $pinFirst, @{ Expression = { Get-RowTime $_.Path }; Descending = $true }, @{ Expression = { Get-Rank $_ } }) }
        2 { @($rows | Sort-Object $pinFirst, What) }
        default { @($rows | Sort-Object $pinFirst, @{ Expression = { Get-Rank $_ } }, @{ Expression = { $extRank[$_.Type] } }) }
    }
    foreach ($r in @($rows)) { if (-not $r) { continue }; [void]$list.Items.Add((New-Row $r)); if ($r.Path) { [void]$shown.Add([string]$r.Path) } }
    # files that have no finding: only when searching, looking at what is new, or pinned
    $find.more = ''
    if (-not $script:scanning -and $name -in 'ALL', 'OK' -and $script:logPaths.Count) {
        if ($find.words.Count -or $find.newOnly) {
            $hits = @(Find-Log $find.words $(if ($find.newOnly) { $script:prevWhen } else { 0 }) 1500); $found = @(foreach ($i in $hits) { if (-not $shown.Contains($script:logPaths[$i])) { [pscustomobject]@{ P = $script:logPaths[$i]; V = $script:logVals[$i] } } })
            $order = switch ([int]$settings.SortBy) { 1 { @{ Expression = { [long]$_.V.Split('|')[1] }; Descending = $true } } 2 { @{ Expression = { [IO.Path]::GetFileName($_.P) } } } default { @{ Expression = { if ($_.V[0] -eq 'S') { 2 } elseif ($_.V[0] -in [char]'C', [char]'V') { 1 } else { 0 } } } } }
            foreach ($f in @($found | Sort-Object $order | Select-Object -First 300)) { [void]$list.Items.Add((New-LogRow $f.P $f.V)) }
            if ($found.Count -gt 300) { $find.more = "Showing 300 of $(if ($hits.Count -ge 1500) { 'over 1,500' } else { $found.Count }) files. Type more to narrow it down." }
        } elseif ($name -eq 'ALL') {
            $at = 0; foreach ($p in @($settings.Pinned)) { if (-not $p -or $shown.Contains([string]$p) -or [string]$p -notmatch '^[A-Za-z]:\\') { continue }; $i = @(Find-Log @([string]$p) 0 5 | Where-Object { $script:logPaths[$_] -ieq $p }); if ($i.Count) { [void]$list.Items.Insert($at, (New-LogRow $p $script:logVals[$i[0]])); $at++ } }
        }
    }
    $list.EndUpdate(); Update-Chips; if ($findBar) { $findBar.Invalidate() }
    if ($view.page -eq 'results') { $empty.Visible = $list.Items.Count -eq 0; if ($empty.Visible) { $empty.BringToFront() } }
}
function Switch-Pin($key) {
    if (-not $key) { return }
    if (Test-Pinned $key) { $settings.Pinned = @($settings.Pinned | Where-Object { $_ -ne $key }); Say 'Unpinned.' } else { $settings.Pinned = @(@($settings.Pinned) + $key | Where-Object { $_ }); Say "Pinned. It stays at the top of your results, in every scan." }
    Save-Settings; Show-Filter $view.filter
}
# What is different from the last time this same check finished
function Get-RowKey($r) { ("$($r.What)|$($r.Path)" -replace '\d+', '#').ToLower() }
function Compare-LastScan {
    $file = Join-Path (Split-Path $settingsFile -Parent) "last_$($script:checkType).txt"; $script:prevWhen = [long]0; $out = @{ First = $true; New = @(); Gone = @(); When = $null }
    try {
        if (Test-Path -LiteralPath $file) {
            $lines = [IO.File]::ReadAllLines($file); $script:prevWhen = [long]$lines[0]; $out.When = New-Object DateTime $script:prevWhen; $out.First = $false; $old = @{}; foreach ($line in ($lines | Select-Object -Skip 1)) { $p = $line.Split("`t"); if ($p.Count -ge 3) { $old[$p[1]] = $p } }
            $now = @{}; foreach ($r in $all) { $k = Get-RowKey $r; $now[$k] = 1; if (-not $old.ContainsKey($k)) { $r.New = $true; if ($r.Level -ne 'OK') { $out.New += $r } } }
            foreach ($k in $old.Keys) { if ($old[$k][0] -in 'WARNING', 'CHECK' -and -not $now.ContainsKey($k)) { $out.Gone += $old[$k][2] } }
        }
        if (-not $script:stopRequested) { $save = New-Object 'Collections.Generic.List[string]'; $save.Add([string](Get-Date).Ticks); foreach ($r in $all) { $save.Add("$($r.Level)`t$(Get-RowKey $r)`t$(([string]$r.What) -replace '\s+', ' ')") }; [IO.File]::WriteAllLines($file, $save) }
    } catch { }
    $out
}
$findBar = New-Object Windows.Forms.Panel -Property @{ Dock = 'Top'; Height = 56; Visible = $false; BackColor = $theme.Night }
$findBar.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($findBar, $true, $null)
$findBack = [Drawing.Color]::FromArgb(38, 36, 50)
$findBox = New-Object Windows.Forms.TextBox -Property @{ BorderStyle = 'None'; BackColor = $findBack; ForeColor = [Drawing.Color]::White; Font = (New-Font 12); MaxLength = 120 }
$findBar.Controls.Add($findBox); $content.Controls.Add($findBar); $findBar.SendToBack()
$findFit = { $w = [int][Math]::Min(420, $findBar.Width * 0.36); $findBox.SetBounds(50, [int](28 - $findBox.PreferredHeight / 2), ($w - 74), $findBox.PreferredHeight); $findBar.Invalidate() }
$findBar.Add_Resize($findFit); $form.Add_Shown($findFit); $form.Add_Shown({ try { [Xaded.Page]::Cue($findBox, 'Search files, folders or types...') } catch { } })
$findTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 220 }
$findTimer.Add_Tick({ $findTimer.Stop(); $find.words = @($findBox.Text.Trim() -split '\s+' | Where-Object { $_ }); Show-Filter $view.filter })
$findBox.Add_TextChanged({ $findTimer.Stop(); $findTimer.Start() }); $findBox.Add_GotFocus({ $findBar.Invalidate() }); $findBox.Add_LostFocus({ $findBar.Invalidate() })
$findFont = New-Font 11 -Bold; $findSmall = New-Font 10.5
$findBar.Add_Paint({
    param($sender, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $g.Clear($theme.Night); $find.rects = @{}
    $w = [int][Math]::Min(420, $sender.Width * 0.36); $box = Get-Rounded 12 8 $w 40 40; $fill = New-Object Drawing.SolidBrush($findBack); $g.FillPath($fill, $box); $fill.Dispose()
    $edge = New-Object Drawing.Pen($(if ($findBox.Focused) { $theme.Accent2 } else { [Drawing.Color]::FromArgb(60, 255, 255, 255) }), 1.6); $g.DrawPath($edge, $box); $edge.Dispose(); $box.Dispose()
    $pen = New-Object Drawing.Pen([Drawing.Color]::FromArgb(190, 255, 255, 255), 2); $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $g.DrawEllipse($pen, 25, 20, 11, 11); $g.DrawLine($pen, 35, 30, 40, 35)
    if ($findBox.Text) { $cx = $w - 8; $g.DrawLine($pen, ($cx - 4), 24, ($cx + 4), 32); $g.DrawLine($pen, ($cx + 4), 24, ($cx - 4), 32); $find.rects['clear'] = New-Object Drawing.Rectangle(($cx - 14), 12, 30, 32) }; $pen.Dispose()
    $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $x = $w + 28
    $names = 'Most serious', 'Newest', 'Name'; $sizes = @($names | ForEach-Object { [int]$g.MeasureString($_, $findFont).Width + 24 }); $whole = ($sizes | Measure-Object -Sum).Sum
    $track = Get-Rounded $x 10 $whole 36 36; $tf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(26, 255, 255, 255)); $g.FillPath($tf, $track); $tf.Dispose(); $track.Dispose()
    for ($k = 0; $k -lt 3; $k++) {
        $on = [int]$settings.SortBy -eq $k; if ($on) { $p = Get-Rounded $x 10 $sizes[$k] 36 36; $pf = New-Object Drawing.SolidBrush($theme.Accent); $g.FillPath($pf, $p); $pf.Dispose(); $p.Dispose() }
        $ink = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($on -or $find.hover -eq "sort:$k") { 255 } else { 170 }), 255, 255, 255)); $g.DrawString($names[$k], $findFont, $ink, (New-Object Drawing.RectangleF($x, 10, $sizes[$k], 37)), $mid); $ink.Dispose()
        $find.rects["sort:$k"] = New-Object Drawing.Rectangle($x, 10, $sizes[$k], 36); $x += $sizes[$k]
    }
    $x += 12; $text = if ($script:lastScan -and -not $script:lastScan.First) { "New since last scan ($($script:lastScan.NewCount))" } else { 'New since last scan' }; $pw = [int]$g.MeasureString($text, $findFont).Width + 28
    if ($x + $pw -lt $sender.Width - 8) {
        $p = Get-Rounded $x 10 $pw 36 36; $pf = New-Object Drawing.SolidBrush($(if ($find.newOnly) { $theme.Accent } else { [Drawing.Color]::FromArgb($(if ($find.hover -eq 'new') { 52 } else { 26 }), 255, 255, 255) })); $g.FillPath($pf, $p); $pf.Dispose(); $p.Dispose()
        $g.DrawString($text, $findFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($x, 10, $pw, 37)), $mid); $find.rects['new'] = New-Object Drawing.Rectangle($x, 10, $pw, 36); $x += $pw + 14
        $note = if ($find.more) { $find.more } elseif ($find.words.Count -or $find.newOnly) { "$($list.Items.Count) found" } elseif ($script:logPaths.Count) { "$('{0:N0}' -f $script:logPaths.Count) files to search" } else { '' }
        $left = New-Object Drawing.StringFormat; $left.LineAlignment = 'Center'; $left.FormatFlags = 'NoWrap'; $left.Trimming = 'EllipsisCharacter'; $soft = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(180, 220, 218, 240)); $g.DrawString($note, $findSmall, $soft, (New-Object Drawing.RectangleF($x, 10, [Math]::Max(1, $sender.Width - $x - 10), 37)), $left); $soft.Dispose()
    }
})
$findBar.Add_MouseMove({ $was = $find.hover; $find.hover = ''; foreach ($k in @($find.rects.Keys)) { if ($find.rects[$k].Contains($_.Location)) { $find.hover = $k } }; if ($was -ne $find.hover) { $findBar.Invalidate() } })
$findBar.Add_MouseLeave({ $find.hover = ''; $findBar.Invalidate() })
$findBar.Add_MouseClick({
    $hit = ''; foreach ($k in @($find.rects.Keys)) { if ($find.rects[$k].Contains($_.Location)) { $hit = $k } }
    if (-not $hit) { if ($_.X -lt $findBar.Width * 0.36) { [void]$findBox.Focus() }; return }
    if ($hit -eq 'clear') { $findBox.Text = ''; [void]$findBox.Focus() }
    elseif ($hit -like 'sort:*') { $settings.SortBy = [int]$hit.Substring(5); Save-Settings; Show-Filter $view.filter }
    elseif ($hit -eq 'new') { if (-not $script:lastScan -or $script:lastScan.First) { Say 'Nothing to compare with yet. Run the same check again later and this shows only what changed.' } else { $find.newOnly = -not $find.newOnly; Show-Filter $view.filter } }
})
function Clear-Find { $findTimer.Stop(); $find.words = @(); $find.newOnly = $false; if ($findBox.Text) { $findBox.Text = ''; $findTimer.Stop() } }
# ---------- Scan summary page ----------
$summaryUi = @{ rects = @{}; hover = ''; width = 940 }
$summaryPanel = New-ScrollPage $summaryUi {
    param($g, $x0, $width)
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft); $y = 20; $s = $script:lastScan
    if (-not $s) { Draw-Hero $g $x0 $y $width 'Scan summary' 'Run a Quick Check or Full Check first. Then this page shows what was checked, how long it took and what changed.'; $ink.Dispose(); $soft.Dispose(); return 170 }
    $long = [TimeSpan]::FromSeconds($s.Seconds); $took = if ($long.TotalMinutes -ge 1) { "$([int][Math]::Floor($long.TotalMinutes)) min $($long.Seconds) sec" } else { "$([Math]::Max(1, $long.Seconds)) seconds" }
    Draw-Hero $g $x0 $y $width 'Scan summary' "$($s.Name), $($s.When.ToString('MMMM d, h:mm tt')). It took $took.$(if ($s.Stopped) { ' It was stopped early.' })"; $y += 150
    $n = $s.Log; $inside = $n.C + $n.V + $n.F + $n.P; $cw = [int](($width - 42) / 4); $k = 0
    foreach ($t in @(@(('{0:N0}' -f $inside), 'Files looked inside', (& $rgb 20 140 230), 0x1F50D), @([string]$s.Findings, 'Worth a look', (& $rgb 225 140 20), 0x26A0), @($(if ($s.First) { '-' } else { [string]$s.NewCount }), 'New since last scan', (& $rgb 124 77 255), 0x2728), @([string]$s.Running, 'Running programs', (& $rgb 15 155 115), 0x2699))) {
        $cx = $x0 + $k * ($cw + 14); Draw-Card $g $cx $y $cw 84 $t[2]; Draw-Tile $g ($cx + 14) ($y + 17) 50 $t[2] $t[2] (Icon $t[3]); $g.DrawString($t[0], $pageHead, $ink, [single]($cx + 74), [single]($y + 8)); $g.DrawString($t[1], $zoneTiny, $soft, [single]($cx + 76), [single]($y + 48)); $k++
    }
    $y += 106
    # every program file, by what happened to it
    $parts = @(@('Clean', ($n.C + $n.V), (& $rgb 30 160 105)), @('Has a finding', $n.F, (& $rgb 220 60 90)), @('Packed, partly checked', $n.P, (& $rgb 225 150 25)), @('Trusted by you', $n.T, (& $rgb 90 130 235)), @('Too big or in use', ($n.B + $n.L), (& $rgb 150 100 210)), @('Out of time', $n.N, (& $rgb 235 120 60)), @('Skipped, low risk', $n.S, (& $rgb 185 183 200))) | Where-Object { $_[1] -gt 0 }
    $total = 0; foreach ($p in $parts) { $total += $p[1] }; $legendRows = [Math]::Ceiling(@($parts).Count / 3); $h = 96 + $legendRows * 30
    if ($total) {
        Draw-Card $g $x0 $y $width $h $theme.Accent; $g.DrawString("What happened to all $('{0:N0}' -f $total) program files", $cardTitle, $ink, [single]($x0 + 18), [single]($y + 14))
        $bw = $width - 36; $track = Get-Rounded ($x0 + 18) ($y + 46) $bw 18 9; $saved = $g.Save(); $g.SetClip($track, [Drawing.Drawing2D.CombineMode]::Intersect); $bx = $x0 + 18.0
        foreach ($p in $parts) { $part = [Math]::Max(3.0, $bw * $p[1] / $total); $b = New-Object Drawing.SolidBrush($p[2]); $g.FillRectangle($b, [single]$bx, [single]($y + 46), [single]($part - 1.5), 18); $b.Dispose(); $bx += $part }
        $g.Restore($saved); $track.Dispose(); $k = 0
        foreach ($p in $parts) { $lx = $x0 + 18 + ($k % 3) * ($bw / 3); $ly = $y + 78 + [Math]::Floor($k / 3) * 30; $b = New-Object Drawing.SolidBrush($p[2]); $g.FillEllipse($b, [single]$lx, [single]($ly + 6), 10, 10); $b.Dispose(); $g.DrawString("$($p[0]): $('{0:N0}' -f $p[1])", $cardBody, $ink, [single]($lx + 16), [single]$ly); $k++ }
        $y += $h + 16
    }
    # time per part
    $steps = @($s.Steps | Where-Object { $_ }); if ($steps.Count) {
        $h = 56 + $steps.Count * 32; Draw-Card $g $x0 $y $width $h $theme.Accent; $g.DrawString('Where the time went', $cardTitle, $ink, [single]($x0 + 18), [single]($y + 14)); $most = [Math]::Max(0.5, ($steps | Measure-Object Seconds -Maximum).Maximum); $ry = $y + 46
        foreach ($t in $steps) {
            $label = ([string]$t.Name).Substring(0, 1).ToUpper() + ([string]$t.Name).Substring(1); $g.DrawString($label, $cardBody, $ink, [single]($x0 + 18), [single]$ry)
            $room = $width - 330; $len = [Math]::Max(6.0, $room * $t.Seconds / $most); $bar2 = Get-Rounded ($x0 + 200) ($ry + 5) $len 12 6; $b = New-Object Drawing.SolidBrush($(if ($t.Ok) { $theme.Accent } else { [Drawing.Color]::FromArgb(225,140,20) })); $g.FillPath($b, $bar2); $b.Dispose(); $bar2.Dispose()
            $g.DrawString("$('{0:0.0}' -f $t.Seconds) s$(if (-not $t.Ok) { ', did not finish' })", $cardBody, $soft, [single]($x0 + 210 + $len), [single]$ry); $ry += 32
        }
        $y += $h + 16
    }
    # what changed
    $lines = @(); if ($s.First) { $lines += ,@('Nothing to compare with yet. Run the same check again later and this shows what changed.', $theme.Soft) }
    else {
        foreach ($r in @($s.New | Select-Object -First 6)) { $lines += ,@("New: $($r.What)$(if ($r.Type -and $r.Type -ne '-') { "  ($($r.Type))" })", $(if ($r.Level -eq 'WARNING') { & $rgb 215 50 80 } elseif ($r.Level -eq 'CHECK') { & $rgb 200 125 10 } else { $theme.Ink })) }
        if ($s.New.Count -gt 6) { $lines += ,@("and $($s.New.Count - 6) more new results", $theme.Soft) }
        if ($s.NewFiles) { $lines += ,@("$('{0:N0}' -f $s.NewFiles) new or changed program file(s) on this PC", $theme.Ink) }
        foreach ($t in @($s.Gone | Select-Object -First 5)) { $lines += ,@("Gone: $t", (& $rgb 30 145 95)) }
        if (-not $lines.Count) { $lines += ,@("Nothing changed since $($s.Since.ToString('MMM d, h:mm tt')).", $theme.Soft) }
    }
    if ($s.Failed.Count) { $lines += ,@("Did not finish: $($s.Failed -join ', ').", (& $rgb 200 125 10)) }
    $trim = New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }; $h = 54 + $lines.Count * 26
    Draw-Card $g $x0 $y $width $h $theme.Accent; $g.DrawString('What changed since last time', $cardTitle, $ink, [single]($x0 + 18), [single]($y + 14)); $ry = $y + 42
    foreach ($l in $lines) { $b = New-Object Drawing.SolidBrush($l[1]); $g.DrawString($l[0], $cardBody, $b, (New-Object Drawing.RectangleF(($x0 + 18), $ry, ($width - 36), 24)), $trim); $b.Dispose(); $ry += 26 }
    $y += $h + 18; $bx = $x0; foreach ($b in @('find', 'Search this scan'), @('report', 'Save a report'), @('log', 'Why was it flagged?'), @('home', 'Back to Home'), @('support', 'Support the app')) { if ($b[0] -eq 'support' -and $script:mood -eq 'found') { continue }; $bx += (Draw-PagePill $g $summaryUi $b[0] $b[1] $bx $y $false) + 10 }
    $ink.Dispose(); $soft.Dispose(); $y + 60
}
$summaryPanel.Add_MouseClick({ switch (Get-PageHit $summaryPanel $_.Location) { 'find' { Open-Search } 'report' { Save-Report } 'log' { Open-DetectionLog } 'home' { Set-Page 'home' } 'support' { Play-Sound 'tab'; Set-Page 'support' } } })
function Open-Search { Play-Sound 'tab'; Clear-Find; Show-Filter 'ALL'; Set-Page 'results'; [void]$findBox.Focus() }
# Checking one file: from the button, by dropping it on the window, or by dropping it on the app's icon
function Start-FileCheck($path, $compare = '') {
    if ($script:scanning -or $script:fileChecking) { [void](Show-Message ((L 'Please wait for the current check to finish first.'))); return }
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { [void](Show-Message 'That file is not there anymore.'); return }
    $isFolder = Test-Path -LiteralPath $path -PathType Container; $opts = Get-ScanOptions; if ($compare) { $opts.Compare = $compare }
    $script:fileSync = [hashtable]::Synchronized(@{ Queue = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'; Percent = 0.0; Text = 'Starting...'; Done = $false; Cancel = $false; Failed = @(); FileResult = $null; FileError = $null })
    $self = @($env:XADED_EXE, $env:SELF, (Join-Path $env:LOCALAPPDATA 'XadedChecker')) | Where-Object { $_ }
    $script:filePs = [powershell]::Create()
    [void]$script:filePs.AddScript($scannerCode).AddArgument($script:fileSync).AddArgument('QuickScan').AddArgument([bool]$isAdmin).AddArgument($self).AddArgument($path).AddArgument($opts)
    $script:fileHandle = $script:filePs.BeginInvoke()
    $script:fileChecking = $true; $script:fileStopped = $false; $script:fileName = [IO.Path]::GetFileName($path)
    if ($isFolder -or $compare) { $tool.id = if ($compare) { 'compare' } else { 'folder' }; $toolsPanel.Jump(0); $tool.rows = @(New-ToolRow 'info' $(if ($compare) { 'Comparing the two files...' } else { "Looking through $($script:fileName)..." }) 'You can follow the progress at the bottom. This page fills in when it is done.'); Set-Page 'tools' } else { Set-Page 'file' }
    Start-Bar; $prog.text = "Checking $($script:fileName)..."; $scanClock.Restart()
    Say "Checking $($script:fileName). This only takes a moment."
}

# ---------- How sure are we? One to five, always from what was really found ----------
$sureBad = @('', 'Only one kind of sign', 'A few signs, no proof', 'Could be malware', 'Very likely malware', 'Definitely malware')
$sureGood = @('', 'We could not look inside', 'Only partly checked', 'Probably safe', 'Very likely safe', 'Verified safe')
function New-Sure($bad, $n) { $n = [Math]::Max(1, [Math]::Min(5, [int]$n)); @{ Bad = $bad; Level = $n; Text = $(if ($bad) { $sureBad[$n] } else { $sureGood[$n] }); Color = $(if ($bad) { if ($n -ge 4) { @(255,95,135) } else { @(255,190,80) } } elseif ($n -ge 3) { @(90,225,155) } else { @(255,190,80) }) } }
$sureStep = @{ low = 1; medium = 2; high = 4; 'very high' = 5 }
function Get-FileSure($r) {
    $known = ($r.Evidence -join ' ') -match 'carries code that only a known trojan has'; $signs = @($r.Evidence).Count
    if ($r.Level -and $sureStep[[string]$r.Confidence]) { New-Sure $true $sureStep[[string]$r.Confidence] }
    elseif ($r.Level -eq 'WARNING') { New-Sure $true $(if ($known) { 5 } else { 4 }) }
    elseif ($r.Disguised) { New-Sure $true 3 }
    elseif (@($r.Labels).Count) { New-Sure $true $(if (($r.Labels -join ' ') -match 'Mentions' -or $signs -le 1) { 1 } elseif ($signs -eq 2) { 2 } else { 3 }) }
    elseif ($r.Known) { New-Sure $false 5 }
    elseif ($r.Locked -or $r.Kind -eq 'archive') { New-Sure $false 1 }
    elseif ($r.Packed) { New-Sure $false 2 }
    elseif ($r.Verdict -eq 'Unknown') { New-Sure $false 2 }
    elseif ($r.Partial) { New-Sure $false 3 }
    else { New-Sure $false 4 }
}
# For a row in the results list. Settings, extensions and startup rows are not files we judged, so they get no bar.
# The same bar for the list. Settings and old detections have no bar, because there is no file to be sure about.
function Get-ListSure($r) {
    if (-not $r.Path -or $r.Path -eq 'PAST' -or $r.Level -eq 'EXT') { return $null }
    if ($r.Level -in 'WARNING', 'CHECK') { $x = Get-RowSure $r.Level $r.Type $r.Meaning; if ($x) { return $x } }
    if ($r.Verdict -eq 'Unknown' -or $r.Meaning -like 'NOT SURE*') { return (New-Sure $false 2) }
    if ($r.Meaning -like 'SAFE TO USE*') { return (New-Sure $false 5) }
    if ($r.Verdict -eq 'Clean' -or $r.Meaning -like 'LIKELY SAFE*') { return (New-Sure $false 4) }
    $null
}
function Get-RowSure($level, $type, $meaning) {
    if ($level -notin 'WARNING', 'CHECK' -or $meaning -notmatch '(?:^|\s)It (.+?)\. Exact text found') { return $null }
    $did = $Matches[1]; $signs = @($did -split ', ').Count; if ($meaning -match 'Confidence: (very high|high|medium|low), because') { return (New-Sure $true $sureStep[$Matches[1]]) }
    if ($level -eq 'WARNING') { return (New-Sure $true $(if ($did -match 'carries code that only a known trojan has') { 5 } else { 4 })) }
    New-Sure $true $(if ($type -match 'Mentions' -or $signs -le 1) { 1 } elseif ($signs -eq 2) { 2 } else { 3 })
}
function Draw-Sure($g, $sure, $y, $width) {
    $ink = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($sure.Color[0], $sure.Color[1], $sure.Color[2])); $soft = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(190, 214, 206, 245)); $off = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(38, 255, 255, 255))
    $g.DrawString('How sure are we?', $sureSmall, $soft, 26, [single]$y); $tw = $g.MeasureString($sure.Text, $sureBold).Width; $g.DrawString($sure.Text, $sureBold, $ink, [single]($width - 24 - $tw), [single]($y - 1))
    $sw = ($width - 52 - 4 * 6) / 5; for ($k = 0; $k -lt 5; $k++) { $seg = Get-Rounded (26 + $k * ($sw + 6)) ($y + 23) $sw 8 8; $g.FillPath($(if ($k -lt $sure.Level) { $ink } else { $off }), $seg); $seg.Dispose() }
    $ink.Dispose(); $soft.Dispose(); $off.Dispose()
}
$sureSmall = New-Font 10.5; $sureBold = New-Font 11 -Bold

# ---------- "This is wrong": you read the report first, and it only leaves when you press Send ----------
$sendJob = @{ ps = $null; handle = $null; name = ''; text = '' }
function Hide-Me([string]$text) { if ($env:USERPROFILE) { $text = $text -replace [regex]::Escape($env:USERPROFILE), '%USERPROFILE%' }; if ($env:USERNAME -and $env:USERNAME.Length -gt 2) { $text = $text -replace "(?<![A-Za-z0-9])$([regex]::Escape($env:USERNAME))(?![A-Za-z0-9])", '(you)' }; $text }
function Send-Report($text, $name, $url = $reportUrl) {
    if ($sendJob.handle) { Say 'Still sending the last report. Try again in a moment.'; return }
    $sendJob.name = $name; $sendJob.text = $text; $sendJob.ps = [powershell]::Create()
    [void]$sendJob.ps.AddScript({
        param($url, $text)
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch { }
        try { [void](Invoke-WebRequest -Uri $url -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes((@{ report = $text } | ConvertTo-Json -Compress))) -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop); 'ok' }
        catch { $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch { }; if ($code -eq 429) { 'busy' } else { 'failed' } }
    }).AddArgument($url).AddArgument($text)
    $sendJob.handle = $sendJob.ps.BeginInvoke(); Say "Sending your report about $name..."
}
function Update-SendReport {
    if (-not $sendJob.handle -or -not $sendJob.handle.IsCompleted) { return }
    $out = ''; try { $out = [string](@($sendJob.ps.EndInvoke($sendJob.handle))[-1]) } catch { }; $sendJob.ps.Dispose(); $sendJob.handle = $null
    if ($out -eq 'ok') { Say "Your report about $($sendJob.name) was sent. Thank you!"; Add-Toast @{ Title = 'Report sent'; Line = $sendJob.name; Sub = 'Thank you. This helps fix false alarms for everyone.'; Tone = 'ok'; Emoji = 0x2705; Life = 7 } }
    else {
        try { [Windows.Forms.Clipboard]::SetText($sendJob.text) } catch { }
        Say "The report was not sent. It is copied, so you can paste it to $($discord.name) on Discord."
        Add-Toast @{ Title = 'Report not sent'; Line = $(if ($out -eq 'busy') { 'Too many reports at once' } else { 'We could not reach the server' }); Sub = "It is copied. Paste it to $($discord.name) on Discord."; Tone = 'warn'; Emoji = 0x26A0; Life = 14 }
    }
}
function New-WrongReport($info) {
    $why = Ask-Text 'Did we get this wrong?' "What is wrong about $($info.Name)? Add your Discord name if you want an answer."
    if (-not $why) { return }
    $cut = { param($t, $n) if (([string]$t).Length -gt $n) { ([string]$t).Substring(0, $n) + '...' } else { [string]$t } }
    $lines = @("What is wrong: $(& $cut $why 400)", "File: $($info.Name)", "Size: $('{0:N0}' -f $info.Size) bytes", "SHA-256: $($info.Hash)", "Made by: $($info.Maker)", "We said: $(& $cut $info.Said 200)", "How sure: $($info.Sure)")
    if ($info.Signs) { $lines += "Signs: $(& $cut $info.Signs 500)" }; if ($info.Proof) { $lines += "Exact text: $(& $cut $info.Proof 400)" }; if ($info.Notes) { $lines += "Notes: $(& $cut $info.Notes 500)" }
    $lines += "App: V$appVersion ($newsStamp)"; $lines = @($lines | ForEach-Object { Hide-Me $_ }); $text = "Xaded Unmask: this result looks wrong`r`n`r`n" + ($lines -join "`r`n")
    $can = $reportUrl -match '^https://' -and -not $settings.Offline; $buttons = @()
    if ($can) { $buttons += @{ Text = 'SEND'; Note = "To $($discord.name)"; Result = 'Yes'; From = @(0,190,240); To = @(124,77,255) } }
    $buttons += @{ Text = 'COPY'; Note = $(if ($can) { 'Send it yourself' } else { "For $($discord.name)" }); Result = 'Retry'; From = $(if ($can) { @(95,70,175) } else { @(0,190,240) }); To = $(if ($can) { @(60,40,130) } else { @(124,77,255) }) }
    $buttons += @{ Text = 'CANCEL'; Note = 'Do not send'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }
    $answer = Show-FancyDialog 'Did we get this wrong?' 'Read it first' $(if ($can) { 'This is everything we send. Not the file itself, and not your Windows name.' } else { "Copy this and paste it to $($discord.name) on Discord. The file itself is not in it." }) $buttons $form 110 $null @(,@('Your report', @(130,200,255), $lines))
    if ($answer -eq 'Yes') { Send-Report $text $info.Name }
    elseif ($answer -eq 'Retry') { try { [Windows.Forms.Clipboard]::SetText($text); Say "Copied. Paste it to $($discord.name) on Discord." } catch { [void](Show-Message "Couldn't copy it. Try once more.") } }
}
function New-FileReport($r, $title) {
    $s = Get-FileSure $r
    New-WrongReport @{ Name = $r.Name; Size = $r.Size; Hash = $(if ($r.Hash) { $r.Hash } else { 'not taken' }); Maker = $(if ($r.Signed) { "$($r.Publisher) (verified)" } else { 'no verified publisher' }); Said = "$title $(@($r.Labels) -join ', ')".Trim(); Sure = "$($s.Level)/5 ($($s.Text))"
                       Signs = @($r.Evidence) -join ', '; Proof = @($r.Proof) -join ', '; Notes = @(@($r.Normal) + @($r.Notes) | Where-Object { $_ }) -join ', ' }
}
function New-RowReport {
    if (-not $list.SelectedItems.Count) { return }
    $row = $list.SelectedItems[0]; $path = [string]$row.Tag; $size = 0; $hash = 'not taken'; $maker = 'not a file'
    if ($path -and $path -ne 'PAST' -and (Test-Path -LiteralPath $path -PathType Leaf)) {
        $size = (Get-Item -LiteralPath $path -Force).Length; if ($size -le 200MB) { try { $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash } catch { } }
        $sig = Get-AuthenticodeSignature -LiteralPath $path -ErrorAction SilentlyContinue; $maker = if ($sig.Status -eq 'Valid') { "$($sig.SignerCertificate.Subject -replace '^CN="?([^",]+).*$', '$1') (verified)" } else { 'no verified publisher' }
    }
    $s = Get-RowSure $row.Name $row.SubItems[1].Text $row.SubItems[3].Text
    New-WrongReport @{ Name = ($row.SubItems[2].Text -replace "^$([char]0x2605) ", ''); Size = $size; Hash = $hash; Maker = $maker; Said = "$($row.Text): $($row.SubItems[1].Text)"; Sure = $(if ($s) { "$($s.Level)/5 ($($s.Text))" } else { 'not rated' }); Signs = ''; Proof = ''; Notes = $row.SubItems[3].Text }
}

# The verdict for one checked file, shared by the result window and the download guard
function Get-FileVerdict($r) {
    $sizeText = if ($r.Size -ge 1MB) { '{0:N1} MB' -f ($r.Size / 1MB) } else { '{0:N0} KB' -f [Math]::Max(1, $r.Size / 1KB) }
    $made = if ($r.Signed) { "Made by: $($r.Publisher) (verified)" } elseif ($r.Identity -and $r.Identity.Status -ne 'NotSigned' -and $r.Identity.Publisher) { "Made by: says $($r.Identity.Publisher), but $($r.Identity.StatusText.ToLower())" } else { 'Made by: unknown (no verified publisher)' }
    if ($r.Identity) { $bits2 = @($(if ($r.Identity.Version) { "Version $($r.Identity.Version)" }), $(if ($r.Identity.Source) { "from $($r.Identity.Source)" }) | Where-Object { $_ }); if ($bits2.Count) { $made += "`n$($bits2 -join ', ')" } }
    $lines = @("$($r.Name)  |  $sizeText  |  added $($r.Added.ToString('MMM d, yyyy'))", $made)
    $red = @(255,110,140); $amber = @(255,200,90); $green = @(120,235,170); $blue = @(130,200,255); $harm = @(); $where = if ($r.Kind -eq 'zip') { " in the $($r.Checked) program(s) inside" } else { '' }
    if ($r.Level -eq 'WARNING') {
        $title = 'Malicious'; $color = $red; $lines += "This is: $($r.Labels -join ', '). Do not run it."
        $harm = @($r.Evidence | Select-Object -First 5) + "Exact text found: $(@($r.Proof | Select-Object -First 5) -join ', ')"
    } elseif ($r.Disguised) {
        $title = 'Suspicious'; $color = $amber; $harm = @('pretends to be a normal file')
        $lines += (L 'It pretends to be a normal file, a trick used to spread malware. Do not open it.')
    } elseif ($r.Labels.Count) {
        $title = 'Suspicious'; $color = $amber; $lines += "$($r.Labels -join ', '), but that is not proof."
        $harm = @($r.Evidence | Select-Object -First 4) + "Exact text found: $(@($r.Proof | Select-Object -First 4) -join ', ')"
    } elseif ($r.Locked) {
        $title = 'Unknown: locked with a password'; $color = $amber
        $lines += 'Nobody can see inside without the password, and that includes your antivirus. "Turn off your antivirus, the password is 1234" is a classic malware trick.'
        $lines += 'If you still trust it, unpack it and check the program inside before you run it.'
    } elseif ($r.Kind -eq 'archive') {
        $title = "Unknown: couldn't open it"; $color = $amber
        $lines += 'It may have a password, be damaged, or need another unpacker. Unpack it yourself, then check the program inside before you run it. If it needed a password, be extra careful: that hides it from antivirus.'
    } elseif ($r.Known) { $title = 'Clean, verified'; $color = $green; $lines += "It is an exact match for the official $($r.Known)." }
    elseif ($r.Packed) {
        $title = 'Unknown, likely a false positive'; $color = $amber
        $lines += 'We found nothing harmful in it. If an antivirus flags it, hidden code is the usual reason. But we could only read part of it, so press VirusTotal once before you trust it.'
    } elseif ($r.Kind -eq 'zip' -and -not $r.Checked) { $title = 'Clean, no programs inside'; $color = $green; $lines += 'There are no programs or scripts in it, so there was nothing to check.' }
    elseif ($r.Signed) { $title = 'Clean, verified'; $color = $green; $lines += "It is signed by $($r.Publisher), nobody changed it since, and we found nothing harmful$where." }
    elseif ($r.Normal.Count -and ($r.Notes -join ' ') -match 'downloads more') { $title = 'Unknown, likely a false positive'; $color = $amber; $lines += 'We found nothing harmful in it. But it downloads more files when it runs, and we cannot check those yet. Press VirusTotal once before you trust it.' }
    elseif ($r.Normal.Count) { $title = 'Clean, likely safe to use'; $color = $green; $lines += "We found no password theft, key logging, mining or trojan code$where. If your antivirus flags it, that is a false positive, because it $(if ($r.Normal.Count) { $r.Normal[0] }) like cheats do." }
    else { $title = 'Clean'; $color = $green; $lines += "We found no RAT, keylogger, stealer, miner or file locker signs$where." }
    if ($r.Level -and $r.Severity) { $lines += "$(if ($r.Level -eq 'WARNING') { 'Risk' } else { 'Risk if it is harmful' }): $($r.Severity). Confidence: $($r.Confidence)." }
    if ($r.Allowed) { $lines += 'You trusted this exact file before, so scans hide it.' }
    $groups = @()
    $groups += ,@($(if ($r.Level -eq 'CHECK' -and -not $r.Disguised) { 'Signs worth checking' } else { 'Harmful signs' }), $(if ($harm.Count) { if ($r.Level -eq 'CHECK' -and -not $r.Disguised) { $amber } else { $red } } else { $green }), $(if ($harm.Count) { $harm } elseif ($r.Locked -or $r.Kind -eq 'archive') { @('we could not look inside') } elseif ($r.Packed) { @('none in the parts we could read') } else { @('none') }))
    if ($r.Level -and $r.Weaker) { $groups += ,@('What would change our mind', $blue, @($(if ($r.Level -ne 'WARNING') { "More worried if: $($r.Stronger)" }), "Less worried if: $($r.Weaker)")) }
    if ($r.Normal.Count -or $r.Packed) { $groups += ,@('Normal for cheats and mods', $blue, @(@($r.Normal) + $(if ($r.Packed) { 'has packed or scrambled code' }) | Where-Object { $_ })) }
    $extraNotes = @($r.Notes | Where-Object { $_ -notmatch 'scrambled so nobody' } | Select-Object -First 3)
    if ($r.Parts) { $extraNotes += "had $($r.Parts) hidden part(s) that we opened and checked too" }
    if (@($r.Hooks).Count) { $extraNotes = @('has a Discord webhook inside. If it is a stealer, you can report it in Tools > Report a webhook') + $extraNotes }
    if ($r.Partial) { $extraNotes += 'has some parts that were too slow or could not be read' }
    if ($extraNotes.Count) { $groups += ,@('Good to know', $amber, $extraNotes) }
    if ($r.Kind -eq 'zip' -and $r.Inner.Count) { $groups += ,@('Inside it', $blue, @($r.Inner | Select-Object -First 4)) }
    @{ Title = $title; Color = $color; Lines = $lines; Groups = $groups; Bad = ($r.Level -eq 'WARNING'); Sure = (Get-FileSure $r) }
}
function Add-FileHistory($r, $bad) {
    Add-History "File: $($r.Name)" (-not $bad) $(if ($bad) { 1 } else { 0 }) $(if ($r.Packed -or $r.Level -eq 'CHECK' -or $r.Locked -or $r.Kind -eq 'archive') { 1 } else { 0 }) $(if ($r.Labels.Count) { ($r.Labels -join ', ').ToLower() } elseif ($r.Disguised) { 'disguised program' } else { '' }) $false
}

function Update-FileCheck {
    if (-not $script:fileChecking) { return }
    $prog.value = $script:fileSync.Percent; $prog.text = "$($script:fileName): $($script:fileSync.Text)"
    if (-not ($script:fileSync.Done -or $script:fileHandle.IsCompleted)) { return }
    try { [void]$script:filePs.EndInvoke($script:fileHandle) } catch { }
    $script:filePs.Dispose(); $script:fileChecking = $false; $scanClock.Stop()
    $prog.value = 100; $prog.text = "Finished checking $($script:fileName)"
    if ($script:summaryText) { Say $script:summaryText } else { Say (L 'Press Quick Check to start, or check a single file.') }
    $r = $script:fileSync.FileResult
    if ($script:fileStopped) { $script:fileStopped = $false; Complete-Bar 'File check stopped' 'off'; return }
    Save-Detections $script:fileSync.Detections
    if (-not $r) {
        Complete-Bar "$($script:fileName) could not be checked" 'off'
        [void](Show-FancyDialog (L 'Check a file') "Couldn't check it" "$($script:fileSync.FileError)" @(@{ Text = 'OK'; Note = (L 'Close this'); Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form)
        return
    }
    Save-Hooks $r.Hooks $r.Path
    if ($r.Kind -in 'folder', 'compare') {
        $script:uiVersion++; $bad = $false
        if ($r.Kind -eq 'folder') { $bad = Set-FolderRows $r; Add-History "Folder: $($r.Name)" (-not $bad) @($r.Rows | Where-Object { $_.Level -eq 'WARNING' }).Count @($r.Rows | Where-Object { $_.Level -eq 'CHECK' }).Count '' $false; $rows = $script:folderRows } else { $script:compareRows = @($r.Rows); $bad = @($r.Rows | Where-Object { $_.Tone -eq 'bad' }).Count -gt 0; $rows = $script:compareRows }
        Complete-Bar $rows[0].Title $(if ($bad) { 'bad' } elseif (@($rows | Where-Object { $_.Tone -eq 'warn' }).Count) { 'warn' } else { 'ok' }); $tool.id = $r.Kind; $tool.rows = @($rows); $toolsPanel.Jump(0); Set-Page 'tools'; Play-Sound $(if ($bad) { 'found' } else { 'clean' }); Add-XP 5; Update-Badges; Send-Notice $(if ($r.Kind -eq 'folder') { 'Folder check done' } else { 'Comparison done' }) $r.Name $rows[0].Title $(if ($bad) { 'found' } elseif (@($rows | Where-Object { $_.Tone -eq 'warn' }).Count) { 'annoyed' } else { 'clean' }); return
    }
    $fv = Get-FileVerdict $r; $title = $fv.Title; $color = $fv.Color; $lines = $fv.Lines; $groups = $fv.Groups; $bad = $fv.Bad
    $script:lastFileResult = "$($r.Name) - $title"
    Complete-Bar "$($r.Name): $title" $(if ($bad) { 'bad' } elseif ($color[0] -gt 200) { 'warn' } else { 'ok' })
    Add-FileHistory $r $bad
    Play-Sound $(if ($bad) { 'found' } else { 'clean' })
    Add-XP 5
    Update-Badges
    Send-Notice $title $r.Name $fv.Sure.Text $(if ($bad) { 'found' } elseif ($color[0] -gt 200) { 'annoyed' } else { 'clean' })
    $answer = Show-FancyDialog (L 'Check a file') $title ($lines -join "`n") @(
        $(if ($bad) { @{ Text = (L 'QUARANTINE'); Note = (L 'Lock it away'); Result = 'Retry'; From = @(255,95,150); To = @(190,40,110) } } else { @{ Text = (L 'FOLDER'); Note = (L 'Open where it is'); Result = 'Yes'; From = @(0,190,240); To = @(124,77,255) } }),
        @{ Text = 'VIRUSTOTAL'; Note = (L 'Second opinion'); Result = 'Ignore'; From = @(0,190,240); To = @(124,77,255) },
        @{ Text = (L 'DONE'); Note = (L 'Close this'); Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form 110 $color $groups $fv.Sure 'Did we get this wrong? Tell us'
    if ($answer -eq 'Yes') { Start-Process explorer.exe "/select,`"$($r.Path)`"" }
    elseif ($answer -eq 'Retry') { Move-ToQuarantine $r.Path }
    elseif ($answer -eq 'Ignore') { Open-VirusTotal $r.Path }
    elseif ($answer -eq 'Abort') { New-FileReport $r $title }
}

# "Check a file" page: a big box to click or drop a file onto
$fileZone = @{ rect = $null; hover = $false; over = $false }
$dashPen = New-Object Drawing.Pen([Drawing.Color]::FromArgb(150, $theme.Accent), 2.5); $dashPen.DashPattern = [single[]]@(6, 4)
$filePanel = New-Object Windows.Forms.Panel -Property @{ Dock='Fill'; Visible=$false; BackColor=$theme.PageTop }
$filePanel.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($filePanel, $true, $null)
$filePanel.Add_Paint({
    param($sender, $e)
    try {
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
        $area = New-Object Drawing.Rectangle(0, 0, [Math]::Max(1, $sender.Width), [Math]::Max(1, $sender.Height))
        Draw-Wash $g $area
        Draw-Snow $g $sender.Width $sender.Height $snowViolet 0
        $cx = $sender.Width / 2
        $scale = [Math]::Min([double]1, ($sender.Height - 12) / [double]556)
        if ($scale -lt 1) { $g.TranslateTransform([single]($cx * (1 - $scale)), [single]6); $g.ScaleTransform([single]$scale, [single]$scale); $top0 = 8 }
        else { $top0 = ($sender.Height - 548) / 2 }
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
        $ink = (New-Object Drawing.SolidBrush($theme.Ink)); $soft = (New-Object Drawing.SolidBrush($theme.Soft)); $violet = (New-Object Drawing.SolidBrush($theme.Accent))
        $t = $snow.t; $bob = 6 * [Math]::Sin($t * 2)
        $halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](40 + 25 * [Math]::Sin($t * 3)), $theme.Accent))
        $g.FillEllipse($halo, [single]($cx - 64), [single]($top0 - 6 + $bob), 128, 128); $halo.Dispose()
        if ($gif) {
            $now = Get-GifFrame $t
            $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]($cx - 54), [single]($top0 + 4 + $bob), 108, 108)
            $saved = $g.Save(); $g.SetClip($circle); $g.InterpolationMode = 'Bilinear'
            $g.DrawImage($now, [single]($cx - 54), [single]($top0 + 4 + $bob), 108, 108); $g.Restore($saved)
            $ring = New-Object Drawing.Pen($theme.Accent, 4); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
        }
        $g.DrawString((L 'Check a single file'), $pageHead, $ink, [single]$cx, [single]($top0 + 124), $mid)
        $g.DrawString((L 'We look inside it for RATs, keyloggers, stealers, crypto miners and file lockers.'), $zoneSmall, $soft, [single]$cx, [single]($top0 + 162), $mid)

        # Drop box
        $zx = $cx - 330; $zy = $top0 + 198; $zw = 660; $zh = 158
        $lit = $fileZone.hover -or $fileZone.over
        $zone = Get-Rounded $zx $zy $zw $zh 28
        $zoneFill = New-Object Drawing.SolidBrush($(if ($lit) { [Drawing.Color]::FromArgb([int](255 - (255 - $theme.Accent.R) * 0.1), [int](255 - (255 - $theme.Accent.G) * 0.1), [int](255 - (255 - $theme.Accent.B) * 0.1)) } else { [Drawing.Color]::White })); $g.FillPath($zoneFill, $zone); $zoneFill.Dispose()
        $march = New-Object Drawing.Pen($(if ($lit) { $theme.Accent } else { [Drawing.Color]::FromArgb(150, $theme.Accent) }), 1.8); $march.DashPattern = [single[]]@(4, 3.5); if ($lit) { $march.DashOffset = [single](-$t * 8) }; $g.DrawPath($march, $zone); $march.Dispose()
        $zone.Dispose()
        # Upload icon
        $iconY = $zy + 16 + $(if ($lit) { 3 * [Math]::Sin($t * 6) } else { 0 })
        $g.FillEllipse($violet, [single]($cx - 23), [single]$iconY, 46, 46)
        $arrow = New-Object Drawing.Pen([Drawing.Color]::White, 3.5); $arrow.StartCap = 'Round'; $arrow.EndCap = 'Round'; $arrow.LineJoin = 'Round'
        $g.DrawLine($arrow, [single]$cx, [single]($iconY + 33), [single]$cx, [single]($iconY + 13))
        $g.DrawLines($arrow, [Drawing.PointF[]]@((New-Object Drawing.PointF(($cx - 8), ($iconY + 20))), (New-Object Drawing.PointF($cx, ($iconY + 12))), (New-Object Drawing.PointF(($cx + 8), ($iconY + 20)))))
        $arrow.Dispose()
        if ($script:fileChecking) {
            $spin = New-Object Drawing.Pen($theme.Accent2, 4); $spin.StartCap = 'Round'; $spin.EndCap = 'Round'
            $g.DrawArc($spin, [single]($cx - 29), [single]($iconY - 6), 58, 58, [single](($t * 300) % 360), 90); $spin.Dispose()
            $g.DrawString("Checking $($script:fileName)...", $zoneTitle, $ink, [single]$cx, [single]($zy + 74), $mid)
            $g.DrawString("$([int][Math]::Round($prog.shown))%  |  $($script:fileSync.Text)", $zoneSmall, $soft, [single]$cx, [single]($zy + 104), $mid)
        } else {
            $g.DrawString($(if ($fileZone.over) { (L 'Let go to check it!') } else { (L 'Drag and drop a file or folder here') }), $zoneTitle, $ink, [single]$cx, [single]($zy + 74), $mid)
            $g.DrawString((L 'or click this box to choose one'), $zoneSmall, $violet, [single]$cx, [single]($zy + 102), $mid)
            $g.DrawString((L 'Programs, scripts, .zip, .rar and .7z'), $zoneTiny, $soft, [single]$cx, [single]($zy + 124), $mid)
        }
        $fileZone.rect = if ($scale -lt 1) { New-Object Drawing.Rectangle([int]($zx * $scale + $cx * (1 - $scale)), [int]($zy * $scale + 6), [int]($zw * $scale), [int]($zh * $scale)) }
                         else { New-Object Drawing.Rectangle([int]$zx, [int]$zy, $zw, $zh) }
        # what we look for: one quiet strip
        $sy = $top0 + 372; Draw-Card $g $zx $sy $zw 78 $theme.Accent; $bw = $zw / 5; $chipMid = New-Object Drawing.StringFormat; $chipMid.LineAlignment = 'Center'; $chipMid.Alignment = 'Center'; $split = New-Object Drawing.Pen([Drawing.Color]::FromArgb(24, 30, 25, 60), 1)
        $k = 0; foreach ($b in @('RATs', 'rat'), @('Stealers', 'key'), @('Keyloggers', 'board'), @('Crypto miners', 'chip'), @('File lockers', 'lock')) {
            $bx = $zx + $k * $bw; if ($k) { $g.DrawLine($split, [single]$bx, [single]($sy + 18), [single]$bx, [single]($sy + 60)) }
            Draw-ThreatIcon $g $b[1] ($bx + $bw / 2) ($sy + 27) $theme.Accent; $g.DrawString((L $b[0]), $rowFont, $ink, (New-Object Drawing.RectangleF($bx, ($sy + 43), $bw, 24)), $chipMid); $k++
        }
        $split.Dispose()
        # the last files you checked
        $recent = @($history | Where-Object { ([string]$_.Kind) -like 'File: *' } | Select-Object -First 3)
        if ($recent.Count) {
            $g.DrawString('Recent checks', $rowFont, $soft, [single]($zx - 1), [single]($sy + 92))
            $rw = ($zw - 24) / 3; $rx = $zx; $ry = $sy + 116; $cutText = New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }
            foreach ($h in $recent) {
                $c = if (-not $h.Clean) { [Drawing.Color]::FromArgb(210,50,80) } elseif ($h.Worth) { [Drawing.Color]::FromArgb(205,135,20) } else { [Drawing.Color]::FromArgb(30,150,100) }
                Draw-Card $g $rx $ry $rw 54 $c; $dot = New-Object Drawing.SolidBrush($c); $g.FillEllipse($dot, [single]($rx + 15), [single]($ry + 33), 8, 8)
                $g.DrawString(([string]$h.Kind).Substring(6), $rowFont, $ink, (New-Object Drawing.RectangleF(($rx + 12), ($ry + 6), ($rw - 22), 22)), $cutText)
                $g.DrawString($(if (-not $h.Clean) { 'Harmful' } elseif ($h.Worth) { 'Worth a second look' } else { 'Nothing harmful found' }), $zoneTiny, $dot, [single]($rx + 27), [single]($ry + 27)); $dot.Dispose(); $rx += $rw + 12
            }
        } else { $g.DrawString((L 'Tip: you can also drop a file straight onto the Checker Icon.'), $zoneSmall, $soft, [single]$cx, [single]($sy + 100), $mid) }
        foreach ($item in $ink, $soft, $violet) { $item.Dispose() }
    } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) file page: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }
})
function Open-FilePicker {
    if ($script:fileChecking) { return }
    $pick = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = (L 'Pick a file to check'); Filter = 'Programs and archives|*.exe;*.dll;*.scr;*.com;*.bat;*.cmd;*.ps1;*.vbs;*.js;*.hta;*.jar;*.py;*.msi;*.zip;*.rar;*.7z|All files|*.*' }
    if ($pick.ShowDialog($form) -eq 'OK') { Start-FileCheck $pick.FileName }
}
$filePanel.Add_MouseMove({ $fileZone.hover = $fileZone.rect -and $fileZone.rect.Contains($_.Location) })
$filePanel.Add_MouseLeave({ $fileZone.hover = $false })
$filePanel.Add_MouseClick({ if ($fileZone.rect -and $fileZone.rect.Contains($_.Location)) { Open-FilePicker } })
$content.Controls.Add($filePanel)
$fileButton.Add_Click({ Set-Page 'file' })
Step-Curtain 0.43
# Quick Check and Full Check pages
$checkPage = @{ start = $null; hoverStart = $false }
$checkInfo = @{
    QuickScan = @{ Title = (L 'Quick Check'); Sub = (L 'A fast look at the places malware usually hides.'); Time = 'Usually under 2 minutes, never more than about 3.'
                   Cards = @(@((L 'New files'), (L 'Anything added in the last 30 days')), @((L 'Hiding spots'), (L 'Downloads, Desktop, app folders, Temp')), @((L 'Running now'), (L 'Programs, startup and connections'))) }
    FullScan = @{ Title = (L 'Full Check (more thorough)'); Sub = (L 'Looks inside every program in your user profile.'); Time = (L 'Can take a long time on a big PC.')
                  Cards = @(@((L 'Every folder'), (L 'Your whole user profile, new and old')), @((L 'Running now'), (L 'Programs, startup and connections')), @((L 'Extra scan'), (L "Plus Windows' built-in scanner"))) }
}
$cardTitle = New-Font 12.5 -Bold; $cardBody = New-Font 11; $startFont = New-Font 15 -Bold
function Get-ScaledRect($x, $y, $w, $h, $scale, $cx) {
    if ($scale -lt 1) { New-Object Drawing.Rectangle([int]($x * $scale + $cx * (1 - $scale)), [int]($y * $scale + 6), [int]($w * $scale), [int]($h * $scale)) }
    else { New-Object Drawing.Rectangle([int]$x, [int]$y, [int]$w, [int]$h) }
}
$checkPanel = New-Object Windows.Forms.Panel -Property @{ Dock='Fill'; Visible=$false; BackColor=$theme.PageTop }
$checkPanel.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($checkPanel, $true, $null)
$checkPanel.Add_Paint({
    param($sender, $e)
    try {
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
        $info = $checkInfo[$view.checkType]
        $area = New-Object Drawing.Rectangle(0, 0, [Math]::Max(1, $sender.Width), [Math]::Max(1, $sender.Height))
        Draw-Wash $g $area
        Draw-Snow $g $sender.Width $sender.Height $snowViolet 0
        $cx = $sender.Width / 2
        $hat = if ([int]$settings.Outfit -or $season.name) { 30 } else { 0 }
        $scale = [Math]::Min([double]1, ($sender.Height - 12) / [double](400 + $hat))
        if ($scale -lt 1) { $g.TranslateTransform([single]($cx * (1 - $scale)), [single]6); $g.ScaleTransform([single]$scale, [single]$scale); $top0 = 8 + $hat }
        else { $top0 = ($sender.Height - 396 - $hat) / 2 + $hat }
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
        $center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
        $ink = (New-Object Drawing.SolidBrush($theme.Ink)); $soft = (New-Object Drawing.SolidBrush($theme.Soft)); $violet = (New-Object Drawing.SolidBrush($theme.Accent))
        $t = $snow.t; $bob = 6 * [Math]::Sin($t * 2)
        $running = $script:scanning
        $halo = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](40 + 25 * [Math]::Sin($t * 3)), $theme.Accent))
        $g.FillEllipse($halo, [single]($cx - 64), [single]($top0 - 6 + $bob), 128, 128); $halo.Dispose()
        $gx = $cx + $(if ($running) { 10 * [Math]::Sin($t * 1.6) } else { 0 })
        if ($gif) {
            $now = Get-GifFrame $t
            $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]($gx - 54), [single]($top0 + 4 + $bob), 108, 108)
            $saved = $g.Save(); $g.SetClip($circle); $g.InterpolationMode = 'Bilinear'
            $g.DrawImage($now, [single]($gx - 54), [single]($top0 + 4 + $bob), 108, 108); $g.Restore($saved)
            $ring = New-Object Drawing.Pen($theme.Accent, 4); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
            Draw-Outfit $g $gx ($top0 + 4 + $bob) 108
        }
        if ($running) { Draw-Searching $g $gx ($top0 + 58 + $bob) 60; Draw-Bubble $g ($cx + 90) ($top0 + 50 + $bob) }
        if ($running) {
            $spin = New-Object Drawing.Pen($theme.Accent2, 5); $spin.StartCap = 'Round'; $spin.EndCap = 'Round'
            $g.DrawArc($spin, [single]($cx - 62), [single]($top0 - 4 + $bob), 124, 124, [single](($t * 240) % 360), 80); $spin.Dispose()
        }
        $g.DrawString($info.Title, $pageHead, $ink, [single]$cx, [single]($top0 + 124), $mid)
        $sub = if ($running) { "$([int][Math]::Round($prog.shown))%  |  $($prog.text)" } else { $info.Sub }
        $g.DrawString($sub, $zoneSmall, $soft, [single]$cx, [single]($top0 + 162), $mid)
        for ($k = 0; $k -lt 3; $k++) {
            $left = [int]($cx - 330 + 230 * $k)
            $lift = 0
            $card = Get-Rounded $left ($top0 + 196 + $lift) 200 92 26
            $cardFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235,255,255,255)); $g.FillPath($cardFill, $card); $cardFill.Dispose(); $card.Dispose()
            $g.DrawString($info.Cards[$k][0], $cardTitle, $ink, [single]($left + 100), [single]($top0 + 212 + $lift), $mid)
            $g.DrawString($info.Cards[$k][1], $cardBody, $soft, (New-Object Drawing.RectangleF(($left + 12), ($top0 + 240 + $lift), 176, 40)), $mid)
        }
        # Start or Stop button
        $bx = $cx - 160; $by = $top0 + 306; $bw = 320; $bh = 54
        $grow = if ($checkPage.hoverStart) { 3 } else { 0 }
        $pill = Get-Rounded ($bx - $grow) ($by - $grow / 2) ($bw + 2 * $grow) ($bh + $grow) ($bh + $grow)
        $pillArea = New-Object Drawing.Rectangle([int]$bx, [int]$by, $bw, $bh)
        $colors = if ($running) { @([Drawing.Color]::FromArgb(255,95,150), [Drawing.Color]::FromArgb(200,40,110)) }
                  elseif ($checkPage.hoverStart) { @($theme.Accent2, $theme.Accent) }
                  else { @($theme.Light, $theme.Strong) }
        $pillFill = New-Object Drawing.Drawing2D.LinearGradientBrush($pillArea, $colors[0], $colors[1], [single]0)
        $g.FillPath($pillFill, $pill); $pillFill.Dispose(); $pill.Dispose()
        $label = if ($running -and $script:checkType -eq $view.checkType) { (L 'Stop this check') } elseif ($running) { (L 'Stop the running check') } else { L $(if ($view.checkType -eq 'FullScan') { (L 'Start Full Check') } else { (L 'Start Quick Check') }) }
        $g.DrawString($label, $startFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($bx, $by, $bw, $bh)), $center)
        $checkPage.start = Get-ScaledRect $bx $by $bw $bh $scale $cx
        $foot = if ($running) { (L 'You can keep using your PC. Stopping keeps the results found so far.') } else { $info.Time }
        $g.DrawString($foot, $zoneSmall, $soft, [single]$cx, [single]($top0 + 374), $mid)
        foreach ($item in $ink, $soft, $violet) { $item.Dispose() }
    } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) check page: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }
})
$checkPanel.Add_MouseMove({ $checkPage.hoverStart = [bool]($checkPage.start -and $checkPage.start.Contains($_.Location)) })
$checkPanel.Add_MouseLeave({ $checkPage.hoverStart = $false })
$checkPanel.Add_MouseClick({
    if (-not ($checkPage.start -and $checkPage.start.Contains($_.Location))) { return }
    if ($script:scanning) { Stop-Check } elseif ($script:fileChecking) { [void](Show-Message ((L 'Please wait for the file check to finish first.'))) } else { Start-Check $view.checkType }
})
$content.Controls.Add($checkPanel)
$quick.Add_Click({ $view.checkType = 'QuickScan'; Set-Page 'check' })
$full.Add_Click({ $view.checkType = 'FullScan'; Set-Page 'check' })
Step-Curtain 0.54
# Settings page: every option, saved automatically
$settingsUi = @{ rects = @{}; hover = ''; width = 720 }
$settingsHead = New-Font 15 -Bold
function Apply-Theme($name, [switch]$KeepSeason) {
    if (-not $KeepSeason -and $season.name) { $settings.SeasonSkip = "$($season.name) $((Get-Date).AddDays(-5).Year)"; $season.name = '' }
    $settings.Theme = $name; $script:theme = if ($season.name) { $seasons[$season.name].Theme } else { $themes[$name] }
    $script:night = $theme.Night; $script:panelColor = $theme.Night
    $script:snowViolet = @(1..3 | ForEach-Object { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb((25 + 25 * $_), $theme.Accent)) })
    $script:dashPen = New-Object Drawing.Pen([Drawing.Color]::FromArgb(150, $theme.Accent), 2.5); $script:dashPen.DashPattern = [single[]]@(6, 4)
    $form.BackColor = $theme.Night; $header.BackColor = $theme.Night; $status.BackColor = $theme.Night; $top.BackColor = $theme.Night
    foreach ($button in $homeButton, $quick, $full, $fileButton, $toolsButton, $show, $startupButton, $infoButton, $settingsButton) {
        $button.BackColor = $theme.Night; $button.FlatAppearance.MouseOverBackColor = $theme.Night; $button.FlatAppearance.MouseDownBackColor = $theme.Night
    }
    $filters.BackColor = $theme.Night; $discordPanel.BackColor = $theme.Night; $list.BackColor = $theme.PageTop; $list.ForeColor = $theme.Ink
    & $paintBar $form $null
    Save-Settings
    $form.Invalidate($true)
}
function Pick-CustomColor {
    $dialog = New-Object Windows.Forms.ColorDialog -Property @{ FullOpen = $true; Color = $theme.Accent }
    if ($dialog.ShowDialog($form) -ne 'OK') { return }
    $settings.CustomAccent = @($dialog.Color.R, $dialog.Color.G, $dialog.Color.B)
    $themes['Custom'] = New-CustomTheme $settings.CustomAccent
    Apply-Theme 'Custom'
}
function Pick-Character {
    $dialog = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Pick a picture or GIF'; Filter = 'Pictures and GIFs|*.gif;*.png;*.jpg;*.jpeg;*.bmp' }
    if ($dialog.ShowDialog($form) -ne 'OK') { return }
    $folder = Join-Path $env:APPDATA 'XadedChecker'
    [void](New-Item -ItemType Directory -Force -Path $folder)
    $target = Join-Path $folder ("character_$([DateTime]::Now.Ticks)" + [IO.Path]::GetExtension($dialog.FileName))
    try { Copy-Item -LiteralPath $dialog.FileName -Destination $target -Force } catch { return }
    if (Load-Character $target) {
        $settings.Character = $target; Save-Settings
        Get-ChildItem -LiteralPath $folder -Filter 'character_*' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $target } | ForEach-Object { try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop } catch { } }
    } else { [void](Show-Message ("That picture couldn't be opened.")) }
}
function Edit-SongName {
    $box = New-Object Windows.Forms.Form -Property @{ Text = 'Song name'; ClientSize = '380,190'; FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; MinimizeBox = $false; StartPosition = 'CenterParent'; Icon = $icon; BackColor = $theme.PageTop; Font = (New-Font 11) }
    $fields = @{}
    $row = 16
    foreach ($pair in @(@('SongTitle', 'Song name'), @('SongArtist', 'Artist'))) {
        $label = New-Object Windows.Forms.Label -Property @{ Text = $pair[1]; Location = (New-Object Drawing.Point(18, $row)); AutoSize = $true; ForeColor = $theme.Ink }
        $field = New-Object Windows.Forms.TextBox -Property @{ Location = (New-Object Drawing.Point(18, ($row + 22))); Width = 344; Text = [string]$settings[$pair[0]] }
        $box.Controls.AddRange(@($label, $field)); $fields[$pair[0]] = $field; $row += 58
    }
    $save = New-Object Windows.Forms.Button -Property @{ Text = 'Save'; Location = '262,146'; Size = '100,32'; DialogResult = 'OK'; FlatStyle = 'Flat'; BackColor = $theme.Accent; ForeColor = [Drawing.Color]::White }
    $box.Controls.Add($save); $box.AcceptButton = $save
    if ($box.ShowDialog($form) -eq 'OK') { $settings.SongTitle = $fields.SongTitle.Text.Trim(); $settings.SongArtist = $fields.SongArtist.Text.Trim(); Save-Settings }
    $box.Dispose()
}
function Pick-SongCover {
    $dialog = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Pick a cover picture'; Filter = 'Pictures|*.png;*.jpg;*.jpeg;*.bmp;*.gif' }
    if ($dialog.ShowDialog($form) -ne 'OK') { return }
    $folder = Join-Path $env:APPDATA 'XadedChecker'; [void](New-Item -ItemType Directory -Force -Path $folder)
    $target = Join-Path $folder ('cover' + [IO.Path]::GetExtension($dialog.FileName))
    try { Copy-Item -LiteralPath $dialog.FileName -Destination $target -Force; $settings.SongCover = $target; Save-Settings } catch { }
}
function Pick-Song {
    $dialog = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Pick a song for the start screen'; Filter = 'Music|*.mp3;*.wav;*.wma;*.m4a' }
    if ($dialog.ShowDialog($form) -ne 'OK') { return }
    $folder = Join-Path $env:APPDATA 'XadedChecker'
    [void](New-Item -ItemType Directory -Force -Path $folder)
    $target = Join-Path $folder ('song' + [IO.Path]::GetExtension($dialog.FileName))
    try { Copy-Item -LiteralPath $dialog.FileName -Destination $target -Force; $settings.Song = $target; $settings.Music = $true; Save-Settings } catch { return }
    $tags = Get-SongTags $target
    $settings.SongTitle = $tags.Title; $settings.SongArtist = $tags.Artist; Save-Settings
    if (-not $tags.Title) { Edit-SongName }
}
function Draw-Switch($g, $x, $y, $on) {
    $track = Get-Rounded $x $y 52 28 28
    $trackFill = New-Object Drawing.SolidBrush($(if ($on) { $theme.Accent } else { [Drawing.Color]::FromArgb(205,200,215) }))
    $g.FillPath($trackFill, $track); $trackFill.Dispose(); $track.Dispose()
    $knobX = if ($on) { $x + 27 } else { $x + 3 }
    $g.FillEllipse([Drawing.Brushes]::White, [single]$knobX, [single]($y + 3), 22, 22)
}
function Draw-Segment($g, $key, $x, $y, $options, $value, $ink) {
    $width = 120 * $options.Count + 8
    $track = Get-Rounded $x $y $width 44 44
    $trackFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235,255,255,255)); $g.FillPath($trackFill, $track); $trackFill.Dispose(); $track.Dispose()
    $center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
    for ($k = 0; $k -lt $options.Count; $k++) {
        $sx = $x + 4 + $k * 120; $id = "seg:${key}:$k"
        if ([int]$value -eq $k) { $pick = Get-Rounded $sx ($y + 4) 120 36 36; $pickFill = New-Object Drawing.SolidBrush($theme.Accent); $g.FillPath($pickFill, $pick); $pickFill.Dispose(); $pick.Dispose() }
        elseif ($settingsUi.hover -eq $id) { $pick = Get-Rounded $sx ($y + 4) 120 36 36; $pickFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(40, $theme.Accent)); $g.FillPath($pickFill, $pick); $pickFill.Dispose(); $pick.Dispose() }
        $g.DrawString((L $options[$k]), $cardTitle, $(if ([int]$value -eq $k) { [Drawing.Brushes]::White } else { $ink }), (New-Object Drawing.RectangleF($sx, ($y + 4), 120, 36)), $center)
        $settingsUi.rects[$id] = New-Object Drawing.Rectangle([int]$sx, [int]($y + 4), 120, 36)
    }
}
function Draw-Toggle($g, $key, $title, $desc, $x, $y, $width, $ink, $soft) {
    $card = Get-Rounded $x $y $width 64 20
    $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($settingsUi.hover -eq "opt:$key") { 255 } else { 230 }), 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
    $g.DrawString((L $title), $cardTitle, $ink, [single]($x + 18), [single]($y + 10))
    $g.DrawString((L $desc), $cardBody, $soft, (New-Object Drawing.RectangleF(($x + 18), ($y + 34), ($width - 110), 24)), (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }))
    Draw-Switch $g ($x + $width - 72) ($y + 18) ([bool]$settings[$key])
    $settingsUi.rects["opt:$key"] = New-Object Drawing.Rectangle([int]$x, [int]$y, [int]$width, 64)
}
function Draw-Action($g, $id, $text, $x, $y) {
    $text = L $text
    $w = [int]($g.MeasureString($text, $cardBody).Width + 30)
    Draw-GlowPill $g $x $y $w 32 $theme.Accent ($settingsUi.hover -eq "act:$id")
    $center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
    $g.DrawString($text, $cardBody, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($x, $y, $w, 32)), $center)
    $settingsUi.rects["act:$id"] = New-Object Drawing.Rectangle([int]$x, [int]$y, $w, 32)
    $w
}
$settingsPanel = New-ScrollPage $settingsUi {
        param($g, $x0, $width)
        $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft); $y = 20
        $g.DrawString('Settings', $pageHead, $ink, [single]$x0, [single]$y)
        $g.DrawString((L 'Changes save automatically and apply straight away.'), $zoneSmall, $soft, [single]($x0 + 2), [single]($y + 40))
        $y += 82

        if ($season.name) { $g.DrawString("The $($season.name) look is on right now. Pick any theme to switch back.", $cardBody, $soft, [single]($x0 + 2), [single]($y - 16)); $y += 14 }
        # Color themes, including your own color
        $g.DrawString((L 'Color theme'), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        $names = @($themes.Keys | Where-Object { $_ -ne 'Custom' }) + 'Custom'
        $i = 0
        foreach ($name in $names) {
            $th = if ($themes.Contains($name)) { $themes[$name] } else { $null }
            $col = $i % 3; $row = [Math]::Floor($i / 3)
            $cx = $x0 + $col * 244; $cy = $y + $row * 104
            $card = Get-Rounded $cx $cy 228 92 22
            $chosen = $settings.Theme -eq $name -and -not $season.name; $hot = $settingsUi.hover -eq "theme:$name"
            $cardFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($hot -or $chosen) { 255 } else { 230 }), 255, 255, 255))
            $g.FillPath($cardFill, $card); $cardFill.Dispose()
            $edgeColor = if ($th) { $th.Accent } else { $theme.Accent }
            if ($chosen) { $edge = New-Object Drawing.Pen($edgeColor, 3); $g.DrawPath($edge, $card); $edge.Dispose() }
            elseif ($hot) { $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(120, $edgeColor), 2); $g.DrawPath($edge, $card); $edge.Dispose() }
            $card.Dispose()
            $strip = Get-Rounded ($cx + 12) ($cy + 12) 204 36 14
            $stripArea = New-Object Drawing.Rectangle([int]($cx + 12), [int]($cy + 12), 204, 36)
            $stripFill = New-Object Drawing.Drawing2D.LinearGradientBrush($stripArea, [Drawing.Color]::Black, [Drawing.Color]::White, [single]0)
            $blend = New-Object Drawing.Drawing2D.ColorBlend(3)
            if ($th) { $blend.Colors = [Drawing.Color[]]@($th.Night, $th.Accent, $th.Accent2); $blend.Positions = [single[]]@(0, 0.55, 1) }
            else { $blend = New-Object Drawing.Drawing2D.ColorBlend(5); $blend.Colors = [Drawing.Color[]]@([Drawing.Color]::FromArgb(255,80,120), [Drawing.Color]::FromArgb(255,200,60), [Drawing.Color]::FromArgb(60,210,120), [Drawing.Color]::FromArgb(40,150,255), [Drawing.Color]::FromArgb(170,90,255)); $blend.Positions = [single[]]@(0, 0.25, 0.5, 0.75, 1) }
            $stripFill.InterpolationColors = $blend
            $g.FillPath($stripFill, $strip); $stripFill.Dispose(); $strip.Dispose()
            $label = if ($name -eq 'Custom') { if ($th) { (L 'Custom (click to change)') } else { (L 'Pick your own color') } } else { $name }
            $g.DrawString($label, $cardTitle, $ink, [single]($cx + 14), [single]($cy + 58))
            if ($chosen) {
                $tick = New-Object Drawing.SolidBrush($edgeColor); $g.FillEllipse($tick, [single]($cx + 190), [single]($cy + 57), 24, 24); $tick.Dispose()
                $mark = New-Object Drawing.Pen([Drawing.Color]::White, 2.5); $mark.StartCap = 'Round'; $mark.EndCap = 'Round'
                $g.DrawLines($mark, [Drawing.PointF[]]@((New-Object Drawing.PointF(($cx + 196), ($cy + 69))), (New-Object Drawing.PointF(($cx + 201), ($cy + 74))), (New-Object Drawing.PointF(($cx + 208), ($cy + 63))))); $mark.Dispose()
            }
            $settingsUi.rects["theme:$name"] = New-Object Drawing.Rectangle([int]$cx, [int]$cy, 228, 92)
            $i++
        }
        $y += [Math]::Ceiling($names.Count / 3) * 104 + 16

        # Character
        $g.DrawString('Character', $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        $card = Get-Rounded $x0 $y $width 90 22
        $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235,255,255,255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
        $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]($x0 + 14), [single]($y + 11), 68, 68)
        if ($gif) {
            $now = Get-GifFrame $snow.t
            $saved = $g.Save(); $g.SetClip($circle, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'Bilinear'; $g.DrawImage($now, [single]($x0 + 14), [single]($y + 11), 68, 68); $g.Restore($saved)
        }
        $ring = New-Object Drawing.Pen($theme.Accent, 3); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
        $g.DrawString((L 'The picture shown around the app'), $cardTitle, $ink, [single]($x0 + 98), [single]($y + 14))
        $g.DrawString($(if ($settings.Character) { (L 'Using your own picture.') } else { (L 'Using the default character.') }), $cardBody, $soft, [single]($x0 + 98), [single]($y + 38))
        $w1 = Draw-Action $g 'character-choose' (L 'Choose picture or GIF') ($x0 + $width - 330) ($y + 29)
        [void](Draw-Action $g 'character-reset' (L 'Use default') ($x0 + $width - 330 + $w1 + 10) ($y + 29))
        $y += 110

        # Snow, sensitivity, text size
        $g.DrawString((L 'Background effect'), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        $effects = @('Snow', 'Rain', 'Fireflies', 'Aurora', (L 'Sakura'), (L 'Stars'), (L 'Embers'), (L 'Bubbles'), (L 'Hearts'), (L 'Match theme'), 'Confetti', 'Fairy dust')
        $ew = [int](($width - 32) / 5)
        $center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
        for ($k = 0; $k -lt $effects.Count; $k++) {
            $ex = $x0 + ($k % 5) * ($ew + 8); $ey = $y + [Math]::Floor($k / 5) * 46; $id = "seg:Weather:$k"
            $chosen = [int]$settings.Weather -eq $k -and -not $season.name; $open = Test-Unlocked 'effect' $k
            $pill = Get-Rounded $ex $ey $ew 38 38
            $pf = New-Object Drawing.SolidBrush($(if ($chosen) { $theme.Accent } elseif ($settingsUi.hover -eq $id) { [Drawing.Color]::FromArgb(70, $theme.Accent) } else { [Drawing.Color]::FromArgb(235, 255, 255, 255) }))
            $g.FillPath($pf, $pill); $pf.Dispose(); $pill.Dispose()
            $g.DrawString($(if ($open) { L $effects[$k] } else { "$($effects[$k]) (Lv $($levelEffects[$k]))" }), $(if ($open) { $cardTitle } else { $zoneTiny }), $(if ($chosen) { [Drawing.Brushes]::White } elseif ($open) { $ink } else { $soft }), (New-Object Drawing.RectangleF($ex, $ey, $ew, 38)), $center)
            $settingsUi.rects[$id] = New-Object Drawing.Rectangle([int]$ex, [int]$ey, $ew, 38)
        }
        if ([int]$settings.Weather -eq 9) { $g.DrawString((L 'Each theme picks its own effect, like bubbles for Ocean and petals for Sakura.'), $cardBody, $soft, [single]($x0 + 4), [single]($y + 140)); $y += 24 }
        $y += 150
        foreach ($seg in @(@('Snow', (L 'Effect amount'), @('Off', (L 'A little'), 'Lots'), ''),
                          @('AnimSpeed', (L 'Animation speed'), @('Slow', 'Normal', 'Fast'), ''),
                          @('Sensitivity', (L 'Detection sensitivity'), @('Relaxed', 'Balanced', 'Strict'), @((L 'Fewer flags: needs more warning signs before flagging a file.'), (L 'Recommended: a file needs a few warning signs that line up.'), (L 'More flags: one fewer warning sign is enough, so expect more false positives.'))[[int]$settings.Sensitivity]),
                          @('TextSize', (L 'Text size'), @('Normal', 'Large', (L 'Extra large')), (L 'Applies next time you open the app.')),
                          @('Language', 'Language', $langNames, (L 'Buttons, menus and main text. Restart the app so everything switches.')))) {
            $g.DrawString((L $seg[1]), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
            Draw-Segment $g $seg[0] $x0 $y $seg[2] $settings[$seg[0]] $ink
            if ($seg[3]) { $g.DrawString((L $seg[3]), $cardBody, $soft, [single]($x0 + 4), [single]($y + 50)); $y += 24 }
            $y += 62
        }

        # Sound and music
        $g.DrawString((L 'Sound and music'), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        foreach ($opt in @(@('Sounds', (L 'Sound effects'), (L 'A soft chime when a check finishes, and an alert when something is found.')),
                           @('Notify', (L 'Notify me when a check finishes'), (L 'Shows a small pop-up if the app is minimized or in the background.')),
                           @('Music', (L 'Start screen music'), (L 'Plays on the start screen until you click start.')))) {
            Draw-Toggle $g $opt[0] $opt[1] $opt[2] $x0 $y $width $ink $soft; $y += 76
        }

        # Behaviour
        $g.DrawString('Options', $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        foreach ($opt in @(@('ShowStart', (L 'Show the start screen when opening'), (L 'The animated screen with the tabs and "click to start".')),
                           @('AskAdmin', (L 'Ask to run as administrator'), (L 'Lets the checker look deeper. Turn off to always run a limited check.')),
                           @('CloseToTray', 'Keep running when you close it', 'The X hides the app next to the clock, so Download guard and the other guards keep working. Right-click the mask there to quit.'),
                           @('AutoQuick', (L 'Check on startup'), (L 'Runs a Quick Check automatically every time the app opens.')),
                           @('Calm', (L 'Reduce motion'), (L 'Stops the bouncing, spinning and falling effects. Easier on the eyes and on slower PCs.')),
                           @('Seasonal', 'Seasonal looks', 'Dresses up for Halloween, Christmas and Valentine''s. Picking a theme turns it off for now.'),
                           @('Speech', 'Speech bubbles', 'She talks a little while checking, and when you poke her.'),
                           @('Compact', (L 'Compact mode'), (L 'Smaller buttons and text for laptop screens. Applies next time you open the app.')))) {
            Draw-Toggle $g $opt[0] $opt[1] $opt[2] $x0 $y $width $ink $soft; $y += 76
        }

        $g.DrawString('Background music', $cardTitle, $ink, [single]($x0 + 2), [single]$y); $y += 28
        Draw-Segment $g 'BgSong' $x0 $y @($bgmSongs | ForEach-Object { $_[1] }) (Get-BgSong) $ink; $y += 62
        $ax = $x0; foreach ($a in @('level', 'Level and outfits'), @('tour', 'Take the tour again'), @('news', "What's new"), @('support', 'Support the app')) { $aw = Draw-Action $g $a[0] $a[1] $ax $y; $ax += $aw + 10 }; $y += 50

        # Protection helpers
        $g.DrawString((L 'Protection'), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        foreach ($opt in @(@('ContextMenu', (L 'Right-click "Check with XADED"'), (L 'Right-click any file to check it. On Windows 11 it is under Show more options.')),
                           @('WatchDownloads', 'Download guard', 'Looks inside new programs and archives as soon as they finish downloading, while this app is open.'),
                           @('BehaviorWatch', 'Behavior watch', 'Links what programs do over time, like starting with Windows and reaching into your browser. It only tells you, it never stops anything.'),
                           @('Offline', 'Offline mode', 'Nothing is ever asked online: no update check, no certificate check, no lookups, no reports. Every check still works.'),
                           @('Reputation', 'Ask others about a fingerprint', 'Lets File identity send a file''s fingerprint (never the file) to a free list of known files. Off unless you allow it.'),
                           @('DefenderScan', 'Let Windows Defender scan too', 'A Full Check also starts a Windows Defender scan. Defender may quarantine what it finds by itself, so this is off unless you want it.'),
                           @('StartupGuard', 'Startup guard', 'Tells you when a program sets itself to start with Windows. You can turn it off right there.'),
                           @('BundleCheck', 'Bundled programs check', 'Tells you when an installer adds more programs than you asked for.'),
                           @('CheckUpdates', (L 'Check for updates'), 'Looks on our website when the app opens and every few hours. It always asks before it installs anything.'))) {
            Draw-Toggle $g $opt[0] $opt[1] $opt[2] $x0 $y $width $ink $soft; $y += 76
        }
        $g.DrawString((L 'Scheduled check'), $cardTitle, $ink, [single]($x0 + 2), [single]$y); $y += 28
        Draw-Segment $g 'Schedule' $x0 $y @('Off', (L 'Every day'), (L 'Every Sunday')) $settings.Schedule $ink
        $g.DrawString((L 'Runs a Quick Check at 6 PM in the background. If your PC is off then, it runs next time it is on.'), $cardBody, $soft, [single]($x0 + 4), [single]($y + 50))
        $y += 92

        # Quarantine
        $y += 10
        $g.DrawString((L 'Quarantine'), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        if (-not $quarantine.Count) { $g.DrawString((L 'Empty. Right-click a result and choose Quarantine to lock a file away.'), $cardBody, $soft, [single]($x0 + 4), [single]$y); $y += 34 }
        for ($k = 0; $k -lt $quarantine.Count; $k++) {
            $card = Get-Rounded $x0 $y $width 56 18
            $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235,255,255,255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
            $g.DrawString([IO.Path]::GetFileName([string]$quarantine[$k].Original), $cardTitle, $ink, [single]($x0 + 16), [single]($y + 6))
            $g.DrawString("$((Get-HistoryTime $quarantine[$k]).ToString('MMM d')): $($quarantine[$k].Original)", $cardBody, $soft, (New-Object Drawing.RectangleF(($x0 + 16), ($y + 30), ($width - 170), 20)), (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisPath'; FormatFlags = 'NoWrap' }))
            [void](Draw-Action $g "restore:$k" (L 'Put back') ($x0 + $width - 120) ($y + 12))
            $y += 64
        }

        # Trusted files
        $g.DrawString((L 'Trusted files'), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        $trustedList = @($settings.Trusted)
        if (-not $trustedList.Count) {
            $g.DrawString((L 'None yet. Right-click a result and choose "Trust this file" to hide it from future checks.'), $cardBody, $soft, [single]($x0 + 4), [single]$y); $y += 34
        }
        for ($k = 0; $k -lt $trustedList.Count; $k++) {
            $card = Get-Rounded $x0 $y $width 56 18
            $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235,255,255,255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
            $g.DrawString([IO.Path]::GetFileName($trustedList[$k]), $cardTitle, $ink, [single]($x0 + 16), [single]($y + 6))
            $g.DrawString($trustedList[$k], $cardBody, $soft, (New-Object Drawing.RectangleF(($x0 + 16), ($y + 30), ($width - 150), 20)))
            [void](Draw-Action $g "untrust:$k" 'Remove' ($x0 + $width - 100) ($y + 12))
            $y += 64
        }
        # Folders to skip
        $y += 10
        $g.DrawString((L 'Folders to skip'), $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
        $ignoreList = @($settings.Ignore)
        if (-not $ignoreList.Count) { $g.DrawString((L 'None. Add big folders you trust, like a game library, to make checks faster.'), $cardBody, $soft, [single]($x0 + 4), [single]$y); $y += 34 }
        for ($k = 0; $k -lt $ignoreList.Count; $k++) {
            $card = Get-Rounded $x0 $y $width 56 18
            $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235,255,255,255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
            $g.DrawString((Split-Path $ignoreList[$k] -Leaf), $cardTitle, $ink, [single]($x0 + 16), [single]($y + 6))
            $g.DrawString($ignoreList[$k], $cardBody, $soft, (New-Object Drawing.RectangleF(($x0 + 16), ($y + 30), ($width - 150), 20)))
            [void](Draw-Action $g "unignore:$k" 'Remove' ($x0 + $width - 100) ($y + 12))
            $y += 64
        }
        [void](Draw-Action $g 'ignore-add' (L 'Add a folder') $x0 $y); $y += 44
        $ink.Dispose(); $soft.Dispose()
        $y + 30
}
$settingsPanel.Add_MouseClick({
    $hit = Get-PageHit $settingsPanel $_.Location
    if ($hit) { Play-Sound 'tab' }
    if ($hit -eq 'theme:Custom') { Pick-CustomColor }
    elseif ($hit -like 'theme:*') { Apply-Theme $hit.Substring(6) }
    elseif ($hit -like 'seg:Weather:*' -and -not (Test-Unlocked 'effect' ([int]$hit.Substring(12)))) { Say "That effect unlocks at level $($levelEffects[[int]$hit.Substring(12)]). See Tools > Level and unlocks." }
    elseif ($hit -like 'seg:*') { $parts = $hit.Split(':'); if ($parts[1] -eq 'Weather' -and $season.name) { Apply-Theme $settings.Theme }; $settings[$parts[1]] = [int]$parts[2]; Save-Settings; if ($parts[1] -eq 'Schedule') { Update-Schedule } elseif ($parts[1] -eq 'BgSong') { Set-BgSong ([int]$parts[2]) } }
    elseif ($hit -like 'opt:*') { $key = $hit.Substring(4); $settings[$key] = -not [bool]$settings[$key]; Save-Settings; if ($key -eq 'ContextMenu') { Set-ContextMenu $settings.ContextMenu } elseif ($key -eq 'Seasonal') { $season.name = if ($settings.Seasonal) { Get-Season (Get-Date) } else { '' }; $settings.SeasonSkip = ''; Apply-Theme $settings.Theme -KeepSeason } }
    elseif ($hit -eq 'act:tour') { Start-Tour } elseif ($hit -eq 'act:level') { Open-Tool 'level'; Set-Page 'tools' } elseif ($hit -eq 'act:news') { Set-Page 'news' } elseif ($hit -eq 'act:support') { Set-Page 'support' }
    elseif ($hit -eq 'act:ignore-add') { Add-IgnoreFolder }
    elseif ($hit -like 'act:restore:*') { Restore-FromQuarantine ([int]$hit.Substring(12)) }
    elseif ($hit -like 'act:unignore:*') { $index = [int]$hit.Substring(13); $list3 = [Collections.ArrayList]@($settings.Ignore); if ($index -lt $list3.Count) { $list3.RemoveAt($index); $settings.Ignore = @($list3); Save-Settings } }
    elseif ($hit -eq 'act:character-choose') { Pick-Character }
    elseif ($hit -eq 'act:character-reset') { $settings.Character = ''; Save-Settings; [void](Load-Character $gifPath) }
    elseif ($hit -like 'act:untrust:*') {
        $index = [int]$hit.Substring(12); $list2 = [Collections.ArrayList]@($settings.Trusted)
        if ($index -lt $list2.Count) { Remove-Trusted ([string]$list2[$index]) }
    }
    $settingsPanel.Invalidate()
})
$settingsButton.Add_Click({ Set-Page 'settings' })
# Generic pill button for the custom-drawn pages
function Draw-PagePill($g, $ui, $id, $text, $x, $y, $danger) {
    $w = [int]($g.MeasureString($text, $cardBody).Width + 30)
    Draw-GlowPill $g $x $y $w 32 $(if ($danger) { [Drawing.Color]::FromArgb(222,58,125) } else { $theme.Accent }) ($ui.hover -eq $id)
    $center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
    $g.DrawString($text, $cardBody, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($x, $y, $w, 32)), $center)
    $ui.rects[$id] = New-Object Drawing.Rectangle([int]$x, [int]$y, $w, 32)
    $w
}
# History page
$historyUi = @{ rects = @{}; hover = '' }
$historyPanel = New-ScrollPage $historyUi {
    param($g, $x0, $width)
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft)
    $y = 20
    $g.DrawString((L 'Check history'), $pageHead, $ink, [single]$x0, [single]$y)
    $g.DrawString((L 'Your last checks on this PC, newest first. Only kept on this PC.'), $zoneSmall, $soft, [single]($x0 + 2), [single]($y + 40))
    $y += 84
    $pcChecks = @($history | Where-Object { ([string]$_.Kind) -notlike 'File:*' })
    $lastClean = $pcChecks | Where-Object { $_.Clean -and -not $_.Stopped } | Select-Object -First 1
    $stats = @(@((Icon 0x1F525), (L 'Clean streak'), "$($script:streak) $(L 'in a row')"),
               @((Icon 0x1F50D), (L 'PC checks run'), [string]$pcChecks.Count),
               @((Icon 0x2705), (L 'Last clean check'), $(if ($lastClean) { (Get-HistoryTime $lastClean).ToString('MMM d') } else { (L 'Not yet') })))
    $cw = [int](($width - 24) / 3)
    for ($k = 0; $k -lt 3; $k++) {
        $cx = $x0 + $k * ($cw + 12)
        $card = Get-Rounded $cx $y $cw 92 24
        $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(240, 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
        $g.DrawString($stats[$k][0], $emojiBig, $ink, [single]($cx + 14), [single]($y + 24))
        $g.DrawString($stats[$k][1], $cardBody, $soft, [single]($cx + 62), [single]($y + 18))
        $g.DrawString($stats[$k][2], $settingsHead, $ink, [single]($cx + 62), [single]($y + 42))
    }
    $y += 112
    # Badges
    $g.DrawString("$(L 'Badges')  ($(@($settings.Badges).Count) / $($badgeList.Count))", $settingsHead, $ink, [single]$x0, [single]$y); $y += 34
    $bw = [int](($width - 30) / 4); $k = 0
    foreach ($id in $badgeList.Keys) {
        $b = $badgeList[$id]; $got = @($settings.Badges) -contains $id
        $bx = $x0 + ($k % 4) * ($bw + 10); $by = $y + [Math]::Floor($k / 4) * 92
        $card = Get-Rounded $bx $by $bw 82 20
        $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($got) { 245 } else { 120 }), 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose()
        if ($got) { $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(160, $theme.Accent), 2); $g.DrawPath($edge, $card); $edge.Dispose() }
        $card.Dispose()
        $g.DrawString($(if ($got) { Icon $b[2] } else { Icon 0x1F512 }), $emojiBig, $(if ($got) { $ink } else { $soft }), [single]($bx + 10), [single]($by + 22))
        $g.DrawString((L $b[0]), $cardTitle, $(if ($got) { $ink } else { $soft }), (New-Object Drawing.RectangleF(($bx + 52), ($by + 12), ($bw - 58), 24)), (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }))
        $g.DrawString((L $b[1]), $zoneTiny, $soft, (New-Object Drawing.RectangleF(($bx + 52), ($by + 36), ($bw - 58), 40)))
        $k++
    }
    $y += [Math]::Ceiling($badgeList.Count / 4) * 92 + 14
    if (-not $history.Count) { $g.DrawString((L 'No checks yet. Run a Quick Check and it will show up here.'), $cardBody, $soft, [single]($x0 + 4), [single]$y); $y += 40 }
    $shown = 0
    foreach ($h in $history) {
        if ($shown -ge 60) { break }
        $shown++
        $card = Get-Rounded $x0 $y $width 66 20
        $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(232, 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
        $tone = if ($h.Stopped -and $h.Clean) { @(150,145,170) } elseif ($h.Clean -and -not $h.Worth) { @(35,165,105) } elseif ($h.Clean) { @(215,150,20) } else { @(225,60,95) }
        $toneColor = [Drawing.Color]::FromArgb($tone[0], $tone[1], $tone[2])
        $dot = New-Object Drawing.SolidBrush($toneColor); $g.FillEllipse($dot, [single]($x0 + 18), [single]($y + 25), 14, 14)
        $kind = [string]$h.Kind
        $g.DrawString($kind, $cardTitle, $ink, (New-Object Drawing.RectangleF(($x0 + 44), ($y + 9), ($width - 230), 24)), (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }))
        $secs = [int]$h.Seconds
        $detail = "$((Get-HistoryTime $h).ToString('ddd MMM d, h:mm tt'))  |  $(if ($secs -ge 60) { "$([int]($secs / 60)) min $($secs % 60) s" } else { "$secs s" })"
        if ($h.Found) { $detail += "  |  $($h.Found)" }
        $g.DrawString($detail, $cardBody, $soft, (New-Object Drawing.RectangleF(($x0 + 44), ($y + 35), ($width - 230), 22)), (New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }))
        $result = if ($h.Stopped -and $h.Clean) { L 'Not finished' } elseif ($h.Clean -and -not $h.Worth) { L 'Clean' } elseif ($h.Clean) { "$($h.Worth) $(L 'worth a look')" } else { "$([Math]::Max(1, [int]$h.Warnings)) $(L 'warning(s)')" }
        $rw = [int]($g.MeasureString($result, $cardTitle).Width + 28)
        $pill = Get-Rounded ($x0 + $width - $rw - 16) ($y + 17) $rw 32 32
        $g.FillPath($dot, $pill); $pill.Dispose(); $dot.Dispose()
        $center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
        $g.DrawString($result, $cardTitle, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(($x0 + $width - $rw - 16), ($y + 17), $rw, 32)), $center)
        $y += 74
    }
    if ($history.Count) { $y += 6; [void](Draw-PagePill $g $historyUi 'clear' (L 'Clear history') $x0 $y $true); $y += 44 }
    $ink.Dispose(); $soft.Dispose()
    $y + 30
}
$historyPanel.Add_MouseClick({
    $hit = Get-PageHit $historyPanel $_.Location
    if ($hit -eq 'clear') {
        Play-Sound 'tab'
        if ((Show-Message ((L 'Clear your whole check history? This resets your clean streak.')) -Question) -eq 'Yes') { $history.Clear(); Save-History }
    }
})

# Startup apps page: what starts with Windows, in plain English, with on/off switches
$approvedBase = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
$startupLoader = @'
$approvedBase = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
$shell = $null
function Get-CommandFile($command) {
    $text = [Environment]::ExpandEnvironmentVariables([string]$command)
    $found = @([regex]::Matches($text, '[A-Za-z]:\\[^"*?<>|]+?\.(exe|bat|cmd|ps1|vbs|js|dll|scr|com|lnk|hta)(?![\w\\])', 'IgnoreCase') | ForEach-Object { $_.Value })
    if (-not $found.Count) { return $null }
    if ($found.Count -gt 1 -and [IO.Path]::GetFileName($found[0]) -match '^(rundll32|regsvr32|wscript|cscript|cmd|powershell|mshta|conhost)\.exe$') { return $found[1] }
    $found[0]
}
function New-StartupItem($name, $command, $hive, $approved, $where) {
    $exe = Get-CommandFile $command
    $item = [pscustomobject]@{ Name = $name; Title = $name; Command = $command; Hive = $hive; Approved = $approved; Where = $where; Exe = $exe; Enabled = $true; Label = ''; Tone = 'ok'; Rank = 2 }
    $root = if ($hive -eq 'HKCU') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
    try { $k = $root.OpenSubKey("$approvedBase\$approved"); if ($k) { $v = $k.GetValue($name); if ($v -is [byte[]] -and $v.Length -and ($v[0] -band 1)) { $item.Enabled = $false }; $k.Close() } } catch { }
    $publisher = $null; $exists = $exe -and (Test-Path -LiteralPath $exe)
    if ($exists) {
        try { $vi = (Get-Item -LiteralPath $exe -Force).VersionInfo; if ($vi.FileDescription -and $vi.FileDescription.Trim()) { $item.Title = $vi.FileDescription.Trim() } } catch { }
        $sig = Get-AuthenticodeSignature -LiteralPath $exe -ErrorAction SilentlyContinue
        if ($sig.Status -eq 'Valid' -and $sig.SignerCertificate) { $publisher = $sig.SignerCertificate.Subject -replace '^CN="?([^",]+).*$', '$1' }
    }
    if ($command -match 'powershell[^\r\n]*\s-(e|ec|enc|encodedcommand)\s|mshta(\.exe)?\s+(http|vbscript|javascript)|(wscript|cscript)(\.exe)?\s.*\\(AppData|Temp)\\') { $item.Tone = 'bad'; $item.Label = 'BAD_SCRIPT' }
    elseif (-not $exe) { $item.Tone = 'warn'; $item.Label = 'UNKNOWN' }
    elseif (-not $exists) { $item.Tone = 'warn'; $item.Label = 'MISSING' }
    elseif ($exe -match '\\(Temp|tmp)\\') { $item.Tone = 'bad'; $item.Label = 'TEMP' }
    elseif ($publisher -match 'Microsoft') { $item.Label = 'MICROSOFT' }
    elseif ($publisher) { $item.Label = "SIGNED:$publisher" }
    else { $item.Tone = 'warn'; $item.Label = 'UNSIGNED' }
    $item.Rank = @{ bad = 0; warn = 1; ok = 2 }[$item.Tone]
    $item
}
$items = New-Object Collections.ArrayList
foreach ($s in @(@('HKCU', 'Software\Microsoft\Windows\CurrentVersion\Run', 'Run', 'Your account'),
                 @('HKLM', 'Software\Microsoft\Windows\CurrentVersion\Run', 'Run', 'All users'),
                 @('HKLM', 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'Run32', 'All users'))) {
    $root = if ($s[0] -eq 'HKCU') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
    try { $key = $root.OpenSubKey($s[1]) } catch { $key = $null }
    if (-not $key) { continue }
    foreach ($n in $key.GetValueNames()) { if ($n) { try { [void]$items.Add((New-StartupItem $n ([string]$key.GetValue($n)) $s[0] $s[2] $s[3])) } catch { } } }
    $key.Close()
}
foreach ($s in @(@('HKCU', [Environment]::GetFolderPath('Startup'), 'Startup folder'), @('HKLM', [Environment]::GetFolderPath('CommonStartup'), 'Startup folder, all users'))) {
    if (-not $s[1] -or -not (Test-Path -LiteralPath $s[1])) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $s[1] -File -Force -ErrorAction SilentlyContinue) {
        if ($file.Name -eq 'desktop.ini') { continue }
        $target = $file.FullName
        if ($file.Extension -eq '.lnk') { try { if (-not $shell) { $shell = New-Object -ComObject WScript.Shell }; $link = $shell.CreateShortcut($file.FullName); if ($link.TargetPath) { $target = "$($link.TargetPath) $($link.Arguments)" } } catch { } }
        try { [void]$items.Add((New-StartupItem $file.Name "`"$target`"" $s[0] 'StartupFolder' $s[2])) } catch { }
    }
}
@($items | Sort-Object @{ Expression = { -not $_.Enabled } }, Rank, Title)
'@
$startup = @{ items = @(); loading = $false; ps = $null; handle = $null }
function Start-StartupLoad {
    if ($startup.loading) { return }
    $startup.loading = $true
    $startup.ps = [powershell]::Create(); [void]$startup.ps.AddScript($startupLoader)
    $startup.handle = $startup.ps.BeginInvoke()
}
function Update-StartupLoad {
    if (-not $startup.loading -or -not $startup.handle.IsCompleted) { return }
    try { $startup.items = @($startup.ps.EndInvoke($startup.handle)) } catch { $startup.items = @() }
    $startup.ps.Dispose(); $startup.loading = $false; $script:uiVersion++
}
function Get-StartupLabel($item) {
    switch -Wildcard ($item.Label) {
        'BAD_SCRIPT' { L 'Runs a hidden or encoded script, a trick malware uses to stay on a PC. Turn it off unless you know it.' }
        'UNKNOWN' { L 'We could not tell which program this runs. Look it up if you do not recognise it.' }
        'MISSING' { L 'The program it points to is gone, so it does nothing. Safe to turn off.' }
        'TEMP' { L 'Runs from a temporary folder, which normal apps almost never do. Look into this one.' }
        'MICROSOFT' { L 'Part of Windows or Microsoft software. Leave it on unless you know you do not need it.' }
        'SIGNED:*' { "$(L 'Made by') $($item.Label.Substring(7)) ($(L 'verified')). $(L 'Safe to keep, or turn off to start Windows faster.')" }
        default { L 'No verified publisher. Fine if you recognise it, otherwise look it up before keeping it.' }
    }
}
function Set-StartupEnabled($item, $on) {
    if ($item.Hive -eq 'HKLM' -and -not $isAdmin) {
        [void](Show-FancyDialog (L 'Startup apps') (L 'Needs administrator') (L "This one starts for every user, so Windows only lets an administrator change it.`nRestart Xaded Unmask as administrator to switch it.") @(@{ Text = 'OK'; Note = (L 'Close this'); Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form)
        return
    }
    try {
        $root = if ($item.Hive -eq 'HKCU') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
        $key = $root.CreateSubKey("$approvedBase\$($item.Approved)")
        $bytes = New-Object byte[] 12
        $bytes[0] = if ($on) { 2 } else { 3 }
        if (-not $on) { [BitConverter]::GetBytes([DateTime]::Now.ToFileTime()).CopyTo($bytes, 4) }
        $key.SetValue($item.Name, $bytes, [Microsoft.Win32.RegistryValueKind]::Binary); $key.Close()
        $item.Enabled = $on
        $note = "$($item.Hive)|$($item.Approved)|$($item.Name)|$($item.Title)"; $start = "$($item.Hive)|$($item.Approved)|$($item.Name)|"
        $settings.StartupOff = @(@($settings.StartupOff | Where-Object { $_ -and -not ([string]$_).StartsWith($start) }) + $(if (-not $on) { $note }) | Where-Object { $_ }); Save-Settings
        if (-not $on) { Unlock-Badge 'spring' }
        Say "$($item.Title) $(if ($on) { L 'will start with Windows again.' } else { L 'will no longer start with Windows. Nothing was deleted.' })"
    } catch { [void](Show-Message ("$(L "Couldn't change it"): $($_.Exception.Message)")) }
}
# ---------- Startup guard and bundled programs: one quiet background loop watches both ----------
$jobStartGuard = @'
param($sync, $startFile, $programFile)
SHARED
$ErrorActionPreference = 'SilentlyContinue'; $tab = [string][char]9
function Read-List($file) { $h = @{}; foreach ($line in [IO.File]::ReadAllLines($file)) { $i = $line.IndexOf($tab); if ($i -gt 0) { $h[$line.Substring(0, $i)] = $line.Substring($i + 1) } }; $h }
function Save-List($file, $h) { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file)); [IO.File]::WriteAllLines($file, [string[]]@($h.Keys | ForEach-Object { "$_$tab$($h[$_])" })) }
function Get-Starts {
    $h = @{}
    foreach ($s in @(@('HKCU', 'Software\Microsoft\Windows\CurrentVersion\Run', 'Run'), @('HKLM', 'Software\Microsoft\Windows\CurrentVersion\Run', 'Run'), @('HKLM', 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'Run32'))) {
        $root = if ($s[0] -eq 'HKCU') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
        $key = $root.OpenSubKey($s[1]); if (-not $key) { continue }
        foreach ($n in $key.GetValueNames()) { if ($n) { $h["$($s[0])|$($s[2])|$n"] = ([string]$key.GetValue($n)) -replace '[\r\n\t]', ' ' } }; $key.Close()
    }
    foreach ($s in @(@('HKCU', [Environment]::GetFolderPath('Startup')), @('HKLM', [Environment]::GetFolderPath('CommonStartup')))) {
        if (-not $s[1] -or -not [IO.Directory]::Exists($s[1])) { continue }
        foreach ($f in [IO.Directory]::GetFiles($s[1])) { $n = [IO.Path]::GetFileName($f); if ($n -ne 'desktop.ini') { $h["$($s[0])|StartupFolder|$n"] = $f } }
    }
    $h
}
function Get-TaskList {
    $h = @{}
    foreach ($t in Get-ScheduledTask) {
        if ($t.TaskName -like 'XADED*') { continue }
        $cmd = (@($t.Actions | ForEach-Object { if ($_.Execute) { "$($_.Execute) $($_.Arguments)" } }) -join '; ') -replace '[\r\n\t]', ' '
        if ($cmd) { $h["TASK|Task|$($t.TaskPath)$($t.TaskName)"] = $cmd }
    }
    $h
}
function Get-Programs {
    $h = @{}
    foreach ($s in @([Microsoft.Win32.Registry]::LocalMachine, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'), @([Microsoft.Win32.Registry]::LocalMachine, 'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'), @([Microsoft.Win32.Registry]::CurrentUser, 'Software\Microsoft\Windows\CurrentVersion\Uninstall')) {
        $root = $s[0].OpenSubKey($s[1]); if (-not $root) { continue }
        foreach ($n in $root.GetSubKeyNames()) {
            $k = $root.OpenSubKey($n); if (-not $k) { continue }
            $name = ([string]$k.GetValue('DisplayName')).Trim() -replace '[\r\n\t|]', ' '
            if ($name -and [string]$k.GetValue('SystemComponent') -ne '1' -and -not $k.GetValue('ParentKeyName') -and [string]$k.GetValue('ReleaseType') -notmatch 'Update|Hotfix') { $h["$name"] = ([string]$k.GetValue('Publisher')).Trim() -replace '[\r\n\t|]', ' ' }
            $k.Close()
        }
        $root.Close()
    }
    $h
}
# the same program with a new version number is an update, not something new
function Get-Plain($name) { ($name -replace '\(.*?\)|\bv?\d+(\.\d+)*\b|x64|x86|64-bit|32-bit', '' -replace '[^\p{L}]+', ' ').Trim().ToLower() }
$firstRun = -not [IO.File]::Exists($startFile); $known = if ($firstRun) { @{} } else { Read-List $startFile }; $away = $true; $told = @{}
$hadTasks = @($known.Keys | Where-Object { $_ -like 'TASK|*' }).Count -gt 0; $tasks = @{}; $nextTask = [DateTime]::MinValue; $nextProgram = [DateTime]::MinValue
$firstPrograms = -not [IO.File]::Exists($programFile); $programs = if ($firstPrograms) { @{} } else { Read-List $programFile }; $fresh = New-Object Collections.ArrayList; $lastFresh = [DateTime]::Now; $programsAway = $true
while (-not $sync.Stop) {
    $now = Get-Starts; $save = $firstRun
    if ([DateTime]::Now -ge $nextTask) { $nextTask = [DateTime]::Now.AddSeconds(60); $fetched = Get-TaskList; $readTasks = $fetched.Count -gt 0; if ($readTasks) { $tasks = $fetched } } else { $readTasks = $false }
    foreach ($k in @($tasks.Keys)) { $now[$k] = $tasks[$k] }
    foreach ($k in @($now.Keys)) {
        if ($known.ContainsKey($k) -and $known[$k] -eq $now[$k]) { continue }
        $changed = $known.ContainsKey($k); $known[$k] = $now[$k]; $save = $true; $p = $k.Split([char[]]'|', 3)
        if ($firstRun -or ($p[0] -eq 'TASK' -and -not $hadTasks) -or -not $sync.On -or $told["$k|$($now[$k])"]) { continue }
        $told["$k|$($now[$k])"] = 1; $command = $now[$k]
        if ($p[1] -eq 'StartupFolder' -and $command -like '*.lnk') { $shell = New-Object -ComObject WScript.Shell; $link = $shell.CreateShortcut($command); if ($link.TargetPath) { $command = "`"$($link.TargetPath)`" $($link.Arguments)" } }
        $item = New-StartupItem $p[2] $command $(if ($p[0] -eq 'TASK') { 'HKCU' } else { $p[0] }) $p[1] $(if ($p[0] -eq 'TASK') { 'Scheduled task' } else { 'Startup' })
        if (-not $item.Enabled) { continue }
        # updates that only change a path, and tasks from known makers, are normal
        if ($item.Tone -eq 'ok' -and ($changed -or $p[0] -eq 'TASK' -or $item.Label -eq 'MICROSOFT')) { continue }
        if ($p[0] -eq 'TASK' -and $item.Label -in 'UNKNOWN', 'MISSING') { continue }
        $item | Add-Member Changed $changed; $item | Add-Member Away $away; $item | Add-Member Task ($p[0] -eq 'TASK'); $sync.Events.Enqueue($item)
    }
    foreach ($k in @($known.Keys)) { if (-not $now.ContainsKey($k) -and ($k -notlike 'TASK|*' -or $readTasks)) { $known.Remove($k); $save = $true } }
    if ($readTasks) { $hadTasks = $true }
    if ($save) { Save-List $startFile $known }
    $firstRun = $false; $away = $false
    # new programs, grouped when they arrive close together
    if ([DateTime]::Now -ge $nextProgram) {
        $nextProgram = [DateTime]::Now.AddSeconds(10); $have = Get-Programs
        if ($have.Count) {
            $plain = @{}; foreach ($n in $programs.Keys) { $plain[(Get-Plain $n)] = 1 }; $save = $firstPrograms
            foreach ($n in @($have.Keys)) { if (-not $programs.ContainsKey($n)) { $save = $true; if (-not $firstPrograms -and -not $plain[(Get-Plain $n)]) { [void]$fresh.Add([pscustomobject]@{ Name = $n; Publisher = $have[$n]; At = [DateTime]::Now }); $lastFresh = [DateTime]::Now } } }
            foreach ($n in $programs.Keys) { if (-not $have.ContainsKey($n)) { $save = $true } }
            $programs = $have; if ($save) { Save-List $programFile $programs }
            $firstPrograms = $false
            if ($fresh.Count -and ($programsAway -or ([DateTime]::Now - $lastFresh).TotalSeconds -ge $sync.Quiet)) { $sync.Installs.Enqueue([pscustomobject]@{ Away = $programsAway; Items = $fresh.ToArray() }); $fresh.Clear() }
            $programsAway = $false
        }
    }
    for ($i = 0; $i -lt 6 -and -not $sync.Stop; $i++) { Start-Sleep -Milliseconds 500 }
}
'@
$jobStartGuard = $jobStartGuard.Replace("SHARED`r`n", "SHARED`n").Replace("SHARED`n", $startupLoader.Substring(0, $startupLoader.IndexOf('$items = New-Object')) + "`n")
$dataDir = Split-Path $settingsFile -Parent; $installFile = Join-Path $dataDir 'installs.txt'
$sguard = @{ sync = $null; ps = $null; handle = $null }
$script:installs = New-Object Collections.ArrayList   # one line per program: group, when, seen live or not, name, publisher, kind
try { if (Test-Path -LiteralPath $installFile) { foreach ($line in [IO.File]::ReadAllLines($installFile)) { $p = $line.Split([char]9); if ($p.Count -ge 6) { [void]$script:installs.Add($p) } } } } catch { }
# Programs that people often get without asking for them, because other installers add them
$bundleAlways = '\b(WebAdvisor|McAfee Security Scan|RAV (Endpoint|Antivirus|VPN)|Web Companion|OneLaunch|Wave Browser|PC App Store|Segurazo|SAntivirus|ByteFence|Search ?Protect|Conduit|Babylon|Ask Toolbar|MyPC ?Backup|Reimage|Restoro|SlimCleaner|WeatherZero|Clear ?Browser|Shift Browser|PC Accelerate|Norton Security Scan|Yahoo! Toolbar|WinZip Driver Updater)\b'
$bundleOften = '\b(Opera|Avast|AVG|McAfee|Norton|CCleaner Browser|Driver Booster|Advanced SystemCare|Yandex)\b'
$bundleHelper = 'Visual C\+\+|Redistributable|\.NET|DirectX|WebView2|Windows SDK|Vulkan|OpenAL|PhysX|Java\b|Microsoft Edge|Microsoft Update|Easy ?Anti-?Cheat|BattlEye|Epic Online Services|Runtime'
function Get-BundleKind($name) { if ($name -match $bundleAlways) { 'always' } elseif ($name -match $bundleHelper) { 'helper' } elseif ($name -match $bundleOften) { 'often' } else { '' } }
function Start-StartGuard {
    if ($sguard.sync) { return }
    $sguard.sync = [hashtable]::Synchronized(@{ Events = [Collections.Queue]::Synchronized((New-Object Collections.Queue)); Installs = [Collections.Queue]::Synchronized((New-Object Collections.Queue)); On = [bool]$settings.StartupGuard; Stop = $false; Quiet = 45 })
    $sguard.ps = [powershell]::Create(); [void]$sguard.ps.AddScript($jobStartGuard).AddArgument($sguard.sync).AddArgument((Join-Path $dataDir 'startup_known.txt')).AddArgument((Join-Path $dataDir 'programs_known.txt')); $sguard.handle = $sguard.ps.BeginInvoke()
}
$startClick = {
    param($id, $spec)
    $i = $spec.Item
    if ($id -eq 'off') { if ($i.Hive -eq 'HKLM' -and -not $isAdmin) { Show-App }; Set-StartupEnabled $i $false; Start-StartupLoad }
    elseif ($id -eq 'check') { Show-App; Start-FileCheck $i.Exe }
    elseif ($id -in 'open', 'page') { Show-App; Set-Page 'startup'; Start-StartupLoad }
}
function Update-StartGuard {
    if (-not $sguard.sync) { return }
    $sguard.sync.On = [bool]$settings.StartupGuard
    $new = @(); while ($sguard.sync.Events.Count) { $new += $sguard.sync.Events.Dequeue() }
    $late = @($new | Where-Object { $_.Away }); if ($late.Count -gt 2) {
        $new = @($new | Where-Object { -not $_.Away }); $worst = @($late | Where-Object { $_.Tone -eq 'bad' }).Count
        Add-Toast @{ Title = "$($late.Count) new startup apps"; Line = 'Added while Xaded Unmask was closed'; Sub = (@($late | Select-Object -First 3 | ForEach-Object { $_.Title }) -join ', '); Tone = $(if ($worst) { 'bad' } else { 'warn' }); Emoji = 0x1F680; Life = 25; Open = $true; Buttons = @(@{ Id = 'page'; Text = 'See them' }, @{ Id = 'later'; Text = 'Later' }); OnClick = $startClick }
    }
    foreach ($i in $new) {
        $can = $i.Exe -and (Test-Path -LiteralPath $i.Exe -PathType Leaf); $b = @()
        if (-not $i.Task) { $b += @{ Id = 'off'; Text = 'Turn it off' } }
        if ($can -and $i.Tone -ne 'ok') { $b += @{ Id = 'check'; Text = 'Check it' } }
        $b += @{ Id = 'later'; Text = 'Keep it' }
        $why = switch -Wildcard ($i.Label) { 'BAD_SCRIPT' { 'It runs a hidden script. Turn it off unless you know it.' } 'TEMP' { 'It runs from a temporary folder, which is unusual.' } 'SIGNED:*' { "Made by $($i.Label.Substring(7)) (verified)" } 'MISSING' { 'The program it points to is not there.' } default { 'No verified publisher. Fine if you know it.' } }
        Add-Toast @{ Title = $(if ($i.Task) { 'New scheduled task' } elseif ($i.Changed) { 'A startup app changed' } else { 'Now starts with Windows' }); Line = $i.Title; Sub = $why; Tone = $(switch ($i.Tone) { 'bad' { 'bad' } 'warn' { 'warn' } default { 'ok' } }); Face = $(if ($i.Tone -eq 'bad') { 'found' }); Emoji = 0x1F680
                     Life = $(if ($i.Tone -eq 'bad') { 60 } else { 20 }); Item = $i; Buttons = $b; OnClick = $startClick; Sound = $(if ($i.Tone -eq 'bad') { 'found' } else { 'tab' }) }
    }
    while ($sguard.sync.Installs.Count) { Add-Install $sguard.sync.Installs.Dequeue() }
}
function Add-Install($group) {
    $items = @($group.Items); if (-not $items.Count) { return }
    $id = [DateTime]::Now.Ticks; $when = $items[0].At.ToString('o'); $rows = @(foreach ($p in $items) { ,@([string]$id, $when, $(if ($group.Away) { 'away' } else { 'live' }), $p.Name, $p.Publisher, (Get-BundleKind $p.Name)) })
    # the first real program is the one you installed. Anything from another maker that is not a helper came along with it.
    if (-not $group.Away) {
        $main = $rows | Where-Object { -not $_[5] } | Select-Object -First 1; if (-not $main) { $main = $rows[0] }
        foreach ($r in $rows) { if ($r[3] -eq $main[3]) { $r[5] = 'main' } elseif (-not $r[5]) { $r[5] = if ($r[4] -and $r[4] -eq $main[4]) { 'same' } else { 'extra' } } }
    }
    foreach ($r in $rows) { [void]$script:installs.Add($r) }; while ($script:installs.Count -gt 200) { $script:installs.RemoveAt(0) }
    try { [IO.File]::WriteAllLines($installFile, [string[]]@($script:installs | ForEach-Object { $_ -join "`t" })) } catch { }
    if ($tool.id -eq 'bundle') { Open-Tool 'bundle' }
    if (-not $settings.BundleCheck) { return }
    $extra = @($rows | Where-Object { $_[5] -in 'extra', 'always' -or ($_[5] -eq 'often') }); if (-not $extra.Count) { return }
    if ($group.Away -and -not @($extra | Where-Object { $_[5] -eq 'always' }).Count) { return }
    $n = $extra.Count; $names = @($extra | Select-Object -First 3 | ForEach-Object { $_[3] }) -join ', '
    Add-Toast @{ Title = $(if ($n -eq 1) { '1 extra program came along' } else { "$n extra programs came along" }); Line = $names; Sub = $(if ($group.Away) { 'Installed while Xaded Unmask was closed' } else { "Installed together with $($main[3])" }); Tone = 'warn'; Emoji = 0x1F381; Life = 40; Open = $true
                 Buttons = @(@{ Id = 'open'; Text = 'See them' }, @{ Id = 'later'; Text = 'I wanted them' }); OnClick = { param($id, $spec) if ($id -eq 'open') { Show-App; Open-Tool 'bundle'; Set-Page 'tools' } } }
}
$startupUi = @{ rects = @{}; hover = ''; width = 860; moving = { $startup.loading } }
$startupPanel = New-ScrollPage $startupUi {
    param($g, $x0, $width)
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft)
    $y = 20; $startup.items = @($startup.items | Sort-Object @{ Expression = { -not $_.Enabled } }, Rank, Title); $items = $startup.items   # turned on ones first
    Draw-Hero $g $x0 $y $width (L 'Startup apps') (L 'Programs that start by themselves when Windows turns on. Turning one off deletes nothing, and you can switch it back on any time.'); $y += 150
    if ($startup.loading) {
        $spin = New-Object Drawing.Pen($theme.Accent, 4); $spin.StartCap = 'Round'; $spin.EndCap = 'Round'
        $g.DrawArc($spin, [single]($x0 + 4), [single]$y, 26, 26, [single](($snow.t * 300) % 360), 100); $spin.Dispose()
        $g.DrawString((L 'Looking at what starts with Windows...'), $cardTitle, $ink, [single]($x0 + 42), [single]($y + 2))
        $ink.Dispose(); $soft.Dispose(); return ($y + 60)
    }
    $on = @($items | Where-Object { $_.Enabled }).Count; $look = @($items | Where-Object { $_.Tone -ne 'ok' -and $_.Label -ne 'MISSING' }).Count
    $stats = @(@($on, 'Start with Windows', @(124,77,255), @(80,150,255), 0x1F680), @(($items.Count - $on), 'Turned off', @(20,170,120), @(60,210,160), 0x1F319), @($look, 'Worth a look', @(240,140,20), @(255,190,60), 0x1F440)); $cw = [int](($width - 28) / 3)
    for ($k = 0; $k -lt 3; $k++) {
        $s = $stats[$k]; $cx = $x0 + $k * ($cw + 14); $c1 = [Drawing.Color]::FromArgb($s[2][0], $s[2][1], $s[2][2]); $c2 = [Drawing.Color]::FromArgb($s[3][0], $s[3][1], $s[3][2])
        Draw-Card $g $cx $y $cw 84 $c1; Draw-Tile $g ($cx + 16) ($y + 17) 50 $c1 $c2 (Icon $s[4])
        $g.DrawString([string]$s[0], $pageHead, $ink, [single]($cx + 78), [single]($y + 8)); $g.DrawString($s[1], $cardBody, $soft, [single]($cx + 80), [single]($y + 48))
    }
    $y += 104
    [void](Draw-PagePill $g $startupUi 'refresh' (L 'Refresh') ($x0 + $width - 96) $y $false); $group = $null
    $trim = New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }; $center = New-Object Drawing.StringFormat; $center.Alignment = 'Center'; $center.LineAlignment = 'Center'
    for ($k = 0; $k -lt $items.Count; $k++) {
        $item = $items[$k]
        if ($group -ne [bool]$item.Enabled) {
            if ($null -ne $group) { $y += 12 }; $group = [bool]$item.Enabled; $gc = if ($group) { [Drawing.Color]::FromArgb(30,165,110) } else { $theme.Soft }
            $gd = New-Object Drawing.SolidBrush($gc); $gb = Get-Rounded $x0 ($y + 7) 5 22 5; $g.FillPath($gd, $gb); $gd.Dispose(); $gb.Dispose()
            $g.DrawString($(if ($group) { "Turned on  ($on)" } else { "Turned off  ($($items.Count - $on))" }), $settingsHead, $ink, [single]($x0 + 13), [single]($y + 2)); $y += 46
        }
        $tone = switch ($item.Tone) { 'bad' { [Drawing.Color]::FromArgb(225,60,95) } 'warn' { [Drawing.Color]::FromArgb(225,145,20) } default { [Drawing.Color]::FromArgb(30,165,110) } }
        Draw-Card $g $x0 $y $width 98 $tone
        $pic = Get-AppPicture $item.Exe; $letter = ([string]$item.Title).Trim(); $letter = if ($letter) { $letter.Substring(0, 1).ToUpper() } else { '?' }
        if ($pic) { $plate = Get-Rounded ($x0 + 18) ($y + 22) 54 54 18; $pf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(28, $tone)); $g.FillPath($pf, $plate); $pf.Dispose(); $plate.Dispose(); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($pic, [single]($x0 + 29), [single]($y + 33), 32, 32) }
        else { $pal = $namePalette[[Math]::Abs($letter[0].GetHashCode()) % $namePalette.Count]; Draw-Tile $g ($x0 + 18) ($y + 22) 54 $pal[0] $pal[1] $letter -Text }
        $g.DrawString([string]$item.Title, $cardTitle, $(if ($item.Enabled) { $ink } else { $soft }), (New-Object Drawing.RectangleF(($x0 + 86), ($y + 12), ($width - 330), 24)), $trim)
        $tag = switch -Wildcard ($item.Label) { 'SIGNED:*' { 'Verified' } 'MICROSOFT' { 'Microsoft' } 'MISSING' { 'Gone' } 'BAD_SCRIPT' { 'Suspicious' } 'TEMP' { 'Suspicious' } 'UNKNOWN' { 'Unknown' } default { 'Not verified' } }
        $nw = [Math]::Min(($width - 330), $g.MeasureString([string]$item.Title, $cardTitle).Width); $tw = [int]$g.MeasureString($tag, $zoneTiny).Width + 18
        $chip = Get-Rounded ($x0 + 92 + $nw) ($y + 13) $tw 22 22; $cf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(34, $tone)); $g.FillPath($cf, $chip); $cf.Dispose(); $chip.Dispose(); $ci = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int]($tone.R * 0.8), [int]($tone.G * 0.75), [int]($tone.B * 0.8))); $g.DrawString($tag, $zoneTiny, $ci, (New-Object Drawing.RectangleF(($x0 + 92 + $nw), ($y + 13), $tw, 22)), $center); $ci.Dispose()
        $g.DrawString((Get-StartupLabel $item), $cardBody, $soft, (New-Object Drawing.RectangleF(($x0 + 86), ($y + 38), ($width - 210), 24)), $trim)
        $tiny = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(150, $theme.Soft)); $g.DrawString("$(L $item.Where)  |  $(if ($item.Exe) { $item.Exe } else { $item.Command })", $zoneTiny, $tiny, (New-Object Drawing.RectangleF(($x0 + 86), ($y + 66), ($width - 210), 20)), $trim); $tiny.Dispose()
        Draw-Switch $g ($x0 + $width - 82) ($y + 26) ([bool]$item.Enabled)
        $state = if ($item.Hive -eq 'HKLM' -and -not $isAdmin) { L 'needs admin' } elseif ($item.Enabled) { L 'On' } else { L 'Off' }
        $g.DrawString($state, $zoneTiny, $soft, (New-Object Drawing.RectangleF(($x0 + $width - 112), ($y + 60), 112, 20)), $center)
        $startupUi.rects["app:$k"] = New-Object Drawing.Rectangle([int]($x0 + $width - 112), [int]$y, 112, 98)
        $y += 110
    }
    if (-not $items.Count) { $g.DrawString((L 'Nothing starts with Windows from the usual places.'), $cardBody, $soft, [single]($x0 + 4), [single]$y); $y += 40 }
    $ink.Dispose(); $soft.Dispose()
    $y + 30
}
$startupPanel.Add_MouseClick({
    $hit = Get-PageHit $startupPanel $_.Location
    if (-not $hit) { return }
    Play-Sound 'tab'
    if ($hit -eq 'refresh') { Start-StartupLoad }
    elseif ($hit -like 'app:*') { $item = @($startup.items)[[int]$hit.Substring(4)]; if ($item) { Set-StartupEnabled $item (-not $item.Enabled) } }
})
# Right-click "Check with XADED" on any file (current user only, removed when turned off)
$menuKey = 'Software\Classes\*\shell\XadedCheck'
function Set-ContextMenu($on) {
    try {
        if ($on) {
            if (-not $env:XADED_EXE -or -not (Test-Path -LiteralPath $env:XADED_EXE)) { return }
            $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($menuKey)
            $key.SetValue('', (L 'Check with XADED')); $key.SetValue('Icon', "`"$env:XADED_EXE`",0")
            $command = $key.CreateSubKey('command'); $command.SetValue('', "`"$env:XADED_EXE`" `"%1`""); $command.Close(); $key.Close()
        } else { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($menuKey, $false) }
    } catch { }
}

# Scheduled Quick Check through Windows Task Scheduler
$taskName = 'XADED CHECKER scheduled check'
function Update-Schedule([switch]$Quiet) {
    try {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
        if ([int]$settings.Schedule -eq 0) { $settings.ScheduledExe = ''; Save-Settings; return }
        if (-not $env:XADED_EXE) { throw (L 'Scheduled checks only work from XadedUnmask.exe.') }
        $action = New-ScheduledTaskAction -Execute $env:XADED_EXE -Argument '--quick'
        $trigger = if ([int]$settings.Schedule -eq 1) { New-ScheduledTaskTrigger -Daily -At '18:00' } else { New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At '18:00' }
        $options = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 3)
        try {
            Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $options -Description 'Runs a Xaded Unmask Quick Check in the background.' -Force -ErrorAction Stop | Out-Null
        } catch {
            $when = if ([int]$settings.Schedule -eq 1) { '/SC DAILY' } else { '/SC WEEKLY /D SUN' }
            $p = Start-Process schtasks.exe -ArgumentList "/Create /TN `"$taskName`" /TR `"\`"$env:XADED_EXE\`" --quick`" $when /ST 18:00 /F" -WindowStyle Hidden -Wait -PassThru
            if ($p.ExitCode -ne 0) { throw $_ }
        }
        $settings.ScheduledExe = $env:XADED_EXE; Save-Settings
    } catch {
        $settings.Schedule = 0; Save-Settings
        if (-not $Quiet) { [void](Show-Message ("$(L "Couldn't set up the scheduled check"): $($_.Exception.Message)")) }
    }
}

Step-Curtain 0.65
# ---------- Pop-ups in the app's own style, shown one at a time ----------
$toastQueue = New-Object Collections.Queue
$toastNow = @{ form = $null; hold = $false }
$toastTiny = New-Font 9.5; $toastBig = New-Font 14 -Bold; $toastLine = New-Font 11.5 -Bold; $toastSmall = New-Font 10.5; $toastBtn = New-Font 10.5 -Bold
function Test-ToastTime { if ($toastNow.hold) { return $false }; $state = 0; try { [void][Xaded.Shell]::SHQueryUserNotificationState([ref]$state) } catch { }; $state -notin 2, 3, 4 }   # not over a full screen game or video
function Show-Toast($spec) {
    $w = 440; $h = if (@($spec.Buttons | Where-Object { $_ }).Count) { 158 } else { 122 }
    $toast = New-Object Windows.Forms.Form -Property @{ FormBorderStyle = 'None'; ShowInTaskbar = $false; TopMost = $true; StartPosition = 'Manual'; ClientSize = "$w,$h"; BackColor = $theme.Night; Opacity = 0 }
    $toast.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($toast, $true, $null)
    $screen = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $home2 = New-Object Drawing.Point(($screen.Right - $w - 18), ($screen.Bottom - $h - 18)); $toast.Location = $home2
    $shape = Get-Rounded 0 0 $w $h 26; $toast.Region = New-Object Drawing.Region($shape); $shape.Dispose()
    $buttons = @(); $bx = 114
    foreach ($b in @($spec.Buttons)) { if ($b) { $bw = [int]$measure.MeasureString([string]$b.Text, $toastBtn).Width + 30; $buttons += @{ id = $b.Id; text = $b.Text; rect = (New-Object Drawing.Rectangle($bx, ($h - 48), $bw, 32)) }; $bx += $bw + 8 } }
    $tone = switch ($spec.Tone) { 'bad' { [Drawing.Color]::FromArgb(255, 95, 135) } 'warn' { [Drawing.Color]::FromArgb(255, 190, 80) } 'ok' { [Drawing.Color]::FromArgb(80, 220, 150) } default { $theme.Accent } }
    $toast.Tag = @{ spec = $spec; buttons = $buttons; born = $clock.Elapsed.TotalSeconds; last = $clock.Elapsed.TotalSeconds; age = 0.0; hover = ''; over = $false; closing = 0.0; home = $home2; tone = $tone; life = $(if ($spec.Life) { $spec.Life } else { 25 }); close = (New-Object Drawing.Rectangle(($w - 40), 8, 30, 30)) }
    $toast.Add_Paint({
        param($sender, $e)
        try {
        $s = $sender.Tag; $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $w = $sender.ClientSize.Width; $h = $sender.ClientSize.Height
        $area = New-Object Drawing.Rectangle(0, 0, $w, $h); $bg = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Night, $theme.Deep, [single]25); $g.FillRectangle($bg, $area); $bg.Dispose()
        $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(70, 255, 255, 255), 1.4); $outline = Get-Rounded 1 1 ($w - 3) ($h - 3) 25; $g.DrawPath($edge, $outline); $edge.Dispose(); $outline.Dispose()
        # picture: her mood when there is one, otherwise an emoji or the app's logo
        $pic = if ($s.spec.Face) { $moodImages[$s.spec.Face] }; $size = 78; $px = 18; $py = 20; $t = $clock.Elapsed.TotalSeconds - $s.born
        if ($pic) {
            if ($s.spec.Face -eq 'clean') { $py -= 4 * [Math]::Abs([Math]::Sin($t * 3)) } elseif ($s.spec.Face -eq 'found') { $py += 1.5 * [Math]::Sin($t * 1.3) }
            $frame2 = Get-Rounded $px $py $size $size 26; $saved = $g.Save(); $g.SetClip($frame2, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'; $side = [Math]::Min($pic.Width, $pic.Height)
            $g.DrawImage($pic, (New-Object Drawing.Rectangle($px, [int]$py, $size, $size)), [int](($pic.Width - $side) / 2), [int](($pic.Height - $side) / 2), $side, $side, [Drawing.GraphicsUnit]::Pixel); $g.Restore($saved)
            $ring = New-Object Drawing.Pen($s.tone, 2.4); $g.DrawPath($ring, $frame2); $ring.Dispose(); $frame2.Dispose()
        } else {
            $tile = Get-Rounded $px $py $size $size 26; $tb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(38, $s.tone)); $g.FillPath($tb, $tile); $tb.Dispose(); $tile.Dispose()
            if ($s.spec.Emoji) { $mid0 = New-Object Drawing.StringFormat; $mid0.Alignment = 'Center'; $mid0.LineAlignment = 'Center'; $g.DrawString((Icon $s.spec.Emoji), $emojiBig, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($px, ($py + 2), $size, $size)), $mid0) }
            else { $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawIcon($icon, (New-Object Drawing.Rectangle(($px + 13), ($py + 13), 52, 52))) }
        }
        $soft = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(165, 255, 255, 255)); $text = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(222, 226, 222, 245)); $ink = New-Object Drawing.SolidBrush($s.tone)
        $trim = New-Object Drawing.StringFormat -Property @{ Trimming = 'EllipsisCharacter'; FormatFlags = 'NoWrap' }; $room = $w - 114 - 20
        $g.FillEllipse($ink, 116, 20, 7, 7); $g.DrawString('Xaded Unmask', $toastTiny, $soft, 126, 14)
        $g.DrawString([string]$s.spec.Title, $toastBig, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(112, 32, $room, 28)), $trim)
        $g.DrawString([string]$s.spec.Line, $toastLine, $text, (New-Object Drawing.RectangleF(113, 59, $room, 22)), $trim)
        if ($s.spec.Sub) { $g.DrawString([string]$s.spec.Sub, $toastSmall, $soft, (New-Object Drawing.RectangleF(113, 81, $room, $(if ($s.buttons.Count) { 22 } else { 36 }))), $(if ($s.buttons.Count) { $trim } else { $null })) }
        # close cross
        $r = $s.close; if ($s.hover -eq 'x') { $cb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(40, 255, 255, 255)); $g.FillEllipse($cb, $r); $cb.Dispose() }
        $cross = New-Object Drawing.Pen([Drawing.Color]::FromArgb($(if ($s.hover -eq 'x') { 255 } else { 130 }), 255, 255, 255), 1.8); $cross.StartCap = 'Round'; $cross.EndCap = 'Round'; $cx = $r.X + 15; $cy = $r.Y + 15
        $g.DrawLine($cross, ($cx - 4), ($cy - 4), ($cx + 4), ($cy + 4)); $g.DrawLine($cross, ($cx + 4), ($cy - 4), ($cx - 4), ($cy + 4)); $cross.Dispose()
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $first = $true
        foreach ($b in $s.buttons) {
            $r = $b.rect; $pill = Get-Rounded $r.X $r.Y $r.Width $r.Height 18; $hot = $s.hover -eq $b.id
            $fill = New-Object Drawing.SolidBrush($(if ($first) { if ($hot) { $theme.Accent2 } else { $theme.Accent } } else { [Drawing.Color]::FromArgb($(if ($hot) { 70 } else { 34 }), 255, 255, 255) })); $g.FillPath($fill, $pill); $fill.Dispose(); $pill.Dispose(); $first = $false
            $g.DrawString($b.text, $toastBtn, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($r.X, $r.Y, $r.Width, $r.Height)), $mid)
        }
        # how long it stays, pauses while the mouse is on it
        $left = [Math]::Max([double]0, 1 - $s.age / $s.life); $g.FillRectangle($ink, 0, [single]($h - 3), [single]($w * $left), 3)
        $soft.Dispose(); $text.Dispose(); $ink.Dispose()
        } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) pop-up: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }
    })
    $toast.Add_MouseMove({ $s = $this.Tag; $s.over = $true; $s.hover = if ($s.close.Contains($_.Location)) { 'x' } else { '' }; foreach ($b in $s.buttons) { if ($b.rect.Contains($_.Location)) { $s.hover = $b.id } }; $this.Cursor = if ($s.hover -or $s.spec.Open) { [Windows.Forms.Cursors]::Hand } else { [Windows.Forms.Cursors]::Default } })
    $toast.Add_MouseLeave({ $this.Tag.over = $false; $this.Tag.hover = '' })
    $toast.Add_MouseClick({
        $s = $this.Tag; if ($s.closing) { return }; $hit = ''
        foreach ($b in $s.buttons) { if ($b.rect.Contains($_.Location)) { $hit = $b.id } }
        if ($s.close.Contains($_.Location)) { $s.closing = $clock.Elapsed.TotalSeconds; return }
        if (-not $hit -and $s.spec.Open) { $hit = 'open' }
        if ($hit -or -not $s.buttons.Count) { $s.closing = $clock.Elapsed.TotalSeconds }
        if ($hit -and $s.spec.OnClick) { & $s.spec.OnClick $hit $s.spec }
    })
    $fade = New-Object Windows.Forms.Timer -Property @{ Interval = 15 }
    $fade.Tag = $toast
    $fade.Add_Tick({
        $box = $this.Tag; $s = $box.Tag; $now = $clock.Elapsed.TotalSeconds; if (-not $s.over) { $s.age += $now - $s.last }; $s.last = $now
        if (-not $s.closing -and $s.age -gt $s.life) { $s.closing = $now }
        $p = if ($s.closing) { 1 - [Math]::Min([double]1, ($now - $s.closing) / 0.25) } else { [Math]::Min([double]1, ($now - $s.born) / 0.35) }
        $ease = 1 - [Math]::Pow(1 - $p, 3); $box.Opacity = $ease; $spot = New-Object Drawing.Point(($s.home.X + [int](46 * (1 - $ease))), $s.home.Y); if ($box.Location -ne $spot) { $box.Location = $spot }
        if ($s.closing -and $p -le 0) { $this.Stop(); $this.Dispose(); $box.Close(); $box.Dispose(); $toastNow.form = $null; Show-NextToast; return }
        $box.Invalidate()
    })
    $toastNow.form = $toast
    [void][Xaded.Console]::ShowWindow($toast.Handle, 4)   # show without stealing focus
    $fade.Start()
    if ($spec.Sound -ne 'none') { Play-Sound $(if ($spec.Sound) { $spec.Sound } else { 'tab' }) }
}
function Show-NextToast { if (-not $toastNow.form -and $toastQueue.Count -and (Test-ToastTime)) { Show-Toast $toastQueue.Dequeue() } }
function Add-Toast($spec) { $toastQueue.Enqueue($spec); Show-NextToast }
function Show-App { if ($form.WindowState -eq 'Minimized') { & $reopen }; $form.Activate() }
# "The check is done" pop-up: happy when nothing was found, sad when something was, and a calm face when it only needs a look
function Send-Notice($title, $line, $text, $face) {
    if (-not $settings.Notify) { return }
    if ($form.WindowState -ne 'Minimized' -and $form.ContainsFocus) { return }
    $tone = @{ clean = 'ok'; found = 'bad'; annoyed = 'warn' }[[string]$face]
    Add-Toast @{ Title = $title; Line = $line; Sub = $text; Face = $face; Tone = $tone; Life = $(if ($face -eq 'found') { 30 } else { 10 }); Open = $true; Sound = 'none'; OnClick = { Show-App }
                 Buttons = $(if ($face -eq 'clean') { @() } else { @(@{ Id = 'open'; Text = 'Show me' }, @{ Id = 'later'; Text = 'Later' }) }) }
}

function Get-Downloads {
    $folder = ''; try { $folder = [Environment]::ExpandEnvironmentVariables([string](Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction Stop).'{374DE290-123F-4565-9164-39C4925E467B}') } catch { }
    foreach ($f in $folder, (Join-Path $env:USERPROFILE 'Downloads'), [Environment]::GetFolderPath('Desktop')) { if ($f -and (Test-Path -LiteralPath $f -PathType Container)) { return $f } }
    $env:TEMP
}
# ---------- Download guard: looks inside new programs and archives as soon as they finish downloading ----------
$downloads = Get-Downloads
$watch = @{ since = Get-Date; seen = @{}; sizes = @{}; ticks = 0; told = @{} }
$guard = @{ queue = (New-Object Collections.Queue); ps = $null; handle = $null; sync = $null; path = '' }
function Start-Guard {
    if ($guard.handle -or $script:scanning -or $script:fileChecking -or -not $guard.queue.Count) { return }
    $path = [string]$guard.queue.Dequeue(); if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $guard.path = $path; $guard.sync = [hashtable]::Synchronized(@{ Queue = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'; Percent = 0.0; Text = ''; Done = $false; Cancel = $false; Failed = @(); FileResult = $null; FileError = $null })
    $self = @($env:XADED_EXE, $env:SELF, (Join-Path $env:LOCALAPPDATA 'XadedChecker')) | Where-Object { $_ }
    $guard.ps = [powershell]::Create(); [void]$guard.ps.AddScript($scannerCode).AddArgument($guard.sync).AddArgument('QuickScan').AddArgument([bool]$isAdmin).AddArgument($self).AddArgument($path).AddArgument((Get-ScanOptions)); $guard.handle = $guard.ps.BeginInvoke()
}
function Update-Guard {
    if (-not $guard.handle -or -not ($guard.sync.Done -or $guard.handle.IsCompleted)) { return }
    try { [void]$guard.ps.EndInvoke($guard.handle) } catch { }; $guard.ps.Dispose(); $guard.handle = $null; $r = $guard.sync.FileResult; $path = $guard.path; Save-Detections $guard.sync.Detections
    $click = { param($id, $spec) if ($id -eq 'lock') { if ($form.WindowState -eq 'Minimized') { & $reopen }; Move-ToQuarantine $spec.Path } elseif ($id -eq 'see') { if ($form.WindowState -eq 'Minimized') { & $reopen }; $form.Activate(); Start-FileCheck $spec.Path } }
    if (-not $r) { Add-Toast @{ Title = 'New download'; Tone = 'warn'; Emoji = 0x1F4E5; Line = [IO.Path]::GetFileName($path); Sub = 'We could not check this one by itself.'; Path = $path; Buttons = @(@{ Id = 'see'; Text = 'Try again' }, @{ Id = 'later'; Text = (L 'Not now') }); OnClick = $click }; return }
    $v = Get-FileVerdict $r; Save-Hooks $r.Hooks $path; Add-FileHistory $r $v.Bad; Update-Badges
    if ($v.Bad) { Play-Sound 'found'; Add-Toast @{ Title = 'Harmful download!'; Face = 'found'; Tone = 'bad'; Sound = 'none'; Line = $r.Name; Sub = $(if ($r.Labels.Count) { "$($r.Labels -join ', '). Do not open it." } else { "$($v.Title) Do not open it." }); Path = $path; Life = 60; Buttons = @(@{ Id = 'lock'; Text = 'Quarantine' }, @{ Id = 'see'; Text = 'Details' }); OnClick = $click } }
    else { Add-Toast @{ Title = $v.Title; Face = $(if ($v.Color[0] -gt 200) { 'annoyed' } else { 'clean' }); Tone = $(if ($v.Color[0] -gt 200) { 'warn' } else { 'ok' }); Line = $r.Name; Sub = "New download checked$(if ($r.Kind -eq 'zip') { ", $($r.Checked) program(s) inside" })"; Path = $path; Life = 9; Buttons = @(@{ Id = 'see'; Text = 'Details' }, @{ Id = 'later'; Text = 'OK' }); OnClick = $click } }
}
$watchTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 1500 }
$watchTimer.Add_Tick({
    Update-UpdateCheck; Update-Guard; Start-Guard; Update-StartGuard; Update-SendReport; Update-Behave; Show-NextToast; $watch.ticks++
    # a trusted file that changes while the app is open
    if (($watch.ticks % 20) -eq 0) {
        foreach ($line in @($settings.TrustInfo)) {
            $p = ([string]$line).Split('|'); if ($p.Count -lt 5 -or $watch.told[$p[0]] -or @($settings.Trusted) -notcontains $p[0] -or -not (Test-Path -LiteralPath $p[0] -PathType Leaf)) { continue }
            try { $i = Get-Item -LiteralPath $p[0] -Force; if ([string]$i.LastWriteTimeUtc.Ticks -eq $p[2] -and [string]$i.Length -eq $p[3]) { continue }; if ((Get-FilePrint $p[0]) -in $p[1], '') { continue } } catch { continue }
            $watch.told[$p[0]] = $true
            Add-Toast @{ Title = 'A trusted file changed'; Tone = 'warn'; Emoji = 0x1F512; Line = [IO.Path]::GetFileName($p[0]); Sub = 'Updates do this. Did you update it?'; Path = $p[0]; Life = 40; Buttons = @(@{ Id = 'see'; Text = 'Check it' }, @{ Id = 'keep'; Text = 'I updated it' })
                         OnClick = { param($id, $spec) if ($id -eq 'see') { if ($form.WindowState -eq 'Minimized') { & $reopen }; $form.Activate(); Start-FileCheck $spec.Path } elseif ($id -eq 'keep') { Add-Audit 'allowed new version' $spec.Path (Get-FilePrint $spec.Path); Save-TrustInfo $spec.Path; $watch.told.Remove($spec.Path) } } }
        }
    }
    if (-not $settings.WatchDownloads -or -not (Test-Path -LiteralPath $downloads)) { return }
    try {
        foreach ($file in (New-Object IO.DirectoryInfo($downloads)).EnumerateFiles()) {
            $when = if ($file.CreationTime -gt $file.LastWriteTime) { $file.CreationTime } else { $file.LastWriteTime }
            if ($when -lt $watch.since) { continue }
            if ($file.Extension -notmatch '^\.(exe|msi|scr|com|bat|cmd|ps1|vbs|js|hta|jar|py|pyw|dll|zip|rar|7z)$') { continue }
            $key = $file.FullName.ToLower()
            if ($watch.seen.ContainsKey($key)) { continue }
            # wait until the file stops growing and nothing is still writing it
            if ($watch.sizes[$key] -ne $file.Length) { $watch.sizes[$key] = $file.Length; continue }
            try { $s = [IO.File]::Open($file.FullName, 'Open', 'Read', 'Read'); $s.Dispose() } catch { continue }
            $watch.seen[$key] = $true; if (-not (Test-Trusted $file.FullName)) { $guard.queue.Enqueue($file.FullName) }
        }
    } catch { }
})

# ---------- Quarantine: lock a file away so it cannot run. Only you can start it, nothing is ever lost, and you can put it back ----------
$nativeCode = @'
using System; using System.IO; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Security.Cryptography;
namespace Xaded {
    // Keeps a quarantined file in a form Windows can not run. The bytes are masked, not encrypted: the folder's permissions do the locking.
    public static class Vault {
        static readonly byte[] Head = Encoding.ASCII.GetBytes("XADEDLOCK2\n");
        static readonly byte[] Mask = { 0xA7, 0x3C, 0x91, 0x5E, 0xD2, 0x48, 0x6B, 0xF5, 0x1D, 0x82, 0xC9, 0x37, 0xE4, 0x59, 0x0F, 0xB6 };
        static string Hex(byte[] b) { StringBuilder s = new StringBuilder(); foreach (byte x in b) s.Append(x.ToString("X2")); return s.ToString(); }
        static string Run(Stream from, Stream to, bool hashInput) {
            using (SHA256 sha = SHA256.Create()) {
                byte[] buf = new byte[1 << 16]; long at = 0; int n;
                while ((n = from.Read(buf, 0, buf.Length)) > 0) {
                    if (hashInput) sha.TransformBlock(buf, 0, n, null, 0);
                    for (int i = 0; i < n; i++) buf[i] ^= Mask[(int)((at + i) & 15)];
                    at += n; if (!hashInput) sha.TransformBlock(buf, 0, n, null, 0); if (to != null) to.Write(buf, 0, n);
                }
                sha.TransformFinalBlock(buf, 0, 0); return Hex(sha.Hash);
            }
        }
        // Both give back the SHA-256 of the real file. Neither ever writes over something that exists.
        public static string Seal(string src, string dst) {
            using (FileStream a = new FileStream(src, FileMode.Open, FileAccess.Read, FileShare.Read)) using (FileStream b = new FileStream(dst, FileMode.CreateNew, FileAccess.Write, FileShare.None)) { b.Write(Head, 0, Head.Length); string h = Run(a, b, true); b.Flush(true); return h; }
        }
        public static string Open(string src, string dst) {
            using (FileStream a = new FileStream(src, FileMode.Open, FileAccess.Read, FileShare.Read)) {
                byte[] h = new byte[Head.Length]; if (a.Read(h, 0, h.Length) != h.Length || Encoding.ASCII.GetString(h) != Encoding.ASCII.GetString(Head)) throw new InvalidDataException("This is not a file from the quarantine.");
                if (dst == null || dst.Length == 0) return Run(a, null, false);
                using (FileStream b = new FileStream(dst, FileMode.CreateNew, FileAccess.Write, FileShare.None)) { string s = Run(a, b, false); b.Flush(true); return s; }
            }
        }
    }
    // Which programs hold a door open into another program. It reads the list Windows keeps. It never reads the other program's memory.
    public static class Doors {
        [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int cls, IntPtr buf, int size, out int need);
        [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(int access, bool inherit, int pid);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
        [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr p, int access, out IntPtr token);
        [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool LookupPrivilegeValue(string sys, string name, out long luid);
        [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Priv { public int Count; public long Luid; public int Attr; }
        [DllImport("advapi32.dll", SetLastError = true)] static extern bool AdjustTokenPrivileges(IntPtr token, bool all, ref Priv p, int len, IntPtr old, IntPtr oldLen);
        public static string Problem = "";
        static bool asked;
        static void Ask() { if (asked) return; asked = true; IntPtr t; if (OpenProcessToken(GetCurrentProcess(), 0x28, out t)) { long id; if (LookupPrivilegeValue(null, "SeDebugPrivilege", out id)) { Priv p = new Priv(); p.Count = 1; p.Luid = id; p.Attr = 2; AdjustTokenPrivileges(t, false, ref p, 0, IntPtr.Zero, IntPtr.Zero); } CloseHandle(t); } }
        // "who|target|rights" for every program that can read, write or start code in one of the targets
        public static string[] Into(int[] targets) {
            Problem = ""; Ask(); List<string> found = new List<string>(); int me = System.Diagnostics.Process.GetCurrentProcess().Id;
            Dictionary<long, int> mine = new Dictionary<long, int>(); foreach (int t in targets) { IntPtr h = OpenProcess(0x1000, false, t); if (h != IntPtr.Zero) mine[h.ToInt64()] = t; }
            if (mine.Count == 0) { Problem = "none of the programs could be opened"; return found.ToArray(); }
            IntPtr buf = IntPtr.Zero; int size = 1 << 22;
            try {
                while (true) { buf = Marshal.AllocHGlobal(size); int need; int st = NtQuerySystemInformation(64, buf, size, out need); if (st == 0) break; Marshal.FreeHGlobal(buf); buf = IntPtr.Zero; if (st != unchecked((int)0xC0000004) || size > (1 << 28)) { Problem = "Windows did not give the list (" + st.ToString("X8") + ")"; return found.ToArray(); } size = Math.Max(size * 2, need + (1 << 20)); }
                int ps = IntPtr.Size, row = ps * 3 + 16; long count = Marshal.ReadIntPtr(buf).ToInt64(); long start = buf.ToInt64() + ps * 2; count = Math.Min(count, (size - ps * 2) / row);
                Dictionary<long, int> objects = new Dictionary<long, int>();
                for (long i = 0; i < count; i++) { IntPtr p = new IntPtr(start + i * row); int t; if (Marshal.ReadIntPtr(p, ps).ToInt64() == me && mine.TryGetValue(Marshal.ReadIntPtr(p, ps * 2).ToInt64(), out t)) { long o = Marshal.ReadIntPtr(p).ToInt64(); if (o != 0) objects[o] = t; } }
                if (objects.Count == 0) { Problem = "Windows hides this list unless the app runs as administrator"; return found.ToArray(); }
                HashSet<string> once = new HashSet<string>();
                for (long i = 0; i < count; i++) { IntPtr p = new IntPtr(start + i * row); int t; if (!objects.TryGetValue(Marshal.ReadIntPtr(p).ToInt64(), out t)) continue; long who = Marshal.ReadIntPtr(p, ps).ToInt64(); if (who == me || who == t) continue; int rights = Marshal.ReadInt32(p, ps * 3); if ((rights & 0x3A) == 0) continue; string s = who + "|" + t + "|" + (rights & 0x3A); if (once.Add(s)) found.Add(s); }
            } catch (Exception e) { Problem = e.Message; } finally { if (buf != IntPtr.Zero) Marshal.FreeHGlobal(buf); foreach (long h in mine.Keys) CloseHandle(new IntPtr(h)); }
            return found.ToArray();
        }
    }
    // Which programs have a file open right now, asked through the Windows Restart Manager
    public static class Holders {
        [StructLayout(LayoutKind.Sequential)] struct Unique { public int Pid; public System.Runtime.InteropServices.ComTypes.FILETIME Start; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Info { public Unique Process; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string App; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string Service; public int Type; public uint Status; public uint Session; [MarshalAs(UnmanagedType.Bool)] public bool Restartable; }
        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmStartSession(out uint handle, int flags, StringBuilder key);
        [DllImport("rstrtmgr.dll")] static extern int RmEndSession(uint handle);
        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmRegisterResources(uint handle, uint files, string[] names, uint apps, IntPtr a, uint services, IntPtr s);
        [DllImport("rstrtmgr.dll")] static extern int RmGetList(uint handle, out uint need, ref uint count, [In, Out] Info[] list, ref uint reasons);
        public static int[] Of(string file) {
            uint h; List<int> r = new List<int>(); if (RmStartSession(out h, 0, new StringBuilder(64)) != 0) return r.ToArray();
            try { if (RmRegisterResources(h, 1, new string[] { file }, 0, IntPtr.Zero, 0, IntPtr.Zero) != 0) return r.ToArray(); uint need, n = 16, why = 0; Info[] list = new Info[16]; int st = RmGetList(h, out need, ref n, list, ref why); if (st == 234) { n = need; list = new Info[n]; st = RmGetList(h, out need, ref n, list, ref why); } if (st == 0) for (int i = 0; i < n; i++) r.Add(list[i].Process.Pid); }
            finally { RmEndSession(h); } return r.ToArray();
        }
    }
}
'@
# Small helpers written in C#. Loaded the first time they are needed, so the app still opens fast.
function Use-Native { if (-not ('Xaded.Vault' -as [type])) { Add-Type -TypeDefinition $nativeCode -ErrorAction Stop } }
$quarantineDir = Join-Path $env:LOCALAPPDATA 'XadedChecker\Quarantine'
$quarantineFile = Join-Path $quarantineDir 'quarantine.json'; $vaultLog = Join-Path $recordDir 'quarantine_log.jsonl'
$quarantine = New-Object Collections.ArrayList
try { if (Test-Path -LiteralPath $quarantineFile) { $savedQ = Get-Content -LiteralPath $quarantineFile -Raw | ConvertFrom-Json; foreach ($q in $savedQ) { if ($q -and $q.Stored) { [void]$quarantine.Add($q) } } } } catch { }
function Save-Quarantine { $script:uiVersion++; [void](New-Item -ItemType Directory -Force -Path $quarantineDir); ConvertTo-Json -InputObject @($quarantine) -Depth 3 | Set-Content -LiteralPath $quarantineFile -Encoding UTF8 -ErrorAction Stop }
$denyRun = { param($path) New-Object Security.AccessControl.FileSystemAccessRule('Everyone', 'ExecuteFile', 'Deny') }
# Only you, administrators and Windows can open the quarantine folder, and nobody can run a file in it
function Protect-Vault {
    [void](New-Item -ItemType Directory -Force -Path $quarantineDir)
    try {
        $acl = New-Object Security.AccessControl.DirectorySecurity; $acl.SetAccessRuleProtection($true, $false); $me = [Security.Principal.WindowsIdentity]::GetCurrent().User
        foreach ($sid in $me, (New-Object Security.Principal.SecurityIdentifier('S-1-5-18')), (New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544'))) { $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow'))) }
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier('S-1-1-0')), 'ExecuteFile', 'ObjectInherit', 'InheritOnly', 'Deny'))); (New-Object IO.DirectoryInfo($quarantineDir)).SetAccessControl($acl); $true
    } catch { $false }
}
# Files Windows needs. These can never be moved, whatever a check says.
function Get-ProtectedReason($path) {
    try { $full = [IO.Path]::GetFullPath([string]$path) } catch { return 'We could not read where this file is.' }
    if ($full.StartsWith('\\')) { return 'This file is on another computer or a network drive.' }
    foreach ($d in @($env:SystemRoot, "$env:ProgramFiles\WindowsApps", "$env:ProgramFiles\Windows Defender", "$env:ProgramFiles\Windows NT", "$env:ProgramFiles\Common Files\microsoft shared", "${env:ProgramFiles(x86)}\Windows Defender", "$env:ProgramData\Microsoft\Windows Defender", "$env:SystemDrive\Recovery", "$env:SystemDrive\Boot", "$env:SystemDrive\EFI")) { if ($d -and $d.Length -gt 4 -and ($full + '\').StartsWith($d.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return "This file is in $d, a folder Windows needs." } }
    if ($full -match '^[A-Za-z]:\\(bootmgr|BOOTNXT|pagefile\.sys|hiberfil\.sys|swapfile\.sys|ntldr|boot\.ini)$') { return 'Windows needs this file to start.' }
    foreach ($own in $env:XADED_EXE, $env:SELF) { if ($own -and $full -ieq $own) { return 'This is Xaded Unmask itself.' } }
    if ($full.StartsWith("$quarantineDir\", [StringComparison]::OrdinalIgnoreCase)) { return 'This file is already locked away.' }
    try { if ((Get-Item -LiteralPath $full -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) { return 'This is only a link to another file.' } } catch { }
    try { $sig = Get-AuthenticodeSignature -LiteralPath $full -ErrorAction Stop; if ($sig.Status -eq 'Valid' -and ($sig.IsOSBinary -or $sig.SignerCertificate.Subject -match 'O=Microsoft (Corporation|Windows)')) { return 'This file is signed by Microsoft and has not been changed.' } } catch { }
    ''
}
function Add-VaultLog($action, $item, $note = '') { Add-Chain $vaultLog ([ordered]@{ When = (Get-Date).ToString('o'); Action = $action; Name = [string]$item.Name; Path = [string]$item.Original; Sha256 = [string]$item.Sha256; Reason = [string]$item.Reason; Verdict = [string]$item.Verdict; Note = [string]$note }) }
# What we said about a file, so the reason stays with it
function Get-KnownReason($path) {
    $r = @($all | Where-Object { $_.Path -and ([string]$_.Path) -ieq $path -and $_.Level -in 'WARNING', 'CHECK' } | Sort-Object { Get-Rank $_ } | Select-Object -First 1)[0]
    if ($r) { return @{ Reason = [string]$r.Type; Verdict = $(if ($r.Verdict) { [string]$r.Verdict } elseif ($r.Level -eq 'WARNING') { 'Malicious' } else { 'Suspicious' }) } }
    $f = if ($script:fileSync) { $script:fileSync.FileResult }; if ($f -and $f.Path -and ([string]$f.Path) -ieq $path) { return @{ Reason = $(if (@($f.Labels).Count) { @($f.Labels) -join ', ' } else { 'You chose to lock it away' }); Verdict = $(if ($f.Verdict) { [string]$f.Verdict } else { 'Unknown' }) } }
    @{ Reason = 'You chose to lock it away'; Verdict = 'Unknown' }
}
# The move itself. The original is only removed after the locked copy was read back and matched, byte for byte.
function Lock-File($path, $reason, $verdict) {
    Use-Native; $i = Get-Item -LiteralPath $path -Force -ErrorAction Stop; $locked = Protect-Vault; $id = [guid]::NewGuid().ToString('N'); $stored = Join-Path $quarantineDir "$id.locked"
    $before = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash; $zone = ''; try { $zone = [string](Get-Content -LiteralPath $path -Stream Zone.Identifier -Raw -ErrorAction Stop) } catch { }
    $item = [pscustomobject]@{ Id = $id; Format = 2; Name = $i.Name; Original = $i.FullName; Stored = $stored; Sha256 = $before; Size = $i.Length; Reason = [string]$reason; Verdict = [string]$verdict; When = (Get-Date).ToString('o'); Written = $i.LastWriteTimeUtc.ToString('o'); Zone = $zone; Guarded = $locked }
    try {
        $sealed = [Xaded.Vault]::Seal($path, $stored); $back = [Xaded.Vault]::Open($stored, ''); if ($sealed -ne $before -or $back -ne $before) { throw 'The locked copy did not match the file, so the file was left where it is.' }
        [void]$quarantine.Insert(0, $item); Save-Quarantine; [IO.File]::Delete($path); if ([IO.File]::Exists($path)) { throw 'Windows did not let us move the file.' }
    } catch { $why = $_.Exception.Message; $quarantine.Remove($item); if ([IO.File]::Exists($path)) { try { [IO.File]::Delete($stored) } catch { }; try { Save-Quarantine } catch { } } else { [void]$quarantine.Insert(0, $item) }; Add-VaultLog 'could not lock' $item $why; throw $why }
    Add-VaultLog 'locked away' $item $(if (-not $locked) { 'the folder permissions could not be set' }); $item
}
function Move-ToQuarantine($path) {
    if (-not $path -or $path -eq 'PAST' -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { [void](Show-Message ((L 'That file is no longer there. It was probably removed already.'))); return }
    $stop = Get-ProtectedReason $path; if ($stop) { [void](Show-Message "This file was left alone. $stop`n`nMoving it could break Windows or this app." 'Not moved'); return }
    $about = Get-KnownReason $path
    $answer = Show-FancyDialog (L 'Quarantine') (L 'Lock this file away?') "$([IO.Path]::GetFileName($path))`n$(L 'It moves to a locked XADED folder and is renamed so it cannot run. Nothing is deleted. Put it back any time from Settings.')" @(
        @{ Text = (L 'QUARANTINE'); Note = (L 'Lock it away'); Result = 'Yes'; From = @(255,95,150); To = @(190,40,110) },
        @{ Text = (L 'CANCEL'); Note = (L 'Leave it'); Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form 40
    if ($answer -ne 'Yes') { return }
    try {
        [void](Lock-File $path $about.Reason $about.Verdict)
        foreach ($r in @($all)) { if ($r.Path -and ([string]$r.Path) -ieq $path) { $all.Remove($r) } }
        Show-Filter $view.filter; $script:tally = Get-Tally; if ($tool.id -eq 'vault') { $tool.rows = @(Get-VaultRows) }
        Say "$(L 'Locked away'): $([IO.Path]::GetFileName($path)). You can put it back in Tools > Quarantine."
        Play-Sound 'clean'; Unlock-Badge 'locked'
    } catch { [void](Show-Message ("$(L "Couldn't move it"): $($_.Exception.Message)`n`n$(L 'If it is running, close it first. Files in Program Files need the app running as administrator.')")) }
}
# Puts one file back. It has to be exactly the file that was locked away, and it never replaces another file.
function Unlock-File($item) {
    Use-Native; $stored = [IO.Path]::GetFullPath([string]$item.Stored); if (-not $stored.StartsWith([IO.Path]::GetFullPath($quarantineDir) + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'The quarantine list was changed by something else, so nothing was put back.' }
    if (-not [IO.File]::Exists($stored)) { throw 'The locked file is missing.' }
    $target = [string]$item.Original; $folder = Split-Path $target -Parent; $moved = ''
    if ((Get-ProtectedReason $target) -match 'folder Windows needs|Windows needs this file|another computer') { $folder = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Put back by Xaded Unmask'; $target = Join-Path $folder $item.Name; $moved = 'We never write into Windows folders, so it is on your Desktop.' }
    [void](New-Item -ItemType Directory -Force -Path $folder); $n = 0; $base = $target; while (Test-Path -LiteralPath $target) { $n++; $target = Join-Path $folder ('{0} (put back{1}){2}' -f [IO.Path]::GetFileNameWithoutExtension($base), $(if ($n -gt 1) { " $n" }), [IO.Path]::GetExtension($base)) }
    if ([int]$item.Format -ge 2) {
        $temp = "$target.xaded-part"; if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
        try { $hash = [Xaded.Vault]::Open($stored, $temp); if ($hash -ne $item.Sha256) { Add-VaultLog 'not put back' $item 'the locked file was changed'; throw 'The locked file is not the same anymore. Something changed it, so it was not put back. It is still in quarantine.' }; [IO.File]::Move($temp, $target) } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
        try { [IO.File]::SetLastWriteTimeUtc($target, [DateTime]::Parse($item.Written, $null, 'RoundtripKind')); if ($item.Zone) { Set-Content -LiteralPath $target -Stream Zone.Identifier -Value $item.Zone -ErrorAction Stop } } catch { }
        try { [IO.File]::Delete($stored) } catch { }
    } else {   # locked by an older version, before fingerprints were kept
        try { $acl = Get-Acl -LiteralPath $stored; [void]$acl.RemoveAccessRule((& $denyRun $stored)); Set-Acl -LiteralPath $stored -AclObject $acl } catch { }; Move-Item -LiteralPath $stored -Destination $target -ErrorAction Stop
    }
    $quarantine.Remove($item); Save-Quarantine; Add-VaultLog 'put back' $item $target; @{ Path = $target; Note = $moved }
}
function Restore-FromQuarantine($index) {
    if ($index -ge $quarantine.Count) { return }; $item = $quarantine[$index]; $name = if ($item.Name) { $item.Name } else { [IO.Path]::GetFileName([string]$item.Original) }
    $bad = $item.Verdict -eq 'Malicious'; $lines = @("Why it was locked: $(if ($item.Reason) { $item.Reason } else { 'not saved' })", "Locked on: $(([DateTime]$item.When).ToString('MMMM d, yyyy h:mm tt'))", "It goes back to: $($item.Original)", $(if ([int]$item.Format -ge 2) { 'We check that it is exactly the same file first' } else { 'An older version locked it, so we cannot check if it changed' }))
    $answer = Show-FancyDialog 'Put it back' $(if ($bad) { 'This file was marked Malicious' } else { 'Put this file back?' }) $(if ($bad) { "$name had proof of malware in it. If you put it back and open it, it can steal your accounts or damage your PC. Only do this if you are sure we were wrong." } else { "$name will be able to run again." }) @(
        @{ Text = $(if ($bad) { 'KEEP IT LOCKED' } else { 'CANCEL' }); Note = 'Safest'; Result = 'No'; From = @(0,190,240); To = @(124,77,255); Safe = $true }, @{ Text = $(if ($bad) { 'PUT BACK ANYWAY' } else { 'PUT BACK' }); Note = 'It can run again'; Result = 'Yes'; From = @(255,95,150); To = @(190,40,110) }) $form 0 $(if ($bad) { @(255,110,140) }) @(,@('About this file', @(130,200,255), $lines))
    if ($answer -ne 'Yes') { return }
    if ($bad -and (Show-Message "Last question: do you really want $name back? It was marked Malicious ($($item.Reason))." -Question) -ne 'Yes') { return }
    try { $done = Unlock-File $item; Say "$(L 'Put back'): $($done.Path). $($done.Note)"; if ($tool.id -eq 'vault') { $tool.rows = @(Get-VaultRows); $script:uiVersion++ } } catch { [void](Show-Message ("$(L "Couldn't put it back"): $($_.Exception.Message)")) }
}
function Get-VaultRows {
    $k = 0; foreach ($q in @($quarantine)) {
        $name = if ($q.Name) { $q.Name } else { [IO.Path]::GetFileName([string]$q.Original) }
        New-ToolRow $(if ($q.Verdict -eq 'Malicious') { 'bad' } else { 'warn' }) "$name$(if ($q.Verdict) { ", $($q.Verdict)" })" "Locked $(([DateTime]$q.When).ToString('MMM d, yyyy h:mm tt')). Why: $(if ($q.Reason) { $q.Reason } else { 'not saved' }). It was at: $($q.Original)$(if ($q.Sha256) { " SHA-256: $($q.Sha256)" })" 'vault' 'Put back' "$k"; $k++ }
    if (-not $quarantine.Count) { New-ToolRow 'ok' 'Nothing is locked away' 'When you quarantine a file it shows up here, with the reason and a button to put it back. We never lock a file away by ourselves.' }
    $log = Test-Chain $vaultLog; if ($log.Count) { New-ToolRow $(if ($log.Ok) { 'info' } else { 'warn' }) "Quarantine log: $($log.Count) line$(if ($log.Count -ne 1) { 's' })" $(if ($log.Ok) { 'Every file that was locked away or put back, with its fingerprint. Nobody edited the log.' } else { 'Lines in this log were changed or removed by something else.' }) 'open' 'Open log' $vaultLog }
}

# ---------- VirusTotal: open a second opinion using only the file's fingerprint ----------
function Open-VirusTotal($path) {
    if ($settings.Offline) { [void](Show-Message 'Offline mode is on, so nothing is opened online. You can change this in Settings.'); return }
    if (-not $path -or $path -eq 'PAST' -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { [void](Show-Message ((L 'That file is no longer there. It was probably removed already.'))); return }
    try {
        Say (L 'Taking the file''s fingerprint...')
        $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLower()
        Start-Process "https://www.virustotal.com/gui/file/$hash"
        Say (L 'Opened VirusTotal. Only the fingerprint was used, the file was not uploaded. If VirusTotal has never seen it, the page will say so.')
    } catch { [void](Show-Message ("$(L "Couldn't read the file"): $($_.Exception.Message)")) }
}

# ---------- Badges ----------
$badgeList = [ordered]@{
    first = @((L 'First check'), (L 'Finish your first PC check'), 0x1F3C1); clean3 = @((L 'Squeaky clean'), (L '3 clean checks in a row'), 0x2728)
    week = @((L 'Clean all week'), (L 'Clean checks on 7 days in a row'), 0x1F525); deep = @((L 'Deep diver'), (L 'Finish a Full Check'), 0x1F30A)
    guard = @((L 'Download guard'), (L 'Check 10 files'), 0x1F6E1); caught = @((L 'Caught one'), (L 'A check found something'), 0x1F3AF)
    locked = @((L 'Locked away'), (L 'Quarantine a file'), 0x1F512); spring = @((L 'Spring cleaning'), (L 'Turn off a startup app'), 0x1F9F9)
    share = @((L 'Show off'), (L 'Save a result card'), 0x1F4F8); owl = @((L 'Night owl'), (L 'Run a check after midnight'), 0x1F989)
    secret = @((L 'Secret keeper'), (L 'Find the secret theme'), 0x1F92B)
}
function Unlock-Badge($id, [switch]$Quiet) {
    if (-not $badgeList.Contains($id) -or @($settings.Badges) -contains $id) { return }
    $settings.Badges = @(@($settings.Badges) + $id | Where-Object { $_ }); Save-Settings
    if ($Quiet) { return }
    $b = $badgeList[$id]; Add-XP 25
    Add-Toast @{ Title = (L 'Badge unlocked!'); Line = (L $b[0]); Sub = (L $b[1]); Emoji = $b[2]; Life = 6; Sound = 'arrive' }
}
function Update-Badges([switch]$Quiet) {
    $pc = @($history | Where-Object { ([string]$_.Kind) -notlike 'File:*' -and -not $_.Stopped })
    if ($pc.Count) { Unlock-Badge 'first' -Quiet:$Quiet }
    if ($script:streak -ge 3) { Unlock-Badge 'clean3' -Quiet:$Quiet }
    if (@($history | Where-Object { ([string]$_.Kind) -like 'File:*' }).Count -ge 10) { Unlock-Badge 'guard' -Quiet:$Quiet }
    if (@($pc | Where-Object { -not $_.Clean }).Count) { Unlock-Badge 'caught' -Quiet:$Quiet }
    # 7 days in a row with a clean check, inside the current clean streak
    $days = New-Object 'Collections.Generic.List[datetime]'
    foreach ($h in $pc) { if (-not $h.Clean) { break }; $d = (Get-HistoryTime $h).Date; if (-not $days.Contains($d)) { $days.Add($d) } }
    $run = 1; for ($i = 1; $i -lt $days.Count; $i++) { if (($days[$i - 1] - $days[$i]).TotalDays -eq 1) { $run++; if ($run -ge 7) { Unlock-Badge 'week' -Quiet:$Quiet; break } } else { $run = 1 } }
    if ($settings.SecretUnlocked) { Unlock-Badge 'secret' -Quiet:$Quiet }
}

# ---------- Update checker: reads a tiny version file you host (line 1: version, line 2: download link) ----------
$appVersion = '1.4.2'
$reportUrl = 'https://xaded-reports.unmasked.workers.dev'   # your own report relay, see relay/README.md. Never put a Discord webhook in the app itself.
# ---------- Updates ----------
# The app reads latest.json on your own website and nothing else. It always asks first, only takes a newer build,
# and only uses a file that matches the size and SHA-256 written there. The old version stays until the new one has started.
$siteUrl = 'https://xaded5.github.io/xaded-unmask/'   # your website, with a slash at the end, like https://you.github.io/xaded-unmask/ . While it is empty, updates are off.
$appBuild = 202612250036   # build.ps1 fills this in, so every build knows if another one is newer
$siteOk = $siteUrl -match '^https://[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/([A-Za-z0-9._~-]+/)*$'
$officialUrl = if ($siteOk) { $siteUrl } else { '' }
$update = @{ ps = $null; handle = $null; newest = ''; info = $null; next = [DateTime]::MinValue; asked = $false; job = $null; jobHandle = $null; sync = $null; shown = -1; manual = $false }
function Read-UpdateInfo([string]$text) {
    if (-not $text -or $text.Length -gt 20000) { return $null }
    try { $j = $text | ConvertFrom-Json } catch { return $null }
    if (-not $j -or [string]$j.version -notmatch '^\d{1,4}(\.\d{1,4}){1,3}$' -or [string]$j.build -notmatch '^\d{8,14}$' -or [string]$j.sha256 -notmatch '^[0-9a-fA-F]{64}$' -or [string]$j.size -notmatch '^\d{6,9}$') { return $null }
    if ([long]$j.build -le [long]$appBuild) { return $null }
    $notes = @(@($j.notes) | Where-Object { $_ } | Select-Object -First 5 | ForEach-Object { $n = ([string]$_) -replace '[^\x20-\x7E]', ''; if ($n.Length -gt 140) { $n.Substring(0, 140) } else { $n } })
    @{ Version = [string]$j.version; Build = [string]$j.build; Sha = ([string]$j.sha256).ToUpper(); Size = [long][string]$j.size; Notes = $notes }
}
function Start-UpdateCheck([switch]$Manual) {
    if (-not $siteOk -or $settings.Offline -or $update.handle -or $update.jobHandle -or (-not $settings.CheckUpdates -and -not $Manual)) { return }
    $update.manual = [bool]$Manual; $update.next = (Get-Date).AddHours(6); $update.ps = [powershell]::Create()
    [void]$update.ps.AddScript({
        param($url)
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch { }
        try { $c = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10 -MaximumRedirection 0 -ErrorAction Stop).Content; if ($c -is [byte[]]) { [Text.Encoding]::UTF8.GetString($c) } else { [string]$c } } catch { 'failed' }
    }).AddArgument("${siteUrl}latest.json?t=$([DateTime]::UtcNow.ToString('yyyyMMddHHmm'))")
    $update.handle = $update.ps.BeginInvoke()
}
function Update-UpdateCheck {
    if ($update.jobHandle) { Update-Download; return }
    if (-not $update.handle) { if ($update.next -ne [DateTime]::MinValue -and (Get-Date) -gt $update.next) { Start-UpdateCheck }; if ($update.info -and -not $update.asked) { Show-UpdateOffer }; return }
    if (-not $update.handle.IsCompleted) { return }
    $text = ''; try { $text = [string](@($update.ps.EndInvoke($update.handle)) -join "`n") } catch { }; $update.ps.Dispose(); $update.handle = $null
    $new = Read-UpdateInfo $text; $manual = $update.manual; $update.manual = $false
    if (-not $new) { if ($manual) { Say $(if ($text -eq 'failed' -or -not $text) { 'We could not reach the website. Check your internet and try again.' } else { "You have the newest version, V$appVersion." }) }; return }
    if (-not $update.info -or $update.info.Build -ne $new.Build) { $update.asked = $settings.UpdateLater -eq "$($new.Build)|$((Get-Date).ToString('yyyy-MM-dd'))" }
    if ($manual) { $update.asked = $false }
    $update.info = $new; $update.newest = $new.Version; $script:uiVersion++
}
# Asks once a day at most, and never during a check, a full screen game or while another window of ours is open
function Show-UpdateOffer([switch]$Now) {
    $new = $update.info; if (-not $new) { return }
    if (-not $Now -and ($script:scanning -or $script:fileChecking -or $tour.on -or -not $form.Visible -or $form.WindowState -eq 'Minimized' -or -not $form.CanFocus -or -not (Test-ToastTime))) { return }
    $update.asked = $true
    if ($script:scanning -or $script:fileChecking) { [void](Show-Message 'Please wait for the current check to finish first.'); return }
    $groups = @(if ($new.Notes.Count) { ,@("What's new", @(130,200,255), $new.Notes) })
    $answer = Show-FancyDialog 'Xaded Unmask' 'A new version is ready' "V$($new.Version), $('{0:N1}' -f ($new.Size / 1MB)) MB. The app downloads it, checks it and restarts." @(
        @{ Text = 'UPDATE NOW'; Note = 'Takes a moment'; Result = 'Yes'; From = @(0,190,240); To = @(124,77,255) },
        @{ Text = 'LATER'; Note = 'Ask me tomorrow'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form 0 $null $groups
    if ($answer -ne 'Yes') { $settings.UpdateLater = "$($new.Build)|$((Get-Date).ToString('yyyy-MM-dd'))"; Save-Settings; return }
    if (-not $env:XADED_EXE -or -not (Test-Path -LiteralPath $env:XADED_EXE -PathType Leaf)) { try { Start-Process $officialUrl } catch { }; return }
    Start-Download $new
}
# UPDATE JOB BEGIN
$jobUpdate = @'
param($sync, $url, $size, $sha, $file)
$ErrorActionPreference = 'Stop'; $in = $null; $out = $null; $resp = $null
try {
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch { }
    try { $out = New-Object IO.FileStream($file, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None) } catch { throw 'We could not write next to the app. Move it to a normal folder, like Desktop, and try again.' }
    $req = [Net.HttpWebRequest][Net.WebRequest]::Create($url); $req.AllowAutoRedirect = $false; $req.Timeout = 20000; $req.ReadWriteTimeout = 30000; $req.UserAgent = 'XadedUnmask'
    try { $resp = $req.GetResponse() } catch { throw 'We could not reach the website. Try again later.' }
    if ([int]$resp.StatusCode -ne 200) { throw 'We could not reach the website. Try again later.' }
    $in = $resp.GetResponseStream(); $buf = New-Object byte[] 65536; $got = [long]0
    while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) { $got += $n; if ($got -gt $size) { throw 'The download was not the file we expected, so it was thrown away.' }; $out.Write($buf, 0, $n); $sync.Got = $got }
    $out.Dispose(); $out = $null
    if ($got -ne $size) { throw 'The download stopped too early. Try again.' }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $sha) { throw 'The download did not match its fingerprint, so it was thrown away. If the update just came out, try again in a few minutes.' }
    $sync.State = 'ready'
} catch { $sync.Error = [string]$_.Exception.Message; if ($out) { $out.Dispose(); $out = $null }; try { [IO.File]::Delete($file) } catch { }; $sync.State = 'failed' }
finally { foreach ($x in $in, $out, $resp) { if ($x) { try { $x.Dispose() } catch { } } } }
'@
# Puts the new file in place of the old one and starts it. Anything that goes wrong puts the old one back.
function Switch-Version($target, $sha, $start) {
    $new = "$target.new"; $old = "$target.old"; $moved = $false; $hold = $null
    try {
        if ([IO.File]::Exists($old)) { [IO.File]::Delete($old) }
        [IO.File]::Move($target, $old); $moved = $true; [IO.File]::Move($new, $target)
        # nobody can change the file between this last look and the start
        $hold = New-Object IO.FileStream($target, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        $h = [Security.Cryptography.SHA256]::Create(); try { $now = [BitConverter]::ToString($h.ComputeHash($hold)).Replace('-', '') } finally { $h.Dispose() }
        if ($now -ne $sha) { throw 'The new file was changed by something else on this PC, so we did not start it.' }
        & $start $target; $hold.Dispose(); ''
    } catch {
        $why = [string]$_.Exception.Message; if ($hold) { $hold.Dispose() }
        if ($moved) { try { if ([IO.File]::Exists($target)) { [IO.File]::Delete($target) }; [IO.File]::Move($old, $target) } catch { $why += " Your old version is saved as $old." } }
        try { [IO.File]::Delete($new) } catch { }; $why
    }
}
# UPDATE JOB END
function Start-Download($new) {
    $update.sync = [hashtable]::Synchronized(@{ Got = [long]0; State = 'busy'; Error = '' }); $update.shown = -1; $update.job = [powershell]::Create()
    [void]$update.job.AddScript($jobUpdate).AddArgument($update.sync).AddArgument("${siteUrl}XadedUnmask.exe?b=$($new.Build)").AddArgument($new.Size).AddArgument($new.Sha).AddArgument("$($env:XADED_EXE).new")
    $update.jobHandle = $update.job.BeginInvoke(); Say 'Downloading the update...'; $script:uiVersion++
}
function Update-Download {
    if ($update.sync.State -eq 'busy') { $p = [int](100 * $update.sync.Got / [Math]::Max(1, $update.info.Size)); if ($p -ne $update.shown) { $update.shown = $p; $script:uiVersion++; Say "Downloading the update... $p%" }; return }
    if ($update.sync.State -eq 'ready' -and ($script:scanning -or $script:fileChecking -or -not $form.CanFocus)) { return }   # finish what you were doing first
    try { [void]$update.job.EndInvoke($update.jobHandle) } catch { }; $update.job.Dispose(); $update.jobHandle = $null; $script:uiVersion++; $why = [string]$update.sync.Error
    if ($update.sync.State -eq 'ready') {
        Save-Settings; $why = Switch-Version $env:XADED_EXE $update.info.Sha { param($exe) Start-Process -FilePath $exe -ArgumentList "--updated $PID" -ErrorAction Stop }
        if (-not $why) { $script:forceClose = $true; $form.Close(); return }
    }
    Say 'The update did not finish.'; [void](Show-Message "The update did not finish, so you still have the version you had.`n`n$why")
}

# ---------- Shareable result card ----------
$cardLogoFile = Join-Path $here 'card_logo.png'
function Save-ShareCard {
    if (-not $script:mood) { [void](Show-Message ((L 'Run a check first, then share your result.'))); return }
    $w = 1200; $h = 630
    $bmp = New-Object Drawing.Bitmap($w, $h)
    $g = [Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'
    $area = New-Object Drawing.Rectangle(0, 0, $w, $h)
    $bg = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Night, $theme.Deep, [single]35); $g.FillRectangle($bg, $area); $bg.Dispose()
    $glowPath2 = New-Object Drawing.Drawing2D.GraphicsPath; $glowPath2.AddEllipse(-100, -60, 700, 700)
    $glow2 = New-Object Drawing.Drawing2D.PathGradientBrush($glowPath2); $glow2.CenterColor = [Drawing.Color]::FromArgb(110, $theme.Accent); $glow2.SurroundColors = [Drawing.Color[]]@([Drawing.Color]::FromArgb(0, $theme.Accent))
    $g.FillPath($glow2, $glowPath2); $glow2.Dispose(); $glowPath2.Dispose()
    Draw-Snow $g $w $h $snowWhite 0
    $clean = $script:mood -eq 'clean'
    $minor = $script:mood -eq 'minor'; $pic = $moodImages[$(if ($minor) { 'clean' } else { $script:mood })]
    $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse(80, 135, 360, 360)
    if ($pic) { $saved = $g.Save(); $g.SetClip($circle); $side = [Math]::Min($pic.Width, $pic.Height); $g.DrawImage($pic, (New-Object Drawing.Rectangle(80, 135, 360, 360)), [int](($pic.Width - $side) / 2), [int](($pic.Height - $side) / 2), $side, $side, [Drawing.GraphicsUnit]::Pixel); $g.Restore($saved) }
    $tone = if ($clean -or $minor) { [Drawing.Color]::FromArgb(60, 215, 140) } else { [Drawing.Color]::FromArgb(255, 90, 120) }
    $ring = New-Object Drawing.Pen($tone, 10); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
    # badge on the picture: a tick or an exclamation mark
    $toneBrush = New-Object Drawing.SolidBrush($tone); $g.FillEllipse($toneBrush, 352, 400, 92, 92)
    $markPen = New-Object Drawing.Pen([Drawing.Color]::White, 11); $markPen.StartCap = 'Round'; $markPen.EndCap = 'Round'; $markPen.LineJoin = 'Round'
    if ($clean -or $minor) { $g.DrawLines($markPen, [Drawing.PointF[]]@([Drawing.PointF]::new(375, 447), [Drawing.PointF]::new(393, 465), [Drawing.PointF]::new(422, 428))) }
    else { $g.DrawLine($markPen, 398, 420, 398, 452); $g.FillEllipse([Drawing.Brushes]::White, 392, 462, 12, 12) }
    $markPen.Dispose()
    $titleFont = New-Object Drawing.Font($roundBold, 58, [Drawing.GraphicsUnit]::Pixel)
    $subFont = New-Object Drawing.Font($round, 30, [Drawing.GraphicsUnit]::Pixel)
    $smallFont = New-Object Drawing.Font($round, 24, [Drawing.GraphicsUnit]::Pixel)
    $headline = if ($clean) { L 'My PC is clean!' } elseif ($minor) { 'No harmful programs found!' } else { L 'Xaded Unmask caught something on my PC' }
    $g.DrawString($headline, $titleFont, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(500, 140, 640, 150)))
    $toneBrush.Dispose()
    $glowInk = New-Object Drawing.SolidBrush($theme.Glow); $softInk = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(215, 208, 240))
    $g.DrawString("$($script:checkName)  |  $((Get-Date).ToString('MMMM d, yyyy'))", $subFont, $glowInk, 502, 300)
    $y = 350
    if ($script:tally) {
        $parts = @($script:tally.Keys | ForEach-Object { "$($script:tally[$_]) $((L $_).ToLower())" })
        $g.DrawString(($parts -join '  |  '), $smallFont, $softInk, (New-Object Drawing.RectangleF(502, $y, 640, 70))); $y += 80
    }
    if ($script:streak -gt 1) { $g.DrawString("$($script:streak) $(L 'clean checks in a row')", $subFont, [Drawing.Brushes]::White, 502, $y) }
    $bar = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(70, 0, 0, 0)); $g.FillRectangle($bar, 0, 550, $w, 80); $bar.Dispose()
    if (Test-Path -LiteralPath $cardLogoFile) { $logo = [Drawing.Image]::FromFile($cardLogoFile); $g.DrawImage($logo, 30, 556, 68, 68); $logo.Dispose() }
    $g.DrawString('Xaded Unmask', (New-Object Drawing.Font($roundBold, 32, [Drawing.GraphicsUnit]::Pixel)), [Drawing.Brushes]::White, 112, 568)
    $right = New-Object Drawing.StringFormat; $right.Alignment = 'Far'
    $g.DrawString("$(L 'made by') xadedd  |  Discord: xaded59", $smallFont, $softInk, (New-Object Drawing.RectangleF(500, 576, 670, 40)), $right)
    $g.Dispose(); $glowInk.Dispose(); $softInk.Dispose()
    $folder = Get-Downloads
    $file = Join-Path $folder "Xaded Unmask result $((Get-Date).ToString('yyyy-MM-dd HHmm')).png"
    try {
        $bmp.Save($file, [Drawing.Imaging.ImageFormat]::Png)
        try { [Windows.Forms.Clipboard]::SetImage($bmp) } catch { }
        Start-Process explorer.exe "/select,`"$file`""
        Say (L 'Saved your result card to Downloads and copied it. You can paste it straight into Discord.')
        Unlock-Badge 'share'
    } catch { [void](Show-Message ("$(L "Couldn't save it"): $($_.Exception.Message)")) }
    $bmp.Dispose()
}

# ---------- Character looking around while a check runs ----------
function Draw-Searching($g, $cx, $cy, $r) {
    $a = $snow.t * 1.5
    $mx = $cx + ($r + 6) * [Math]::Cos($a); $my = $cy + ($r * 0.55) * [Math]::Sin($a) + 10
    $lens = New-Object Drawing.Pen($theme.Accent, 4); $handle = New-Object Drawing.Pen($theme.Accent2, 6); $handle.StartCap = 'Round'; $handle.EndCap = 'Round'
    $glass = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(90, 200, 235, 255))
    $g.FillEllipse($glass, [single]($mx - 14), [single]($my - 14), 28, 28)
    $g.DrawEllipse($lens, [single]($mx - 14), [single]($my - 14), 28, 28)
    $g.DrawLine($handle, [single]($mx + 10), [single]($my + 10), [single]($mx + 24), [single]($my + 24))
    $lens.Dispose(); $handle.Dispose(); $glass.Dispose()
}

# ---------- Mini mode: a small always-on-top widget ----------
$mini = New-Object Windows.Forms.Form -Property @{ FormBorderStyle = 'None'; ShowInTaskbar = $false; TopMost = $true; StartPosition = 'Manual'; ClientSize = '230,312'; BackColor = $theme.Night; Text = 'Xaded Unmask' }
$mini.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($mini, $true, $null)
$miniUi = @{ hover = ''; rects = @{}; drag = $null; title = (New-Font 12.5 -Bold); small = (New-Font 10.5); btn = (New-Font 11 -Bold) }
$miniTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 15 }
$miniTimer.Add_Tick({ $snow.t = Get-AnimTime; $prog.shown += ($prog.value - $prog.shown) * 0.12; $mini.Invalidate() })
$mini.Add_Paint({
    param($sender, $e)
    try {
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
        $area = New-Object Drawing.Rectangle(0, 0, 230, 312)
        $bg = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Night, $theme.Deep, [single]90); $g.FillRectangle($bg, $area); $bg.Dispose()
        Draw-Snow $g 230 312 $snowWhite 0
        $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(150, $theme.Glow), 2); $outline = Get-Rounded 1 1 227 309 30; $g.DrawPath($edge, $outline); $edge.Dispose(); $outline.Dispose()
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
        $sway = if ($script:scanning) { 8 * [Math]::Sin($snow.t * 1.6) } else { 0 }
        if (-not $script:scanning -and $script:mood -and $moodImages[$script:mood]) { Draw-Mood $g 115 44 100 }
        elseif ($gif) {
            $now = Get-GifFrame $snow.t
            $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single](65 + $sway), 44, 100, 100)
            $saved = $g.Save(); $g.SetClip($circle); $g.InterpolationMode = 'Bilinear'; $g.DrawImage($now, [single](65 + $sway), 44, 100, 100); $g.Restore($saved)
            $ring = New-Object Drawing.Pen($theme.Glow, 3); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
            Draw-Outfit $g (115 + $sway) 44 100
        }
        if ($script:scanning) { Draw-Searching $g (115 + $sway) 92 50 }
        $status = if ($script:scanning) { "$(L 'Checking...') $([int][Math]::Round($prog.shown))%" } elseif ($script:mood -eq 'clean') { L 'All clear!' } elseif ($script:mood -eq 'found') { L 'Found something' } elseif ($script:mood -eq 'minor') { if ($script:ranBefore) { 'See Warnings' } else { 'Looking good' } } else { L 'Ready when you are!' }
        $g.DrawString($status, $miniUi.title, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF(0, 150, 230, 28)), $mid)
        if ($script:scanning) {
            $track = Get-Rounded 25 182 180 8 8; $trackFill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(40, 255, 255, 255)); $g.FillPath($trackFill, $track); $trackFill.Dispose(); $track.Dispose()
            $done = Get-Rounded 25 182 ([Math]::Max(8, 180 * $prog.shown / 100)) 8 8; $doneFill = New-Object Drawing.SolidBrush($theme.Accent2); $g.FillPath($doneFill, $done); $doneFill.Dispose(); $done.Dispose()
        } elseif ($script:streak -gt 0) {
            $g.DrawString("$($script:streak) $(L 'clean checks in a row')", $miniUi.small, (New-Object Drawing.SolidBrush($theme.Glow)), (New-Object Drawing.RectangleF(0, 176, 230, 22)), $mid)
        }
        $miniUi.rects = @{ main = (New-Object Drawing.Rectangle(25, 206, 180, 40)); open = (New-Object Drawing.Rectangle(25, 254, 180, 36)) }
        $mainText = if ($script:scanning) { L 'Stop' } else { L 'Quick Check' }
        foreach ($b in @(@('main', $mainText), @('open', (L 'Open full app')))) {
            $r = $miniUi.rects[$b[0]]; $pill = Get-Rounded $r.X $r.Y $r.Width $r.Height $r.Height
            $fill = if ($b[0] -eq 'main') { New-Object Drawing.Drawing2D.LinearGradientBrush($r, $(if ($miniUi.hover -eq 'main') { $theme.Accent } else { $theme.Accent2 }), $theme.Accent, [single]0) } else { New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($miniUi.hover -eq 'open') { 70 } else { 35 }), 255, 255, 255)) }
            $g.FillPath($fill, $pill); $fill.Dispose(); $pill.Dispose()
            $g.DrawString($b[1], $miniUi.btn, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($r.X, $r.Y, $r.Width, $r.Height)), $mid)
        }
    } catch { }
})
$mini.Add_MouseDown({ if ($_.Button -eq 'Left') { $miniUi.drag = $_.Location } })
$mini.Add_MouseUp({ $miniUi.drag = $null })
$mini.Add_MouseMove({
    if ($miniUi.drag -and $_.Button -eq 'Left') { $mini.Location = New-Object Drawing.Point(($mini.Left + $_.X - $miniUi.drag.X), ($mini.Top + $_.Y - $miniUi.drag.Y)); return }
    $miniUi.hover = ''; foreach ($k in @($miniUi.rects.Keys)) { if ($miniUi.rects[$k].Contains($_.Location)) { $miniUi.hover = $k } }
})
$mini.Add_MouseClick({
    if ($miniUi.rects.main -and $miniUi.rects.main.Contains($_.Location)) { Play-Sound 'tab'; if ($script:scanning) { Stop-Check } else { $view.checkType = 'QuickScan'; Start-Check 'QuickScan' } }
    elseif ($miniUi.rects.open -and $miniUi.rects.open.Contains($_.Location)) { Play-Sound 'tab'; Close-Mini }
})
function Open-Mini {
    $screen = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    if (-not $mini.Region) { $mini.Region = New-Object Drawing.Region((Get-Rounded 0 0 230 312 30)); $mini.Location = New-Object Drawing.Point(($screen.Right - 250), ($screen.Bottom - 332)) }
    $script:skipBalloon = $true; $form.WindowState = 'Minimized'
    $mini.Show(); $miniTimer.Start()
}
function Close-Mini { $miniTimer.Stop(); $mini.Hide(); & $reopen }

Step-Curtain 0.76
# ---------- XP and levels ----------
$levelEffects = @{ 10 = 3; 11 = 6 }   # effect number = level needed
$outfits = @(@('None', 1), @('Bow', 2), @('Cat ears', 3), @('Crown', 5), @('Halo', 8), @('Santa hat', 99), @('Witch hat', 99))
function Test-Unlocked($kind, $id) {
    $level = Get-Level $settings.XP
    if ($kind -eq 'effect') { return (-not $levelEffects.ContainsKey([int]$id)) -or $level -ge $levelEffects[[int]$id] }
    if ($id -eq 2 -and @($settings.Codes) -contains 'Cat ears') { return $true }
    $level -ge $outfits[$id][1]
}
function Add-XP($amount) {
    $today = (Get-Date).ToString('yyyy-MM-dd')
    if ($settings.XPDay -ne $today) { $settings.XPDay = $today; $settings.XPToday = 0 }
    $amount = [Math]::Min([int]$amount, 200 - [int]$settings.XPToday); if ($amount -le 0) { return }   # daily limit, so nobody has to grind
    $before = Get-Level $settings.XP; $settings.XP = [int]$settings.XP + $amount; $settings.XPToday = [int]$settings.XPToday + $amount; Save-Settings
    $after = Get-Level $settings.XP; if ($after -le $before) { return }
    $new = @(); foreach ($n in $levelThemes.Keys) { if ($after -ge $levelThemes[$n][0]) { if (-not $themes.Contains($n)) { $new += "$n theme" }; $themes[$n] = $levelThemes[$n][1] } }
    foreach ($o in $outfits) { if ($o[1] -gt $before -and $o[1] -le $after) { $new += $o[0] } }
    if ($before -lt 3 -and $after -ge 3) { $new += 'Confetti effect' }; if ($before -lt 6 -and $after -ge 6) { $new += 'Fairy dust effect' }
    Add-Toast @{ Title = 'Level up!'; Line = "You are level $after"; Sub = $(if ($new.Count) { "Unlocked: $($new -join ', ')" } else { 'Keep going!' }); Emoji = 0x2B50; Life = 7; Sound = 'clean' }
}
function Draw-Levels($g, $x0, $y, $width, $ink, $soft) {
    $xp = [int]$settings.XP; $level = Get-Level $xp; $from = 50 * $level * ($level - 1); $to = 50 * $level * ($level + 1)
    $card = Get-Rounded $x0 $y $width 96 24; $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(238, 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
    $g.DrawString("Level $level", $pageHead, $ink, [single]($x0 + 20), [single]($y + 10))
    $right = New-Object Drawing.StringFormat; $right.Alignment = 'Far'
    $g.DrawString("$xp XP  |  $($to - $xp) to level $($level + 1)", $cardBody, $soft, (New-Object Drawing.RectangleF($x0, ($y + 22), ($width - 20), 24)), $right)
    $bw = $width - 40; $track = Get-Rounded ($x0 + 20) ($y + 60) $bw 16 16; $tf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(40, $theme.Accent)); $g.FillPath($tf, $track); $tf.Dispose(); $track.Dispose()
    $done = Get-Rounded ($x0 + 20) ($y + 60) ([Math]::Max(16, $bw * ($xp - $from) / ($to - $from))) 16 16; $df = New-Object Drawing.SolidBrush($theme.Accent); $g.FillPath($df, $done); $df.Dispose(); $done.Dispose()
    $y += 114
    $g.DrawString('Outfits (click one to wear it)', $settingsHead, $ink, [single]$x0, [single]$y); $y += 34
    $w = [int](($width - 40) / 5)
    for ($k = 0; $k -lt 5; $k++) {
        $x = $x0 + $k * ($w + 10); $open = Test-Unlocked 'outfit' $k; $on = [int]$settings.Outfit -eq $k
        $card = Get-Rounded $x $y $w 128 22; $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($toolsUi.hover -eq "fit:$k") { 255 } elseif ($open) { 236 } else { 130 }), 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose()
        if ($on) { $edge = New-Object Drawing.Pen($theme.Accent, 3); $g.DrawPath($edge, $card); $edge.Dispose() }; $card.Dispose()
        $face = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(70, $theme.Accent)); $g.FillEllipse($face, [single]($x + $w / 2 - 25), [single]($y + 34), 50, 50); $face.Dispose()
        Draw-Outfit $g ($x + $w / 2) ($y + 34) 50 $k
        $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
        $g.DrawString($(if ($open) { $outfits[$k][0] } else { "Level $($outfits[$k][1])" }), $cardTitle, $(if ($open) { $ink } else { $soft }), (New-Object Drawing.RectangleF($x, ($y + 96), $w, 24)), $mid)
        $toolsUi.rects["fit:$k"] = New-Object Drawing.Rectangle([int]$x, [int]$y, $w, 128)
    }
    $y += 146
    $g.DrawString('What each level unlocks', $settingsHead, $ink, [single]$x0, [single]$y); $y += 32
    foreach ($u in @(@(2, 'Starlight theme, Bow'), @(3, 'Confetti effect, Cat ears'), @(4, 'Cotton Candy theme'), @(5, 'Crown'), @(6, 'Fairy dust effect'), @(7, 'Galaxy theme'), @(8, 'Halo'))) {
        $g.DrawString("$(if ($level -ge $u[0]) { [char]0x2713 } else { '-' })  Level $($u[0]):  $($u[1])", $cardBody, $(if ($level -ge $u[0]) { $ink } else { $soft }), [single]($x0 + 6), [single]$y); $y += 26
    }
    $g.DrawString('Quick Check 20 XP  |  Full Check 50 XP  |  file check 5 XP  |  badge 25 XP  |  first open each day 10 XP', $zoneTiny, $soft, [single]($x0 + 6), [single]($y + 8))
    $y + 46
}
# Outfits sit on top of the round picture, so they fit any character
function Draw-Outfit($g, $cx, $top, $size, $kind = -1) {
    if ($kind -lt 0) { $kind = if ($season.name -and $settings.Outfit -eq 0) { $seasons[$season.name].Outfit } else { [int]$settings.Outfit } }
    if (-not $kind) { return }
    $u = $size / 100.0; $saved = $g.Save(); $g.TranslateTransform([single]$cx, [single]$top); $g.ScaleTransform([single]$u, [single]$u); $g.SmoothingMode = 'AntiAlias'
    $b = { param($r, $gr, $bl) New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($r, $gr, $bl)) }
    $pf = { param($x, $y) New-Object Drawing.PointF($x, $y) }
    $line = New-Object Drawing.Pen([Drawing.Color]::FromArgb(120, 40, 15, 40), 2); $line.LineJoin = 'Round'
    switch ($kind) {
        1 { $c = & $b 255 95 150; $d = & $b 215 55 115
            foreach ($s in -1, 1) { $w = New-Object Drawing.Drawing2D.GraphicsPath; $w.AddBezier(0, 4, (14 * $s), -22, (38 * $s), -20, (34 * $s), 4); $w.AddBezier((34 * $s), 4, (38 * $s), 26, (14 * $s), 28, 0, 4); $g.FillPath($c, $w); $g.DrawPath($line, $w); $w.Dispose() }
            $g.FillEllipse($d, -8, -4, 16, 16); $g.DrawEllipse($line, -8, -4, 16, 16); $c.Dispose(); $d.Dispose() }
        2 { $c = New-Object Drawing.SolidBrush($theme.Accent); $d = & $b 255 175 205
            foreach ($s in -1, 1) { $o = [Drawing.PointF[]]@((& $pf (44 * $s) 24), (& $pf (40 * $s) -24), (& $pf (12 * $s) 4)); $i = [Drawing.PointF[]]@((& $pf (38 * $s) 14), (& $pf (37 * $s) -10), (& $pf (22 * $s) 5)); $g.FillPolygon($c, $o); $g.DrawPolygon($line, $o); $g.FillPolygon($d, $i) }; $c.Dispose(); $d.Dispose() }
        3 { $c = & $b 255 205 70; $o = [Drawing.PointF[]]@((& $pf -32 10), (& $pf -36 -24), (& $pf -16 -8), (& $pf 0 -32), (& $pf 16 -8), (& $pf 36 -24), (& $pf 32 10)); $g.FillPolygon($c, $o); $g.DrawPolygon($line, $o); $c.Dispose()
            $k = 0; foreach ($x in -18, 0, 18) { $d = & $b @(255,90,255)[$k] @(80,200,120)[$k] @(120,255,180)[$k]; $g.FillEllipse($d, ($x - 4), -4, 8, 8); $d.Dispose(); $k++ } }
        4 { $f = 3 * [Math]::Sin($snow.t * 2); $p1 = New-Object Drawing.Pen([Drawing.Color]::FromArgb(90, 255, 230, 130), 13); $p2 = New-Object Drawing.Pen([Drawing.Color]::FromArgb(255, 214, 90), 6); $g.DrawEllipse($p1, -32, [single](-24 + $f), 64, 17); $g.DrawEllipse($p2, -32, [single](-24 + $f), 64, 17); $p1.Dispose(); $p2.Dispose() }
        5 { $c = & $b 215 45 60; $w = [Drawing.Brushes]::White; $h = New-Object Drawing.Drawing2D.GraphicsPath; $h.AddBezier(-36, 8, -26, -46, 26, -50, 46, -10); $h.AddLine(46, -10, 34, 8); $g.FillPath($c, $h); $g.DrawPath($line, $h); $h.Dispose(); $c.Dispose(); $r = Get-Rounded (-42) 2 84 16 16; $g.FillPath($w, $r); $g.DrawPath($line, $r); $r.Dispose(); $g.FillEllipse($w, 38, -16, 18, 18); $g.DrawEllipse($line, 38, -16, 18, 18) }
        6 { $c = & $b 58 32 82; $o = [Drawing.PointF[]]@((& $pf -26 6), (& $pf 2 -56), (& $pf 16 -42), (& $pf 26 6)); $g.FillPolygon($c, $o); $g.DrawPolygon($line, $o); $g.FillEllipse($c, -48, -2, 96, 18); $g.DrawEllipse($line, -48, -2, 96, 18); $d = & $b 238 112 30; $g.FillRectangle($d, -25, -6, 50, 9); $c.Dispose(); $d.Dispose() }
    }
    $line.Dispose(); $g.Restore($saved)
}

# ---------- Theme maker ----------
$maker = @{ colors = $null }
function Get-ThemeCode { if (-not $maker.colors) { $maker.colors = @($theme.Accent, $theme.Accent2, $theme.Panel) }; 'XC-' + (@($maker.colors | ForEach-Object { '{0:X2}{1:X2}{2:X2}' -f $_.R, $_.G, $_.B }) -join '-') }
function Set-ThemeCode($code) {
    $made = New-CodeTheme $code; if (-not $made) { return $false }
    $maker.colors = @(([string]$code).Trim().Substring(3).Split('-') | ForEach-Object { [Drawing.ColorTranslator]::FromHtml("#$_") })
    $settings.MadeTheme = ([string]$code).Trim().ToUpper(); $themes['My theme'] = $made; Save-Settings; $true
}
function Edit-MakerColor($k) {
    [void](Get-ThemeCode); $dialog = New-Object Windows.Forms.ColorDialog -Property @{ FullOpen = $true; Color = $maker.colors[$k] }
    if ($dialog.ShowDialog($form) -eq 'OK') { $maker.colors[$k] = $dialog.Color }
}
function Draw-ThemeMaker($g, $x0, $y, $width, $ink, $soft) {
    $code = Get-ThemeCode
    if ($maker.code -ne $code) { $maker.code = $code; $maker.preview = New-CodeTheme $code }
    $w = [int](($width - 24) / 3); $k = 0
    foreach ($n in @(@('Main color', 'Buttons and highlights'), @('Second color', 'Glow and gradients'), @('Dark color', 'Top and bottom bars'))) {
        $x = $x0 + $k * ($w + 12); $card = Get-Rounded $x $y $w 110 22; $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($toolsUi.hover -eq "mk:$k") { 255 } else { 236 }), 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose(); $card.Dispose()
        $sw = Get-Rounded ($x + 12) ($y + 12) ($w - 24) 42 16; $sb = New-Object Drawing.SolidBrush($maker.colors[$k]); $g.FillPath($sb, $sw); $sb.Dispose(); $sw.Dispose()
        $g.DrawString($n[0], $cardTitle, $ink, [single]($x + 14), [single]($y + 60)); $g.DrawString($n[1], $zoneTiny, $soft, [single]($x + 14), [single]($y + 84))
        $toolsUi.rects["mk:$k"] = New-Object Drawing.Rectangle([int]$x, [int]$y, $w, 110); $k++
    }
    $y += 124; $p = $maker.preview
    # small preview of the app in the new colors
    $card = Get-Rounded $x0 $y $width 120 22; $saved = $g.Save(); $g.SetClip($card, [Drawing.Drawing2D.CombineMode]::Intersect)
    foreach ($band in @(@($p.Night, 0, 36), @($p.Panel, 36, 40), @($p.PageTop, 76, 44))) { $bb = New-Object Drawing.SolidBrush($band[0]); $g.FillRectangle($bb, [single]$x0, [single]($y + $band[1]), [single]$width, [single]$band[2]); $bb.Dispose() }
    $g.DrawString('Xaded Unmask', $cardTitle, [Drawing.Brushes]::White, [single]($x0 + 16), [single]($y + 8)); $gl = New-Object Drawing.SolidBrush($p.Glow); $g.DrawString('preview', $cardBody, $gl, [single]($x0 + 170), [single]($y + 9)); $gl.Dispose()
    for ($k = 0; $k -lt 4; $k++) { $bx = $x0 + 14 + $k * 112; $pill = Get-Rounded $bx ($y + 42) 102 28 14; $lg = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF($bx, ($y + 42), 103, 28)), $(if ($k) { $p.ButtonTop } else { $p.Accent2 }), $(if ($k) { $p.ButtonBottom } else { $p.Accent }), [single]0); $g.FillPath($lg, $pill); $lg.Dispose(); $pill.Dispose() }
    $pi = New-Object Drawing.SolidBrush($p.Ink); $g.DrawString('Ready when you are!', $cardTitle, $pi, [single]($x0 + 16), [single]($y + 86)); $pi.Dispose()
    $g.Restore($saved); $card.Dispose(); $y += 134
    $g.DrawString("Your code:  $code", $cardTitle, $ink, [single]($x0 + 2), [single]$y)
    $y + 34
}

# ---------- She talks: speech bubbles, and reactions when you poke her ----------
$talk = @{ text = ''; until = 0.0; next = 0.0; last = '' }
$scanLines = 'um... what''s this file?', 'j-just looking around...', 'this folder is kinda dark...', 'is it okay if I peek in here?', 'oh! it''s just a game, phew', 'so many files... I can do this', 'please don''t be a virus...', 'I''m being really careful, promise',
             'you''re okay, I''m on it', 'no rush, this takes a bit', 'you can keep using your PC', 'take a breath, I''ll tell you what I find', 'nothing scary so far', 'almost there, hang in there'
$pokeLines = @{ blush = @('eep! h-hi...', 'o-oh... hello', 'um... you noticed me?', '...hi (^-^)'); jump = @('wah!', 'that tickles!', 'hehe, okay okay!'); annoyed = @('...', 'I''m trying to focus...', 'okay, that''s enough...', 'please stop poking me') }
function Say-Bubble($text, $seconds) { if (-not $settings.Speech) { return }; $talk.text = $text; $talk.until = $clock.Elapsed.TotalSeconds + $seconds }
function Update-Talk {
    if (-not $script:scanning) { $talk.next = 0; return }
    $now = $clock.Elapsed.TotalSeconds; if ($now -lt $talk.next) { return }
    $line = $talk.last
    $found = $script:tally -and ($script:tally.Values | Measure-Object -Sum).Sum -gt 0   # no "all good" lines once something turned up
    $calm = if ($found) { @('um... I found something. I''ll show you at the end', 'don''t worry, we can fix this together', 'take a breath, I''ll explain everything') } else { $scanLines[0..12] }
    while ($line -eq $talk.last) { $line = if ($prog.value -ge 85 -and -not $found) { @('almost done, you''re doing great', 'just the last bit...', 'almost there, hang in there') | Get-Random } else { $calm | Get-Random } }
    $talk.last = $line; Say-Bubble $line 4.2; $talk.next = $now + 7
}
function Draw-Bubble($g, $x, $y, $maxWidth = 230) {
    $left = $talk.until - $clock.Elapsed.TotalSeconds; if ($left -le 0 -or -not $talk.text) { return }
    $alpha = [int](255 * [Math]::Min([double]1, $left / 0.4)); $size = $g.MeasureString($talk.text, $cardBody, $maxWidth)
    $w = $size.Width + 28; $h = $size.Height + 18; $top = $y - $h / 2
    $shape = Get-Rounded $x $top $w $h 20; $tail = [Drawing.PointF[]]@((New-Object Drawing.PointF(($x + 3), ($y - 7))), (New-Object Drawing.PointF(($x - 12), ($y + 3))), (New-Object Drawing.PointF(($x + 3), ($y + 7))))
    $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($alpha, 255, 255, 255)); $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb([int]($alpha * 0.6), $theme.Accent), 1.6)
    $g.FillPath($fill, $shape); $g.DrawPath($edge, $shape); $g.FillPolygon($fill, $tail); $fill.Dispose(); $edge.Dispose(); $shape.Dispose()
    $inkB = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($alpha, $theme.Ink)); $g.DrawString($talk.text, $cardBody, $inkB, (New-Object Drawing.RectangleF(($x + 14), ($top + 9), ($size.Width + 4), ($size.Height + 4)))); $inkB.Dispose()
}
$poke = @{ kind = ''; until = 0.0; start = 0.0; times = @(); rect = $null }
function Invoke-Poke {
    $now = $clock.Elapsed.TotalSeconds; $poke.times = @(@($poke.times | Where-Object { $now - $_ -lt 6 }) + $now); $n = $poke.times.Count
    $poke.kind = if ($n -ge 5) { 'annoyed' } elseif ($n -ge 3) { 'jump' } else { 'blush' }
    $poke.start = $now; $poke.until = $now + 2.4
    Say-Bubble ($pokeLines[$poke.kind] | Get-Random) 2.4; Play-Sound 'tab'
}
function Get-Poke { if ($clock.Elapsed.TotalSeconds -lt $poke.until) { $poke.kind } else { '' } }
# Draws the picture for a poke in the round frame
function Draw-Poke($g, $cx, $y, $size) {
    $kind = Get-Poke; $pic = $moodImages[$(if ($kind -eq 'jump') { 'clean' } else { $kind })]; if (-not $pic) { return $y }
    $e = $clock.Elapsed.TotalSeconds - $poke.start; $x = $cx - $size / 2
    if ($kind -eq 'jump') { $y -= 16 * [Math]::Abs([Math]::Sin($e * 7)) * [Math]::Max([double]0, 1 - $e / 2.4) } elseif ($kind -eq 'annoyed') { $x += 3 * [Math]::Sin($e * 45) * [Math]::Max([double]0, 1 - $e / 0.5) }
    $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse([single]$x, [single]$y, [single]$size, [single]$size)
    $saved = $g.Save(); $g.SetClip($circle, [Drawing.Drawing2D.CombineMode]::Intersect); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($pic, [single]$x, [single]$y, [single]$size, [single]$size); $g.Restore($saved)
    $ring = New-Object Drawing.Pen($(if ($kind -eq 'annoyed') { [Drawing.Color]::FromArgb(225, 60, 95) } else { [Drawing.Color]::FromArgb(255, 125, 175) }), 4); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose()
    if ($kind -eq 'annoyed') {
        $mark = New-Object Drawing.Pen([Drawing.Color]::FromArgb(225, 50, 80), 4); $mark.StartCap = 'Round'; $mark.EndCap = 'Round'; $mx = $x + $size * 0.86; $my = $y + $size * 0.1
        foreach ($a in @(-9, -9, 0, 90), @(9, -9, 90, 90), @(9, 9, 180, 90), @(-9, 9, 270, 90)) { $g.DrawArc($mark, [single]($mx + $a[0] * 1.3 - 7), [single]($my + $a[1] * 1.3 - 7), 14, 14, $a[2], $a[3]) }; $mark.Dispose()
    } else {
        for ($k = 0; $k -lt 4; $k++) { $p = [Math]::Min([double]1, $e / 1.6); $hb = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb([int](220 * (1 - $p)), 255, 110, 170)); Draw-Heart $g $hb ($cx + ($k - 1.5) * $size * 0.3) ($y + $size * 0.3 - $p * $size * 0.6) 9; $hb.Dispose() }
    }
    $y
}

# ---------- One safety tip a day ----------
$tips = 'Roblox staff will never ask for your password or cookie.', 'If a video says to turn off your antivirus first, close it.', 'Free Robux generators do not exist. Every one of them wants your account.', 'Never paste code into your browser''s console for someone else.', 'Turn on 2-step verification for Roblox and Discord today.',
        'A "verify" page that asks you to press Win+R and paste something is a virus trick.', 'QR codes sent on Discord can log a stranger into your account.', 'Use a different password for every site. A password manager makes it easy.', 'Before trading, check the name letter by letter. Scammers copy names.', 'Zip files with a password in the video description are a classic trick.',
        'Your friend sent a weird link? Their account may be stolen. Ask them somewhere else.', 'Keep Windows updated. Many attacks use old, already fixed holes.', 'Remove browser extensions you do not use.', 'Never trade outside the game''s own trade window.', 'Download from the official site, not the first ad in search.',
        'A game asking for administrator rights is worth a second look.', 'Back up photos and school work somewhere else.', 'If a deal has a countdown, someone wants you to rush. Slow down.', '"I accidentally reported you" messages on Discord are always a scam.', 'Real giveaways never need you to sign in through a link.', 'Lock your PC with Win+L when you walk away.'
$tipToday = $tips[[int]([DateTime]::Today - [DateTime]'2026-01-01').TotalDays % $tips.Count]

# ---------- Weekly recap picture ----------
function Save-RecapCard {
    $since = (Get-Date).AddDays(-7); $week = @($history | Where-Object { (Get-HistoryTime $_) -ge $since })
    if (-not $week.Count) { [void](Show-Message ('No checks in the last 7 days yet. Run one first!')); return }
    $pc = @($week | Where-Object { ([string]$_.Kind) -notlike 'File:*' }).Count; $files = $week.Count - $pc
    $most = 0; $badFiles = 0   # the same files show up in every check, so count the worst check once
    foreach ($h in $week) { if ($h.Clean) { continue }; if (([string]$h.Kind) -like 'File:*') { $badFiles++ } else { $most = [Math]::Max($most, [Math]::Max(1, [int]$h.Warnings)) } }
    $threats = $most + $badFiles
    $bmp = New-Object Drawing.Bitmap(1200, 630); $g = [Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'
    $area = New-Object Drawing.Rectangle(0, 0, 1200, 630); $bg = New-Object Drawing.Drawing2D.LinearGradientBrush($area, $theme.Night, $theme.Deep, [single]35); $g.FillRectangle($bg, $area); $bg.Dispose(); Draw-Snow $g 1200 630 $snowWhite 0
    $px = [Drawing.GraphicsUnit]::Pixel; $fBig = New-Object Drawing.Font($roundBold, 60, $px); $fNum = New-Object Drawing.Font($roundBold, 96, $px); $fMid = New-Object Drawing.Font($round, 30, $px); $fSmall = New-Object Drawing.Font($round, 24, $px)
    $glowInk = New-Object Drawing.SolidBrush($theme.Glow); $softInk = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(215, 208, 240)); $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
    $g.DrawString('My week in safety', $fBig, [Drawing.Brushes]::White, 60, 44); $g.DrawString("$($since.ToString('MMM d')) - $((Get-Date).ToString('MMM d, yyyy'))", $fMid, $glowInk, 64, 122)
    $k = 0
    foreach ($s in @(@($pc, 'PC checks', $theme.Accent2), @($files, 'files checked', $theme.Accent), @($threats, 'threats found', $(if ($threats) { [Drawing.Color]::FromArgb(255, 90, 120) } else { [Drawing.Color]::FromArgb(60, 215, 140) })))) {
        $x = 60 + $k * 266; $card = Get-Rounded $x 190 250 240 44; $cf = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(36, 255, 255, 255)); $g.FillPath($cf, $card); $cf.Dispose(); $card.Dispose()
        $nb = New-Object Drawing.SolidBrush($s[2]); $g.DrawString([string]$s[0], $fNum, $nb, (New-Object Drawing.RectangleF($x, 218, 250, 116)), $mid); $nb.Dispose(); $g.DrawString($s[1], $fMid, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($x, 352, 250, 44)), $mid); $k++
    }
    $pic = $moodImages[$(if ($threats) { 'blush' } else { 'clean' })]; if (-not $pic) { $pic = $gif }
    $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse(884, 170, 270, 270); if ($pic) { $side = [Math]::Min($pic.Width, $pic.Height); $saved = $g.Save(); $g.SetClip($circle); $g.DrawImage($pic, (New-Object Drawing.Rectangle(884, 170, 270, 270)), [int](($pic.Width - $side) / 2), [int](($pic.Height - $side) / 2), $side, $side, $px); $g.Restore($saved) }
    $ring = New-Object Drawing.Pen($theme.Glow, 8); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose(); Draw-Outfit $g 1019 170 270
    $g.DrawString("Level $(Get-Level $settings.XP)$(if ($script:streak -gt 1) { "  |  $($script:streak) clean checks in a row" })  |  $(@($settings.Badges).Count) badges", $fMid, $softInk, 64, 462)
    $bar = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(70, 0, 0, 0)); $g.FillRectangle($bar, 0, 550, 1200, 80); $bar.Dispose()
    if (Test-Path -LiteralPath $cardLogoFile) { $logo = [Drawing.Image]::FromFile($cardLogoFile); $g.DrawImage($logo, 30, 556, 68, 68); $logo.Dispose() }
    $right = New-Object Drawing.StringFormat; $right.Alignment = 'Far'
    $g.DrawString('Xaded Unmask', (New-Object Drawing.Font($roundBold, 32, $px)), [Drawing.Brushes]::White, 112, 568); $g.DrawString('made by xadedd  |  Discord: xaded59', $fSmall, $softInk, (New-Object Drawing.RectangleF(500, 576, 670, 40)), $right); $g.Dispose()
    $folder = Get-Downloads
    $file = Join-Path $folder "Xaded Unmask week $((Get-Date).ToString('yyyy-MM-dd')).png"
    try { $bmp.Save($file, [Drawing.Imaging.ImageFormat]::Png); try { [Windows.Forms.Clipboard]::SetImage($bmp) } catch { }; Start-Process explorer.exe "/select,`"$file`""; Say 'Saved your weekly recap to Downloads and copied it. You can paste it straight into Discord.'; Unlock-Badge 'share' }
    catch { [void](Show-Message ("Couldn't save it: $($_.Exception.Message)")) }
    $bmp.Dispose()
}

# ---------- Explain it simply ----------
function Get-Explanation($level, $type, $what, $meaning) {
    $t = "$type"
    if ($level -eq 'RAN BEFORE') { return @('It is gone, but it did run', 'Windows Defender stopped it and it is not on your PC anymore. It was already running when it got caught, so it may have copied passwords first.', 'About your accounts, not your PC', 'From your phone, change your passwords and sign out of Discord, Roblox and your email everywhere. If you already did that after the date shown, you are done.', @(255,190,80)) }
    if ($level -eq 'REMOVED' -and $meaning -like '*LIKELY A FALSE ALARM*') { return @('Gone, and likely a false alarm', 'Windows Defender removed it before this check. The name it used is a guess that is often wrong about cheats and new programs. We cannot look inside it anymore, so we cannot promise it was safe.', 'Not worried', 'Nothing. If you want it back, download it again and drop it on Check a file before you open it.', @(130,200,255)) }
    if ($level -eq 'REMOVED') { return @('Already gone', 'This is old news. Windows Defender caught it before this check and it is not on your PC anymore. We only list it so you know it happened.', 'Not worried, unless you opened it', 'Nothing, if you never opened it. If you did, change your passwords from your phone to be safe.', @(130,200,255)) }
    if ($level -eq 'SAFE') { return @('Safe to use', 'This is Xaded Unmask itself, the copy you have open. Antivirus apps are careful with new programs that have no paid certificate.', 'Not worried', 'Nothing. You can keep using it.', @(120,235,170)) }
    if ($level -eq 'LIKELY SAFE') { return @('Likely safe to use', 'Antivirus apps flag it because of how it works, not because it does harm. We looked inside all of it and found nothing that steals, logs keys, mines or controls your PC.', 'Not worried', 'You can use it if you trust where you got it. No scanner is perfect, so for something from a stranger, get a second opinion on VirusTotal first.', @(120,235,170)) }
    if ($level -eq 'NOT SURE') { return @('Probably a false positive, but check once', 'We found nothing harmful in it. Part of it is hidden or it brings other programs, so we could not see everything.', 'A little worried', 'Look it up on VirusTotal before you use it. If only a few unknown scanners flag it, it is often a false alarm. If the big names agree, delete it.', @(255,200,90)) }
    if ($t -match 'Another copy') { return @('Another copy of this app', 'It is an older version of Xaded Unmask, or a fake that copies it.', 'A little worried', 'Delete it, or drop it on the official download page to see if it is real.', @(130,200,255)) }
    if ($t -match 'false positive') { return @('This is probably a false alarm', 'Defender flagged it in a way that is often wrong about cheats and new programs.', 'A little worried', 'Look it up on VirusTotal before you use it.', @(255,200,90)) }
    if ($t -match '^(Possible|Mentions)') { return @('It has one sign, but no proof', 'Something in it matches a word or habit that malware also has. Cheats, cracks and hotkey apps often do too, and we did not find the rest of what real malware needs.', 'A little worried', 'If you trust where it came from, it is probably fine. If not, use VirusTotal for a second opinion before you run it.', @(255,200,90)) }
    if ($t -match 'Harmful program let in|Antivirus blocked') { return @('Something harmful changed your firewall', 'A firewall rule is helping a harmful program, or is stopping your antivirus.', 'Very worried', 'Quarantine the program first, then delete the firewall rule.', @(255,110,140)) }
    if ($t -match 'Firewall') { return @('This is a setting, not a virus', 'The firewall decides which programs other computers can reach. One of its settings is more open than it should be.', 'A little worried', 'Turn the firewall on, or delete the rule if you did not make it.', @(255,200,90)) }
    if ($t -match 'Past detection') { return @('Defender already removed this', 'It was on your PC before, and Windows got rid of it.', 'Depends if it ever ran', 'If you opened it, or the result says it was running, change your passwords from your phone and sign out everywhere.', @(255,200,90)) }
    if ($t -match 'Keylog') { return @('This may be recording your typing', 'It has code that watches your keyboard and saves or sends what you type. That is how passwords get stolen.', 'Very worried', 'Do not type passwords on this PC. Quarantine it, then open Tools > What do I do now?', @(255,110,140)) }
    if ($t -match 'Roblox risk') { return @('An extension that can touch your Roblox login', 'It is allowed to read the login cookie or change Roblox pages. Some real ones need that, but bad ones use it to steal accounts.', 'A little worried', 'If you do not remember adding it or do not need it, remove it from your browser and log out of all Roblox sessions.', @(255,200,90)) }
    if ($t -match 'stealer') { return @('This may be stealing your logins', 'It goes after saved passwords, cookies or login tokens and sends them to someone.', 'Very worried', 'Quarantine it now. Then open Tools > What do I do now? and change your passwords from your phone.', @(255,110,140)) }
    if ($t -match '\bRAT\b|backdoor|Remote access') { return @('This may let a stranger control your PC', 'It matches tools that let someone see your screen, open files or turn on your camera from far away.', 'Very worried', 'Unplug the internet if you can, quarantine it, then follow Tools > What do I do now?', @(255,110,140)) }
    if ($t -match 'miner') { return @('This may be using your PC to make money', 'It uses your processor or graphics card to earn crypto for someone else, which makes your PC hot and slow.', 'Worried', 'Quarantine it and restart. Your passwords are probably okay, but check again after.', @(255,150,110)) }
    if ($t -match 'locker') { return @('This may lock your files for ransom', 'It has commands that delete Windows backups, which ransomware does right before locking your files.', 'Very worried', 'Do not run it. Quarantine it now and make sure your important files are backed up somewhere else.', @(255,110,140)) }
    if ($t -match 'Disguised') { return @('A program dressed up as a normal file', 'It pretends to be a picture or document, but it is really a program.', 'Very worried', 'Do not open it. Quarantine it.', @(255,110,140)) }
    if ($t -match 'startup|Hidden trigger|hijack|Blocks security') { return @('Something is set to run in a sneaky way', 'It starts by itself in a place or a way that normal programs rarely use.', 'A little worried', 'Look up the name. If you do not know it, turn it off on the Startup apps page.', @(255,200,90)) }
    if ($t -match 'Protection off') { return @('Your antivirus is off', 'Windows is not checking files as you open them, so anything bad can run freely.', 'Worried', 'Open Windows Security > Virus and threat protection and turn on Real-time protection.', @(255,150,110)) }
    if ($t -match 'High risk') { return @('An extension with a lot of power', 'It can see or change almost everything you do in your browser. Ad blockers need this, but so do bad ones.', 'Depends on what it is', 'Keep it if you know it and use it. Remove it if you do not remember adding it.', @(255,200,90)) }
    if ($level -eq 'OK') { return @('This one is good news', 'We looked and it is fine.', 'Not worried', 'Nothing to do.', @(120,235,170)) }
    if ($level -in 'WARNING', 'CHECK') { return @('Worth a second look', 'It showed a warning sign, but that is not proof it is bad.', 'A little worried', 'Look up the name, or right-click it and choose VirusTotal for a second opinion.', @(255,200,90)) }
    @('Just so you know', 'This is information about your PC, not a problem.', 'Not worried', 'Nothing to do.', @(120,200,255))
}
function Show-Explanation {
    if (-not $list.SelectedItems.Count) { [void](Show-Message ((L 'Click a row first. Some rows have no file to show.'))); return }
    $row = $list.SelectedItems[0]; $x = Get-Explanation $row.Name $row.SubItems[1].Text $row.SubItems[2].Text $row.SubItems[3].Text
    $path = [string]$row.Tag; $can = $path -and $path -ne 'PAST' -and (Test-Path -LiteralPath $path -PathType Leaf)
    $buttons = @(); if ($can -and $row.Name -in 'WARNING', 'CHECK', 'NOT SURE') { $buttons += @{ Text = 'QUARANTINE'; Note = 'Lock it away'; Result = 'Retry'; From = @(255,95,150); To = @(190,40,110) } }
    if ($can) { $buttons += @{ Text = 'VIRUSTOTAL'; Note = 'Second opinion'; Result = 'Ignore'; From = @(0,190,240); To = @(124,77,255) } }
    $buttons += @{ Text = 'GOT IT'; Note = 'Close this'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }
    $answer = Show-FancyDialog 'Explain it simply' $x[0] "$($row.SubItems[2].Text)`n`nWhat it is: $($x[1])`n`nHow worried to be: $($x[2])`n`nWhat to do: $($x[3])" $buttons $form 130 $x[4] @() (Get-RowSure $row.Name $row.SubItems[1].Text $row.SubItems[3].Text) $(if ($row.Name -in 'WARNING', 'CHECK') { 'Did we get this wrong? Tell us' } else { '' })
    if ($answer -eq 'Retry') { Move-ToQuarantine $path } elseif ($answer -eq 'Ignore') { Open-VirusTotal $path } elseif ($answer -eq 'Abort') { New-RowReport }
}

# ---------- Tools page: each tool fills a list of rows, slow ones work in the background ----------
$jobShared = @'
function Row($tone, $title, $text, $act = '', $actText = '', $data = '') { [pscustomobject]@{ Tone = $tone; Title = [string]$title; Text = [string]$text; Act = $act; ActText = $actText; Data = $data } }
function RegValue($path, $name) { try { (Get-ItemProperty -LiteralPath $path -ErrorAction Stop).$name } catch { $null } }
'@
$jobScore = @'
param($startupCount, $daysSinceCheck, $lastClean)
$parts = New-Object Collections.ArrayList
function Part($points, $got, $title, $good, $tip) { [void]$parts.Add(@{ Points = $points; Got = $got; Title = $title; Good = $good; Tip = $tip }) }
$mp = $null; try { $mp = Get-MpComputerStatus -ErrorAction Stop } catch { }
$others = @(); try { $others = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop | Where-Object { $_.displayName -notmatch 'Defender' -and (($_.productState -shr 12) -band 1) }) } catch { }
$other = if ($others.Count) { [string]$others[0].displayName }
if ($other) { Part 30 30 'Virus protection' "$other is protecting this PC." '' }
elseif ($mp) { Part 30 $(if ($mp.RealTimeProtectionEnabled) { 30 } else { 0 }) 'Virus protection' 'Real-time protection is on.' 'Real-time protection is OFF. Turn it on in Windows Security > Virus and threat protection.' }
else { Part 0 0 'Virus protection' '' 'Could not read this, so it is not counted.' }
if ($mp -and -not $other) { $old = [int]$mp.AntivirusSignatureAge; Part 10 $(if ($old -le 3) { 10 } elseif ($old -le 14) { 5 } else { 0 }) 'Virus definitions' "Updated $old day(s) ago." "Last updated $old day(s) ago. Open Windows Security and press Check for updates." }
$fw = $null; try { $fw = @(Get-NetFirewallProfile -ErrorAction Stop) } catch { }
if ($fw) { $off = @($fw | Where-Object { [string]$_.Enabled -notin 'True', '1' }); Part 15 $(if ($off.Count) { 0 } else { 15 }) 'Firewall' 'On for every network type.' "Off for: $(($off | ForEach-Object { $_.Name }) -join ', '). Turn it on in Windows Security > Firewall." }
else { Part 0 0 'Firewall' '' 'Could not read this, so it is not counted.' }
$updated = $null; try { $updated = (New-Object -ComObject Microsoft.Update.AutoUpdate).Results.LastInstallationSuccessDate } catch { }
if ($updated -is [datetime] -and $updated.Year -gt 2000) { $age = [int]((Get-Date) - $updated).TotalDays; Part 15 $(if ($age -le 35) { 15 } elseif ($age -le 70) { 7 } else { 0 }) 'Windows updates' "Last installed $age day(s) ago." "Last installed $age day(s) ago. Open Settings > Windows Update and install what is waiting." }
else { Part 0 0 'Windows updates' '' 'Could not read this, so it is not counted.' }
$uac = RegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' 'EnableLUA'
if ($null -ne $uac) { Part 10 $(if ($uac) { 10 } else { 0 }) 'Ask before big changes (UAC)' 'Windows asks before a program changes the system.' 'Turned off, so programs can change Windows silently. Search Start for "User Account Control" and turn it back up.' }
Part 5 $(if ($startupCount -le 12) { 5 } elseif ($startupCount -le 20) { 2 } else { 0 }) 'Startup apps' "$startupCount app(s) start with Windows." "$startupCount apps start with Windows. Turn off ones you do not need on the Startup apps page."
$fresh = $daysSinceCheck -ge 0 -and $daysSinceCheck -le 7
Part 15 $(if ($fresh -and $lastClean) { 15 } elseif ($fresh) { 5 } else { 0 }) 'Recent check' 'Checked this week and it was clean.' $(if ($fresh) { 'Your last check found something. Open the Warnings filter and deal with it.' } else { 'No full check result from the last 7 days. Run a Quick Check.' })
$max = 0; $sum = 0; foreach ($p in $parts) { $max += $p.Points; $sum += $p.Got }
Row 'score' '' '' '' '' $(if ($max -lt 55) { -1 } else { [int][Math]::Round(100 * $sum / $max) })
foreach ($p in $parts) {
    if (-not $p.Points) { Row 'info' $p.Title $p.Tip }
    elseif ($p.Got -eq $p.Points) { Row 'ok' "$($p.Title)  +$($p.Got)" $p.Good }
    else { Row $(if ($p.Got) { 'warn' } else { 'bad' }) "$($p.Title)  $($p.Got) of $($p.Points)" $p.Tip }
}
'@
$jobDiscord = @'
$any = $false
foreach ($name in 'Discord', 'DiscordPTB', 'DiscordCanary') {
    $base = Join-Path $env:LOCALAPPDATA $name
    $apps = @(Get-ChildItem -LiteralPath $base -Directory -Filter 'app-*' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if (-not $apps.Count) { continue }
    $any = $true; $app = $apps[0].FullName; $clean = $true
    foreach ($core in @(Get-ChildItem -LiteralPath (Join-Path $app 'modules') -Directory -Filter 'discord_desktop_core*' -ErrorAction SilentlyContinue)) {
        $index = Join-Path $core.FullName 'discord_desktop_core\index.js'
        if (-not (Test-Path -LiteralPath $index)) { continue }
        $code = [string](Get-Content -LiteralPath $index -Raw)
        if (($code -replace '\s', '') -match "^module\.exports=require\(['""]\./core\.asar['""]\);?$") { continue }
        $clean = $false
        if ($code -match 'webhook|XMLHttpRequest|https\.request|api/v\d+/users/@me|token') { Row 'bad' "$name was changed to send data out" "Extra code was added to Discord's startup file that talks to the internet or reads your login. Uninstall Discord, install it again from discord.com, then change your password (that signs out every device)." 'path' 'Show the file' $index }
        elseif ($code -match 'betterdiscord|vencord|openasar|replugged') { Row 'warn' "$name has a mod installed" "This looks like a Discord mod (BetterDiscord or similar). Fine if you installed it yourself, but mods can read everything in Discord." 'path' 'Show the file' $index }
        else { Row 'bad' "$name's startup file was changed" "This file is normally one short line, and stealers often hide here. If you did not install a Discord mod, reinstall Discord from discord.com and change your password." 'path' 'Show the file' $index }
    }
    if ((Test-Path -LiteralPath (Join-Path $app 'resources\_app.asar')) -or (Test-Path -LiteralPath (Join-Path $app 'resources\app') -PathType Container)) { $clean = $false; Row 'warn' "$name's main files were swapped" 'Mods like Vencord do this. If you did not install one, reinstall Discord from discord.com and change your password.' 'path' 'Show the folder' (Join-Path $app 'resources') }
    $exe = Join-Path $app "$name.exe"
    if (Test-Path -LiteralPath $exe) { $sig = Get-AuthenticodeSignature -LiteralPath $exe -ErrorAction SilentlyContinue; if ($sig -and $sig.Status -eq 'HashMismatch') { $clean = $false; Row 'bad' "$name.exe was modified" 'The program no longer matches what Discord signed. Reinstall it from discord.com and change your password.' 'path' 'Show the file' $exe } }
    if ($clean) { Row 'ok' "$name looks untouched" 'Its startup file is the normal one and we found no swapped files.' }
}
if (-not $any) { Row 'info' 'Discord app not found' 'The desktop app is not installed for this Windows user, so there was nothing to check.' }
'@
$jobCamera = @'
$rows = @()
foreach ($kind in @(@('webcam', 'Webcam'), @('microphone', 'Microphone'))) {
    $base = "HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\$($kind[0])"
    $keys = @(Get-ChildItem -LiteralPath $base -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -ne 'NonPackaged' }) + @(Get-ChildItem -LiteralPath "$base\NonPackaged" -ErrorAction SilentlyContinue)
    foreach ($k in $keys) {
        $start = $k.GetValue('LastUsedTimeStart'); $stop = $k.GetValue('LastUsedTimeStop')
        if (-not $start) { continue }
        $path = $k.PSChildName -replace '#', '\'; $isFile = $path -match '^[A-Za-z]:\\'
        $name = if ($isFile) { [IO.Path]::GetFileName($path) } else { ($path -split '_')[0] }
        $when = [DateTime]::FromFileTime([long]$start); $now = -not $stop
        $odd = $isFile -and $path -match '\\(Temp|Downloads)\\'
        $rows += [pscustomobject]@{ When = $when; Now = $now; Row = (Row $(if ($odd) { 'bad' } elseif ($now) { 'warn' } else { 'ok' }) "$name used your $($kind[1].ToLower())" "$(if ($now) { 'IN USE RIGHT NOW, since' } else { 'Last used' }) $($when.ToString('ddd MMM d, h:mm tt'))$(if ($odd) { '. It runs from a Temp or Downloads folder, so look into it.' })$(if ($isFile) { "  |  $path" })" $(if ($isFile) { 'path' } else { '' }) 'Show file' $path) }
    }
}
$rows | Sort-Object @{ E = 'Now'; Descending = $true }, @{ E = 'When'; Descending = $true } | Select-Object -First 40 | ForEach-Object { $_.Row }
if (-not $rows.Count) { Row 'info' 'Nothing recorded' 'Windows has no record of any app using your webcam or microphone.' }
Row 'info' 'Good to know' 'This is the list Windows keeps itself. Advanced malware can avoid it, so it is a clue and not proof. You can block apps in Windows Settings > Privacy and security.'
'@
$jobBrowser = @'
$known = 'google\.|bing\.com|duckduckgo\.com|search\.brave\.com|yahoo\.|ecosia\.org|startpage\.com|qwant\.com|yandex\.|baidu\.com|ya\.ru|perplexity\.ai|kagi\.com'
$found = 0
$net = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
if (RegValue $net 'ProxyEnable') { $found++; Row 'warn' 'A proxy is on' "Your web traffic goes through $(RegValue $net 'ProxyServer'). Fine if you set it up (some VPNs and school or work PCs do). If not, turn it off in Windows Settings > Network > Proxy." 'uri' 'Open setting' 'ms-settings:network-proxy' }
if ($auto = RegValue $net 'AutoConfigURL') { $found++; Row 'warn' 'A proxy script is set' "Windows loads its proxy rules from $auto. If you did not set this, turn it off in Windows Settings > Network > Proxy." 'uri' 'Open setting' 'ms-settings:network-proxy' }
foreach ($b in @(@('Chrome', 'Google\Chrome', "$env:LOCALAPPDATA\Google\Chrome\User Data"), @('Edge', 'Microsoft\Edge', "$env:LOCALAPPDATA\Microsoft\Edge\User Data"), @('Brave', 'BraveSoftware\Brave', "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data"))) {
    foreach ($hive in 'HKCU:', 'HKLM:') {
        $pol = "$hive\SOFTWARE\Policies\$($b[1])"
        foreach ($n in 'HomepageLocation', 'NewTabPageLocation', 'DefaultSearchProviderSearchURL', 'ProxyServer', 'ProxyPacUrl') { if ($v = RegValue $pol $n) { $found++; Row 'warn' "$($b[0]) is locked to a setting" "$n is forced to $v. Normal on school or work PCs, but hijackers use this too." } }
        foreach ($list in @(@('ExtensionInstallForcelist', 'an extension you cannot remove'), @('RestoreOnStartupURLs', 'a page that opens by itself'))) {
            $k = Get-Item -LiteralPath "$pol\$($list[0])" -ErrorAction SilentlyContinue
            if ($k) { foreach ($n in $k.GetValueNames()) { $found++; Row 'warn' "$($b[0]) is forced to use $($list[1])" "$($k.GetValue($n)). Normal on school or work PCs, but hijackers use this too." } }
        }
    }
    foreach ($profile in @(Get-ChildItem -LiteralPath $b[2] -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' })) {
        foreach ($file in 'Preferences', 'Secure Preferences') {
            $path = Join-Path $profile.FullName $file
            if (-not (Test-Path -LiteralPath $path)) { continue }
            try { $j = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop } catch { continue }
            $urls = @()
            $m = [regex]::Match($j, '"homepage"\s*:\s*"(https?:[^"]+)"'); if ($m.Success -and $j -notmatch '"homepage_is_newtabpage"\s*:\s*true') { $urls += ,@('homepage', $m.Groups[1].Value) }
            $m = [regex]::Match($j, '"startup_urls"\s*:\s*\[([^\]]*)\]'); if ($m.Success -and $j -match '"restore_on_startup"\s*:\s*4') { foreach ($u in [regex]::Matches($m.Groups[1].Value, '"(https?:[^"]+)"')) { $urls += ,@('startup page', $u.Groups[1].Value) } }
            $m = [regex]::Match($j, '"template_url_data"\s*:\s*\{.*?"url"\s*:\s*"((?:https?:|\{google)[^"]*)"', 'Singleline')
            if ($m.Success -and $m.Groups[1].Value -notmatch "^\{google" -and $m.Groups[1].Value -notmatch "^https?://([^/]*\.)?($known)") { $found++; Row 'warn' "$($b[0]) uses an unusual search engine" "Searches in $($profile.Name) go to $(($m.Groups[1].Value -split '\?')[0]). If you did not choose it, change it in the browser's search settings and remove extensions you do not know." }
            foreach ($u in $urls) { if ($u[1] -notmatch "^https?://([^/]*\.)?($known)") { $found++; Row 'info' "$($b[0]) $($u[0]): $(([uri]$u[1]).Host)" "Set to $($u[1]) in $($profile.Name). Fine if you chose it." } }
        }
    }
}
$shell = $null
foreach ($dir in @([Environment]::GetFolderPath('Desktop'), "$env:PUBLIC\Desktop", "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs") | Where-Object { $_ }) {
    foreach ($lnk in @(Get-ChildItem -LiteralPath $dir -Filter '*.lnk' -ErrorAction SilentlyContinue)) {
        try { if (-not $shell) { $shell = New-Object -ComObject WScript.Shell }; $s = $shell.CreateShortcut($lnk.FullName) } catch { continue }
        if ($s.TargetPath -match '\\(chrome|msedge|brave|firefox|opera|launcher)\.exe$' -and $s.Arguments -match 'https?://|--load-extension' -and $s.Arguments -notmatch '--app') { $found++; Row 'bad' "$($lnk.BaseName) shortcut was changed" "It secretly adds: $($s.Arguments). Delete this shortcut and make a new one." 'path' 'Show shortcut' $lnk.FullName }
    }
}
if (-not $found) { Row 'ok' 'No hijack signs found' 'No proxy, forced settings, odd search engine or changed shortcuts in Chrome, Edge or Brave.' }
'@
$jobSkipList = @'
param($isAdmin)
if (-not $isAdmin) { Row 'info' 'Needs administrator' 'Windows hides this list from normal programs. Close the app, right-click it, choose Run as administrator, then come back here.'; return }
try { $mp = Get-MpPreference -ErrorAction Stop } catch { Row 'info' 'Could not read the list' 'Windows Defender is not available here. Another antivirus may be in charge.'; return }
$n = 0
foreach ($kind in @(@('ExclusionPath', 'folder or file'), @('ExclusionProcess', 'program'), @('ExclusionExtension', 'file type'))) {
    foreach ($v in @($mp.($kind[0]) | Where-Object { $_ })) {
        $n++; $wide = $v -match '^[A-Za-z]:\\?$|\\(Users|Downloads|Temp|AppData|Desktop)(\\[^\\]+)?\\?$|^\.?(exe|dll|bat|ps1)$'
        Row $(if ($wide) { 'bad' } else { 'warn' }) $v "Defender never checks this $($kind[1])$(if ($wide) { ', and it covers a place malware loves' }). Remove it unless you added it on purpose. A cheat that needs it may stop working." 'unskip' 'Remove' "$($kind[0])|$v"
    }
}
if (-not $n) { Row 'ok' 'Nothing is being skipped' 'Defender has no folders, programs or file types it was told to ignore.' }
'@
$jobSnapshot = @'
$list = @{ Startup = @(); Programs = @(); Files = @(); Extensions = @(); Tasks = @(); Services = @() }
foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce') { $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue; if ($key) { foreach ($n in $key.GetValueNames()) { $list.Startup += "$n = $($key.GetValue($n))" } } }
foreach ($d in [Environment]::GetFolderPath('Startup'), [Environment]::GetFolderPath('CommonStartup')) { if ($d) { $list.Startup += @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) } }
foreach ($k in 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall') { $list.Programs += @(Get-ChildItem -LiteralPath $k -ErrorAction SilentlyContinue | ForEach-Object { $_.GetValue('DisplayName') } | Where-Object { $_ }) }
try { $list.Tasks = @(Get-ScheduledTask -ErrorAction Stop | ForEach-Object { "$($_.TaskPath)$($_.TaskName)" }) } catch { }
try { $list.Services = @(Get-Service -ErrorAction Stop | Where-Object { $_.Name -notmatch '_[0-9a-f]{4,8}$' } | ForEach-Object { "$($_.DisplayName) ($($_.Name))" }) } catch { }
foreach ($b in "$env:LOCALAPPDATA\Google\Chrome\User Data", "$env:LOCALAPPDATA\Microsoft\Edge\User Data", "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data") {
    foreach ($p in @(Get-ChildItem -LiteralPath $b -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' })) { $list.Extensions += @(Get-ChildItem -LiteralPath (Join-Path $p.FullName 'Extensions') -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[a-p]{32}$' } | ForEach-Object { $_.FullName }) }
}
$files = New-Object 'Collections.Generic.List[string]'
$stack = New-Object Collections.Stack
foreach ($r in @("$env:USERPROFILE\Downloads", "$env:USERPROFILE\Desktop", $env:APPDATA, $env:LOCALAPPDATA, "$env:USERPROFILE\AppData\LocalLow", $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)})) { if ($r -and [IO.Directory]::Exists($r)) { $stack.Push(@($r, 0)) } }
while ($stack.Count -and $files.Count -lt 60000) {
    $e = $stack.Pop()
    try {
        foreach ($i in (New-Object IO.DirectoryInfo($e[0])).EnumerateFileSystemInfos()) {
            if ($i -is [IO.DirectoryInfo]) { if ($e[1] -lt 4 -and -not ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $i.Name -notmatch '^(node_modules|\.git|Cache|Code Cache|WinSxS)$' -and $i.FullName -notmatch '\\XadedChecker$') { $stack.Push(@($i.FullName, ($e[1] + 1))) } }
            elseif ($i.Extension -match '^\.(exe|dll|bat|cmd|ps1|vbs|js|scr|sys|jar)$') { $files.Add($i.FullName) }
        }
    } catch { }
}
$list.Files = $files.ToArray()
[pscustomobject]$list
'@

# ---------- Scam link checker: works offline, never opens the link ----------
$goodSites = 'roblox.com', 'rbxcdn.com', 'discord.com', 'discord.gg', 'discord.gift', 'discordapp.com', 'discord.new', 'discordstatus.com', 'wikipedia.org', 'steamcommunity.com', 'steampowered.com', 'ebay.com', 'paypal.com', 'google.com', 'youtube.com', 'youtu.be', 'github.com', 'microsoft.com', 'twitch.tv', 'epicgames.com', 'minecraft.net', 'virustotal.com', 'reddit.com', 'tiktok.com', 'instagram.com', 'x.com', 'amazon.com', 'apple.com'
$brandNames = 'roblox', 'discord', 'discordapp', 'steamcommunity', 'steampowered', 'paypal', 'ebay', 'epicgames', 'minecraft'
function Get-Distance([string]$a, [string]$b) {
    $prev = 0..$b.Length
    for ($i = 1; $i -le $a.Length; $i++) {
        $cur = @($i) + @(0) * $b.Length
        for ($j = 1; $j -le $b.Length; $j++) { $cost = if ($a[$i - 1] -ceq $b[$j - 1]) { 0 } else { 1 }; $cur[$j] = [Math]::Min([Math]::Min($cur[$j - 1] + 1, $prev[$j] + 1), $prev[$j - 1] + $cost) }
        $prev = $cur
    }
    $prev[$b.Length]
}
function ConvertTo-Plain([string]$t) { $t.ToLower().Replace('rn', 'm').Replace('vv', 'w').Replace('0', 'o').Replace('1', 'l').Replace('3', 'e').Replace('4', 'a').Replace('5', 's').Replace('i', 'l').Replace('-', '') }
function New-ToolRow($tone, $title, $text, $act = '', $actText = '', $data = '') { [pscustomobject]@{ Tone = $tone; Title = [string]$title; Text = [string]$text; Act = $act; ActText = $actText; Data = $data } }
function Test-Link([string]$text) {
    $link = $text.Trim().Trim('<', '>', '"', "'"); if (-not $link) { return }
    if ($link -notmatch '^[a-z][a-z0-9+.-]*://') { $link = "http://$link" }
    $uri = $null
    if (-not [Uri]::TryCreate($link, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -notin 'http', 'https' -or -not $uri.Host) { New-ToolRow 'warn' "That doesn't look like a web link" 'Paste the whole address, like https://www.roblox.com/home.'; return }
    $site = $uri.Host.ToLower().TrimEnd('.'); $labels = $site.Split('.')
    $isIp = $uri.HostNameType -in 'IPv4', 'IPv6'
    $take = if ($labels.Count -ge 3 -and $labels[-1].Length -eq 2 -and $labels[-2] -match '^(co|com|net|org|gov|ac)$') { 3 } else { 2 }
    $root = if ($isIp -or $labels.Count -lt $take) { $site } else { $labels[(-$take)..-1] -join '.' }
    $name = $root.Split('.')[0]; $bad = @(); $odd = @()
    $official = $goodSites -contains $root -or $root -match '^(ebay|amazon|google)\.(co\.)?[a-z]{2}$|^(ebay|amazon|google)\.com\.[a-z]{2}$'
    if ($uri.UserInfo) { $bad += "The part before the @ is a trick. The link really goes to $site." }
    if (-not $official) {
        if ($site -match '(^|\.)xn--' -or $uri.Host -match '[^\x00-\x7F]') { $bad += 'It uses special letters that look like normal ones, a trick to copy real sites.' }
        if ($isIp) { $bad += 'It goes to a bare number address. Real sites use a name.' }
        $hit = $false
        foreach ($brand in $brandNames) {
            if ($name -eq $brand) { $bad += "It uses the name $brand with the wrong ending. Real addresses for it are ones like $(@($goodSites | Where-Object { $_ -like "$brand.*" })[0])."; $hit = $true; break }
            if ($site -like "*$brand*") { $bad += "It puts the word $brand in the address, but the real owner of this link is $root."; $hit = $true; break }
        }
        if (-not $hit) { foreach ($brand in $brandNames) {
            if ($brand.Length -lt 5) { continue }
            $near = @($labels | Where-Object { $_.Length -ge 4 -and [Math]::Abs($_.Length - $brand.Length) -le 1 -and ((ConvertTo-Plain $_) -eq (ConvertTo-Plain $brand) -or (Get-Distance $_ $brand) -le 1 -or ($brand.Length -ge 7 -and (Get-Distance (ConvertTo-Plain $_) (ConvertTo-Plain $brand)) -le 1)) })
            if ($near.Count) { $bad += "It says $($near[0]), which is spelled to look like $brand."; break }
        } }
        if ($root -match '^(bit\.ly|tinyurl\.com|t\.co|is\.gd|cutt\.ly|rb\.gy|shorturl\.at|grabify\.link|iplogger\.(org|com)|goo\.gl|linkvertise\.com|lootlinks?\.(co|org))$') { $odd += 'It is a shortened or tracking link, so you cannot see where it ends up.' }
        if ("$site$($uri.AbsolutePath)" -match '(free|claim|gift|giveaway|verify|reward|generator|unban).{0,20}(robux|nitro|skin|knife|godly|item|account)|(robux|nitro).{0,20}(free|claim|gift|generator|verify)') { $bad += 'It promises free items or asks you to verify, the most common trick for stealing accounts.' }
        if ($labels[-1] -in 'gift', 'zip', 'mov', 'xyz', 'top', 'click', 'icu', 'tk', 'ml', 'ga', 'cf', 'gq', 'rest', 'cam', 'monster') { $odd += "It ends in .$($labels[-1]), an ending scammers use a lot." }
        if ($uri.Scheme -eq 'http' -and $text -match '^http:') { $odd += 'It is not a secure (https) link.' }
    }
    if ($uri.AbsolutePath -match '\.(exe|scr|bat|cmd|msi|jar|vbs|js|hta|ps1|zip|rar|7z)$') { $odd += "It downloads a file ($($Matches[1])). Check the file here before opening it." }
    if ($bad.Count) { New-ToolRow 'bad' "Looks like a scam: $site" 'Do not open it and do not type your password there.' }
    elseif ($odd.Count) { New-ToolRow 'warn' "Be careful: $site" 'Nothing proves it is a scam, but there are warning signs.' }
    elseif ($official) { New-ToolRow 'ok' "Real site: $root" 'This is an official address we know. People can still post scams on real sites, so watch what the page asks for.' }
    else { New-ToolRow 'info' "We don't know this site: $root" 'No scam signs in the address, but that does not make it safe. Never sign in through a link someone sent you.' }
    foreach ($r in $bad) { New-ToolRow 'bad' 'Why' $r }; foreach ($r in $odd) { New-ToolRow 'warn' 'Why' $r }
}

# ---------- Small text box pop-up ----------
function Ask-Text($title, $label, $value = '') { Show-Message $label $title -Ask ([string]$value) }

# ---------- Live watch: what happens on this PC while you run something ----------
$jobLive = @'
param($sync, $roots, $own)
$ErrorActionPreference = 'SilentlyContinue'
function Ev($tone, $title, $text, $path = '') { [void]$sync.Events.Add([pscustomobject]@{ Tone = $tone; Title = [string]$title; Text = [string]$text; Path = [string]$path; At = (Get-Date) }) }
function Get-Procs { try { Get-CimInstance Win32_Process -ErrorAction Stop | Select-Object ProcessId, ParentProcessId, Name, ExecutablePath, CommandLine } catch { Get-Process | ForEach-Object { [pscustomobject]@{ ProcessId = $_.Id; ParentProcessId = 0; Name = "$($_.ProcessName).exe"; ExecutablePath = $_.Path; CommandLine = '' } } } }
function Get-Runs { $h = @{}; foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce') { $key = Get-Item -LiteralPath $k; if ($key) { foreach ($n in $key.GetValueNames()) { $h["$k|$n"] = [string]$key.GetValue($n) } } }; $h }
$tasks = @{}; try { foreach ($t in Get-ScheduledTask -ErrorAction Stop) { $tasks["$($t.TaskPath)$($t.TaskName)"] = 1 } } catch { $tasks = $null }
$skip = $null; try { $skip = @((Get-MpPreference -ErrorAction Stop).ExclusionPath) } catch { }
$hosts = "$env:SystemRoot\System32\drivers\etc\hosts"; $hostsWas = [IO.File]::GetLastWriteTimeUtc($hosts)
$runs = Get-Runs; $known = @{}; foreach ($p in Get-Procs) { $known["$($p.ProcessId)|$($p.Name)"] = 1 }
$tracked = @{}; $nets = @{}; $files = @{}; $risky = '^(powershell|pwsh|cmd|wscript|cscript|mshta|rundll32|regsvr32|schtasks|reg|certutil|bitsadmin|vssadmin|bcdedit|wmic)\.exe$'
$watcher = $null; try { $watcher = New-Object Xaded.FolderWatch(, [string[]]@($roots)) } catch { }
$sync.Ready = $true; $win = "$env:SystemRoot\"
while (-not $sync.Stop) {
    foreach ($p in Get-Procs) {
        $id = "$($p.ProcessId)|$($p.Name)"; if ($known[$id] -or $p.ProcessId -eq $own -or $p.ParentProcessId -eq $own) { continue }; $known[$id] = 1
        $path = [string]$p.ExecutablePath; $parent = $tracked[[int]$p.ParentProcessId]; $isWin = -not $path -or $path.StartsWith($win, [StringComparison]::OrdinalIgnoreCase)
        if ($isWin -and -not $parent) { continue }
        $tracked[[int]$p.ProcessId] = $p.Name; $cmd = [string]$p.CommandLine; $from = if ($parent) { "Opened by $parent. " } else { '' }
        if ($p.Name -eq 'conhost.exe') { continue }
        if ($cmd -match 'Add-MpPreference|DisableRealtime|vssadmin.+delete|-enc(odedcommand)?\s|FromBase64String|DownloadString') { Ev 'bad' "$($p.Name) ran a suspicious command" "$from$(if ($cmd.Length -gt 220) { $cmd.Substring(0, 220) + '...' } else { $cmd })" $(if (-not $isWin) { $path }) }
        elseif ($parent -and $p.Name -match $risky) { Ev 'warn' "$parent opened $($p.Name)" "Programs use this to run hidden commands. Some installers do too. $(if ($cmd.Length -gt 200) { $cmd.Substring(0, 200) + '...' } else { $cmd })" }
        else { $sig = Get-AuthenticodeSignature -LiteralPath $path; $who = if ($sig.Status -eq 'Valid') { "Signed by $($sig.SignerCertificate.Subject -replace '^CN="?([^",]+).*$', '$1')." } else { 'No verified publisher.' }; Ev 'info' "Started: $($p.Name)" "$from$who $path" $path }
    }
    if ($tracked.Count) {
        foreach ($c in @(Get-NetTCPConnection -State Established, SynSent | Where-Object { $tracked.ContainsKey([int]$_.OwningProcess) -and $_.RemoteAddress -notmatch '^(127\.|0\.|::1|::$|192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.|fe80)' })) {
            $name = $tracked[[int]$c.OwningProcess]; $key = "$name|$($c.RemoteAddress)"; if ($nets[$key]) { continue }; $nets[$key] = 1
            $site = @(Get-DnsClientCache | Where-Object { $_.Data -eq $c.RemoteAddress } | Select-Object -First 1)[0].Entry; $where = if ($site) { "$site ($($c.RemoteAddress), port $($c.RemotePort))" } else { "$($c.RemoteAddress), port $($c.RemotePort). We could not find its name." }
            if ($site -match 'ngrok|duckdns|playit\.gg|serveo|no-ip|ddns') { Ev 'bad' "$name connected to a tunnel or dynamic address" "$where. Trojans use these to reach their owner." }
            elseif ($site -match 'discord(app)?\.com|telegram\.org|pastebin\.com' -and $name -notmatch '^(Discord|Telegram|chrome|msedge|firefox|brave|opera)') { Ev 'warn' "$name talks to $site" 'Some cheats use this for login or status. Stealers use it to send out what they took.' }
            elseif ($c.RemotePort -notin 80, 443) { Ev 'warn' "$name connected on an unusual port" $where }
            else { Ev 'info' "$name went online" $where }
        }
    }
    $line = $null; $n = 0
    while ($watcher -and $n -lt 300 -and $watcher.Seen.TryDequeue([ref]$line)) {
        $n++; $at = $line.IndexOf('|'); $path = $line.Substring($at + 1); $k = $path.ToLower(); if ($files[$k] -or $path -match '\\XadedChecker\\|__PSScriptPolicyTest|\\(Google|Mozilla|BraveSoftware|Microsoft\\Edge)\\') { continue }; $files[$k] = 1
        if ($path -match '\\Startup\\') { Ev 'bad' "Something was added to the Startup folder" "It will run every time Windows starts. $path" $path }
        elseif ($path -match '\.lnk$') { continue }
        else { Ev $(if ($path -match '\\(Temp|Roaming)\\[^\\]+\.(exe|scr|bat|cmd|ps1|vbs)$') { 'warn' } else { 'info' }) "$(if ($line.StartsWith('new')) { 'New' } else { 'Changed' }) file: $([IO.Path]::GetFileName($path))" $path $path }
    }
    $now = Get-Runs; foreach ($k in $now.Keys) { if ($runs[$k] -ne $now[$k]) { Ev 'warn' "Now starts with Windows: $($k.Split('|')[1])" $now[$k] } }; $runs = $now
    Start-Sleep -Milliseconds 600
}
if ($watcher) { $watcher.Stop(); $sync.OtherFiles = $watcher.Others }
if ($tasks) { foreach ($t in Get-ScheduledTask) { if (-not $tasks["$($t.TaskPath)$($t.TaskName)"]) { Ev 'warn' "New scheduled task: $($t.TaskName)" "It can run by itself later. $(@($t.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)" }) -join '; ')" } } }
if ($null -ne $skip) { foreach ($x in @((Get-MpPreference).ExclusionPath)) { if ($x -and $skip -notcontains $x) { Ev 'bad' 'Defender was told to ignore a folder' "Malware does this to hide. $x" } } }
if ([IO.File]::GetLastWriteTimeUtc($hosts) -ne $hostsWas) { Ev 'bad' 'The hosts file was changed' 'It can send you to fake websites or block antivirus updates.' }
$sync.Done = $true
'@
$live = @{ on = $false; stopping = $false; ps = $null; handle = $null; sync = $null; since = $null; next = 0.0; ended = $null }
function Start-Live {
    if ($live.on) { return }
    $live.sync = [hashtable]::Synchronized(@{ Events = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); Stop = $false; Done = $false; Ready = $false; OtherFiles = 0 })
    $roots = @($env:APPDATA, $env:LOCALAPPDATA, $env:ProgramData, (Get-Downloads), [Environment]::GetFolderPath('Desktop')) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    $live.ps = [powershell]::Create(); [void]$live.ps.AddScript($jobLive).AddArgument($live.sync).AddArgument([string[]]@($roots)).AddArgument([int]$PID); $live.handle = $live.ps.BeginInvoke()
    $live.on = $true; $live.stopping = $false; $live.since = Get-Date; $live.ended = $null; $live.next = 0; Say 'Live watch is on. Wait for "Ready", then open the program you want to watch.'
}
function Stop-Live { if ($live.on -and -not $live.stopping) { $live.stopping = $true; $live.sync.Stop = $true; Say 'Finishing up: comparing scheduled tasks and settings...' } }
function Get-LiveRows {
    if (-not $live.sync) { return @(
        (New-ToolRow 'warn' 'This does not protect you while the program runs' 'The program really runs on your PC, so check the file first and never do this with something marked Malicious. A spare PC or virtual machine is safest.'),
        (New-ToolRow 'info' 'How it works' 'Press Start watching, wait for Ready, open the program, use it for a minute, then press Stop.')) }
    $ev = @($live.sync.Events.ToArray()); $bad = @($ev | Where-Object { $_.Tone -eq 'bad' }).Count; $warn = @($ev | Where-Object { $_.Tone -eq 'warn' }).Count
    if ($live.on) { $t = (Get-Date) - $live.since; New-ToolRow $(if ($bad) { 'bad' } else { 'info' }) $(if ($live.stopping) { 'Finishing up...' } elseif (-not $live.sync.Ready) { 'Getting ready, hold on...' } else { "Ready. Watching for $('{0}:{1:00}' -f [int][Math]::Floor($t.TotalMinutes), $t.Seconds). Open the program now." }) "$($ev.Count) thing(s) seen so far. Very short-lived programs can be missed." }
    else {
        if ($bad) { New-ToolRow 'bad' "$bad thing(s) malware does" 'Close the program, quarantine it, and run a Full Check.' }
        elseif ($warn) { New-ToolRow 'warn' "$warn thing(s) worth a look" 'Not proof by itself. Read the yellow rows and see if they make sense for this program.' }
        elseif ($ev.Count) { New-ToolRow 'ok' 'Nothing suspicious happened' 'Only normal activity while we watched. Some malware waits hours before it does anything.' }
        else { New-ToolRow 'info' 'Nothing happened' 'We did not see a new program start. Press Start watching again, wait for Ready, then open it.' }
        New-ToolRow 'info' 'Good to know' "Files can come from other apps that were open at the same time. $($live.sync.OtherFiles) other file change(s) were normal data like logs and pictures."
    }
    $order = @{ bad = 0; warn = 1; info = 2 }
    foreach ($x in @($ev | Sort-Object @{ Expression = { $order[$_.Tone] } }, @{ Expression = { $_.At }; Descending = $true } | Select-Object -First 80)) { $real = $x.Path -and (Test-Path -LiteralPath $x.Path -PathType Leaf); New-ToolRow $x.Tone $x.Title "$($x.At.ToString('h:mm:ss')): $($x.Text)" $(if ($real) { 'check' } else { '' }) 'Check file' $x.Path }
}
function Update-Live {
    if (-not $live.on -or $clock.Elapsed.TotalSeconds -lt $live.next) { return }
    $live.next = $clock.Elapsed.TotalSeconds + 1
    if ($live.sync.Done -or $live.handle.IsCompleted) { try { [void]$live.ps.EndInvoke($live.handle) } catch { }; $live.ps.Dispose(); $live.on = $false; $live.ended = Get-Date; Say 'Live watch finished. See what happened below.'; Play-Sound $(if (@($live.sync.Events.ToArray() | Where-Object { $_.Tone -eq 'bad' }).Count) { 'found' } else { 'clean' }) }
    if ($tool.id -eq 'live') { $tool.rows = @(Get-LiveRows); $script:uiVersion++ }
}
$identCode = [regex]::Match($scannerCode, '(?s)# IDENT BEGIN.*?# IDENT END').Value; . ([scriptblock]::Create($identCode))
$jobIdent = "param(`$path, `$online)`n$identCode`nGet-Identity `$path ([bool]`$online)"
# ---------- File identity: who made it, what it says about itself, and what others know about its fingerprint ----------
$idTool = @{ path = ''; id = $null; rep = @() }; $repCache = Join-Path $recordDir 'reputation.json'
function Get-VtKey { if (-not $settings.VtKey) { return '' }; try { $s = ConvertTo-SecureString ([string]$settings.VtKey) -ErrorAction Stop; [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)) } catch { '' } }
function Get-Age($when) { $d = (Get-Date) - [DateTime]$when; if ($d.TotalHours -lt 1) { 'just now' } elseif ($d.TotalDays -lt 1) { "$([int]$d.TotalHours) hour(s) ago" } elseif ($d.TotalDays -lt 60) { "$([int]$d.TotalDays) day(s) ago" } else { "$([int]($d.TotalDays / 30)) months ago" } }
# Sends the 64 letters of the fingerprint and nothing else. Never the file, its name or its folder.
$jobRep = @'
param($hash, $key)
$ErrorActionPreference = 'Stop'; try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch { }
function Ask($url, $head) { try { @{ Code = 200; Data = (Invoke-WebRequest -Uri $url -Headers $head -UseBasicParsing -TimeoutSec 15).Content | ConvertFrom-Json } } catch { $c = 0; try { $c = [int]$_.Exception.Response.StatusCode } catch { }; @{ Code = $c; Data = $null } } }
$t = [DateTime]::Now.ToString('o'); $h = $hash.ToLower()
$a = Ask "https://hashlookup.circl.lu/lookup/sha256/$h" @{ Accept = 'application/json' }
$src = 'CIRCL hashlookup'
if ($a.Code -eq 200 -and $a.Data) { $d = $a.Data; $when = ''; try { $when = [DateTimeOffset]::FromUnixTimeSeconds([long][double]::Parse([string]$d.'insert-timestamp', [Globalization.CultureInfo]::InvariantCulture)).LocalDateTime.ToString('o') } catch { }; [pscustomobject]@{ Source = $src; State = $(if ($d.KnownMalicious) { 'flagged' } else { 'known' }); Text = "$(if ($d.KnownMalicious) { "Listed as malicious by: $(@($d.KnownMalicious) -join ', ')." } else { "Listed as known software$(if ($d.FileName) { ", as $([IO.Path]::GetFileName([string]$d.FileName))" }), from $($d.source)." })"; DataAt = $when; AskedAt = $t; Url = '' } }
elseif ($a.Code -eq 404) { [pscustomobject]@{ Source = $src; State = 'none'; Text = 'Never seen this file.'; DataAt = ''; AskedAt = $t; Url = '' } } else { [pscustomobject]@{ Source = $src; State = 'error'; Text = "Did not answer$(if ($a.Code) { " (code $($a.Code))" })."; DataAt = ''; AskedAt = $t; Url = '' } }
if ($key) {
    $b = Ask "https://www.virustotal.com/api/v3/files/$h" @{ 'x-apikey' = $key }; $src = 'VirusTotal'; $page = "https://www.virustotal.com/gui/file/$h"
    if ($b.Code -eq 200 -and $b.Data) { $at = $b.Data.data.attributes; $s = $at.last_analysis_stats; $hit = [int]$s.malicious + [int]$s.suspicious; $sum = $hit + [int]$s.undetected + [int]$s.harmless; $when = ''; try { $when = [DateTimeOffset]::FromUnixTimeSeconds([long]$at.last_analysis_date).LocalDateTime.ToString('o') } catch { }; [pscustomobject]@{ Source = $src; State = $(if ($hit) { 'flagged' } else { 'clean' }); Text = "$hit of $sum scanners flagged it."; DataAt = $when; AskedAt = $t; Url = $page } }
    elseif ($b.Code -eq 404) { [pscustomobject]@{ Source = $src; State = 'none'; Text = 'Never seen this file.'; DataAt = ''; AskedAt = $t; Url = '' } } else { [pscustomobject]@{ Source = $src; State = 'error'; Text = $(switch ($b.Code) { 401 { 'Your key was not accepted.' } 429 { 'You used up your free lookups for now. Try again later.' } default { 'Did not answer.' } }); DataAt = ''; AskedAt = $t; Url = '' } }
}
'@
function Read-RepCache($hash) { try { if ([IO.File]::Exists($repCache)) { $j = [IO.File]::ReadAllText($repCache) | ConvertFrom-Json; $e = $j.PSObject.Properties[$hash]; if ($e) { return @($e.Value | ForEach-Object { $_ }) } } } catch { }; @() }
function Save-RepCache($hash, $rows) { try { $o = @{}; if ([IO.File]::Exists($repCache)) { ([IO.File]::ReadAllText($repCache) | ConvertFrom-Json).PSObject.Properties | Select-Object -Last 300 | ForEach-Object { $o[$_.Name] = $_.Value } }; $o[$hash] = @($rows); [void][IO.Directory]::CreateDirectory($recordDir); [IO.File]::WriteAllText($repCache, ($o | ConvertTo-Json -Depth 5 -Compress)) } catch { } }
function Get-RepRows($rows) {
    foreach ($r in @($rows)) {
        if (-not $r) { continue }; $age = "Asked $(Get-Age $r.AskedAt)$(if ($r.DataAt) { ". Their information is from $(([DateTime]$r.DataAt).ToString('MMM d, yyyy')), $(Get-Age $r.DataAt)" })."
        switch ($r.State) {
            'none' { New-ToolRow 'info' "$($r.Source): no information" "$($r.Text) That is normal for new or rare files and does not mean anything bad. $age" }
            'known' { New-ToolRow 'info' "$($r.Source): known file" "$($r.Text) Many people having a file does not prove it is safe. $age" }
            'clean' { New-ToolRow 'info' "$($r.Source): $($r.Text)" "Good to know, but not proof that it is safe. New malware starts at zero. $age" $(if ($r.Url) { 'uri' }) 'Open page' $r.Url }
            'flagged' { New-ToolRow 'warn' "$($r.Source): $($r.Text)" "This is what others say, not proof. Cheats and mods often get a few of these. Look at which names agree and what they call it. It does not change our own result. $age" $(if ($r.Url) { 'uri' }) 'Open page' $r.Url }
            default { New-ToolRow 'info' "$($r.Source): no answer" "$($r.Text) Nothing about the file changes because of this. $age" }
        } }
}
function Get-IdRows {
    if (-not $idTool.id) { return @((New-ToolRow 'info' 'Pick a file' 'See who made it, if its signature is real, its version, where it came from, and its fingerprint. Everything is read on your PC.'), (New-ToolRow 'info' 'What a signature means' 'It shows who made a file and that nobody changed it. It does not prove a file is safe, and a file without one is not automatically bad. Most free tools and cheats have none.')) }
    $o = $idTool.id; $tone = if ($o.Problems.Count) { 'warn' } elseif ($o.Status -eq 'Valid') { 'ok' } else { 'info' }
    New-ToolRow $tone "$($o.Name): $($o.StatusText)" "$(if ($o.Publisher) { "Publisher: $($o.Publisher). " })$(if ($o.Status -eq 'Valid') { 'This shows who made it. It does not prove it is safe.' } elseif ($o.Status -eq 'NotSigned') { 'We can not say who made it. That alone does not make it bad.' } else { 'Worth a closer look, but not proof of anything bad.' })"
    foreach ($p in $o.Problems) { New-ToolRow 'warn' "Look closer: it $($p[1])" "$($p[2]). Why it matters: $($p[4]) Surer if: $($p[5]) Less worrying if: $($p[6]) [$($p[0])]" 'check' 'Check file' $o.Path }
    if ($o.Publisher) { New-ToolRow 'info' 'Certificate' "Given by $($o.Issuer). Good from $($o.ValidFrom.ToString('MMM d, yyyy')) to $($o.ValidTo.ToString('MMM d, yyyy')). Chain: $(if ($o.ChainOk) { 'complete and trusted by Windows' } elseif ($o.ChainText) { "problem ($($o.ChainText))" } else { 'not checked' }). Cancelled: $($o.Revoked). Time stamp: $(if ($o.Stamped) { 'yes' } else { 'no' })." }
    New-ToolRow 'info' 'What it says about itself' "$(@($(if ($o.Product) { "Product: $($o.Product)" }), $(if ($o.About) { "About: $($o.About)" }), $(if ($o.Company) { "Company: $($o.Company)" }), $(if ($o.Version) { "Version: $($o.Version)" }) | Where-Object { $_ }) -join '. ')$(if (-not ($o.Product -or $o.About -or $o.Company -or $o.Version)) { 'Nothing. Many small tools leave this empty' }). Anyone can type anything here, so it proves nothing."
    New-ToolRow 'info' 'The file' "$(if ($o.Kind) { "$($o.Kind), " })$('{0:N0}' -f $o.Size) bytes. Added $($o.Created.ToString('MMM d, yyyy h:mm tt')), changed $($o.Changed.ToString('MMM d, yyyy h:mm tt')).$(if ($o.Source) { " Downloaded from $($o.Source)." }) $($o.Path)" 'path' 'Show it' $o.Path
    New-ToolRow 'info' 'Fingerprint (SHA-256)' $o.Sha256 'copy' 'Copy' $o.Sha256; foreach ($n in $o.Notes) { New-ToolRow 'info' 'Good to know' $n }
    if ($settings.Offline) { New-ToolRow 'info' 'Offline mode is on' 'Nothing is asked online. You can change this in Settings.' } else { Get-RepRows $idTool.rep }
}
function Open-Identity($path) { if (-not $path -or $path -eq 'PAST' -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { [void](Show-Message ((L 'That file is no longer there. It was probably removed already.'))); return }
    $idTool.path = $path; $idTool.id = $null; $idTool.rep = @(); Set-Page 'tools'; $tool.id = 'id'; $tool.rows = @(); $toolsPanel.Jump(0)
    Start-ToolJob $jobIdent @([string]$path, [bool](-not $settings.Offline)) 'Reading who made it...' { param($out) $idTool.id = @($out | Where-Object { $_ -and $_.PSObject.Properties['StatusText'] })[0]; if ($idTool.id) { $idTool.rep = @(Read-RepCache $idTool.id.Sha256) }; Get-IdRows } }
function Start-RepLookup {
    if (-not $idTool.id -or $settings.Offline) { return }
    if (-not $settings.Reputation) {
        $answer = Show-FancyDialog 'Look it up online' 'Ask others about this file?' 'Only the fingerprint is sent: 64 letters and numbers that say nothing about you. The file, its name and its folder stay on your PC.' @(@{ Text = 'ALLOW'; Note = 'Turn lookups on'; Result = 'Yes'; From = @(0,190,240); To = @(124,77,255) }, @{ Text = 'NOT NOW'; Note = 'Stay offline'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form 0 $null @(,@('Who gets asked', @(130,200,255), @('CIRCL hashlookup, a free list of known files run by a security team in Luxembourg', 'VirusTotal too, but only if you add your own free key', 'They can see your internet address, like any website', 'You can turn this off in Settings')))
        if ($answer -ne 'Yes') { return }; $settings.Reputation = $true; Save-Settings }
    Start-ToolJob $jobRep @([string]$idTool.id.Sha256, [string](Get-VtKey)) 'Asking about the fingerprint...' { param($out) $idTool.rep = @($out | Where-Object { $_ -and $_.Source }); Save-RepCache $idTool.id.Sha256 $idTool.rep; Get-IdRows }
}
function Set-VtKey { $k = Ask-Text 'Your VirusTotal key' 'Make a free account on virustotal.com, copy your API key and paste it here. It is stored locked to your Windows account. Leave it empty to remove it.'
    if ($null -eq $k) { return }; $k = $k.Trim(); if ($k -and $k -notmatch '^[0-9a-fA-F]{64}$') { [void](Show-Message 'That is not a VirusTotal key. It has 64 letters and numbers.'); return }
    $settings.VtKey = $(if ($k) { ConvertFrom-SecureString (ConvertTo-SecureString $k -AsPlainText -Force) } else { '' }); Save-Settings; Say $(if ($k) { 'Key saved. VirusTotal is asked too from now on.' } else { 'Key removed.' }) }
# ---------- Behavior watch: links what programs do over time. It uses what Windows itself reports, and it only tells you ----------
# It never reads what you type, your messages, your files' contents or the screen, and it never stops or changes a program.
$watchCode = @'
param($sync, $own, $folder, $offline)
# CORRELATE BEGIN
# What each kind of event is called, and how much it says. Weak kinds only add detail, they never count.
$actKinds = @{ persist = 'starts itself with Windows'; hidden = 'runs hidden commands'; sensitive = 'can look inside a program that holds your logins'; data = 'has a file open where your browser or Discord keeps logins'; tamper = 'turned off or weakened your protection'; net = 'talks to an unusual address'; code = 'has suspicious code inside'; mine = 'connects to a mining pool' }
$strongKinds = 'sensitive', 'data', 'tamper'
$weakKinds = @{ busy = 'uses a lot of processor'; dropped = 'came from another program'; unsigned = 'has no verified publisher'; place = 'runs from a Temp or AppData folder'; online = 'went online' }
# Each story names the exact kinds that have to be there together. One kind is never enough, and weak kinds are never counted.
$stories = @(
    @{ Id = 'BEH-KEYS'; Name = 'May be a keylogger'; Severity = 'critical'; Need = @('typing'); Any = @('persist', 'net'); Why = 'It has code that records typing, and now it runs with a way to come back or to send things out. We can not see typing being recorded, and we never look at what you type.'; Stronger = 'It sends data to a Discord webhook or a Telegram bot.'; Weaker = 'It is a macro or hotkey tool.' }
    @{ Id = 'BEH-RAT'; Name = 'Acts like a remote access trojan'; Severity = 'critical'; Need = @('persist', 'net'); Any = @('hidden', 'sensitive', 'data', 'tamper', 'code'); Why = 'It comes back after a restart, reaches an unusual address, and does something it should not need to. Together that is how someone controls a PC from outside.'; Stronger = 'You did not install it, or the address belongs to a tunnel service.'; Weaker = 'It is a remote help or game hosting tool you set up yourself.' }
    @{ Id = 'BEH-STEAL'; Name = 'Acts like a password stealer'; Severity = 'critical'; Need = @('net'); Any = @('data', 'sensitive'); Why = 'It reaches into the place where your logins are kept, and it talks to an unusual address.'; Stronger = 'You just opened it for the first time, or you got it from a stranger.'; Weaker = 'It is a password manager, a backup tool or a browser you use.' }
    @{ Id = 'BEH-MINE'; Name = 'Acts like a hidden crypto miner'; Severity = 'medium'; Need = @('mine'); Any = @('persist', 'hidden', 'tamper'); Why = 'It connects to a mining pool, and it starts by itself or hides. Using a lot of processor alone never counts.'; Stronger = 'You did not install a miner.'; Weaker = 'You mine on purpose.' }
    @{ Id = 'BEH-HIDE'; Name = 'Hides and settles in'; Severity = 'high'; Need = @('tamper'); Any = @('persist', 'hidden', 'net', 'sensitive', 'mine'); Why = 'It weakened your protection and then did something else. Normal programs rarely need both.'; Stronger = 'You did not turn anything off yourself.'; Weaker = 'It is a Windows tweak tool you ran.' }
    @{ Id = 'BEH-REACH'; Name = 'Gets into other programs and stays'; Severity = 'high'; Need = @('sensitive', 'persist'); Any = @(); Why = 'It can look inside a program that holds your logins, and it starts with Windows.'; Stronger = 'It also goes online.'; Weaker = 'It is security, backup or accessibility software.' })
function Get-Subject($pid2, $procs, $isPlain) {   # walks up to the program that started it all, but never past Windows itself
    $seen = @{}; $now = $procs[[string]$pid2]; $best = $null
    while ($now -and -not $seen[[string]$now.Pid] -and $seen.Count -lt 12) { $seen[[string]$now.Pid] = 1; if ($now.Path -and -not (& $isPlain $now.Path)) { $best = $now }; $now = $procs[[string]$now.Ppid] }; $best
}
# $events: what happened (Path, Kind, What, At, Pid). $facts: what we know about each program file. Nothing in here looks at the PC, so it can be tested with recorded events.
function Get-Stories($events, $facts, $minutes = 60) {
    foreach ($g in @($events | Where-Object { $_.Path } | Group-Object { ([string]$_.Path).ToLower() })) {
        $f = $facts[$g.Name]; if (-not $f) { $f = @{} }; if ($f.Windows) { continue }
        $all3 = @($g.Group | Sort-Object At); $end = $all3[-1].At; $list = @($all3 | Where-Object { ($end - $_.At).TotalMinutes -le $minutes -or $_.Kind -eq 'persist' }); $kinds = @{}; foreach ($e in $list) { if ($actKinds[[string]$e.Kind]) { $kinds[[string]$e.Kind] = $true } }
        if ($f.Code) { $kinds['code'] = $true }; if ($f.Typing) { $kinds['typing'] = $true; $kinds['code'] = $true }; if ($f.Mines) { $kinds['code'] = $true }
        $real = @($kinds.Keys | Where-Object { $_ -ne 'typing' }); $strong = @($real | Where-Object { $strongKinds -contains $_ }); if ($real.Count -lt 2) { continue }
        # A program with a real, unbroken signature gets more room: admin tools, backup and security software do some of this for a living
        if ($f.Signed -and ($real.Count -lt 3 -or -not $strong.Count)) { continue }
        foreach ($s in $stories) {
            if (@($s.Need | Where-Object { -not $kinds[$_] }).Count -or ($s.Any.Count -and -not @($s.Any | Where-Object { $kinds[$_] }).Count)) { continue }
            $sure = if ($f.Malicious) { 'high' } elseif ($real.Count -ge 3 -and $strong.Count -and -not $f.Signed) { 'high' } elseif ($real.Count -ge 3) { 'medium' } else { 'low' }
            $side = @(); foreach ($w in $weakKinds.Keys) { if (@($list | Where-Object { $_.Kind -eq $w }).Count) { $side += $weakKinds[$w] } }; if (-not $f.Signed) { $side += $weakKinds.unsigned }; if ($g.Name -match '\\(temp|appdata)\\') { $side += $weakKinds.place }
            [pscustomobject]@{ Id = $s.Id; Name = $s.Name; Path = [string]$all3[-1].Path; File = [IO.Path]::GetFileName(([string]$all3[-1].Path).Replace('\', '/')); Verdict = $(if ($f.Malicious) { 'Malicious' } else { 'Suspicious' }); Severity = $s.Severity; Confidence = $sure; Kinds = @($real | Sort-Object); Why = $s.Why; Stronger = $s.Stronger; Weaker = $s.Weaker; Side = @($side | Select-Object -Unique); Publisher = [string]$f.Publisher; Signed = [bool]$f.Signed; From = [string]$f.From
                              Line = @($list | Where-Object { $actKinds[[string]$_.Kind] -or $_.Kind -eq 'start' } | Sort-Object At | Select-Object -Last 14 | ForEach-Object { "$($_.At.ToString('HH:mm:ss'))  $($_.What)" }); First = $list[0].At; Last = $end }
            break
        }
    }
}
# Is this address unusual? A normal website on the normal port is not.
function Get-NetReason($site, $address, $port) {
    if ($port -in 3333, 3334, 4444, 5555, 7777, 14433, 14444, 45560, 45700 -and "$site" -match 'pool|mine|xmr|nicehash|hash|ethermine|nanopool|moneroocean') { return @('mine', "Connected to a mining pool: $site, port $port") }
    if ("$site" -match '(^|\.)(ngrok(-free)?\.(io|app|dev)|duckdns\.org|playit\.gg|ply\.gg|serveo\.net|no-ip\.(org|com|biz)|ddns\.net|hopto\.org|zapto\.org|sytes\.net|loca\.lt|trycloudflare\.com|portmap\.(io|host))$') { return @('net', "Connected to a tunnel or moving address: $site, port $port") }
    if (-not $site -and $port -notin 80, 443, 8080, 53, 123, 5228) { return @('net', "Connected to $address, port $port, and that address has no name") }
    $null
}
# Command lines can hold passwords and login cookies, so only the risky kind is noted and secrets are blanked
function Get-CommandReason([string]$name, [string]$cmd) {
    $safe = $cmd -replace '(?i)(_\|WARNING:|\.ROBLOSECURITY)\S*', '(hidden)' -replace '(?i)(token|password|passwd|pwd|secret|key|auth|cookie)([=:\s"]+)\S+', '$1$2(hidden)' -replace '[A-Za-z0-9+/=_-]{40,}', '(long text)'; if ($safe.Length -gt 160) { $safe = $safe.Substring(0, 160) + '...' }
    if ($cmd -match '(?i)Add-MpPreference|Set-MpPreference\s+-Disable|DisableAntiSpyware|DisableRealtimeMonitoring|netsh\s+advfirewall\s+set\s+\w+\s+state\s+off|sc(\.exe)?\s+(stop|config|delete)\s+(WinDefend|Sense|WdNisSvc)') { return @('tamper', "Tried to weaken your protection: $safe") }
    if ($name -match '(?i)^(powershell|pwsh|cmd|mshta|wscript|cscript|rundll32|regsvr32|certutil|bitsadmin)\.exe$' -and $cmd -match '(?i)-e(nc|ncodedcommand|c)?\s+[A-Za-z0-9+/=]{20,}|FromBase64String|DownloadString|DownloadFile|-w(indowstyle)?\s+h(idden)?\b|mshta(\.exe)?["\s]+(https?|javascript|vbscript):|-urlcache|/transfer') { return @('hidden', "Ran a hidden command: $safe") }
    if ($cmd -match '(?i)schtasks(\.exe)?["\s]+.*/create|New-ScheduledTask|sc(\.exe)?["\s]+create\s|New-Service\s|reg(\.exe)?["\s]+add\s.*\\(Run|RunOnce|Winlogon)\b') { return @('persist', "Set something to start by itself: $safe") }
    $null
}
# CORRELATE END
$ErrorActionPreference = 'SilentlyContinue'
$file = Join-Path $folder 'behavior.jsonl'; $procs = @{}; $facts = @{}; $events = New-Object Collections.ArrayList; $told = @{}; $win = "$env:SystemRoot\".ToLower(); $sig = @{}
$isPlain = { param($p) $x = ([string]$p).ToLower(); $x.StartsWith($win) -or $facts[$x].Windows }
function Note($kind, $p, $what) {
    $path = if ($p -is [string]) { $p } else { [string]$p.Path }; $row = [pscustomobject]@{ At = [DateTime]::Now; Kind = $kind; Path = $path; Pid = $(if ($p -is [string]) { 0 } else { [int]$p.Pid }); What = [string]$what }
    if ($kind -notin 'start', 'end') { $twin = "$kind|$path|$what"; if ($told[$twin]) { return }; $told[$twin] = 1 }
    [void]$events.Add($row); if ($kind -ne 'end') { [void]$sync.Recent.Add($row); while ($sync.Recent.Count -gt 120) { $sync.Recent.RemoveAt(0) } }; $sync.Count++
    try { if ((New-Object IO.FileInfo($file)).Length -gt 5MB) { [IO.File]::Copy($file, "$file.old", $true); [IO.File]::WriteAllText($file, '') }; [IO.File]::AppendAllText($file, "$([ordered]@{ At = $row.At.ToString('o'); Kind = $kind; Path = $path; Pid = $row.Pid; What = $row.What } | ConvertTo-Json -Compress)`r`n") } catch { }
}
function Learn($path) {   # signature and what our own scanner says about the file, looked up once
    $k = ([string]$path).ToLower(); if (-not $k -or $facts.ContainsKey($k)) { return }; $s = Get-AuthenticodeSignature -LiteralPath $path; $ok = [string]$s.Status -eq 'Valid'; $who = if ($ok -and $s.SignerCertificate) { $s.SignerCertificate.Subject -replace '^CN="?([^",]+).*$', '$1' } else { '' }
    $facts[$k] = @{ Signed = $ok; Publisher = $who; Windows = $ok -and ($s.IsOSBinary -or ($k.StartsWith($win) -and $who -match '^Microsoft')); Code = $false; Typing = $false; Mines = $false; Malicious = $false; From = '' }
    if (-not $ok -and (Test-Path -LiteralPath $path)) { [void]$sync.Look.Add([string]$path) }   # the app scans it with the normal engine and sends the answer back
}
function Seen($id, $ppid, $name, $path, $cmd, $quiet) {
    if ([int]$id -eq $own -or [int]$ppid -eq $own) { return }; if (-not $path) { try { $path = (Get-Process -Id $id -ErrorAction Stop).Path } catch { } }
    $old = $procs[[string]$id]; if ($old -and $old.Name -eq $name -and -not $old.End) { return }
    $p = @{ Pid = [int]$id; Ppid = [int]$ppid; Name = [string]$name; Path = [string]$path; Start = [DateTime]::Now; End = $null }; $procs[[string]$id] = $p; if ($path) { Learn $path }; if ($quiet) { return }
    $boss = $procs[[string]$ppid]; $by = Get-Subject $id $procs $isPlain
    if ($path -and -not (& $isPlain $path)) { Note 'start' $p "Started$(if ($boss) { ", opened by $($boss.Name)" })"; $x = $facts[$path.ToLower()]; if ($x -and $boss -and $boss.Path -and -not (& $isPlain $boss.Path)) { $x.From = $boss.Name; Note 'dropped' $p "Opened by $($boss.Name)" } }
    if ($cmd -and $by) { $r = Get-CommandReason $name $cmd; if ($r) { Note $r[0] $by $r[1] } }
}
function Get-All { try { Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, Name, ExecutablePath, CommandLine -ErrorAction Stop; Say-Part 'programs' '' } catch { Say-Part 'programs' 'only a short list, without who opened what'; foreach ($x in Get-Process) { [pscustomobject]@{ ProcessId = $x.Id; ParentProcessId = 0; Name = "$($x.ProcessName).exe"; ExecutablePath = $x.Path; CommandLine = '' } } } }
# every source works by itself. When one is not there, the others go on and the page says which one is missing
function Say-Part($name, $why) { if ($why) { $sync.Parts[$name] = [string]$why } elseif ($sync.Parts[$name]) { $sync.Parts.Remove($name) } }
# An empty log, or a log this PC does not have (Sysmon is optional), is normal and not a problem worth showing
function Get-Log($filter, $max) {
    try { Get-WinEvent -FilterHashtable $filter -MaxEvents $max -ErrorAction Stop }
    catch { if ($_.FullyQualifiedErrorId -match '^(NoMatchingEventsFound|NoMatchingLogsFound|LogInfoUnavailable)' -or ($_.Exception.HResult -eq 0) -or $_.Exception.Message -match '^Success') { return }; throw }
}
function Short($e) { $m = [string]$e.Exception.Message; if ($m -match 'is not recognized') { 'Windows does not have this here' } else { ($m -split "`n")[0] } }
function Get-Autos {   # every place we know where a program can set itself to start
    $h = @{}
    foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon') { $key = Get-Item -LiteralPath $k; if ($key) { foreach ($n in $key.GetValueNames()) { if ($k -notlike '*Winlogon' -or $n -in 'Shell', 'Userinit') { $h["startup entry|$n"] = [string]$key.GetValue($n) } } } }
    foreach ($d in [Environment]::GetFolderPath('Startup'), [Environment]::GetFolderPath('CommonStartup')) { if ($d) { foreach ($x in [IO.Directory]::GetFiles($d)) { $h["Startup folder|$([IO.Path]::GetFileName($x))"] = $x } } }
    $s = Get-Item -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services'; if ($s) { foreach ($n in $s.GetSubKeyNames()) { try { $v = $s.OpenSubKey($n); if ([int]$v.GetValue('Type') -band 0x10) { $h["service|$n"] = [string]$v.GetValue('ImagePath') }; $v.Close() } catch { } } }
    $h
}
function Get-Tasks { $h = @{}; try { foreach ($t in Get-ScheduledTask -ErrorAction Stop) { $h["scheduled task|$($t.TaskPath)$($t.TaskName)"] = (@($t.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)" }) -join '; ') } } catch { }; $h }
function Get-ExeIn([string]$text) { $t = [Environment]::ExpandEnvironmentVariables($text); if ($t -match '^\s*"([^"]+\.(exe|com|scr|bat|cmd|ps1|vbs|js))"' -or $t -match '([A-Za-z]:\\[^"<>|]+?\.(exe|com|scr|bat|cmd|ps1|vbs|js))\b') { $Matches[1] } else { '' } }
function Compare-Autos($was, $now) { foreach ($k in $now.Keys) { if ($was[$k] -ne $now[$k]) { $where = $k.Split([char[]]'|', 2); $exe = Get-ExeIn $now[$k]; $x = $exe; if (-not $x) { continue }; Learn $x
            # a script host in the entry says nothing, the script or program it opens does
            if (& $isPlain $x) { $rest = $now[$k].Substring([Math]::Min($now[$k].Length, $now[$k].IndexOf($exe) + $exe.Length)); $inner = Get-ExeIn $rest; $r = Get-CommandReason ([IO.Path]::GetFileName($x)) $now[$k]; if ($inner) { $x = $inner; Learn $x } elseif ($r) { Note 'persist' "$($where[0]) $($where[1])" "A new $($where[0]) runs a hidden command: $($where[1])"; Note $r[0] "$($where[0]) $($where[1])" $r[1]; continue } else { continue } }
            Note 'persist' $x "New $($where[0]): $($where[1])" } } }
# --- how Windows tells us about new programs: its own trace when we may use it, otherwise its process list every second
$sync.Source = 'process list, every 2 seconds'; $watcher = $null; $ender = $null
try { $q = New-Object Management.WqlEventQuery('SELECT * FROM Win32_ProcessStartTrace'); $watcher = New-Object Management.ManagementEventWatcher($q); $watcher.Options.Timeout = [TimeSpan]::FromMilliseconds(5); $watcher.Start(); $ender = New-Object Management.ManagementEventWatcher((New-Object Management.WqlEventQuery('SELECT * FROM Win32_ProcessStopTrace'))); $ender.Options.Timeout = [TimeSpan]::FromMilliseconds(5); $ender.Start(); $sync.Source = 'Windows process events' } catch { $watcher = $null; $ender = $null }
foreach ($p in @(Get-All)) { Seen $p.ProcessId $p.ParentProcessId $p.Name $p.ExecutablePath $p.CommandLine $true }
$autos = Get-Autos; $tasks = Get-Tasks; $skip = $null; $real = $null; try { $mp = Get-MpPreference -ErrorAction Stop; $skip = @($mp.ExclusionPath) + @($mp.ExclusionProcess) } catch { }
$native = $false; try { Add-Type -TypeDefinition $sync.Native -ErrorAction Stop; $native = $true } catch { $native = [bool]('Xaded.Doors' -as [type]) }
$nets = @{}; $cpu = @{}; $next = @{ net = 0; auto = 0; task = 90; door = 6; data = 4; cpu = 0; sys = 0; list = 0 }; $clock2 = [Diagnostics.Stopwatch]::StartNew(); $eventsFrom = [DateTime]::Now; $sync.Ready = $true
$logins = @("$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Login Data", "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Network\Cookies", "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Login Data", "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Network\Cookies", "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data\Default\Login Data", "$env:APPDATA\Opera Software\Opera Stable\Login Data", "$env:LOCALAPPDATA\Google\Chrome\User Data\Local State")
while (-not $sync.Stop) {
    $t = $clock2.Elapsed.TotalSeconds
        try {
        if ($watcher) {
            for ($n = 0; $n -lt 200; $n++) { $e = $null; try { $e = $watcher.WaitForNextEvent() } catch { break }; $more = $null; try { $more = Get-CimInstance Win32_Process -Filter "ProcessId=$($e.ProcessID)" -Property ExecutablePath, CommandLine } catch { }; Seen $e.ProcessID $e.ParentProcessID $e.ProcessName $more.ExecutablePath $more.CommandLine $false }
            for ($n = 0; $n -lt 200; $n++) { $e = $null; try { $e = $ender.WaitForNextEvent() } catch { break }; $p = $procs[[string]$e.ProcessID]; if ($p -and -not $p.End) { $p.End = [DateTime]::Now; if ($p.Path -and -not (& $isPlain $p.Path)) { Note 'end' $p 'Closed' } } }
        } elseif ($t -ge $next.list) {
            $next.list = $t + 2; $here = @{}; foreach ($p in @(Get-All)) { $here[[string]$p.ProcessId] = 1; Seen $p.ProcessId $p.ParentProcessId $p.Name $p.ExecutablePath $p.CommandLine $false }
            if ($here.Count) { foreach ($k in @($procs.Keys)) { $p = $procs[$k]; if (-not $here[$k] -and -not $p.End) { $p.End = [DateTime]::Now; if ($p.Path -and -not (& $isPlain $p.Path)) { Note 'end' $p 'Closed' } } } }
        }
        } catch { Say-Part 'programs' (Short $_) }
        try {
        if ($t -ge $next.auto) { $next.auto = $t + 4; $now = Get-Autos; Compare-Autos $autos $now; $autos = $now }
        } catch { Say-Part 'startup entries' (Short $_) }
        try {
        if ($t -ge $next.task) { $next.task = $t + 60; $now = Get-Tasks; if ($now.Count) { Compare-Autos $tasks $now; $tasks = $now }
            if ($null -ne $skip) { $mp = Get-MpPreference; foreach ($x in @($mp.ExclusionPath) + @($mp.ExclusionProcess)) { if ($x -and $skip -notcontains $x) { $skip += $x; foreach ($k in @($facts.Keys)) { if ($k -eq $x.ToLower() -or $k.StartsWith($x.ToLower().TrimEnd('\') + '\')) { Note 'tamper' $k "Defender was told to skip it: $x" } } } } } }
        } catch { Say-Part 'scheduled tasks' (Short $_) }
        try {
        if ($t -ge $next.net) {
            $next.net = $t + 5; $names = $null
            foreach ($c in @(Get-NetTCPConnection -State Established, SynSent -ErrorAction SilentlyContinue)) {
                $p = $procs[[string]$c.OwningProcess]; if (-not $p -or -not $p.Path -or (& $isPlain $p.Path) -or $c.RemoteAddress -match '^(127\.|0\.|::1|::$|192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.|fe80)') { continue }
                $k = "$($p.Path)|$($c.RemoteAddress)|$($c.RemotePort)"; if ($nets[$k]) { continue }; $nets[$k] = 1; if ($null -eq $names) { $names = @{}; foreach ($d in Get-DnsClientCache) { if ($d.Data) { $names[[string]$d.Data] = [string]$d.Entry } } }
                $r = Get-NetReason $names[[string]$c.RemoteAddress] $c.RemoteAddress $c.RemotePort; if ($r) { Note $r[0] $p $r[1] } elseif (-not $facts[$p.Path.ToLower()].Signed) { Note 'online' $p "Went online: $(if ($names[[string]$c.RemoteAddress]) { $names[[string]$c.RemoteAddress] } else { $c.RemoteAddress })" }
            } }
        } catch { Say-Part 'connections' (Short $_) }
        try {
        if ($native -and $t -ge $next.door) {
            $next.door = $t + 8; $aim = @{}; foreach ($p in $procs.Values) { if (-not $p.End -and $p.Name -match '^(lsass|chrome|msedge|brave|firefox|opera|Discord)\.exe$') { $aim[$p.Pid] = $p.Name } }
            if ($aim.Count) { foreach ($d in [Xaded.Doors]::Into([int[]]@($aim.Keys))) { $b = $d.Split('|'); $p = $procs[$b[0]]; $goal = $aim[[int]$b[1]]; if (-not $p -or -not $p.Path -or (& $isPlain $p.Path) -or $p.Name -eq $goal) { continue }; Note 'sensitive' $p "Can $(if ([int]$b[2] -band 0x10) { 'read' } else { 'change' }) the memory of $goal" }; Say-Part 'reaching into other programs' ([Xaded.Doors]::Problem) } }
        } catch { Say-Part 'reaching into other programs' (Short $_) }
        try {
        if ($native -and $t -ge $next.data) { $next.data = $t + 4; foreach ($f2 in $logins) { if (-not [IO.File]::Exists($f2)) { continue }; foreach ($id in [Xaded.Holders]::Of($f2)) { $p = $procs[[string]$id]; if ($p -and $p.Path -and -not (& $isPlain $p.Path) -and $p.Name -notmatch '^(chrome|msedge|brave|opera|firefox)\.exe$') { Note 'data' $p "Has a login file open: $([IO.Path]::GetFileName($f2))" } } } }
        } catch { Say-Part 'login files' (Short $_) }
        try {
        if ($t -ge $next.cpu) { $gap = $t - [double]$cpu.at; $next.cpu = $t + 30; $was = $cpu.v; $cpu = @{ at = $t; v = @{} }; foreach ($x in Get-Process) { try { $cpu.v[$x.Id] = $x.TotalProcessorTime.TotalSeconds } catch { } }; if ($was -and $gap -gt 5) { foreach ($k in $cpu.v.Keys) { if ($was.ContainsKey($k) -and ($cpu.v[$k] - $was[$k]) / $gap / [Environment]::ProcessorCount -gt 0.4) { $p = $procs[[string]$k]; if ($p -and $p.Path -and -not (& $isPlain $p.Path)) { Note 'busy' $p 'Used a lot of processor for half a minute' } } } } }
        } catch { Say-Part 'processor use' (Short $_) }
        try {
        if ($t -ge $next.sys) {   # what Windows and Sysmon wrote down since we last looked
            $next.sys = $t + 15; $from = $eventsFrom; $eventsFrom = [DateTime]::Now
            foreach ($e in @(Get-Log @{ LogName = 'System'; Id = 7045; StartTime = $from } 20)) { $x = Get-ExeIn ([string]$e.Properties[1].Value); if ($x) { Learn $x; if (-not (& $isPlain $x)) { Note 'persist' $x "New service: $($e.Properties[0].Value)" } } }
            foreach ($e in @(Get-Log @{ LogName = 'Microsoft-Windows-Windows Defender/Operational'; Id = 1121, 1122; StartTime = $from } 20)) { if ($e.Message -match '(?m)Process Name:\s*(\S.*\.exe)') { $x = $Matches[1].Trim(); Learn $x; if (-not (& $isPlain $x)) { Note 'sensitive' $x 'Defender stopped it from doing something risky' } } }
            foreach ($e in @(Get-Log @{ LogName = 'Microsoft-Windows-Sysmon/Operational'; Id = 8, 10; StartTime = $from } 200)) { $m = $e.Message; if ($m -match '(?m)^SourceImage:\s*(.+?)\s*$') { $a = $Matches[1]; if ($m -match '(?m)^TargetImage:\s*(.+?)\s*$') { $b = $Matches[1]; Learn $a; if ($b -match '\\(lsass|chrome|msedge|brave|firefox|opera|Discord)\.exe$' -and $a -ne $b -and -not (& $isPlain $a) -and ($e.Id -eq 8 -or $m -match '(?m)^GrantedAccess:\s*0x[0-9A-Fa-f]*[13579BDF][0-9A-Fa-f]\s*$')) { Note 'sensitive' $a "Reached into $([IO.Path]::GetFileName($b)) (Sysmon)" } } } }
        }
        } catch { Say-Part 'Windows event log' (Short $_) }
        try {
        foreach ($k in @($sync.Facts.Keys)) { $v = $sync.Facts[$k]; $sync.Facts.Remove($k); if ($facts[$k]) { foreach ($n in $v.Keys) { $facts[$k][$n] = $v[$n] } } }
        # old events and closed programs are forgotten, so a long session stays small
        while ($events.Count -gt 3000) { $events.RemoveAt(0) }; if ($procs.Count -gt 1500) { foreach ($k in @($procs.Keys)) { if ($procs[$k].End -and ([DateTime]::Now - $procs[$k].End).TotalMinutes -gt 60) { $procs.Remove($k) } } }
        foreach ($s in @(Get-Stories @($events.ToArray()) $facts)) { $k = "$($s.Path)|$($s.Id)|$($s.Confidence)|$(@($s.Kinds) -join ',')"; if (-not $told[$k]) { $told[$k] = 1; [void]$sync.Found.Add($s) } }
    } catch { $sync.Trouble = "$($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
    $sync.Beat = [DateTime]::Now; Start-Sleep -Milliseconds 700
}
foreach ($w in $watcher, $ender) { if ($w) { try { $w.Stop(); $w.Dispose() } catch { } } }
'@
$behave = @{ ps = $null; handle = $null; sync = $null; found = New-Object Collections.ArrayList; look = $null; since = $null; next = 0.0 }
function Start-Behave {
    if ($behave.handle -or $script:uninstalled) { return }
    $behave.sync = [hashtable]::Synchronized(@{ Stop = $false; Ready = $false; Count = 0; Source = ''; Parts = [hashtable]::Synchronized(@{}); Trouble = ''; Beat = $null; Native = $nativeCode; Facts = [hashtable]::Synchronized(@{}); Look = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); Found = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)); Recent = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList)) })
    [void][IO.Directory]::CreateDirectory($recordDir); $behave.ps = [powershell]::Create(); $behave.ps.Runspace.ThreadOptions = 'ReuseThread'; [void]$behave.ps.AddScript($watchCode).AddArgument($behave.sync).AddArgument([int]$PID).AddArgument($recordDir).AddArgument([bool]$settings.Offline); $behave.handle = $behave.ps.BeginInvoke(); $behave.since = Get-Date
}
function Stop-Behave { if ($behave.sync) { $behave.sync.Stop = $true } }
# Asks the normal scanner about a program that has no verified publisher, one at a time
function Update-Behave {
    if (-not $behave.handle) { if ($settings.BehaviorWatch -and -not $quietStart) { Start-Behave }; return }
    if ($behave.handle.IsCompleted) { try { [void]$behave.ps.EndInvoke($behave.handle) } catch { }; $behave.ps.Dispose(); $behave.handle = $null; if ($settings.BehaviorWatch) { $settings.BehaviorWatch = $false; Save-Settings; Say 'Behavior watch stopped by itself, so we turned it off. You can turn it on again in Tools.' }; return }
    if (-not $settings.BehaviorWatch) { Stop-Behave; return }; $s = $behave.sync
    if ($behave.look) { if ($behave.look.sync.Done -or $behave.look.handle.IsCompleted) { try { [void]$behave.look.ps.EndInvoke($behave.look.handle) } catch { }; $behave.look.ps.Dispose(); $r = $behave.look.sync.FileResult; if ($r) { $kinds = @($r.Rules | Where-Object { $_ -and -not $_.Excused -and $_.Strength -notin 'weak', 'context' } | ForEach-Object { $_.Group }); $s.Facts[$behave.look.path.ToLower()] = @{ Code = [bool]@($r.Labels).Count; Malicious = $r.Level -eq 'WARNING'; Typing = ($kinds -contains 'key-log' -and @($r.Rules | Where-Object { $_.Group -eq 'keyboard' }).Count -gt 0); Mines = $kinds -contains 'mining' } }; $behave.look = $null } }
    elseif ($s.Look.Count -and -not $script:scanning -and -not $script:fileChecking) {
        $path = [string]$s.Look[0]; $s.Look.RemoveAt(0); if (Test-Path -LiteralPath $path -PathType Leaf) { $j = @{ path = $path; sync = [hashtable]::Synchronized(@{ Queue = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'; Percent = 0.0; Text = ''; Done = $false; Cancel = $false; Failed = @(); FileResult = $null; FileError = $null }) }
            $own2 = @($env:XADED_EXE, $env:SELF, (Join-Path $env:LOCALAPPDATA 'XadedChecker')) | Where-Object { $_ }; $j.ps = [powershell]::Create(); [void]$j.ps.AddScript($scannerCode).AddArgument($j.sync).AddArgument('QuickScan').AddArgument([bool]$isAdmin).AddArgument($own2).AddArgument($path).AddArgument((Get-ScanOptions)); $j.handle = $j.ps.BeginInvoke(); $behave.look = $j }
    }
    while ($s.Found.Count) {
        $f = $s.Found[0]; $s.Found.RemoveAt(0); [void]$behave.found.Insert(0, $f)
        Save-Detections @([pscustomobject]@{ When = (Get-Date).ToString('o'); Source = 'behavior watch'; Name = $f.File; Path = $f.Path; Sha256 = (Get-FilePrint $f.Path); Verdict = $f.Verdict; Severity = $f.Severity; Confidence = $f.Confidence; Labels = @($f.Name); Reason = "$($f.Why) What happened: $(@($f.Line) -join '; ')"; Stronger = $f.Stronger; Weaker = $f.Weaker; Rules = @([pscustomobject]@{ Id = $f.Id; Rule = $f.Name; Group = 'behavior'; Strength = 'several events'; Evidence = (@($f.Kinds | ForEach-Object { $_ }) -join ', '); Excused = $false; Severity = $f.Severity; Confidence = $f.Confidence; Why = $f.Why; Stronger = $f.Stronger; Weaker = $f.Weaker }); Action = 'none, only reported' })
        if ($f.Confidence -ne 'low') { Add-Toast @{ Title = $f.Name; Tone = $(if ($f.Verdict -eq 'Malicious') { 'bad' } else { 'warn' }); Face = $(if ($f.Verdict -eq 'Malicious') { 'found' } else { 'annoyed' }); Line = $f.File; Sub = 'Several things it did fit together. See what happened.'; Life = 40; Buttons = @(@{ Id = 'see'; Text = 'Show me' }, @{ Id = 'later'; Text = 'Later' }); OnClick = { param($id, $spec) if ($id -eq 'see') { Show-App; Set-Page 'tools'; Open-Tool 'behave' } } } }
        if ($tool.id -eq 'behave') { $tool.rows = @(Get-BehaveRows); $script:uiVersion++ }
    }
    if ($tool.id -eq 'behave' -and $clock.Elapsed.TotalSeconds -ge $behave.next) { $behave.next = $clock.Elapsed.TotalSeconds + 3; $tool.rows = @(Get-BehaveRows); $script:uiVersion++ }
}
function Get-BehaveRows {
    $s = $behave.sync
    if (-not $settings.BehaviorWatch -or -not $s) { New-ToolRow 'info' 'Behavior watch is off' 'Turn it on and it keeps an eye on what programs do together over time: starting with Windows, hiding commands, reaching into your browser or Discord, turning off protection, and odd connections.' }
    elseif (-not $s.Ready) { New-ToolRow 'info' 'Getting ready...' 'Learning which programs are already open.' }
    else { New-ToolRow $(if ($behave.found.Count) { 'warn' } else { 'ok' }) $(if ($behave.found.Count) { "$(if ($behave.found.Count -eq 1) { '1 thing' } else { "$($behave.found.Count) things" }) to look at" } elseif ($s.Parts.Count -ge 5) { 'Watching, but Windows shows us very little here' } else { 'Watching, nothing suspicious so far' }) "$($s.Count) event$(if ($s.Count -ne 1) { 's' }) since $($behave.since.ToString('h:mm tt')). Source: $($s.Source).$(if (-not $isAdmin) { ' Run the app as administrator to see more.' })$(if ($s.Trouble) { " Last problem: $($s.Trouble)" })"
        if ($s.Parts.Count) { New-ToolRow 'warn' "$(if ($s.Parts.Count -eq 1) { '1 thing' } else { "$($s.Parts.Count) things" }) we can not see right now" "$(@($s.Parts.Keys | Sort-Object | ForEach-Object { "$($_): $($s.Parts[$_])" }) -join '. '). The rest still works." } }
    foreach ($f in @($behave.found | Select-Object -First 20)) {
        New-ToolRow $(if ($f.Verdict -eq 'Malicious' -or $f.Confidence -eq 'high') { 'bad' } else { 'warn' }) "$($f.File): $($f.Name)" "Risk if it is harmful: $($f.Severity). Confidence: $($f.Confidence), from $(@($f.Kinds).Count) different things it did. $($f.Why)$(if ($f.Signed) { " It is signed by $($f.Publisher)." })$(if ($f.From) { " It was opened by $($f.From)." })" 'check' 'Check file' $f.Path
        New-ToolRow 'info' 'What happened, in order' (@($f.Line) -join '   |   ') 'path' 'Show it' $f.Path; New-ToolRow 'info' 'What would change our mind' "More worried if: $($f.Stronger) Less worried if: $($f.Weaker)" }
    New-ToolRow 'info' 'What it never does' 'It never reads what you type, your messages, your screen or what is inside your files. It never closes a program or changes a setting. One thing alone, like being unsigned or using a lot of processor, never shows a warning.'
    if ($s) { foreach ($e in @($s.Recent.ToArray() | Select-Object -Last 25 | Sort-Object At -Descending)) { New-ToolRow 'info' "$(if ($e.Path) { [IO.Path]::GetFileName($e.Path) } else { 'Windows' })" "$($e.At.ToString('h:mm:ss tt')): $($e.What)" } }
    $file = Join-Path $recordDir 'behavior.jsonl'; if ([IO.File]::Exists($file)) { New-ToolRow 'info' 'Event log' 'Every program start and stop and everything above, kept only on this PC. The oldest lines are dropped when it gets big.' 'open' 'Open log' $file }
}
# ---------- Account lockdown, webhook reports, trust list, folder check, compare ----------
$lockSteps = @(
    @('Use your phone for this', 'If something is still on this PC, it can see new passwords too. The buttons open the right page so you know where to go.', '', '', ''),
    @('Email first (Google)', 'Your email can reset everything else. Sign out devices you do not know, then change the password.', 'uri', 'Google devices', 'https://myaccount.google.com/device-activity'),
    @('Email first (Microsoft or Outlook)', 'Change the password, then choose Sign me out everywhere under advanced security options.', 'uri', 'Microsoft security', 'https://account.microsoft.com/security'),
    @('Discord', 'User Settings > My Account > Change Password. That signs out every device. Then User Settings > Devices to double check, and Authorized Apps to remove apps you do not know.', 'uri', 'Open Discord', 'https://discord.com/channels/@me'),
    @('Roblox', 'Settings > Security: change the password, then log out of all other sessions. Check that your email and 2-step verification are still yours.', 'uri', 'Roblox security', 'https://www.roblox.com/my/account#!/security'),
    @('Steam', 'Account details > Authorized Devices: sign out everywhere. Also check for a Web API key you did not make, trade scammers use those.', 'uri', 'Steam account', 'https://store.steampowered.com/account/'),
    @('Epic Games', 'This help page shows how to sign out of all devices.', 'uri', 'Epic help', 'https://www.epicgames.com/help/en-US/account-c-202300000001645/account-security-c-202300000001755/how-do-i-sign-out-of-all-devices-and-all-signed-in-sessions-for-my-epic-games-account-a202300000014282'),
    @('Anything with money', 'eBay, PayPal, your bank, crypto wallets. Change the password and look for payments you did not make. Move crypto to a new wallet, not just a new password.', '', '', ''),
    @('Clean the PC, then change them again', 'Run a Full Check here and a Defender Offline scan. If something was found, change the important passwords once more after it is gone.', 'uri', 'Windows Security', 'windowsdefender://threat'))
$script:hooks = New-Object Collections.ArrayList
function Save-Hooks($found, $path) { foreach ($h in @($found)) { if (-not $h) { continue }; $bits = ([string]$h).Split([char[]]'|', 2); $url = "https://discord.com/$($bits[0])"; $from = if ($bits.Count -gt 1) { $bits[1] } else { [string]$path }; if (-not @($script:hooks | Where-Object { $_.Url -eq $url }).Count) { [void]$script:hooks.Add([pscustomobject]@{ Url = $url; Path = $from }) } } }
function Get-HookRows {
    New-ToolRow 'info' 'What this is' 'Stealers send what they take to a Discord webhook, which is a secret posting address. Reporting it lets Discord shut it down, which protects everyone else too.'
    $k = 0; foreach ($h in $script:hooks) { $id = if ($h.Url -match 'webhooks/(\d+)') { $Matches[1] } else { '?' }; New-ToolRow 'warn' "Webhook $id" "Found in $(if ($h.Path) { [IO.Path]::GetFileName($h.Path) } else { 'text you pasted' }). Not every webhook is bad: only report it if it came from a stealer." 'hook' 'Copy report' "$k"; $k++ }
    if (-not $script:hooks.Count) { New-ToolRow 'ok' 'No webhooks found yet' 'When a check finds one inside a suspicious file, it shows up here. You can also paste one.' }
    New-ToolRow 'info' 'Do not post in it or share it' 'Messing with it can tip off the owner. The report has everything Discord needs.' 'uri' 'How to report' 'https://discord.com/safety/how-to-report-content-to-discord'
}
function Copy-HookReport($k) {
    $h = $script:hooks[$k]; if (-not $h) { return }; $hash = ''; if ($h.Path -and (Test-Path -LiteralPath $h.Path -PathType Leaf)) { try { $hash = (Get-FileHash -LiteralPath $h.Path -Algorithm SHA256).Hash } catch { } }
    $text = "Hello, I am reporting a Discord webhook that is built into malware. It is used to receive stolen account data.`r`n`r`nWebhook: $($h.Url)`r`n$(if ($h.Path) { "Found inside this file: $([IO.Path]::GetFileName($h.Path))`r`n" })$(if ($hash) { "File fingerprint (SHA-256): $hash`r`n" })Date found: $((Get-Date).ToString('MMMM d, yyyy'))`r`n`r`nPlease disable the webhook and look into the server it belongs to. Thank you."
    try { [Windows.Forms.Clipboard]::SetText($text); Say 'Report copied. Discord''s report page is opening, paste it there.'; Start-Process 'https://discord.com/safety/how-to-report-content-to-discord' } catch { [void](Show-Message "Couldn't copy it: $($_.Exception.Message)") }
}
function Save-TrustInfo($path, $hides = $null) {
    try { $i = Get-Item -LiteralPath $path -Force -ErrorAction Stop; $h = Get-FilePrint $path
          if ($null -eq $hides) { $hides = ''; foreach ($line in @($settings.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 6 -and $p[0] -ieq $path) { $hides = $p[5] } } }
          $settings.TrustInfo = @(@($settings.TrustInfo | Where-Object { $_ -and ([string]$_).Split('|')[0] -ne $path }) + "$path|$h|$($i.LastWriteTimeUtc.Ticks)|$($i.Length)|$((Get-Date).ToString('yyyy-MM-dd'))|$(([string]$hides).Replace('|', '/'))"); Save-Settings } catch { }
}
function Get-TrustRows {
    New-ToolRow 'info' 'What trusting a file means' 'We hide the results you were shown, for that exact file and nothing else. The fingerprint (SHA-256) has to match. If the file changes, it is checked again like any other file. A folder, a file name or a publisher can never be trusted here.'
    $info = @{}; foreach ($line in @($settings.TrustInfo)) { $p = ([string]$line).Split('|'); if ($p.Count -ge 5) { $info[$p[0].ToLower()] = $p } }; $logged = Get-AuditedPrints
    foreach ($t in @($settings.Trusted)) {
        $name = [IO.Path]::GetFileName($t); $o = $info[([string]$t).ToLower()]
        if (-not (Test-Path -LiteralPath $t -PathType Leaf)) { New-ToolRow 'info' "$name is gone" "The file was moved or deleted. $t" 'undo' 'Remove' "t|$t"; continue }
        $now = Get-FilePrint $t; $same = $o -and $now -eq $o[1]; $who = ''; try { $sg = Get-AuthenticodeSignature -LiteralPath $t -ErrorAction Stop; $who = if ($sg.SignerCertificate) { "$($sigWords[[string]$sg.Status]). Publisher: $(Get-CertName $sg.SignerCertificate.Subject)" } else { 'Not signed' } } catch { }
        if ($same -and -not $logged[$now.ToUpper()]) { New-ToolRow 'warn' "$name was not trusted by you" "Something added it to the list without this app, so it is ignored. $t" 'undo' 'Remove' "t|$t"; continue }
        if ($same) { New-ToolRow 'ok' $name "Trusted on $($o[4]), unchanged. $who. Hides: $(if ($o.Count -ge 6 -and $o[5]) { $o[5].Replace(';', ', ') } else { 'only notes, nothing bad was found' }). SHA-256: $now. $t" 'undo' 'Stop trusting' "t|$t" }
        else { New-ToolRow 'warn' "$name changed, so it is not trusted anymore" "It was $($o[1]), now it is $now. $who. Check it, then trust it again if you updated it. $t" 'check' 'Check file' $t; New-ToolRow 'info' "Did you update $($name)?" 'Then trust the new version.' 'retrust' 'Trust again' $t }
    }
    if (-not @($settings.Trusted).Count) { New-ToolRow 'info' 'No trusted files yet' 'Add a file you know is safe, or right-click any result and choose Trust.' }
    $audit = Test-Audit; if ($audit.Count) { New-ToolRow $(if ($audit.Ok) { 'info' } else { 'warn' }) "Trust log: $($audit.Count) change$(if ($audit.Count -ne 1) { 's' })" $(if ($audit.Ok) { 'Every file you trusted or removed, with its fingerprint, signature and time. Nobody edited the log.' } else { 'Someone changed or removed lines in this log. Check that every trusted file here is really yours.' }) 'open' 'Open log' $auditLog }
}
$script:folderRows = @(); $script:compareRows = @(); $script:compareOld = ''
$script:ownPrint = ''; $script:realOther = $null
function Compare-RealCopy($path) { try { $h = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash; $script:realOther = @{ Name = [IO.Path]::GetFileName($path); Hash = $h; Same = ($script:ownPrint -and $h -eq $script:ownPrint) } } catch { [void](Show-Message "Couldn't read that file.") } }
function Get-RealRows {
    $exe = $env:XADED_EXE
    if (-not $exe -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { New-ToolRow 'info' 'You are running the script version' 'This works with XadedUnmask.exe. You can still compare two copies with the button above.' }
    else {
        if (-not $script:ownPrint) { try { $script:ownPrint = (Get-FileHash -LiteralPath $exe -Algorithm SHA256 -ErrorAction Stop).Hash } catch { New-ToolRow 'warn' 'Could not read the fingerprint' $_.Exception.Message; return } }
        New-ToolRow 'info' 'The fingerprint of the copy you are using' "$(($script:ownPrint -split '(.{8})' | Where-Object { $_ }) -join ' ')   (V$appVersion, build $appBuild, $('{0:N1}' -f ((Get-Item -LiteralPath $exe).Length / 1MB)) MB)"
        New-ToolRow 'info' 'Now check it on the official page' 'Drop XadedUnmask.exe on the official download page. Do not only trust the number here, because a fake app could show a fake number.'
    }
    if ($script:realOther) {
        if ($script:realOther.Same) { New-ToolRow 'ok' "$($script:realOther.Name) is identical to yours" 'Not a single letter is different.' }
        else { New-ToolRow 'warn' "$($script:realOther.Name) is different from yours" "It could be another version, a broken download or a fake. Check it on the official page before you open it. Its fingerprint: $(($script:realOther.Hash -split '(.{8})' | Where-Object { $_ }) -join ' ')" }
    }
}
function Set-FolderRows($r) {
    $rows = @($r.Rows); $bad = @($rows | Where-Object { $_.Level -eq 'WARNING' }); $look = @($rows | Where-Object { $_.Level -eq 'CHECK' }); $dark = @($rows | Where-Object { $_.Level -in 'PACKED', 'UNREAD' }); $fine = @($rows | Where-Object { $_.Level -eq 'FP' }); $out = @()
    $sum = "We looked at $('{0:N0}' -f $r.Checked) program(s), script(s) and archive(s). $('{0:N0}' -f $r.Other) other files, like pictures and text, cannot run by themselves.$(if ($r.Denied) { " $($r.Denied) folder(s) could not be opened." })$(if ($r.Cut) { ' It was a very big folder, so not everything was checked.' })"
    $out += if ($bad.Count) { New-ToolRow 'bad' "$($bad.Count) harmful file(s) in $($r.Name)" $sum } elseif ($look.Count) { New-ToolRow 'warn' "$($look.Count) file(s) worth a second look in $($r.Name)" $sum } elseif (-not $r.Checked) { New-ToolRow 'info' "No programs in $($r.Name)" $sum } elseif ($dark.Count) { New-ToolRow 'ok' "No harmful signs in $($r.Name)" "$sum $($dark.Count) file(s) could not be fully read, see below." } else { New-ToolRow 'ok' "$($r.Name) looks clean" $sum }
    foreach ($x in @(@($bad) + @($look) + @($dark) + @($fine) | Select-Object -First 150)) { $out += New-ToolRow $(switch ($x.Level) { 'WARNING' { 'bad' } 'CHECK' { 'warn' } 'FP' { 'ok' } default { 'info' } }) $(if ($x.Level -eq 'FP') { "$($x.Name): false positive" } else { $x.Name }) $x.Text 'check' 'Details' $x.Path }
    $script:folderRows = $out; $bad.Count -gt 0
}
# Bundled programs: what came along with things you installed
$jobBundle = @'
param($always)
foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall') {
    foreach ($key in Get-ChildItem -LiteralPath $k -ErrorAction SilentlyContinue) {
        $n = [string]$key.GetValue('DisplayName'); if (-not $n -or [string]$key.GetValue('SystemComponent') -eq '1') { continue }
        [pscustomobject]@{ Name = $n; Publisher = [string]$key.GetValue('Publisher'); Day = [string]$key.GetValue('InstallDate'); Shady = $n -match $always }
    }
}
'@
function Get-BundleRows($apps) {
    $apps = @($apps); $here2 = @{}; foreach ($a in $apps) { $here2[$a.Name] = 1 }; $shown = @{}; $any = $false
    foreach ($a in @($apps | Where-Object { $_.Shady })) {
        if ($shown[$a.Name]) { continue }; $shown[$a.Name] = 1; $any = $true
        $near = @($apps | Where-Object { $_.Day -and $_.Day -eq $a.Day -and $_.Name -ne $a.Name -and -not $_.Shady } | Select-Object -ExpandProperty Name -Unique); $with = if ($near.Count -gt 0 -and $near.Count -le 4) { " Installed the same day as $($near -join ', ')." } else { '' }
        New-ToolRow 'warn' $a.Name "Often added by other installers without people noticing. Not a virus, but remove it if you did not want it.$with" 'uri' 'Open Apps list' 'ms-settings:appsfeatures'
    }
    $ids = @($script:installs | Where-Object { $_[2] -eq 'live' } | ForEach-Object { $_[0] } | Select-Object -Unique); [array]::Reverse($ids)
    foreach ($id in @($ids | Select-Object -First 15)) {
        $g2 = @($script:installs | Where-Object { $_[0] -eq $id }); $main = $g2 | Where-Object { $_[5] -eq 'main' } | Select-Object -First 1; $extra = @($g2 | Where-Object { $_[5] -in 'extra', 'often', 'always' }); $help = @($g2 | Where-Object { $_[5] -in 'helper', 'same' })
        $when = ([DateTime]::Parse($main[1])).ToString('MMM d, h:mm tt'); $any = $true
        New-ToolRow $(if ($extra.Count) { 'info' } else { 'ok' }) "You installed $($main[3])" "$when.$(if (-not $extra.Count) { ' Nothing extra came with it.' })$(if ($help.Count) { " Normal helpers: $(@($help | ForEach-Object { $_[3] }) -join ', ')." })"
        foreach ($x in $extra) { if ($here2[$x[3]]) { New-ToolRow 'warn' "Came along: $($x[3])" "$(if ($x[4]) { "Made by $($x[4]). " })Added within a minute or two of $($main[3]). Remove it if you did not ask for it." 'uri' 'Open Apps list' 'ms-settings:appsfeatures' } else { New-ToolRow 'ok' "Came along: $($x[3])" 'You already removed it.' } }
    }
    if (-not $any) { New-ToolRow 'ok' 'No unwanted extras found' "We looked at $(@($apps | Select-Object -ExpandProperty Name -Unique).Count) installed programs. While this app is open, it also tells you when an installer adds more than you asked for." }
}

# Junk cleaner: only fixed places that programs fill with throwaway files, only files nobody touched for a week
$junkPlaces = @'
$week = [DateTime]::Now.AddDays(-7)
function Get-JunkPlaces($admin) {
    $l = $env:LOCALAPPDATA; $list = @()
    if ($l -and $env:TEMP -and $env:TEMP -like "$env:USERPROFILE\*" -and $env:TEMP -match '\\Temp(\\|$)') { $list += ,@('temp', 'Temporary files', 'Leftovers from installers and updates.', @($env:TEMP), '') }
    if ($admin -and $env:SystemRoot) { $list += ,@('wintemp', 'Windows temporary files', 'The same thing, for Windows itself.', @("$env:SystemRoot\Temp"), '') }
    if ($l) {
        $list += ,@('dumps', 'Crash reports', 'Saved when a program crashes. Only useful to whoever made it.', @("$l\CrashDumps", "$l\Microsoft\Windows\WER\ReportArchive", "$l\Microsoft\Windows\WER\ReportQueue"), '')
        $list += ,@('roblox', 'Roblox logs', 'Old text logs. Your settings and login are not in here.', @("$l\Roblox\logs"), 'RobloxPlayerBeta')
        $web = @(); foreach ($b in "$l\Google\Chrome\User Data", "$l\Microsoft\Edge\User Data", "$l\BraveSoftware\Brave-Browser\User Data") { if ([IO.Directory]::Exists($b)) { foreach ($p in [IO.Directory]::GetDirectories($b)) { if ([IO.Path]::GetFileName($p) -match '^(Default|Profile \d+)$') { $web += "$p\Cache\Cache_Data" } } } }
        if ($web.Count) { $list += ,@('web', 'Browser cache', 'Saved copies of pictures from websites. Your passwords, history and logins stay.', $web, '') }
    }
    if ($env:APPDATA) { $list += ,@('discord', 'Discord cache', 'Saved copies of pictures. Your login and messages stay.', @("$env:APPDATA\discord\Cache\Cache_Data"), '') }
    ,$list
}
# never follows a link to another folder
function Get-JunkFiles($root) {
    if (-not [IO.Directory]::Exists($root)) { return }
    $top = New-Object IO.DirectoryInfo($root); if ($top.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    $stack = New-Object Collections.Stack; $stack.Push($top); $n = 0
    while ($stack.Count -and $n -lt 200000) {
        try { foreach ($i in $stack.Pop().EnumerateFileSystemInfos()) {
            if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($i -is [IO.DirectoryInfo]) { $stack.Push($i) } elseif ($i.LastWriteTime -lt $week -and $i.CreationTime -lt $week) { $n++; $i }
        } } catch { }
    }
}
'@
$jobJunk = @'
param([bool]$admin, $downloads)
PLACES
function Size($b) { if ($b -ge 1GB) { '{0:N1} GB' -f ($b / 1GB) } elseif ($b -ge 1MB) { '{0:N0} MB' -f ($b / 1MB) } else { '{0:N0} KB' -f [Math]::Max(1, $b / 1KB) } }
$total = [long]0; $rows = @()
foreach ($p in (Get-JunkPlaces $admin)) {
    $sum = [long]0; $n = 0; foreach ($r in $p[3]) { foreach ($f in Get-JunkFiles $r) { $sum += $f.Length; $n++ } }
    if ($sum -lt 1MB) { continue }; $total += $sum
    $rows += Row 'info' "$($p[1]): $(Size $sum)" "$($p[2]) $('{0:N0}' -f $n) file(s), all older than a week." 'junk' 'Clean' "$($p[0])|$n|$(Size $sum)|$($p[1])"
}
# installers you already used: only setup files, only old ones
$old = @(Get-ChildItem -LiteralPath $downloads -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(exe|msi)$' -and $_.LastWriteTime -lt [DateTime]::Now.AddDays(-30) -and $_.CreationTime -lt [DateTime]::Now.AddDays(-30) } | Where-Object { $_.Extension -eq '.msi' -or $_.Name -match 'setup|install' -or "$($_.VersionInfo.FileDescription) $($_.VersionInfo.ProductName)" -match '\b(setup|installer|installation)\b' } | Sort-Object Length -Descending)
$sum = [long]0; foreach ($f in $old) { $sum += $f.Length }
$found = @($rows).Count + $old.Count
if (-not $found) { Row 'ok' 'Nothing worth cleaning' 'Your PC is already tidy.'; return }
Row 'ok' "About $(Size ($total + $sum)) can be cleaned" 'Pick what you want to clean. Nothing happens until you press a button and say yes.'
$rows
if ($old.Count) { Row 'info' "Old installers: $(Size $sum)" "$($old.Count) setup file(s) in Downloads, older than a month. These go to the Recycle Bin, so you can get them back." 'bin' $(if ($old.Count -gt 1) { 'Bin all' } else { 'Bin it' }) (@($old | ForEach-Object { $_.FullName }) -join '|')
    foreach ($f in @($old | Select-Object -First 25)) { Row 'info' "$($f.Name) ($(Size $f.Length))" "From $($f.LastWriteTime.ToString('MMM d, yyyy'))" 'bin' 'Bin it' $f.FullName } }
'@
$jobJunk = $jobJunk.Replace('PLACES', $junkPlaces)
$jobJunkClean = @'
param([bool]$admin, $id)
PLACES
$sum = [long]0; $n = 0; $kept = 0; $place = @((Get-JunkPlaces $admin) | Where-Object { $_[0] -eq $id })[0]
if ($place -and $place[4] -and (Get-Process -Name $place[4] -ErrorAction SilentlyContinue)) { Row 'warn' 'Close Roblox first' 'It is using these files right now.'; return }
foreach ($r in $place[3]) { foreach ($f in @(Get-JunkFiles $r)) { $size = $f.Length; try { $f.Delete(); $sum += $size; $n++ } catch { $kept++ } } }
[pscustomobject]@{ Sum = $sum; Count = $n; Kept = $kept }
'@
$jobJunkClean = $jobJunkClean.Replace('PLACES', $junkPlaces)
function Start-Junk { Start-ToolJob $jobJunk @([bool]$isAdmin, (Get-Downloads)) 'Looking for junk. This can take a moment...' $null }
function Clear-Junk($data) {
    $p = $data.Split('|')
    $answer = Show-FancyDialog 'Junk cleaner' "Clean $($p[2])?" "This removes $('{0:N0}' -f [int]$p[1]) file(s) from $($p[3]).`nThey do not go to the Recycle Bin. Files in use are left alone." @(
        @{ Text = 'CLEAN'; Note = 'Remove them'; Result = 'Yes'; From = @(0,190,240); To = @(124,77,255) },
        @{ Text = 'CANCEL'; Note = 'Keep everything'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form 20
    if ($answer -ne 'Yes') { return }
    Start-ToolJob $jobJunkClean @([bool]$isAdmin, $p[0]) "Cleaning $($p[3].ToLower())..." { param($out) $o = @($out)[0]; if ($o -and $null -ne $o.Sum) { Say "Cleaned $('{0:N0}' -f $o.Count) file(s), $('{0:N1}' -f ($o.Sum / 1MB)) MB.$(if ($o.Kept) { " $('{0:N0}' -f $o.Kept) in use were left alone." })"; $script:junkAgain = $true } else { $o } }
}
function Move-ToBin($paths) {
    $paths = @($paths | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }); if (-not $paths.Count) { Say 'Those files are not there anymore.'; Open-Tool 'junk'; return }
    $what = if ($paths.Count -eq 1) { [IO.Path]::GetFileName($paths[0]) } else { "$($paths.Count) old installers" }
    if ((Show-Message "Move $what to the Recycle Bin?`n`nYou can get it back from there." -Question) -ne 'Yes') { return }
    Add-Type -AssemblyName Microsoft.VisualBasic; $n = 0
    foreach ($f in $paths) { try { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($f, 'OnlyErrorDialogs', 'SendToRecycleBin'); $n++ } catch { } }
    Say "Moved $n file(s) to the Recycle Bin."; Open-Tool 'junk'
}

# Leftover finder: things that still point to programs you already removed
$jobLeft = @'
param([bool]$admin)
STARTS
# gone for sure: the drive is there and we were allowed to look inside the closest folder that still exists
function Test-Gone($path) {
    if ($path -notmatch '^[A-Za-z]:\\' -or $path -match '\\WindowsApps\\|[*?%]') { return $false }
    if ([IO.File]::Exists($path) -or [IO.Directory]::Exists($path)) { return $false }
    try { $drive = New-Object IO.DriveInfo($path.Substring(0, 1)); if (-not $drive.IsReady -or $drive.DriveType -ne 'Fixed') { return $false } } catch { return $false }
    $dir = [IO.Path]::GetDirectoryName($path)
    while ($dir) { if ([IO.Directory]::Exists($dir)) { try { foreach ($x in [IO.Directory]::EnumerateFileSystemEntries($dir)) { break }; return $true } catch { return $false } }; $dir = [IO.Path]::GetDirectoryName($dir) }
    $false
}
$rows = @(); $ErrorActionPreference = 'SilentlyContinue'
foreach ($i in $items) {
    if (-not $i.Enabled -or -not $i.Exe -or -not (Test-Gone $i.Exe)) { continue }
    $can = $i.Hive -eq 'HKCU' -or $admin
    $rows += Row 'info' "Startup entry: $($i.Title)" "The program it starts is gone. $($i.Exe)$(if (-not $can) { ' Run as administrator to turn it off.' })" $(if ($can) { 'left' }) 'Turn it off' "s|$($i.Hive)|$($i.Approved)|$($i.Name)|$($i.Title)"
}
foreach ($t in Get-ScheduledTask) {
    if ($t.State -eq 'Disabled' -or $t.TaskPath -like '\Microsoft\*' -or $t.TaskName -like 'XADED*') { continue }
    $exe = @($t.Actions | Where-Object { $_.Execute } | ForEach-Object { [Environment]::ExpandEnvironmentVariables([string]$_.Execute).Trim('"', ' ') }); if (-not $exe.Count -or @($exe | Where-Object { -not (Test-Gone $_) }).Count) { continue }
    $rows += Row 'info' "Scheduled task: $($t.TaskName)" "The program it runs is gone. $($exe[0])$(if (-not $admin) { ' Windows may ask for administrator rights to turn it off.' })" 'left' 'Turn it off' "t|$($t.TaskPath)|$($t.TaskName)"
}
$apps = @{}
$key = Get-Item 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules'
if ($key) { foreach ($n in $key.GetValueNames()) {
    $line = [string]$key.GetValue($n); if ($line -notmatch '\|Active=TRUE\|' -or $line -notmatch '\|App=([^|]+)') { continue }
    $app = [Environment]::ExpandEnvironmentVariables($Matches[1]); if (-not $apps.ContainsKey($app)) { $apps[$app] = @() }; $apps[$app] += $n
} }
foreach ($app in @($apps.Keys | Sort-Object)) { if (Test-Gone $app) { $rows += Row 'info' "Firewall rule: $([IO.Path]::GetFileName($app))" "Lets a program through that is gone. $app$(if (-not $admin) { ' Run as administrator to turn it off.' })" $(if ($admin) { 'left' }) 'Turn it off' "f|$([IO.Path]::GetFileName($app))|$($apps[$app] -join '|')" } }
foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall') {
    foreach ($a in Get-ChildItem -LiteralPath $k) {
        $n = [string]$a.GetValue('DisplayName'); $u = [Environment]::ExpandEnvironmentVariables([string]$a.GetValue('UninstallString')); if (-not $n -or $u -match 'msiexec' -or $u -notmatch '^"?([A-Za-z]:\\[^"]+?\.exe)') { continue }
        $un = $Matches[1]; if (Test-Gone $un) { $rows += Row 'info' "Still in your Apps list: $n" "Its uninstaller is gone, so the program was probably deleted by hand. $un" 'uri' 'Open Apps list' 'ms-settings:appsfeatures' }
    }
}
if ($rows.Count) { Row 'ok' "$($rows.Count) leftover(s) found" 'They are harmless clutter. Turning one off deletes nothing, and you can turn it back on in the Undo center.'; $rows | Select-Object -First 120 } else { Row 'ok' 'No leftovers found' 'Nothing on this PC points to a program that is gone.' }
'@
$jobLeft = $jobLeft.Replace("STARTS`r`n", "STARTS`n").Replace("STARTS`n", $startupLoader.Replace('@($items | Sort-Object @{ Expression = { -not $_.Enabled } }, Rank, Title)', '') + "`n")
function Set-Leftover($data, $on) {
    $p = $data.Split('|'); $title = ''
    try {
        switch ($p[0]) {
            's' { Set-StartupEnabled ([pscustomobject]@{ Hive = $p[1]; Approved = $p[2]; Name = $p[3]; Title = $p[4]; Enabled = (-not $on) }) $on; return }
            't' { $title = "Scheduled task: $($p[2])"; if ($on) { [void](Enable-ScheduledTask -TaskPath $p[1] -TaskName $p[2] -ErrorAction Stop) } else { [void](Disable-ScheduledTask -TaskPath $p[1] -TaskName $p[2] -ErrorAction Stop) } }
            'f' { $title = "Firewall rule: $($p[1])"; foreach ($n in @($p | Select-Object -Skip 2)) { Set-NetFirewallRule -Name $n -Enabled $(if ($on) { 'True' } else { 'False' }) -ErrorAction Stop } }
        }
        $settings.LeftOff = @(@($settings.LeftOff | Where-Object { $_ -and $_ -ne $data }) + $(if (-not $on) { $data }) | Where-Object { $_ }); Save-Settings
        Say "$title $(if ($on) { 'is on again.' } else { 'is off. Turn it back on any time in the Undo center.' })"
    } catch { [void](Show-Message "Windows did not allow that. Open Xaded Unmask as administrator and try again.`n`n$($_.Exception.Message)") }
}

# ---------- Tools page ----------
$toolList = @(
    @('folder', 'Folder check', 'Look through a whole folder at once', 0x1F4C2), @('compare', 'Compare versions', 'What changed between an old and new file', 0x2696), @('live', 'Live watch', 'See what a program does while it runs', 0x1F441),
    @('behave', 'Behavior watch', 'Links what programs do over time', 0x1F441), @('id', 'File identity', 'Who made it, signature and version', 0x1F4CB), @('vault', 'Quarantine', 'Files you locked away, and put them back', 0x1F512),
    @('real', 'Is my copy real?', 'Make sure this app is not a fake', 0x1F6E1), @('trust', 'Trust list', 'Files you trust, and if they changed', 0x1F512), @('lock', 'Account lockdown', 'Sign out everywhere, change passwords', 0x1F510), @('hook', 'Report a webhook', 'Help shut down a stealer', 0x1F4E3),
    @('score', 'Safety score', 'Your PC graded out of 100, with tips', 0x1F4AF), @('guide', 'What do I do now?', 'Step by step help if something was found', 0x1F198),
    @('link', 'Scam link checker', 'Paste a link before you open it', 0x1F517), @('discord', 'Discord safety', 'Looks for changes to Discord''s files', 0x1F4AC),
    @('snap', 'Before and after', 'See what an installer added to your PC', 0x1F4F7), @('camera', 'Webcam and mic', 'Which apps used them, and when', 0x1F3A5),
    @('browser', 'Browser hijack check', 'Changed homepage, search or proxy', 0x1F310), @('clip', 'Clipboard swap test', 'Is something swapping copied addresses?', 0x1F4CB),
    @('skip', 'Defender skip list', 'What Defender was told to ignore', 0x1F6E1), @('undo', 'Undo center', 'Everything this app changed, with undo', 0x21A9),
    @('bundle', 'Bundled programs', 'Extras that installers added', 0x1F381), @('junk', 'Junk cleaner', 'Old temp files, logs and installers', 0x1F9F9), @('left', 'Leftover finder', 'Bits of programs you removed', 0x1F9E9),
    @('recap', 'Weekly recap', 'Make a picture of your week to share', 0x1F4C5), @('level', 'Level and unlocks', 'Earn XP for themes, effects and outfits', 0x2B50),
    @('maker', 'Theme maker', 'Build a theme and share its code', 0x1F3A8), @('uninstall', 'Clean uninstall', 'Remove everything this app added', 0x1F5D1))
$toolsUi = @{ rects = @{}; hover = ''; width = 940; moving = { $tool.busy -or $tool.id -eq 'level' } }
$toolGroups = @(@('Is something wrong?', 'Find out, then fix it', (& $rgb 230 60 110), @('guide', 'lock', 'behave', 'vault', 'score', 'discord', 'browser', 'camera', 'clip', 'hook')),
                @('Before you click or install', 'Check first, relax later', (& $rgb 20 140 230), @('link', 'folder', 'id', 'compare', 'snap', 'live', 'trust', 'skip', 'real')),
                @('Tidy up', 'Clear out what you do not need', (& $rgb 20 150 105), @('bundle', 'junk', 'left')),
                @('Your app', 'Fun stuff and settings', (& $rgb 124 77 255), @('level', 'recap', 'maker', 'undo', 'uninstall')))
$toolColors = @{}; $k = 0
foreach ($c in @('behave', 230, 50, 95, 255, 125, 150), @('id', 20, 130, 215, 85, 195, 255), @('vault', 225, 95, 30, 255, 165, 80), @('real', 25, 150, 140, 90, 215, 200), @('bundle', 215, 55, 110, 255, 130, 170), @('junk', 20, 150, 105, 80, 220, 165), @('left', 60, 110, 225, 110, 165, 255), @('folder', 20, 130, 215, 85, 195, 255), @('compare', 145, 70, 220, 200, 140, 255), @('live', 15, 150, 120, 80, 220, 165), @('trust', 60, 110, 225, 110, 165, 255), @('lock', 225, 95, 30, 255, 165, 80), @('hook', 200, 55, 175, 245, 130, 220), @('guide', 230, 50, 95, 255, 125, 150), @('score', 15, 160, 115, 80, 220, 165), @('discord', 88, 101, 242, 140, 150, 255), @('camera', 225, 95, 30, 255, 165, 80), @('browser', 15, 130, 215, 85, 195, 255), @('clip', 145, 70, 220, 200, 140, 255), @('link', 10, 140, 200, 70, 210, 235), @('snap', 215, 55, 150, 255, 130, 200), @('skip', 40, 100, 215, 110, 165, 255), @('level', 235, 150, 10, 255, 205, 70), @('recap', 200, 55, 175, 245, 130, 220), @('maker', 120, 75, 250, 90, 200, 250), @('undo', 25, 150, 140, 90, 215, 200), @('uninstall', 115, 115, 140, 165, 165, 190)) { $toolColors[$c[0]] = @((& $rgb $c[1] $c[2] $c[3]), (& $rgb $c[4] $c[5] $c[6])) }
$tool = @{ id = ''; rows = @(); busy = ''; ps = $null; handle = $null; done = $null; input = '' }
$snapFile = Join-Path $env:APPDATA 'XadedChecker\snapshot.txt'
$clipTest = @{ step = -1; next = 0.0; saved = $null; bad = @() }
$clipSamples = @(@('Bitcoin', '1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa'), @('Ethereum', '0x000000000000000000000000000000000000dEaD'), @('Litecoin', 'LM2WMpR1Rp6j3Sa59cMXMs1SPzj9eXpGc1'))
function Start-ToolJob($code, $arguments, $busy, $done) {
    if ($tool.handle) { return }
    $param = if ($code -match '(?s)^\s*(param\([^\)]*\))') { $Matches[1] } else { '' }
    $tool.busy = $busy; $tool.done = $done; $tool.rows = @(); $tool.job = $tool.id
    $tool.ps = [powershell]::Create(); [void]$tool.ps.AddScript("$param`n$jobShared`n$($code.Substring($param.Length))")
    foreach ($a in $arguments) { [void]$tool.ps.AddArgument($a) }
    $tool.handle = $tool.ps.BeginInvoke()
}
function Update-Tool {
    if ($tool.handle -and $tool.handle.IsCompleted) {
        $out = @(); try { $out = @($tool.ps.EndInvoke($tool.handle)) } catch { $out = @(New-ToolRow 'warn' 'This tool hit a problem' $_.Exception.Message) }
        $tool.ps.Dispose(); $tool.handle = $null; $tool.busy = ''; $script:uiVersion++
        if ($tool.id -ne $tool.job) { if ($tool.done) { [void](& $tool.done $out) }; Open-Tool $tool.id; return }
        $tool.rows = if ($tool.done) { @(& $tool.done $out) } else { $out }; $script:uiVersion++
    }
    if ($script:junkAgain -and -not $tool.handle) { $script:junkAgain = $false; if ($tool.id -eq 'junk') { Open-Tool 'junk' } }
    Update-Live
    if ($clipTest.step -ge 0 -and $clock.Elapsed.TotalSeconds -ge $clipTest.next) { Step-ClipTest }
}
function Step-ClipTest {
    $n = $clipTest.step; $now = ''
    try { $now = [Windows.Forms.Clipboard]::GetText() } catch { }
    if ($n -gt 0 -and $now -ne $clipSamples[$n - 1][1]) { $clipTest.bad += ,@($clipSamples[$n - 1][0], $now) }
    if ($n -lt $clipSamples.Count) {
        try { [Windows.Forms.Clipboard]::SetText($clipSamples[$n][1]) } catch { }
        $clipTest.step++; $clipTest.next = $clock.Elapsed.TotalSeconds + 1.6; return
    }
    $clipTest.step = -1; $tool.busy = ''; $script:uiVersion++
    try { if ($clipTest.saved) { [Windows.Forms.Clipboard]::SetText($clipTest.saved) } else { [Windows.Forms.Clipboard]::Clear() } } catch { }
    if ($tool.id -ne 'clip') { return }
    $swapped = @($clipTest.bad | Where-Object { $_[1] -match '^(0x[0-9a-fA-F]{40}|bc1[0-9a-z]{20,}|ltc1[0-9a-z]{20,}|[13LM][1-9A-HJ-NP-Za-km-z]{25,40})$' })
    $tool.rows = if ($swapped.Count) { @(New-ToolRow 'bad' 'Something is swapping copied addresses!' "We copied a $($swapped[0][0]) address and it turned into $($swapped[0][1]). Do not send any crypto from this PC. Run a Full Check now.") + @(New-ToolRow 'info' 'What to do' 'Open "What do I do now?" on the Tools page and follow the steps.' 'tool' 'Open guide' 'guide') }
        elseif ($clipTest.bad.Count) { @(New-ToolRow 'warn' 'The clipboard changed during the test' 'It did not turn into another address, so this was probably a clipboard app or you copying something. Try once more without touching anything.' 'tool' 'Test again' 'clip') }
        else { @(New-ToolRow 'ok' 'Your clipboard is not being changed' 'We copied three test addresses and all of them stayed the same. Some malware waits, so still check the first and last letters of an address before you pay.') }
    Add-XP 5
}
function Add-UndoNote($kind, $text) { $settings.UndoLog = @(@("$((Get-Date).ToString('o'))|$kind|$text") + @($settings.UndoLog) | Where-Object { $_ } | Select-Object -First 60); Save-Settings }
$guideSteps = @(
    @('Lock the file away', 'Open your warnings, right-click each red result and choose Quarantine. It cannot run after that.', 'page', 'See warnings', 'warnings'),
    @('Use a different device for passwords', 'If something was watching this PC, it would see the new password too. Use your phone.', '', '', ''),
    @('Change your Roblox password and sign out everywhere', 'On your phone: Roblox Settings > Security > Log out of all other sessions. Turn on 2-step verification too.', 'uri', 'Roblox help', 'https://en.help.roblox.com/hc/en-us/articles/203313380'),
    @('Change your Discord password', 'Changing it signs out every device and makes a stolen login useless. Turn on two-factor too.', 'uri', 'Discord help', 'https://support.discord.com/hc/en-us/articles/218410947'),
    @('Then your email and anything with money', 'Email first, because it can reset everything else. Check for forwarding rules you did not make.', '', '', ''),
    @('Let Windows scan too', 'Open Windows Security and run a Full scan, or an Offline scan if things keep coming back.', 'uri', 'Open Windows Security', 'windowsdefender://threat'),
    @('Check again', 'Run a Full Check here. If it is clean twice in a row, you are in good shape.', 'page', 'Full Check', 'full'))
$guideTicks = @{}
function Compare-Snapshot($now) {
    $old = @{}; $n = 0
    foreach ($line in [IO.File]::ReadAllLines($snapFile)) { $i = $line.IndexOf("`t"); if ($i -lt 1) { continue }; $k = $line.Substring(0, $i); if (-not $old[$k]) { $old[$k] = New-Object 'Collections.Generic.List[string]' }; $old[$k].Add($line.Substring($i + 1)) }
    foreach ($k in @(@('Startup', 'Starts with Windows now', 'bad'), @('Extensions', 'New browser extension', 'warn'), @('Tasks', 'New scheduled task', 'warn'), @('Services', 'New background service', 'warn'), @('Programs', 'New program', 'info'), @('Files', 'New program file', 'info'))) {
        $had = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase); foreach ($v in $old[$k[0]]) { if ($v) { [void]$had.Add([string]$v) } }
        $new = @($now.($k[0]) | Where-Object { -not $had.Contains([string]$_) })
        $n += $new.Count
        foreach ($v in @($new | Select-Object -First 25)) { $file = [string]$v -match '^[A-Za-z]:\\'; New-ToolRow $k[2] $(if ($file) { "$($k[1]): $([IO.Path]::GetFileName($v))" } else { $k[1] }) $v $(if ($file) { 'path' } else { '' }) 'Show' $v }
        if ($new.Count -gt 25) { New-ToolRow 'info' "$($k[1]): $($new.Count - 25) more" 'Only the first 25 are listed.' }
    }
    if (-not $n) { New-ToolRow 'ok' 'Nothing new' "Nothing was added since your snapshot from $(([DateTime]::Parse($old['When'][0])).ToString('MMM d, h:mm tt'))." }
}
function Get-UndoRows {
    for ($k = 0; $k -lt $quarantine.Count; $k++) { New-ToolRow 'warn' "Locked away: $([IO.Path]::GetFileName([string]$quarantine[$k].Original))" $quarantine[$k].Original 'undo' 'Put back' "q|$k" }
    foreach ($s in @($settings.StartupOff)) { $p = ([string]$s).Split('|'); if ($p.Count -ge 4) { New-ToolRow 'info' "Startup app turned off: $($p[3])" 'It no longer starts with Windows.' 'undo' 'Turn back on' "s|$s" } }
    foreach ($d in @($settings.LeftOff)) { $p = ([string]$d).Split('|'); if ($p.Count -ge 3) { New-ToolRow 'info' $(if ($p[0] -eq 't') { "Scheduled task turned off: $($p[2])" } else { "Firewall rule turned off: $($p[1])" }) 'It pointed to a program that is gone.' 'undo' 'Turn back on' "l|$d" } }
    foreach ($t in @($settings.Trusted)) { New-ToolRow 'info' "Trusted: $([IO.Path]::GetFileName($t))" "Hidden from checks. $t" 'undo' 'Stop trusting' "t|$t" }
    foreach ($t in @($settings.Ignore)) { New-ToolRow 'info' "Folder skipped: $(Split-Path $t -Leaf)" $t 'undo' 'Check it again' "i|$t" }
    if ($settings.ContextMenu -and $env:XADED_EXE) { New-ToolRow 'info' 'Right-click menu entry' 'Adds "Check with XADED" when you right-click a file.' 'undo' 'Remove' 'm|' }
    if ([int]$settings.Schedule) { New-ToolRow 'info' 'Scheduled check' "Runs $(if ([int]$settings.Schedule -eq 1) { 'every day' } else { 'every Sunday' }) at 6 PM." 'undo' 'Turn off' 'c|' }
    foreach ($u in @($settings.UndoLog)) { $p = ([string]$u).Split([char[]]'|', 3); if ($p.Count -eq 3 -and $p[1] -eq 'skip') { New-ToolRow 'info' 'Removed from Defender''s skip list' "$($p[2].Split('|')[-1])  (add it back yourself in Windows Security if you need it)" 'uri' 'Open Windows Security' 'windowsdefender://threatsettings' } }
}
function Invoke-Undo($data) {
    $k = $data.Substring(0, 1); $v = $data.Substring(2)
    switch ($k) {
        'q' { Restore-FromQuarantine ([int]$v) }
        't' { Remove-Trusted $v }
        'i' { $settings.Ignore = @($settings.Ignore | Where-Object { $_ -ne $v }) }
        'l' { Set-Leftover $v $true }
        'm' { $settings.ContextMenu = $false; Set-ContextMenu $false }
        'c' { $settings.Schedule = 0; Update-Schedule }
        's' { $p = $v.Split('|'); Set-StartupEnabled ([pscustomobject]@{ Hive = $p[0]; Approved = $p[1]; Name = $p[2]; Title = $p[3]; Enabled = $false }) $true }
    }
    Save-Settings; $tool.rows = if ($tool.id -eq 'trust') { @(Get-TrustRows) } else { @(Get-UndoRows) }
}
function Start-Uninstall {
    $kept = if ($quarantine.Count) { "`nYour $($quarantine.Count) quarantined file(s) stay locked in their folder. Put them back first if you need them." } else { '' }
    $answer = Show-FancyDialog 'Clean uninstall' 'Remove everything?' "This removes the right-click entry, scheduled check, settings, history and badges, then closes the app. Startup apps you turned off stay off.$kept" @(
        @{ Text = 'REMOVE IT'; Note = 'Clean up and close'; Result = 'Yes'; From = @(255,95,150); To = @(190,40,110) },
        @{ Text = 'CANCEL'; Note = 'Keep everything'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form 60
    if ($answer -ne 'Yes') { return }
    Set-ContextMenu $false
    try { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue } catch { }
    if ($sguard.sync) { $sguard.sync.Stop = $true; [void]$sguard.handle.AsyncWaitHandle.WaitOne(5000) }
    if ($behave.handle) { Stop-Behave; [void]$behave.handle.AsyncWaitHandle.WaitOne(8000) }
    $script:uninstalled = $true   # stops anything from saving again
    try { Remove-Item -LiteralPath (Split-Path $settingsFile -Parent) -Recurse -Force -ErrorAction Stop } catch { }
    if ($env:XADED_EXE -and (Test-Path -LiteralPath $env:XADED_EXE)) { try { Start-Process -FilePath $env:XADED_EXE -ArgumentList "--cleanup $PID" } catch { } }
    [void](Show-Message ("All cleaned up. The last step is yours: delete XadedUnmask.exe.`n`nThanks for using Xaded Unmask!"))
    $script:forceClose = $true; $form.Close()
}
function Open-Tool($id) {
    $tool.id = $id; $tool.rows = @(); $toolsPanel.Jump(0)
    if ($tool.handle) { return }
    switch ($id) {
        'score' {
            $last = $history | Where-Object { ([string]$_.Kind) -notlike 'File:*' -and -not $_.Stopped } | Select-Object -First 1
            if (-not $startup.items.Count) { Start-StartupLoad }
            $run = 0; foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') { $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue; if ($key) { $run += $key.ValueCount } }
            $on = if ($startup.items.Count) { @($startup.items | Where-Object { $_.Enabled }).Count } else { $run }
            Start-ToolJob $jobScore @([int]$on, [int]$(if ($last) { ((Get-Date) - (Get-HistoryTime $last)).TotalDays } else { -1 }), [bool]($last -and $last.Clean)) 'Grading your PC...' $null
        }
        'discord' { Start-ToolJob $jobDiscord @() 'Looking at Discord''s files...' $null }
        'camera' { Start-ToolJob $jobCamera @() 'Reading the webcam and mic log...' $null }
        'browser' { Start-ToolJob $jobBrowser @() 'Looking at your browsers...' $null }
        'skip' { Start-ToolJob $jobSkipList @([bool]$isAdmin) 'Reading Defender''s list...' $null }
        'undo' { $tool.rows = @(Get-UndoRows) }
        'bundle' { Start-ToolJob $jobBundle @($bundleAlways) 'Looking at your installed programs...' { param($out) Get-BundleRows $out } }
        'junk' { Start-Junk }
        'left' { Start-ToolJob $jobLeft @([bool]$isAdmin) 'Looking for leftovers...' $null }
        'folder' { $tool.rows = @($script:folderRows) }
        'compare' { $tool.rows = @($script:compareRows) }
        'live' { $tool.rows = @(Get-LiveRows) }
        'trust' { $tool.rows = @(Get-TrustRows) }
        'behave' { $tool.rows = @(Get-BehaveRows) }
        'id' { $tool.rows = @(Get-IdRows) }
        'vault' { $tool.rows = @(Get-VaultRows) }
        'real' { $tool.rows = @(Get-RealRows) }
        'hook' { $tool.rows = @(Get-HookRows) }
    }
    $script:uiVersion++
}
function Get-ToolButtons {
    switch ($tool.id) {
        'link' { ,@('link', 'Paste a link') }
        'folder' { ,@('folder', 'Choose a folder') }
        'compare' { ,@('compare', 'Pick the two files') }
        'live' { if ($live.on) { if (-not $live.stopping) { ,@('live-stop', 'Stop and show results') } } else { ,@('live-start', 'Start watching') } }
        'trust' { ,@('trust-add', 'Add a file') }
        'behave' { if ($settings.BehaviorWatch) { ,@('behave-off', 'Turn it off') } else { ,@('behave-on', 'Turn it on') } }
        'id' { ,@('id-pick', 'Pick a file'); if ($idTool.id -and -not $settings.Offline) { ,@('id-ask', $(if ($idTool.rep.Count) { 'Ask again' } else { 'Look it up online' })); ,@('id-key', 'VirusTotal key') } }
        'vault' { ,@('vault-add', 'Lock a file away') }
        'real' { if ($script:ownPrint) { ,@('real-copy', 'Copy my fingerprint') }; ,@('real-pick', 'Compare another copy'); if ($officialUrl) { ,@('real-page', 'Open the download page'); if (-not $settings.Offline) { ,@('real-new', 'Look for updates') } } }
        'hook' { ,@('hook-paste', 'Paste a webhook') }
        'clip' { if ($clipTest.step -lt 0) { ,@('clip', 'Start the test') } }
        'snap' { ,@('snap-before', $(if (Test-Path -LiteralPath $snapFile) { 'Take a new "before" snapshot' } else { '1. Take a snapshot' })); if (Test-Path -LiteralPath $snapFile) { ,@('snap-after', '2. Show what changed') } }
        'recap' { ,@('recap', 'Make my recap card') }
        'uninstall' { ,@('uninstall', 'Uninstall...') }
        'maker' { ,@('mk-copy', 'Copy theme code'); ,@('mk-paste', 'Paste a code'); ,@('mk-use', 'Use this theme') }
        { $_ -in 'score', 'discord', 'camera', 'browser', 'skip', 'bundle', 'junk', 'left' } { if (-not $tool.busy) { ,@('again', 'Check again') } }
    }
}
$toolAbout = @{
    behave = 'Watches real Windows events and links the ones that belong together. Several different things have to fit before it says anything, and it only tells you. It works while this app is open.'
    id = 'Shows who made a file and if that can be proven. A signature does not make a file safe, and no signature does not make it bad.'
    vault = 'Files you locked away. Before one goes back, we check that it is exactly the same file. Windows files can never be moved here.'
    real = 'Every file has a fingerprint. If one letter inside it changes, the whole fingerprint changes. The official download page shows what it should be.'
    bundle = 'Installers sometimes add other programs without making it clear. This lists what came along, so you can remove what you did not want.'
    junk = 'Finds files that programs left behind and nobody has touched for a week. Your own documents, photos and games are never looked at. Nothing is removed until you say yes.'
    left = 'Finds things that still point to programs you already removed. They are harmless, but they slow down startup and make lists messy.'
    folder = 'Pick a folder, or drop one anywhere on this window. Every program, script and archive inside it is looked at, even in subfolders. Good for unpacked cheats and modpacks.'
    compare = 'Pick the old file, then the new one. You see what the new version can do that the old one could not, and which web addresses were added.'
    live = 'Watches for new programs, files, startup entries and connections while you run something. It shows what happened. It cannot stop it.'
    trust = 'You trust exact files, by their fingerprint. Other files in the same folder, or a new file with the same name, are still checked. If a trusted file changes, you get told.'
    lock = 'Do this if a stealer ran on your PC. Tick each step as you go.'
    hook = 'If a stealer has a Discord webhook inside, this helps you report it.'
    link = 'Copy the link (do not open it), press the button and paste it. The check happens on your PC and the link is never visited.'
    clip = 'Some malware waits until you copy a crypto address and swaps in the thief''s. This copies three public test addresses and sees if they change. Takes about 5 seconds. Whatever text you had copied is put back.'
    snap = 'Take a snapshot, install the thing you are unsure about, then come back to see the startup apps, services, tasks, extensions and program files it added. Installing something risky is still risky. This only shows what it did.'
    recap = 'Makes a picture with your checks, files checked and threats from the last 7 days. It is saved to Downloads and copied, ready to paste into Discord.'
    uninstall = 'Removes the right-click entry, the scheduled check, and your settings, history and badges. Quarantined files are never deleted.'
    undo = 'Everything Xaded Unmask changed on this PC. Nothing here is permanent.'
    guide = 'Take a breath, this is fixable. Tick each step as you go.'
    score = 'How well protected this PC is right now. It is a guide, not a guarantee.'
    discord = 'Stealers like to hide inside Discord''s own files, so they start every time Discord does.'
    camera = 'Every app Windows recorded using your webcam or microphone, newest first.'
    browser = 'Hijackers change where your browser goes so they can show ads or steal logins.'
    skip = 'Cheats often ask you to add an exclusion. Anything on this list can hide from Defender completely.'
    level = 'Checks, badges and daily visits earn XP. Everything you already had stays free.'
    maker = 'Click a color to change it. Send the code to a friend and they can paste it here.'
}
$toolsPanel = New-ScrollPage $toolsUi {
    param($g, $x0, $width)
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft)
    $wrap = New-Object Drawing.StringFormat; $y = 20
    if (-not $tool.id) {
        Draw-Hero $g $x0 $y $width 'Tools' 'Things a normal scan can''t tell you. Is that link a scam? Did something change Discord? Who used your webcam?'; $y += 150
        $cols = if ($width -ge 840) { 3 } else { 2 }; $cw = [int](($width - 14 * ($cols - 1)) / $cols)
        foreach ($sec in $toolGroups) {
                        $g.DrawString($sec[0], $settingsHead, $ink, [single]$x0, [single]$y); $hw = $g.MeasureString($sec[0], $settingsHead).Width
            $g.DrawString($sec[1], $cardBody, $soft, [single]($x0 + 6 + $hw), [single]($y + 6)); $y += 40; $k = 0
            foreach ($id in $sec[3]) {
                $t = $toolList | Where-Object { $_[0] -eq $id } | Select-Object -First 1; $col = @($theme.Accent, $theme.Accent)
                $cx = $x0 + ($k % $cols) * ($cw + 14); $cy = $y + [Math]::Floor($k / $cols) * 110
                Draw-Card $g $cx $cy $cw 98 $col[0]
                Draw-Tile $g ($cx + 16) ($cy + 22) 54 $col[0] $col[1] (Icon $t[3])
                $g.DrawString($t[1], $cardTitle, $ink, [single]($cx + 82), [single]($cy + 17))
                $g.DrawString($t[2], $cardBody, $soft, (New-Object Drawing.RectangleF(($cx + 82), ($cy + 42), ($cw - 96), 46)))
                $toolsUi.rects["open:$id"] = New-Object Drawing.Rectangle([int]$cx, [int]$cy, $cw, 98); $k++
            }
            $y += [Math]::Ceiling($sec[3].Count / $cols) * 110 + 16
        }
        $ink.Dispose(); $soft.Dispose(); return ($y + 10)
    }
    $about = $toolList | Where-Object { $_[0] -eq $tool.id } | Select-Object -First 1
    [void](Draw-PagePill $g $toolsUi 'back' '< All tools' $x0 $y $false); $y += 46
    $g.DrawString($about[1], $pageHead, $ink, [single]$x0, [single]$y); $y += 42
    $h = $g.MeasureString($toolAbout[$tool.id], $zoneSmall, [int]$width).Height
    $g.DrawString($toolAbout[$tool.id], $zoneSmall, $soft, (New-Object Drawing.RectangleF(($x0 + 2), $y, $width, ($h + 4)))); $y += $h + 16
    if ($tool.id -eq 'maker') { $y = Draw-ThemeMaker $g $x0 $y $width $ink $soft }
    if ($tool.id -eq 'level') { $y = Draw-Levels $g $x0 $y $width $ink $soft }
    $bx = $x0
    foreach ($b in @(Get-ToolButtons)) { $bx += (Draw-PagePill $g $toolsUi "do:$($b[0])" $b[1] $bx $y ($b[0] -eq 'uninstall')) + 10 }
    if ($bx -ne $x0) { $y += 48 }
    if ($tool.busy) {
        $spin = New-Object Drawing.Pen($theme.Accent, 4); $spin.StartCap = 'Round'; $spin.EndCap = 'Round'
        $g.DrawArc($spin, [single]($x0 + 4), [single]$y, 26, 26, [single](($clock.Elapsed.TotalSeconds * 300) % 360), 100); $spin.Dispose()
        $g.DrawString($tool.busy, $cardTitle, $ink, [single]($x0 + 42), [single]($y + 2)); $y += 48
    }
    $rows = @($tool.rows)
    $ticks = $tool.id -in 'guide', 'lock'
    if ($ticks) { $n = 0; $rows = @($(if ($tool.id -eq 'lock') { $lockSteps } else { $guideSteps }) | ForEach-Object { New-ToolRow $(if ($guideTicks["$($tool.id)$n"]) { 'ok' } else { 'info' }) "$($n + 1). $($_[0])" $_[1] $_[2] $_[3] $_[4]; $n++ }) }
    if ($tool.id -eq 'undo' -and -not $rows.Count) { $rows = @(New-ToolRow 'ok' 'Nothing to undo' 'This app has not changed anything yet.') }
    for ($k = 0; $k -lt $rows.Count; $k++) {
        $r = $rows[$k]
        if ($r.Tone -eq 'score') {
            $score = [int]$r.Data; if ($score -lt 0) { $g.DrawString('Not enough to give a fair grade: too much could not be read.', $cardTitle, $ink, [single]($x0 + 2), [single]$y); $y += 38; continue }
            $c = if ($score -ge 85) { [Drawing.Color]::FromArgb(35,165,105) } elseif ($score -ge 60) { [Drawing.Color]::FromArgb(215,150,20) } else { [Drawing.Color]::FromArgb(225,60,95) }
            $grade = if ($score -ge 95) { 'A+' } elseif ($score -ge 85) { 'A' } elseif ($score -ge 75) { 'B' } elseif ($score -ge 60) { 'C' } elseif ($score -ge 40) { 'D' } else { 'F' }
            $base = New-Object Drawing.Pen([Drawing.Color]::FromArgb(40, $c), 14); $arc = New-Object Drawing.Pen($c, 14); $arc.StartCap = 'Round'; $arc.EndCap = 'Round'
            $g.DrawArc($base, [single]($x0 + 16), [single]($y + 8), 120, 120, 135, 270); $g.DrawArc($arc, [single]($x0 + 16), [single]($y + 8), 120, 120, 135, [single][Math]::Max(1, 270 * $score / 100)); $base.Dispose(); $arc.Dispose()
            $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'
            $g.DrawString([string]$score, $pageHead, $ink, (New-Object Drawing.RectangleF(($x0 + 16), ($y + 8), 120, 116)), $mid)
            $g.DrawString("Grade: $grade", $pageHead, $ink, [single]($x0 + 164), [single]($y + 32))
            $g.DrawString($(if ($score -ge 85) { 'Nice, this PC is well protected.' } elseif ($score -ge 60) { 'Pretty good. Fix the yellow and red ones below.' } else { 'Let''s fix the red ones first.' }), $zoneSmall, $soft, [single]($x0 + 166), [single]($y + 74)); $y += 144; continue
        }
        $act = if ($r.Act) { [int]$g.MeasureString($r.ActText, $cardBody).Width + 46 } else { 0 }
        $left = if ($ticks) { 54 } else { 22 }; $room = [int]($width - $left - 16 - $act)
        $th = $g.MeasureString($r.Title, $cardTitle, $room).Height; $bh = if ($r.Text) { $g.MeasureString($r.Text, $cardBody, $room).Height } else { 0 }
        $h = [Math]::Max(52, $th + $bh + 24)
        $card = Get-Rounded $x0 $y $width $h 20
        $fill = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(236, 255, 255, 255)); $g.FillPath($fill, $card); $fill.Dispose()
        $c = switch ($r.Tone) { 'bad' { [Drawing.Color]::FromArgb(225,60,95) } 'warn' { [Drawing.Color]::FromArgb(215,150,20) } 'ok' { [Drawing.Color]::FromArgb(35,165,105) } default { [Drawing.Color]::FromArgb(95,130,235) } }
        $sb = New-Object Drawing.SolidBrush($c)
        if ($ticks) {
            $done = [bool]$guideTicks["$($tool.id)$k"]; $ring = New-Object Drawing.Pen($c, 2.5); if ($done) { $g.FillEllipse($sb, [single]($x0 + 16), [single]($y + $h / 2 - 12), 24, 24) }; $g.DrawEllipse($ring, [single]($x0 + 16), [single]($y + $h / 2 - 12), 24, 24); $ring.Dispose()
            if ($done) { $mark = New-Object Drawing.Pen([Drawing.Color]::White, 2.5); $my = $y + $h / 2; $g.DrawLines($mark, [Drawing.PointF[]]@((New-Object Drawing.PointF(($x0 + 22), $my)), (New-Object Drawing.PointF(($x0 + 27), ($my + 5))), (New-Object Drawing.PointF(($x0 + 34), ($my - 6))))); $mark.Dispose() }
            $toolsUi.rects["tick:$k"] = New-Object Drawing.Rectangle([int]$x0, [int]$y, ($room + 50), [int]$h)
        } else { $saved = $g.Save(); $g.SetClip($card, [Drawing.Drawing2D.CombineMode]::Intersect); $g.FillRectangle($sb, [single]$x0, [single]$y, 7, [single]$h); $g.Restore($saved) }
        $sb.Dispose(); $card.Dispose()
        $ty = $y + ($h - $th - $bh) / 2
        $g.DrawString($r.Title, $cardTitle, $ink, (New-Object Drawing.RectangleF(($x0 + $left), $ty, $room, ($th + 2))))
        if ($r.Text) { $g.DrawString($r.Text, $cardBody, $soft, (New-Object Drawing.RectangleF(($x0 + $left), ($ty + $th), $room, ($bh + 4)))) }
        if ($act) { [void](Draw-PagePill $g $toolsUi "row:$k" $r.ActText ($x0 + $width - $act) ($y + $h / 2 - 16) $false) }
        $y += $h + 8
    }
    $tool.shown = $rows
    $ink.Dispose(); $soft.Dispose(); $y + 30
}
$toolsPanel.Add_MouseClick({
    $hit = Get-PageHit $toolsPanel $_.Location
    # a step's button sits beside its tick area, so buttons are looked at first
    if (-not $hit) { return }
    Play-Sound 'tab'
    if ($hit -like 'open:*') { Open-Tool $hit.Substring(5) }
    elseif ($hit -eq 'back') { $tool.id = ''; $tool.rows = @(); $toolsPanel.Jump(0) }
    elseif ($hit -like 'tick:*') { $k = [int]$hit.Substring(5); $guideTicks["$($tool.id)$k"] = -not $guideTicks["$($tool.id)$k"] }
    elseif ($hit -like 'mk:*') { Edit-MakerColor ([int]$hit.Substring(3)) }
    elseif ($hit -like 'fit:*') { $k = [int]$hit.Substring(4); if (Test-Unlocked 'outfit' $k) { $settings.Outfit = $k; Save-Settings } else { Say "That outfit unlocks at level $($outfits[$k][1])." } }
    elseif ($hit -like 'do:*') {
        switch ($hit.Substring(3)) {
            'again' { Open-Tool $tool.id }
            'link' { $guess = ''; try { $guess = [Windows.Forms.Clipboard]::GetText().Trim() } catch { }; if ($guess -notmatch '^\S{4,400}$' -or $guess -notmatch '\.') { $guess = '' }
                     $link = Ask-Text 'Scam link checker' 'Paste the link here. It will not be opened.' $guess; if ($link) { $tool.rows = @(New-ToolRow 'info' 'Checked' $link) + @(Test-Link $link); Add-XP 2 } }
            'clip' { $clipTest.saved = $null; $clipTest.bad = @(); try { $clipTest.saved = [Windows.Forms.Clipboard]::GetText() } catch { }; $clipTest.step = 0; $clipTest.next = 0; $tool.rows = @(); $tool.busy = 'Testing. Please don''t copy anything for a few seconds...' }
            'snap-before' { Start-ToolJob $jobSnapshot @() 'Taking a snapshot. This can take a minute...' { param($out) $s = $out[0]; $lines = New-Object 'Collections.Generic.List[string]'; $lines.Add("When`t$((Get-Date).ToString('o'))"); foreach ($k in 'Startup', 'Extensions', 'Tasks', 'Services', 'Programs', 'Files') { foreach ($v in $s.$k) { $lines.Add("$k`t$v") } }; [void](New-Item -ItemType Directory -Force -Path (Split-Path $snapFile -Parent)); [IO.File]::WriteAllLines($snapFile, $lines); New-ToolRow 'ok' 'Snapshot saved' "Remembered $($s.Files.Count) program files, $($s.Startup.Count) startup apps, $($s.Programs.Count) programs and $($s.Extensions.Count) extensions. Install the thing now, then press Show what changed." } }
            'snap-after' { Start-ToolJob $jobSnapshot @() 'Comparing with your snapshot...' { param($out) Compare-Snapshot $out[0] } }
            'recap' { Save-RecapCard }
            'folder' { $pick = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = 'Pick the folder to check'; ShowNewFolderButton = $false }; if ($pick.ShowDialog($form) -eq 'OK') { Start-FileCheck $pick.SelectedPath } }
            'compare' {
                $kinds = 'Programs and archives|*.exe;*.dll;*.scr;*.bat;*.cmd;*.ps1;*.vbs;*.js;*.jar;*.py;*.msi;*.zip;*.rar;*.7z|All files|*.*'
                $one = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = '1 of 2: pick the OLD version'; Filter = $kinds }; if ($one.ShowDialog($form) -ne 'OK') { return }
                $two = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = '2 of 2: pick the NEW version'; Filter = $kinds }; if ($two.ShowDialog($form) -ne 'OK') { return }
                Start-FileCheck $two.FileName $one.FileName
            }
            'behave-on' { $settings.BehaviorWatch = $true; Save-Settings; if (-not $behave.handle) { Start-Behave }; Say 'Behavior watch is on. It works while this app is open.'; $tool.rows = @(Get-BehaveRows) }
            'behave-off' { $settings.BehaviorWatch = $false; Save-Settings; Stop-Behave; Say 'Behavior watch is off.'; $tool.rows = @(Get-BehaveRows) }
            'id-pick' { $pick = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Pick a file to look at'; Filter = 'All files|*.*' }; if ($pick.ShowDialog($form) -eq 'OK') { Open-Identity $pick.FileName } }
            'id-ask' { Start-RepLookup }
            'id-key' { Set-VtKey }
            'vault-add' { $pick = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Pick a file to lock away'; Filter = 'All files|*.*' }; if ($pick.ShowDialog($form) -eq 'OK') { Move-ToQuarantine $pick.FileName; $tool.rows = @(Get-VaultRows) } }
            'live-start' { Start-Live; $tool.rows = @(Get-LiveRows) }
            'live-stop' { Stop-Live; $tool.rows = @(Get-LiveRows) }
            'real-copy' { try { [Windows.Forms.Clipboard]::SetText($script:ownPrint); Say 'Copied the fingerprint of your copy.' } catch { } }
            'real-new' { Say 'Looking for a newer version...'; Start-UpdateCheck -Manual }
            'real-page' { try { Start-Process $officialUrl } catch { } }
            'real-pick' {
                $pick = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Pick another copy of Xaded Unmask'; Filter = 'Programs|*.exe|All files|*.*' }; if ($pick.ShowDialog($form) -ne 'OK') { return }
                Compare-RealCopy $pick.FileName; $tool.rows = @(Get-RealRows)
            }
            'trust-add' { $pick = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Pick a file you know is safe'; Filter = 'All files|*.*' }; if ($pick.ShowDialog($form) -eq 'OK') { Add-Trusted $pick.FileName; $tool.rows = @(Get-TrustRows) } }
            'hook-paste' { $text = Ask-Text 'Report a webhook' 'Paste the webhook address. It will not be opened.'; if ($text) { if ($text -match 'api/webhooks/\d{17,20}/[\w-]{40,}') { Save-Hooks $Matches[0] ''; $tool.rows = @(Get-HookRows) } else { [void](Show-Message "That isn't a full Discord webhook. They look like discord.com/api/webhooks/numbers/letters.") } } }
            'uninstall' { Start-Uninstall }
            'mk-copy' { try { [Windows.Forms.Clipboard]::SetText((Get-ThemeCode)); Say "Copied your theme code: $(Get-ThemeCode)" } catch { } }
            'mk-paste' { $code = Ask-Text 'Theme maker' 'Paste a theme code (it starts with XC-).'; if ($code) { if (Set-ThemeCode $code) { Apply-Theme 'My theme' } else { [void](Show-Message ("That isn't a theme code. They look like XC-7C4DFF-00C8FF-0E0A22.")) } } }
            'mk-use' { [void](Set-ThemeCode (Get-ThemeCode)); Apply-Theme 'My theme' }
        }
    }
    elseif ($hit -like 'row:*') {
        $r = @($tool.shown)[[int]$hit.Substring(4)]; if (-not $r) { return }
        switch ($r.Act) {
            'path' { if (Test-Path -LiteralPath $r.Data) { Start-Process explorer.exe "/select,`"$($r.Data)`"" } else { Say 'That file is not there anymore.' } }
            'uri' { try { Start-Process $r.Data } catch { } }
            'tool' { if ($r.Data -eq 'clip') { $tool.rows = @(); } ; Open-Tool $r.Data }
            'page' { if ($r.Data -eq 'warnings') { Show-Filter 'WARNING'; Set-Page 'results' } else { $view.checkType = 'FullScan'; Set-Page 'check' } }
            'undo' { Invoke-Undo $r.Data }
            'check' { Start-FileCheck $r.Data }
            'hook' { Copy-HookReport ([int]$r.Data) }
            'junk' { Clear-Junk $r.Data }
            'bin' { Move-ToBin $r.Data.Split('|') }
            'left' { Set-Leftover $r.Data $false; $tool.rows = @($tool.rows | Where-Object { $_.Data -ne $r.Data }) }
            'open' { try { Start-Process notepad.exe "`"$($r.Data)`"" } catch { } }
            'copy' { try { [Windows.Forms.Clipboard]::SetText([string]$r.Data); Say 'Copied.' } catch { } }
            'vault' { Restore-FromQuarantine ([int]$r.Data) }
            'audit' { try { Start-Process notepad.exe "`"$auditLog`"" } catch { } }
            'retrust' { Add-Audit 'allowed new version' $r.Data (Get-FilePrint $r.Data); Save-TrustInfo $r.Data; $watch.told.Remove($r.Data); $tool.rows = @(Get-TrustRows); Say 'Trusted the new version.' }
            'unskip' {
                $p = $r.Data.Split([char[]]'|', 2)
                if ((Show-Message ("Let Defender check this again?`n`n$($p[1])") -Question) -eq 'Yes') {
                    try { $what = @{ $p[0] = $p[1] }; Remove-MpPreference @what -ErrorAction Stop; Add-UndoNote 'skip' $r.Data; Open-Tool 'skip' } catch { [void](Show-Message ("Couldn't remove it: $($_.Exception.Message)")) }
                }
            }
        }
    }
})
# ---------- Support page: tips in crypto, always optional ----------
$supportUi = @{ rects = @{}; hover = ''; width = 860; moving = { $tip.copied -and $clock.Elapsed.TotalSeconds -lt $tip.copied + 6.2 } }
$supportPanel = New-ScrollPage $supportUi {
    param($g, $x0, $width)
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft); $y = 20; $coin = $coins[$tip.k]
    Draw-Hero $g $x0 $y $width 'Support Xaded Unmask' 'Every check is free and stays free. If this app saved you some trouble, a tip helps it keep going. It is always optional.'; $y += 150
    $lw = 318; $k = 0; $top1 = $y; $cut = New-Object Drawing.StringFormat; $cut.LineAlignment = 'Center'
    foreach ($c in $coins) {
        $on = $k -eq $tip.k; Draw-Card $g $x0 $y $lw 106 $c.C1
        if ($on) { $edge = New-Object Drawing.Pen($theme.Accent, 2.2); $line = Get-Rounded $x0 $y $lw 106 18; $g.DrawPath($edge, $line); $edge.Dispose(); $line.Dispose() }
        Draw-Coin $g $c ($x0 + 20) ($y + 29) 48
        $g.DrawString($c.Name, $settingsHead, $ink, [single]($x0 + 84), [single]($y + 24)); $g.DrawString($c.Net, $cardBody, $soft, [single]($x0 + 86), [single]($y + 55))
        if ($on) { $dot = New-Object Drawing.SolidBrush($theme.Accent); $g.DrawString((Icon 0x2705), $emojiFont, $dot, (New-Object Drawing.RectangleF(($x0 + $lw - 46), ($y + 38), 30, 31)), $iconMid); $dot.Dispose() }
        $supportUi.rects["coin:$k"] = New-Object Drawing.Rectangle([int]$x0, [int]$y, $lw, 106); $y += 118; $k++
    }
    # the picked coin: QR code, address and copy button
    $rx = $x0 + $lw + 16; $rw = $width - $lw - 16; $h = 460; Draw-Card $g $rx $top1 $rw $h $coin.C1
    $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'; $mid.LineAlignment = 'Center'; $cx = $rx + $rw / 2
    $pic = Get-CoinQr $coin; $q = $pic.Width; $qx = [int]($cx - $q / 2); $qy = $top1 + 36
    $frame3 = Get-Rounded ($qx - 16) ($qy - 16) ($q + 32) ($q + 32) 24; $edge = New-Object Drawing.Pen([Drawing.Color]::FromArgb(40, 30, 25, 60), 1.4); $g.FillPath([Drawing.Brushes]::White, $frame3); $g.DrawPath($edge, $frame3); $edge.Dispose(); $frame3.Dispose()
    $saved = $g.Save(); $g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'; $g.DrawImage($pic, $qx, [int]$qy, $q, $q); $g.Restore($saved)
    # the first and last six letters stand out, those are the ones to compare
    $a = $coin.Address; $half = [int][Math]::Ceiling($a.Length / 2); $rowsA = @(@($a.Substring(0, $half), 0), @($a.Substring($half), $half)); $ay = $qy + 262; $tint = New-Object Drawing.SolidBrush($theme.Accent)
    $exact = [Drawing.StringFormat]::GenericTypographic; $step = [Math]::Max($g.MeasureString('0000000000', $addressFont, 900, $exact).Width, $g.MeasureString('MMMMMMMMMM', $addressFont, 900, $exact).Width) / 10
    foreach ($row in $rowsA) { $ax = $cx - $row[0].Length * $step / 2; for ($i = 0; $i -lt $row[0].Length; $i++) { $at = $row[1] + $i; $g.DrawString([string]$row[0][$i], $addressFont, $(if ($at -lt 6 -or $at -ge $a.Length - 6) { $tint } else { $soft }), [single]($ax + $i * $step), [single]$ay, $exact) }; $ay += 24 }
    $tint.Dispose()
    $fresh = $tip.copied -and $clock.Elapsed.TotalSeconds -lt $tip.copied + 6; $label = if ($fresh) { 'Copied' } else { "Copy $($coin.Tick) address" }; $bw = 230; $bx = [int]($cx - $bw / 2); $by = [int]($ay + 12); $hot = $supportUi.hover -eq 'copy'
    Draw-GlowPill $g $bx $by $bw 42 $(if ($fresh) { [Drawing.Color]::FromArgb(35, 165, 105) } else { $theme.Accent }) $hot
    $g.DrawString($label, $cardTitle, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF($bx, $by, $bw, 42)), $mid); $supportUi.rects['copy'] = New-Object Drawing.Rectangle($bx, $by, $bw, 42)
    $g.DrawString($(if ($fresh -and $tip.text) { $tip.text } else { $coin.Only }), $cardBody, $soft, (New-Object Drawing.RectangleF(($rx + 24), ($by + 46), ($rw - 48), 34)), $mid)
    $y = $top1 + $h + 14
    Draw-Card $g $x0 $y $width 74 $theme.Accent; Draw-ThreatIcon $g 'lock' ($x0 + 34) ($y + 37) $theme.Accent
    $g.DrawString('Before you send', $cardTitle, $ink, [single]($x0 + 66), [single]($y + 14)); $g.DrawString('Compare the colored letters with what your wallet shows. Crypto payments cannot be undone.', $cardBody, $soft, [single]($x0 + 66), [single]($y + 38)); $y += 92
    $ink.Dispose(); $soft.Dispose(); $y + 10
}
$supportPanel.Add_MouseClick({
    $hit = Get-PageHit $supportPanel $_.Location; if (-not $hit) { return }; Play-Sound 'tab'
    if ($hit -like 'coin:*') { $tip.k = [int]$hit.Substring(5); $tip.copied = 0.0; $tip.text = '' }
    elseif ($hit -eq 'copy') { Copy-CoinAddress }
    $script:uiVersion++
})

# ---------- What's new ----------
$newsStamp = '2026-12-24'; $newsId = '2026-12-24.6'   # change this to show the What's new window again
$newsGroups = @(
    @('New', (& $rgb 20 150 105), @(
        @(0x1F680, 'Startup guard', 'Tells you when a program sets itself to start with Windows, with a button to turn it off.'),
        @(0x1F6E1, 'Is my copy real?', 'Shows the fingerprint of your copy, so you can make sure it is not a fake.'),
        @(0x1F381, 'Bundled programs check', 'Tells you when an installer adds programs you did not ask for.'),
        @(0x1F4CA, 'Confidence bar', 'Shows how sure we are about a file, from one small sign to definitely malware.'),
        @(0x1F4DD, 'Tell us we got it wrong', 'Got a false alarm? Read the report, then send it. Nothing is sent by itself.'),
        @(0x1F9F9, 'Junk cleaner', 'Finds temporary files, old logs and used installers. It always asks first.'),
        @(0x1F9E9, 'Leftover finder', 'Finds startup entries, tasks and firewall rules from programs you already removed.'),
        @(0x1F6E1, 'Download guard', 'Looks inside new programs as soon as they finish downloading, while the app is open.'),
        @(0x1F3B5, 'Two new songs', 'Rainy Day and Starlight. Switch with the arrows next to the music button.'),
        @(0x1F496, 'Support page', 'Leave a tip in crypto if you want to. Every check stays free.'),
        @(0x1F4CC, 'Close it to the tray', 'Keep running now hides the app next to the clock. Settings has a switch so the X always does that.'),
        @(0x2B06, 'Updates by itself', 'When a new version is out, the app asks you, downloads it, checks it and restarts.'),
        @(0x1F4CA, 'How sure, on every row', 'The results list has a small bar for each file, so you do not have to open them one by one.'),
        @(0x1F441, 'Behavior watch', 'Links what programs do over time, like settling into startup and reaching into your browser. It only tells you. Turn it on in Tools.'),
        @(0x1F4CB, 'File identity', 'Shows who made a file, if the signature is real, its version and where it came from.'),
        @(0x1F310, 'Offline mode', 'One switch in Settings, and nothing is ever asked online.'),
        @(0x1F512, 'Safer quarantine', 'Files are checked before they go back, Windows files can never be moved, and everything is written down.'),
        @(0x2728, 'New mask logo', 'The mask replaces the old shield on the start screen, the taskbar and the file itself.'),
        @(0x1F50D, 'Search every feature', 'One search box at the top finds any page, tool or setting, so you do not have to click through tabs.'),
        @(0x1F4AC, 'Community', 'A button for our Discord server, next to the developer name.'),
        @(0x1F50D, 'Search a scan', 'Find any file after a check and see if it was really looked at.'),
        @(0x1F441, 'Live watch, folder check and compare', 'See what a program does while it runs, check whole folders, and compare two versions.'))),
    @('Better', (& $rgb 60 110 225), @(
        @(0x2696, 'Fairer verdicts', 'Clean, Unknown, Suspicious or Malicious. Malicious needs signs that fit together, or code only a known trojan has. No score adds up small signs.'),
        @(0x1F4CA, 'How bad and how sure', 'Shown separately now. A scary sign with weak evidence is never called malware.'),
        @(0x1F4DD, 'Why was it flagged?', 'Every detection is kept with the rule, the exact text and the reason. Open it from Scan summary.'),
        @(0x1F512, 'Trust by fingerprint', 'You trust one exact file, never its folder, and every change is logged.'),
        @(0x1F514, 'New pop-ups', 'They match the app, show how the check went, and wait until your full screen game is done.'),
        @(0x1F551, 'Old detections are separate', 'Anything already gone from your PC is under the Removed tab, away from your warnings.'),
        @(0x2705, 'Clearer false positives', 'Cheats with nothing harmful inside now show in the False positives tab, with the reason antivirus apps flag them.'),
        @(0x2728, 'New Home page', 'Your result, what we looked for and what to do next, all in one place. One set of icons everywhere.'),
        @(0x1F4C2, 'Bigger files', 'Downloads and Desktop are checked up to 300 MB, and .jar, .py and .msi files are looked at too.'))),
    @('Fixed', (& $rgb 215 95 30), @(
        @(0x1F527, 'Fakes using our name', 'Files named after this app used to be skipped. Now they are checked like anything else.'),
        @(0x1F527, 'Skipped files counted as clean', 'Files that are too big or locked now say so.'),
        @(0x1F527, 'Blank tabs', 'Tools, Startup apps, Info and Settings show up again.'))))
$newsUi = @{ rects = @{}; hover = ''; width = 860 }
$newsPanel = New-ScrollPage $newsUi {
    param($g, $x0, $width)
    $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft); $y = 20
    Draw-Hero $g $x0 $y $width "What's new" "Everything that changed in V$appVersion. Last updated $(([DateTime]$newsStamp).ToString('MMMM d, yyyy'))."; $y += 150
    foreach ($grp in $newsGroups) {
        $g.DrawString($grp[0], $settingsHead, $ink, [single]$x0, [single]$y); $y += 38
        foreach ($n in $grp[2]) {
            $h = [Math]::Max(66, $g.MeasureString($n[2], $cardBody, [int]($width - 100)).Height + 42)
            Draw-Card $g $x0 $y $width $h $grp[1]; Draw-Tile $g ($x0 + 13) ($y + ($h - 42) / 2) 42 $theme.Accent $theme.Accent (Icon $n[0])
            $g.DrawString($n[1], $cardTitle, $ink, [single]($x0 + 70), [single]($y + 11)); $g.DrawString($n[2], $cardBody, $soft, (New-Object Drawing.RectangleF(($x0 + 70), ($y + 34), ($width - 90), ($h - 36)))); $y += $h + 8
        }
        $y += 14
    }
    $x = $x0; $x += (Draw-PagePill $g $newsUi 'home' 'Go to Home' $x $y $false) + 10; [void](Draw-PagePill $g $newsUi 'tour' 'Show me around' $x $y $false); $y += 40
    $ink.Dispose(); $soft.Dispose(); $y + 24
}
$newsPanel.Add_MouseClick({ switch (Get-PageHit $newsPanel $_.Location) { 'home' { Play-Sound 'tab'; Set-Page 'home' } 'tour' { Play-Sound 'tab'; Start-Tour } } })

# ---------- First-time tour: dims the app and points at one thing at a time ----------
$tour = @{ on = $false; k = 0; dim = $null; card = $null; hover = ''; rects = @{}; ring = [Drawing.Rectangle]::Empty }
$tourHead = New-Font 17 -Bold; $tourBody = New-Font 11.5; $tourBtn = New-Font 11 -Bold; $tourTiny = New-Font 10
$tourSteps = @(
    @{ At = $null; Page = 'home'; Title = 'Welcome!'; Text = "This app tells you if a download is really dangerous or just a false alarm.`nWant a quick look around? It takes 30 seconds." },
    @{ At = { $quick }; Page = 'home'; Title = 'Check your PC'; Text = 'Quick Check looks at new and risky files. Full Check, right next to it, looks at everything and takes longer.' },
    @{ At = { $fileButton }; Page = 'home'; Title = 'Got one file you are unsure about?'; Text = 'Check it here before you open it. You can also drop a file or folder anywhere on the window.' },
    @{ At = { $filters }; Page = 'home'; Title = 'Your results'; Text = 'After a check, everything is sorted here. Start with Warnings. Yellow means worth a look, not "you have a virus".' },
    @{ At = { $toolsButton }; Page = 'home'; Title = 'Extra help'; Text = 'Scam link checker, junk cleaner, live watch and more. If something bad ran, open "What do I do now?" first.' },
    @{ At = { $startupButton }; Page = 'home'; Title = 'What starts with Windows'; Text = 'See every program that opens by itself, and switch off the ones you do not need.' },
    @{ At = { $settingsButton }; Page = 'home'; Title = 'Make it yours'; Text = 'Change themes, sounds, music and what gets watched. You can take this tour again from here too.' },
    @{ At = $null; Page = 'home'; Title = "You're all set!"; Text = "Press Quick Check to start your first scan.`nThe app never deletes anything without asking you." })
function Get-TourCard { $s = $tourSteps[$tour.k]; if ($s.At) { @(420, 190) } else { @(460, 290) } }
function Move-Tour {
    if (-not $tour.on) { return }
    if ($form.WindowState -eq 'Minimized') { $tour.dim.Hide(); $tour.card.Hide(); return }
    $area = $form.RectangleToScreen($form.ClientRectangle); $s = $tourSteps[$tour.k]; $size = Get-TourCard; $tour.dim.Bounds = $area
    $hole = [Drawing.Rectangle]::Empty; if ($s.At) { $c = & $s.At; $hole = $form.RectangleToClient($c.RectangleToScreen($c.ClientRectangle)); if ($hole.Width -lt 500) { $hole.Inflate(5, 5) }; $hole.Intersect((New-Object Drawing.Rectangle(0, 0, $area.Width, $area.Height))) }
    $tour.ring = $hole; $region = New-Object Drawing.Region((New-Object Drawing.Rectangle(0, 0, $area.Width, $area.Height)))
    if (-not $hole.IsEmpty) { $cut = Get-Rounded $hole.X $hole.Y $hole.Width $hole.Height ([Math]::Min(36, $hole.Height)); $region.Exclude($cut); $cut.Dispose() }
    $old = $tour.dim.Region; $tour.dim.Region = $region; if ($old) { $old.Dispose() }
    if ($hole.IsEmpty) { $x = ($area.Width - $size[0]) / 2; $y = ($area.Height - $size[1]) / 2 }
    else { $x = [Math]::Max(14, [Math]::Min($area.Width - $size[0] - 14, $hole.X + $hole.Width / 2 - $(if ($hole.Width -gt 500) { $hole.Width / 2 - 20 } else { $size[0] / 2 }))); $y = $hole.Bottom + 16 }
    $tour.card.ClientSize = New-Object Drawing.Size($size[0], $size[1]); $tour.card.Location = New-Object Drawing.Point([int]($area.X + $x), [int]($area.Y + $y))
    $shape = Get-Rounded 0 0 $size[0] $size[1] 28; $old = $tour.card.Region; $tour.card.Region = New-Object Drawing.Region($shape); $shape.Dispose(); if ($old) { $old.Dispose() }
    if (-not $tour.dim.Visible) { $tour.dim.Show($form) }; if (-not $tour.card.Visible) { $tour.card.Show($tour.dim) }; $tour.card.Invalidate()
}
function Stop-Tour {
    if (-not $tour.on) { return }
    $tour.on = $false; $toastNow.hold = $false; $settings.TourDone = $true; Save-Settings; $tour.card.Close(); $tour.dim.Close(); $tour.card.Dispose(); $tour.dim.Dispose(); $tour.card = $null; $tour.dim = $null; $form.Activate(); Show-NextToast
}
function Step-Tour($by) { $k = $tour.k + $by; if ($k -ge $tourSteps.Count) { Stop-Tour; return }; if ($k -lt 0) { return }; $tour.k = $k; $tour.hover = ''; Play-Sound 'tab'; if ($view.page -ne $tourSteps[$k].Page) { Set-Page $tourSteps[$k].Page }; Move-Tour }
function Start-Tour {
    if ($tour.on) { return }
    $tour.on = $true; $tour.k = 0; $tour.hover = ''; $toastNow.hold = $true; Set-Page 'home'
    $tour.dim = New-Object Windows.Forms.Form -Property @{ FormBorderStyle = 'None'; ShowInTaskbar = $false; StartPosition = 'Manual'; BackColor = [Drawing.Color]::FromArgb(8, 5, 22); Opacity = 0.68 }
    $tour.card = New-Object Windows.Forms.Form -Property @{ FormBorderStyle = 'None'; ShowInTaskbar = $false; StartPosition = 'Manual'; BackColor = [Drawing.Color]::White }
    $tour.card.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($tour.card, $true, $null)
    $tour.card.Add_Paint({
        param($sender, $e)
        try {
            $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'; $w = $sender.ClientSize.Width; $h = $sender.ClientSize.Height; $s = $tourSteps[$tour.k]; $g.Clear([Drawing.Color]::White); $tour.rects = @{}
            $ink = New-Object Drawing.SolidBrush($theme.Ink); $soft = New-Object Drawing.SolidBrush($theme.Soft); $mid = New-Object Drawing.StringFormat; $mid.Alignment = 'Center'
            if ($s.At) { $g.DrawString($s.Title, $tourHead, $ink, (New-Object Drawing.RectangleF(24, 20, ($w - 40), 32))); $g.DrawString($s.Text, $tourBody, $soft, (New-Object Drawing.RectangleF(25, 56, ($w - 48), 70))) }
            else {
                $pic = if ($gif) { Get-GifFrame 0 }; if ($tour.k -and $moodImages['clean']) { $pic = $moodImages['clean'] }
                if ($pic) { $circle = New-Object Drawing.Drawing2D.GraphicsPath; $circle.AddEllipse(($w / 2 - 44), 22, 88, 88); $saved = $g.Save(); $g.SetClip($circle); $g.InterpolationMode = 'HighQualityBicubic'; $g.DrawImage($pic, [single]($w / 2 - 44), 22, 88, 88); $g.Restore($saved); $ring = New-Object Drawing.Pen($theme.Accent, 3); $g.DrawPath($ring, $circle); $ring.Dispose(); $circle.Dispose() }
                $g.DrawString($s.Title, $tourHead, $ink, (New-Object Drawing.RectangleF(0, 122, $w, 32)), $mid); $g.DrawString($s.Text, $tourBody, $soft, (New-Object Drawing.RectangleF(30, 158, ($w - 60), 70)), $mid)
            }
            $by = $h - 50; $mid.LineAlignment = 'Center'; $x = $w - 22
            $last = $tour.k -eq $tourSteps.Count - 1; $names = @(,@('next', $(if (-not $tour.k) { 'Show me' } elseif ($last) { 'Done' } else { 'Next' }))); if ($tour.k -and -not $last) { $names += ,@('back', 'Back') }; if (-not $last) { $names += ,@('skip', 'Skip') }
            foreach ($n in $names) {
                $bw = [int]$g.MeasureString($n[1], $tourBtn).Width + 30; $x -= $bw; $hot = $tour.hover -eq $n[0]; $pill = Get-Rounded $x $by $bw 34 34
                $fill = New-Object Drawing.SolidBrush($(if ($n[0] -eq 'next') { if ($hot) { $theme.Accent2 } else { $theme.Accent } } else { [Drawing.Color]::FromArgb($(if ($hot) { 45 } else { 20 }), $theme.Accent) })); $g.FillPath($fill, $pill); $fill.Dispose(); $pill.Dispose()
                $g.DrawString($n[1], $tourBtn, $(if ($n[0] -eq 'next') { [Drawing.Brushes]::White } else { $ink }), (New-Object Drawing.RectangleF($x, $by, $bw, 34)), $mid); $tour.rects[$n[0]] = New-Object Drawing.Rectangle([int]$x, [int]$by, $bw, 34); $x -= 8
            }
            for ($i = 0; $i -lt $tourSteps.Count; $i++) { $dot = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($(if ($i -eq $tour.k) { 255 } else { 60 }), $theme.Accent)); $g.FillEllipse($dot, [single](26 + $i * 13), [single]($by + 14), 7, 7); $dot.Dispose() }
            $ink.Dispose(); $soft.Dispose()
        } catch { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') "$(Get-Date) tour: $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }
    })
    $tour.card.Add_MouseMove({ $was = $tour.hover; $tour.hover = ''; foreach ($k in @($tour.rects.Keys)) { if ($tour.rects[$k].Contains($_.Location)) { $tour.hover = $k } }; if ($was -ne $tour.hover) { $this.Cursor = if ($tour.hover) { [Windows.Forms.Cursors]::Hand } else { [Windows.Forms.Cursors]::Default }; $this.Invalidate() } })
    $tour.card.Add_MouseClick({ $hit = ''; foreach ($k in @($tour.rects.Keys)) { if ($tour.rects[$k].Contains($_.Location)) { $hit = $k } }; if ($hit -eq 'next') { Step-Tour 1 } elseif ($hit -eq 'back') { Step-Tour (-1) } elseif ($hit -eq 'skip') { Stop-Tour } })
    $tour.dim.Add_MouseClick({ if ($tour.k) { Step-Tour 1 } })
    Move-Tour
}
$form.Add_Move({ if ($tour.on) { Move-Tour } }); $form.Add_Resize({ if ($tour.on) { Move-Tour } })
# After the app opens: the tour the first time, then a small window with what changed. It shows once for every update.
$newsTop = @(
    @('Fairer results', 'Being unsigned, scrambled or in AppData never makes a file malicious. You see how bad it would be and how sure we are.'),
    @('Search every feature', 'Use the search box at the top to jump to any tool or setting.'),
    @('See why it was flagged', 'Every result says what was found and what would change our mind.'),
    @('Reports go straight to us', 'Got a false alarm? Press "Tell us" on the result. You read it first.'),
    @('Behavior watch', 'New in Tools: links what programs do over time. It only tells you.'))
function Show-NewsNote {
    $lines = @($newsTop | ForEach-Object { "$($_[0]). $($_[1])" })
    $answer = Show-FancyDialog 'Xaded Unmask' "What's new" "Here is what changed in V$appVersion." @(
        @{ Text = 'SEE ALL'; Note = 'Every change'; Result = 'Yes'; From = @(0,190,240); To = @(124,77,255) },
        @{ Text = 'GOT IT'; Note = 'Close this'; Result = 'No'; From = @(95,70,175); To = @(60,40,130); Safe = $true }) $form 0 $null @(,@('In this update', @(130,200,255), $lines))
    if ($answer -eq 'Yes') { Set-Page 'news' }
}
$tourTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 1800 }
$tourTimer.Add_Tick({
    $this.Stop(); if ($quietStart -or $script:scanning) { $toastNow.hold = $false; Show-NextToast; return }
    if ($settings.SeenNews -ne $newsId) {
        $settings.SeenNews = $newsId; Save-Settings
        if (-not $script:brandNew -and $form.Visible -and $form.WindowState -ne 'Minimized' -and -not $script:fileChecking) { Show-NewsNote }
    }
    if (-not $settings.TourDone -and -not $script:goSupport) { Start-Tour } else { $toastNow.hold = $false; Show-NextToast }
})

$toolsButton.Add_Click({ $tool.id = ''; $tool.rows = @(); Set-Page 'tools' })

# Ignore folders, picked in Settings
function Add-IgnoreFolder {
    $dialog = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = (L 'Pick a folder for checks to skip, like a big game library.') }
    if ($dialog.ShowDialog($form) -ne 'OK') { return }
    $path = $dialog.SelectedPath.TrimEnd('\')
    if (@($settings.Ignore) -notcontains $path) { $settings.Ignore = @(@($settings.Ignore) + $path | Where-Object { $_ }); Save-Settings }
}
$startupButton.Add_Click({ Set-Page 'startup'; Start-StartupLoad })
$dragEnter = {
    if ($_.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) {
        $_.Effect = 'Copy'
        if (-not $script:dragging) { $script:dragging = $true; $script:statusBeforeDrag = $status.Text; Say (L 'Let go to check this file.') }
        if (-not $script:scanning -and $view.page -ne 'file') { Set-Page 'file' }
        $fileZone.over = $true
    }
}
$dragLeave = { $fileZone.over = $false; if ($script:dragging) { $script:dragging = $false; Say $script:statusBeforeDrag } }
$dragDrop = {
    $fileZone.over = $false; $script:dragging = $false; Say $script:statusBeforeDrag
    $files = @($_.Data.GetData([Windows.Forms.DataFormats]::FileDrop))
    if ($files.Count) { Start-FileCheck ([string]$files[0]) }
}
function Enable-Drop($control) {
    $control.AllowDrop = $true
    $control.Add_DragEnter($dragEnter); $control.Add_DragLeave($dragLeave); $control.Add_DragDrop($dragDrop)
    foreach ($child in $control.Controls) { Enable-Drop $child }
}
$form.Add_Shown({
    Set-AppCursor $form; Enable-Drop $form; Set-Page $(if ($script:goSupport) { 'support' } else { 'home' })
    Set-ContextMenu ([bool]$settings.ContextMenu)
    $toastNow.hold = $true; Update-Badges -Quiet
    Start-UpdateCheck; Start-StartGuard; $tourTimer.Start()
    $today = (Get-Date).ToString('yyyy-MM-dd')
    if (-not $quietStart -and $settings.LastDay -ne $today) { $settings.LastDay = $today; Save-Settings; Add-XP 10; Add-Toast @{ Title = 'Tip of the day'; Line = 'Stay safe out there!'; Sub = $tipToday; Emoji = 0x1F4A1; Life = 9 } }
    if ([int]$settings.Schedule -gt 0 -and $env:XADED_EXE -and $settings.ScheduledExe -ne $env:XADED_EXE) { Update-Schedule -Quiet }
    $watchTimer.Start()
    if ($autoRun) { $view.checkType = 'QuickScan'; Start-Check 'QuickScan'; Add-Toast @{ Title = 'Scheduled check started'; Line = 'Quick Check is running quietly'; Sub = 'Click here to watch.'; Life = 8; Open = $true; Sound = 'none'; OnClick = { Show-App } } }
    elseif ($settings.AutoQuick -and -not $env:XADED_FILE) { $view.checkType = 'QuickScan'; Start-Check 'QuickScan' }
    if ($env:XADED_FILE -and (Test-Path -LiteralPath $env:XADED_FILE)) { Start-FileCheck $env:XADED_FILE }
})
$form.MinimumSize = '820,620'
$fit = { $list.Columns[3].Width = [Math]::Max(330, $list.ClientSize.Width - 725) }
$list.Add_ClientSizeChanged($fit); $form.Add_Shown($fit)

Step-Curtain 0.87
# Tray icon, "click to re-open" notification and close confirmation
$tray = New-Object Windows.Forms.NotifyIcon -Property @{ Icon=$icon; Text='Xaded Unmask - click to open'; Visible=$true }
$script:lastState = 'Maximized'
$inTray = @{ on = $false; told = $false; wake = $null; offered = '' }
$reopen = {
    if ($inTray.on) { $inTray.on = $false; $trayTimer.Stop(); if ($inTray.wake) { $inTray.wake.Dispose(); $inTray.wake = $null }; $form.Show() }
    $form.WindowState = $script:lastState; $form.Activate()
}
function Hide-ToTray {
    if ($inTray.on) { return }
    $script:skipBalloon = $true; $form.WindowState = 'Minimized'; $script:skipBalloon = $false; $inTray.on = $true; $form.Hide()
    try { $inTray.wake = New-Object Threading.EventWaitHandle($false, [Threading.EventResetMode]::AutoReset, 'Local\XadedUnmask.Show') } catch { $inTray.wake = $null }
    $trayTimer.Start()
    if (-not $inTray.told) { $inTray.told = $true; Add-Toast @{ Title = (L 'Xaded Unmask is still running'); Line = 'It is next to the clock.'; Sub = 'Click the mask to open it. Right-click it to quit.'; Life = 7; Open = $true; Sound = 'none'; OnClick = { Show-App } } }
}
# While it is hidden: come back when the app is opened again, and say it once if there is an update
$trayTimer = New-Object Windows.Forms.Timer -Property @{ Interval = 400 }
$trayTimer.Add_Tick({
    if ($inTray.wake -and $inTray.wake.WaitOne(0)) { Show-App; return }
    if ($update.info -and -not $update.asked -and $inTray.offered -ne $update.info.Build) { $inTray.offered = $update.info.Build; Add-Toast @{ Title = (L 'Update available'); Line = 'A new version of Xaded Unmask is ready.'; Sub = 'Click here to see it.'; Life = 12; Open = $true; Sound = 'none'; OnClick = { Show-App } } }
})
$trayMenu = New-Object Windows.Forms.ContextMenuStrip; $tray.ContextMenuStrip = $trayMenu
[void]$trayMenu.Items.Add('Open Xaded Unmask', $null, { Show-App })
[void]$trayMenu.Items.Add('Quick Check', $null, { Show-App; if (-not $script:scanning -and -not $script:fileChecking) { $view.checkType = 'QuickScan'; Start-Check 'QuickScan' } })
[void]$trayMenu.Items.Add('-')
[void]$trayMenu.Items.Add('Quit', $null, { $script:forceClose = $true; $form.Close() })
$tray.Add_MouseClick({ if ($_.Button -eq 'Left') { & $reopen } })

$form.Add_Resize({
    if ($form.WindowState -ne 'Minimized') { $script:lastState = $form.WindowState; if ($mini.Visible) { $miniTimer.Stop(); $mini.Hide() } }
    if ($form.WindowState -eq 'Minimized' -and $script:skipBalloon) { $script:skipBalloon = $false }
    elseif ($form.WindowState -eq 'Minimized') {
        if (-not $toastNow.form -and -not $toastNow.hold) { Add-Toast @{ Title = (L 'Xaded Unmask is still running'); Line = (L 'Click here to re-open it.'); Life = 5; Open = $true; Sound = 'none'; OnClick = { Show-App } } }
    }
})
function Show-CloseDialog {
    Show-FancyDialog (L 'Wait a sec!') (L 'Leaving already?') (L "Keep running hides the app. Your check keeps going.`nClose app stops your check and quits.") @(
        @{ Text = (L 'KEEP RUNNING'); Note = 'Next to the clock'; Result = 'No'; From = @(0,190,240); To = @(124,77,255); Safe = $true },
        @{ Text = (L 'CLOSE APP'); Note = (L 'Quit Xaded Unmask'); Result = 'Yes'; From = @(255,95,150); To = @(190,40,110) }) $form
}

$form.Add_FormClosing({
    if ($_.CloseReason -eq 'UserClosing' -and -not $script:forceClose -and ($settings.CloseToTray -or (Show-CloseDialog) -eq 'No')) { $_.Cancel = $true; Hide-ToTray; return }
    Stop-Behave
})

if ($autoRun) { $script:skipBalloon = $true; $form.WindowState = 'Minimized' }
$form.Add_Shown({ $form.Refresh(); Open-Curtain; Start-Background })
$form.Add_Resize({ if ($form.WindowState -eq 'Minimized') { Stop-Background } elseif ($form.Visible) { Start-Background } })
# Run on its own, never attached to another window (closing that window would close the app too)
[Windows.Forms.Application]::Run($form)
try { if ($Error.Count) { Add-Content -LiteralPath (Join-Path $env:TEMP 'xaded_ui_errors.log') (@("$(Get-Date) last errors:") + @($Error | Select-Object -First 8 | ForEach-Object { "  $_ (line $($_.InvocationInfo.ScriptLineNumber))" })) } } catch { }
if ($script:scanning) { $script:sync.Cancel = $true; try { $script:scanPs.Stop() } catch { } }
try { [Xaded.Pump]::Stop() } catch { }
if ($live.on) { $live.sync.Stop = $true }
if ($sguard.sync) { $sguard.sync.Stop = $true }
Stop-Background
$trayTimer.Stop(); $tray.Dispose()
if ($behave.handle) { try { [void]$behave.handle.AsyncWaitHandle.WaitOne(3000) } catch { } }
[Environment]::Exit(0)   # really quit: a helper that is still busy must not keep a hidden copy running
