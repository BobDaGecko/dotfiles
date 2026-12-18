<#
.SYNOPSIS
Gives PowerShell 7, cmd and Windows Terminal the same look as zsh in WSL.

.DESCRIPTION
- Prompt: p10k-rainbow.omp.json, the look of .p10k.zsh as an Oh My Posh theme,
  goes to your Windows home folder.
- PowerShell 7: its profile loads that theme. A line that loaded another Oh My
  Posh theme is commented out.
- cmd: Clink uses the same theme and collapses old prompts.
- Windows Terminal: one look for every profile (MesloLGS NF, Dracula, 70%
  acrylic), purple tabs for profiles that run ssh, cmd without admin rights,
  Shift+Enter for Claude inside tmux, and the bell. terminal.md has the
  reasons. Profiles, icons and other keys stay as they are.

It needs no admin rights and installs nothing. If something it needs is
missing, it lists that and changes nothing. A file it changes is saved next to
itself first. Safe to run again.

Run it in PowerShell 7 (pwsh). It rewrites the Windows Terminal settings as
plain JSON, so comments in that file are lost (the saved copy has them).

.PARAMETER TerminalSettings
The Windows Terminal settings file. Default: the one of the Store version.

.PARAMETER TerminalOnly
Changes only the Windows Terminal settings.

.EXAMPLE
pwsh -ExecutionPolicy Bypass -File .\shells.ps1 -WhatIf
Shows what it would change, without changing anything.

.EXAMPLE
pwsh -ExecutionPolicy Bypass -File .\shells.ps1
#>
#Requires -Version 7.3
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$TerminalSettings = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
    [switch]$TerminalOnly
)

Set-StrictMode -Version 3
$ErrorActionPreference = 'Stop'

# The PATH first: the installer's folder changed between versions
$omp = Get-Command oh-my-posh.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1 -ExpandProperty Source
if (-not $omp) { $omp = "$env:LOCALAPPDATA\Programs\oh-my-posh\bin\oh-my-posh.exe" }
$clinkDir = "${env:ProgramFiles(x86)}\clink"
$clink = "$clinkDir\clink_x64.exe"
$themeSource = "$PSScriptRoot\p10k-rainbow.omp.json"
$theme = "$HOME\p10k-rainbow.omp.json"
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

function Save-Copy([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
        Copy-Item -LiteralPath $Path "$Path.backup-$stamp" -WhatIf:$false
        "saved: $Path.backup-$stamp"
    }
}

# What has to be there first. The versions are the ones the theme was made
# with; winget checks each download's hash. A newer one that is already there
# is fine to try.
$missing = @()
if (-not (Test-Path -LiteralPath $TerminalSettings)) { $missing += "Windows Terminal settings: $TerminalSettings (open Windows Terminal once)" }
if (-not (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\Windows\Fonts", "$env:SystemRoot\Fonts" -Filter 'MesloLGS NF*' -ErrorAction Ignore)) {
    $missing += 'font MesloLGS NF: the four files listed in the README of github.com/romkatv/powerlevel10k'
}
if (-not $TerminalOnly) {
    if (-not (Test-Path $omp)) { $missing += 'Oh My Posh: winget install --id JanDeDobbeleer.OhMyPosh --exact --version 25.6.0' }
    if (-not (Test-Path $clink)) { $missing += 'Clink: winget install --id chrisant996.Clink --exact --version 1.9.20' }
    if (-not (Test-Path -LiteralPath $themeSource)) { $missing += "the theme next to this script: $themeSource" }
}
if ($missing) {
    $missing | ForEach-Object { "MISSING  $_" }
    'Nothing was changed.'
    exit 1
}

if (-not $TerminalOnly) {
    # Theme
    $same = (Test-Path $theme) -and (Get-FileHash $theme).Hash -eq (Get-FileHash -LiteralPath $themeSource).Hash
    if (-not $same -and $PSCmdlet.ShouldProcess($theme, 'Write the prompt theme')) {
        Save-Copy $theme
        Copy-Item -LiteralPath $themeSource $theme
    }

    # PowerShell 7 profile. Without Oh My Posh or the theme, PowerShell starts
    # with its plain prompt instead of an error.
    $block = @'
# Prompt: p10k look through Oh My Posh (theme: ~\p10k-rainbow.omp.json)
if ((Get-Command oh-my-posh -ErrorAction Ignore) -and (Test-Path "$HOME\p10k-rainbow.omp.json")) {
    oh-my-posh init pwsh --config "$HOME\p10k-rainbow.omp.json" | Invoke-Expression
}
'@
    $profileFile = $PROFILE.CurrentUserCurrentHost
    $lines = @(if (Test-Path -LiteralPath $profileFile) { Get-Content -LiteralPath $profileFile })
    if (-not ($lines -match 'p10k-rainbow\.omp\.json') -and $PSCmdlet.ShouldProcess($profileFile, 'Load the theme, instead of any other Oh My Posh theme')) {
        Save-Copy $profileFile
        New-Item -ItemType Directory -Force (Split-Path $profileFile) | Out-Null
        $lines = @($lines | ForEach-Object {
            if ($_ -match '^(?!\s*#).*oh-my-posh.*\sinit\s+pwsh.*Invoke-Expression\s*$') { "# $_"; "profile: commented out: $_" | Out-Host } else { $_ }
        })
        if ($lines) { $lines += '' }
        Set-Content -LiteralPath $profileFile -Value ($lines + $block)
    }

    # cmd, through Clink. The same as `clink config prompt use oh-my-posh`.
    $clinkSettings = [ordered]@{
        'clink.customprompt' = "$clinkDir\themes\oh-my-posh.clinkprompt"
        'ohmyposh.exepath'   = $omp
        'ohmyposh.theme'     = $theme
        'prompt.transient'   = 'always'
    }
    if ($PSCmdlet.ShouldProcess('Clink', "Set $($clinkSettings.Keys -join ', ')")) {
        Save-Copy "$env:LOCALAPPDATA\clink\clink_settings"
        foreach ($name in $clinkSettings.Keys) {
            & $clink set $name $clinkSettings[$name] | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "clink set $name failed" }
        }
    }
}

# Windows Terminal. -AsHashtable keeps the order of the keys.
$before = Get-Content -Raw -LiteralPath $TerminalSettings
$s = $before | ConvertFrom-Json -AsHashtable -Depth 64
if ($s['profiles'] -isnot [Collections.IDictionary]) { throw 'This settings file has no profiles.defaults and profiles.list. Open Settings in Windows Terminal and save once.' }

function Set-Named([string]$List, [Collections.IDictionary]$Item) {
    # Adds $Item to a list of things with a name, or replaces the one with its name
    $s[$List] = @(@($s[$List]) | Where-Object { $null -ne $_ -and $_['name'] -ne $Item['name'] }) + @($Item)
}

$look = [ordered]@{
    colorScheme                   = 'Dracula'
    font                          = [ordered]@{ face = 'MesloLGS NF'; size = 12 }
    opacity                       = 70
    useAcrylic                    = $true
    padding                       = '12'
    adjustIndistinguishableColors = 'never' # the default, automatic, shifts theme colours
    historySize                   = 30000
    bellStyle                     = 'all'
}
if ($null -eq $s['profiles']['defaults']) { $s['profiles']['defaults'] = [ordered]@{} }
foreach ($key in $look.Keys) { $s['profiles']['defaults'][$key] = $look[$key] }
foreach ($p in $s['profiles']['list']) {
    # A profile's own value would win over the defaults
    foreach ($key in @($look.Keys) + 'fontFace', 'fontSize') { $p.Remove($key) }
    if ("$($p['commandline'])" -match '^\s*"?([^"]*\\)?ssh(\.exe)?"?\s') { $p['tabColor'] = '#BD93F9' }
    if ("$($p['commandline'])" -match '\\cmd\.exe"?\s*$' -and $p['elevate']) { $p['elevate'] = $false }
}

Set-Named schemes ([ordered]@{
    name = 'Dracula'; background = '#282A36'; foreground = '#F8F8F2'
    cursorColor = '#F8F8F2'; selectionBackground = '#44475A'
    black = '#21222C'; red = '#FF5555'; green = '#50FA7B'; yellow = '#F1FA8C'
    blue = '#BD93F9'; purple = '#FF79C6'; cyan = '#8BE9FD'; white = '#F8F8F2'
    brightBlack = '#6272A4'; brightRed = '#FF6E6E'; brightGreen = '#69FF94'; brightYellow = '#FFFFA5'
    brightBlue = '#D6ACFF'; brightPurple = '#FF92DF'; brightCyan = '#A4FFFF'; brightWhite = '#FFFFFF'
})
Set-Named themes ([ordered]@{
    name   = 'Dracula Glass'
    window = [ordered]@{ applicationTheme = 'dark' }
    tabRow = [ordered]@{ background = '#21222CCC'; unfocusedBackground = '#21222CCC' }
    tab    = [ordered]@{ background = 'terminalBackground'; unfocusedBackground = '#00000000'; showCloseButton = 'always' }
})
$s['theme'] = 'Dracula Glass'
$s['useAcrylicInTabRow'] = $true
$s['copyOnSelect'] = $true

# Shift+Enter (terminal.md). Other actions and keys stay.
$id = 'User.ShiftEnterCsiU'
$s['actions'] = @(@($s['actions']) | Where-Object { $null -ne $_ -and $_['id'] -ne $id }) + @([ordered]@{
    command = [ordered]@{ action = 'sendInput'; input = "`e[13;2u" }; id = $id; name = 'Send Shift+Enter (CSI u)'
})
$s['keybindings'] = @(@($s['keybindings']) | Where-Object { $null -ne $_ -and $_['keys'] -ne 'shift+enter' }) + @([ordered]@{ id = $id; keys = 'shift+enter' })

if ($PSCmdlet.ShouldProcess($TerminalSettings, 'Set the shared look, ssh tab colour, Shift+Enter and bell')) {
    Save-Copy $TerminalSettings
    $s | ConvertTo-Json -Depth 64 | Set-Content -LiteralPath $TerminalSettings -Encoding utf8NoBOM
    'Done. Close every Windows Terminal window and open it again.'
}
