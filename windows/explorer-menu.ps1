<#
.SYNOPSIS
Adds or removes "Edit in Neovim (WSL)" in Explorer's right-click menu.

.DESCRIPTION
The entry appears on files, on folders and on the empty space inside a folder.
It runs Neovim in WSL on that file or folder (through ~/.local/bin/nvim-win
from the dotfiles).

The command is wsl.exe itself, with no wt.exe in front, so a path goes to WSL
as one argument whatever it contains (";", "%", spaces). Windows opens it in
the default terminal app, so set Windows Terminal's Settings, Startup,
"Default terminal application" to Windows Terminal. It then uses the look
of Windows Terminal's default profile settings.

It writes only under HKCU:\Software\Classes, so it needs no admin rights and
affects only your account. On Windows 11 the entry is under "Show more
options" (or Shift+right-click): the new top-level menu only takes packaged
apps.

Your WSL home folder is asked from WSL when you run this, so nothing personal
is stored in the repo.

.PARAMETER Remove
Removes the entry instead of adding it.

.PARAMETER Distro
The WSL distribution to run Neovim in. Default: Debian.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\explorer-menu.ps1 -WhatIf
Shows what it would change, without changing anything.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\explorer-menu.ps1 -Distro Debian

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\explorer-menu.ps1 -Remove
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [switch]$Remove,
    [string]$Distro = 'Debian'
)

Set-StrictMode -Version 3
$ErrorActionPreference = 'Stop'

$verb = 'EditInNeovimWSL'
$label = 'Edit in Neovim (WSL)'
# Item type => the Explorer placeholder for its path. The folder background
# has no selected item; %V is the folder being shown.
$targets = [ordered]@{
    'Software\Classes\*\shell'                    = '%1'
    'Software\Classes\Directory\shell'            = '%1'
    'Software\Classes\Directory\Background\shell' = '%V'
}
# Through .NET rather than the registry provider, which reads the "*" key as
# a wildcard
$hkcu = [Microsoft.Win32.Registry]::CurrentUser

if ($Remove) {
    foreach ($parent in $targets.Keys) {
        $key = "$parent\$verb"
        if ($null -eq $hkcu.OpenSubKey($key)) { continue }
        if ($PSCmdlet.ShouldProcess("HKCU:\$key", 'Remove menu entry')) {
            $hkcu.DeleteSubKeyTree($key, $false)
        }
    }
    return
}

# The name goes on the command line unquoted: wsl.exe takes quotes around a
# -d value as part of the name. WSL names are letters, digits, . _ and -, so
# this also keeps out quotes, ";" and spaces.
if ($Distro -notmatch '^[A-Za-z0-9._-]+$') { throw "Not a WSL distribution name: $Distro" }

# The Linux side prints UTF-8; read it as such in case the home has non-ASCII
# characters. `printf %s ~` rather than "$HOME" because Windows PowerShell 5.1
# doesn't escape quotes inside arguments to programs.
$savedEncoding = [Console]::OutputEncoding
try {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    $linuxHome = & wsl.exe -d $Distro -e sh -c 'printf %s ~'
    $found = $LASTEXITCODE
} finally {
    [Console]::OutputEncoding = $savedEncoding
}
if ($found -ne 0 -or -not "$linuxHome".StartsWith('/')) {
    throw "Couldn't read the home folder from WSL distribution '$Distro' (wsl.exe -l lists them)."
}
$nvimWin = "$linuxHome/.local/bin/nvim-win"
if ($nvimWin.Contains('"')) { throw "Quotes aren't supported in the WSL home path: $linuxHome" }
& wsl.exe -d $Distro -e test -x $nvimWin
if ($LASTEXITCODE -ne 0) {
    Write-Warning "$nvimWin isn't there yet. Apply the dotfiles in '$Distro' first, or the entry will fail."
}

foreach ($parent in $targets.Keys) {
    $key = "$parent\$verb"
    # wsl.exe -e passes the quoted path to nvim-win as one argument, with no
    # shell in between. Stored as REG_SZ, so Explorer doesn't expand %VARS%.
    $command = 'wsl.exe -d {0} -e "{1}" "{2}"' -f $Distro, $nvimWin, $targets[$parent]
    if ($PSCmdlet.ShouldProcess("HKCU:\$key", "Set menu entry '$label' to run: $command")) {
        $verbKey = $hkcu.CreateSubKey($key)
        try {
            $verbKey.SetValue('', $label)
            $verbKey.SetValue('Icon', "$env:SystemRoot\System32\wsl.exe")
        } finally { $verbKey.Close() }
        $commandKey = $hkcu.CreateSubKey("$key\command")
        try { $commandKey.SetValue('', $command) } finally { $commandKey.Close() }
    }
}
