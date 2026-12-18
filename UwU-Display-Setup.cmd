@echo off
setlocal EnableExtensions DisableDelayedExpansion
title UwU display task setup
echo UwU display task setup
echo.
set "UWU_SETUP=%~f0"
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "result=1"
if /i "%~1"=="--elevated" goto install
echo Checking administrator access...
"%PS_EXE%" -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop'; $me=[Security.Principal.WindowsIdentity]::GetCurrent(); $p=[Security.Principal.WindowsPrincipal]::new($me); if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Start-Process -FilePath $env:UWU_SETUP -ArgumentList '--elevated' -Verb RunAs; exit 42 }; exit 0"
set "status=%errorlevel%"
if "%status%"=="42" exit /b 0
if "%status%"=="0" goto install
echo SETUP STOPPED - Administrator approval was cancelled or could not be obtained.
echo You can also right-click this file and select Run as administrator.
goto finish

:install
echo Installing DisplaySleep and DisplayWake for REX-DIY-1\rex...
echo.
rem Read the PowerShell section of this file directly. No companion script is needed.
"%PS_EXE%" -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop'; $lines=[IO.File]::ReadAllLines($env:UWU_SETUP); $marker=[Array]::IndexOf($lines,':UWU_POWERSHELL'); if ($marker -lt 0 -or $marker+1 -ge $lines.Length) { throw 'Installer is incomplete.' }; $source = $lines[($marker+1)..($lines.Length-1)] -join [Environment]::NewLine; & ([scriptblock]::Create($source)); exit $LASTEXITCODE"
set "result=%errorlevel%"
echo.
if "%result%"=="12" goto finish
if not "%result%"=="0" goto failed
echo SUCCESS - Both display tasks are registered and ready.
echo No sleep or wake command was sent.
goto finish

:failed
echo SETUP FAILED - PowerShell returned exit code %result%.
echo The error details are above.

:finish
echo.
echo Press any key to close this window.
pause >nul
exit /b %result%

:UWU_POWERSHELL
$ErrorActionPreference = 'Stop'
$user = 'REX-DIY-1\rex'
$exe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"


# Fingerprints of the two older installers' commands (UTF-8, LF endings).
# Never run a command read from an existing task to identify it.
$previous = @{
    DisplaySleep = @('96D7631DFFB49BC5ECC9BE140FB4EA7AC751642819487E1BF5878E1166CE2B51', '439EAF04DB30059F7B42BF0ED6328C62D9500039FAAB5B9850954B73AF534834')
    DisplayWake  = @('8ED02CD17EF7589CE579FF73B8E20F779E77A98EBD2D5F4228A350F4F248D28D', 'D170ECB759E337EF1E8C098F57009BB335B4E74278AC8B9290B0ACAE3C94276F')
}

function Get-DisplayCommandHash([string]$Text) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text.Trim().Replace("`r", ''))
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') }
    finally { $sha.Dispose() }
}

function Get-DisplayTaskStatus($Task, $Name, $ScriptText, $ArgumentsText) {
    if ($null -eq $Task) { return 'Create' }
    if ($Task.Actions.Count -ne 1 -or $Task.Triggers.Count -gt 0) { return 'Confirm' }
    $act = $Task.Actions[0]
    $owner = [string]$Task.Principal.UserId
    if ($owner -notin @($user, $identity.User.Value, $env:USERNAME)) { return 'Confirm' }
    if ($act.Execute -notin @($exe, 'powershell.exe')) { return 'Confirm' }
    $encodedArg = [regex]::Match([string]$act.Arguments, '(?i)^-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand ([a-z0-9+/=]+)$')
    if (-not $encodedArg.Success) { return 'Confirm' }
    try {
        $oldText = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($encodedArg.Groups[1].Value))
    } catch { return 'Confirm' }
    $hash = Get-DisplayCommandHash $oldText
    if ($hash -ne (Get-DisplayCommandHash $ScriptText)) {
        if ($hash -in $previous[$Name]) { return 'Update' }
        return 'Confirm'
    }
    if ($act.Execute -eq $exe -and $act.Arguments -ceq $ArgumentsText -and
        [string]::IsNullOrEmpty($act.WorkingDirectory) -and
        [string]$Task.Principal.LogonType -in @('Interactive','3') -and
        [string]$Task.Principal.RunLevel -in @('Limited','0') -and
        $Task.Settings.Enabled -and $Task.Settings.AllowDemandStart -and
        [string]$Task.Settings.MultipleInstances -in @('IgnoreNew','2') -and
        $Task.Settings.ExecutionTimeLimit -in @('PT1M','PT60S','PT1M0S') -and
        $Task.Description -eq "UwU display control: $Name") {
        return 'Unchanged'
    }
    return 'Update'
}

function Install-UwUDisplayTasks {
$common = @'
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class DisplayControl {
    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(
        IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern void mouse_event(
        uint flags, int dx, int dy, uint data, UIntPtr extra);
}
"@
'@

$tasks = [ordered]@{
    DisplaySleep = @'
Start-Sleep -Seconds 1
# WM_SYSCOMMAND / SC_MONITORPOWER / power off
[void][DisplayControl]::SendMessage(
    [IntPtr]0xFFFF, 0x0112, [IntPtr]0xF170, [IntPtr]2
)
'@
    DisplayWake = @'
[DisplayControl]::mouse_event(1, 0, 1, 0, [UIntPtr]::Zero)
Start-Sleep -Milliseconds 100
[DisplayControl]::mouse_event(1, 0, -1, 0, [UIntPtr]::Zero)
'@
}

    $existing = @{}
    foreach ($task in (Get-ScheduledTask -TaskPath '\')) {
        if ($task.TaskPath -eq '\') { $existing[$task.TaskName] = $task }
    }
    $plan = [ordered]@{}
    $conflicts = @()
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 1)

    foreach ($name in $tasks.Keys) {
        $scriptText = $common + [Environment]::NewLine + $tasks[$name]
        [void][scriptblock]::Create($scriptText)
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($scriptText))
        $arguments = "-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand $encoded"
        $action = New-ScheduledTaskAction -Execute $exe -Argument $arguments

        $definition = @{
            TaskName    = $name
            TaskPath    = '\'
            Description = "UwU display control: $name"
            Action      = $action
            Principal   = $principal
            Settings    = $settings
        }
        $old = $existing[$name]
        $status = Get-DisplayTaskStatus $old $name $scriptText $arguments
        $plan[$name] = @{ Status = $status; Definition = $definition }
        if ($status -eq 'Confirm') {
            $conflicts += $name
            Write-Host "Existing task requires review: \$name" -ForegroundColor Yellow
            Write-Host "  User: $($old.Principal.UserId)"
            Write-Host "  Description: $($old.Description)"
            Write-Host "  Program: $($old.Actions.Execute -join ', ')"
        }
    }

    # Ask once before modifying either task. Only an explicit Y or YES replaces a conflict.
    if ($conflicts.Count -gt 0) {
        $answer = Read-Host "Replace these unrecognized tasks: $($conflicts -join ', ')? [y/N]"
        if ($answer -notin @('y','yes')) {
            Write-Host 'Cancelled. No tasks were changed.'
            exit 12
        }
    }

    foreach ($name in $plan.Keys) {
        $entry = $plan[$name]
        $definition = $entry.Definition
        if ($entry.Status -eq 'Unchanged') {
            Write-Host "Unchanged  $name"
        } elseif ($entry.Status -eq 'Create') {
            Register-ScheduledTask @definition | Out-Null
            Write-Host "Created    $name"
        } else {
            Register-ScheduledTask @definition -Force | Out-Null
            Write-Host "Updated    $name"
        }
    }

    $saved = @(Get-ScheduledTask -TaskPath '\' -TaskName DisplaySleep,DisplayWake)
    $saved | Sort-Object TaskName |
        Select-Object TaskName, State, @{Name='User'; Expression={$_.Principal.UserId}} |
        Format-Table -AutoSize | Out-Host

    if ($saved.Count -ne 2) {
        throw 'Could not verify both task registrations.'
    }
    foreach ($item in $saved) {
        $target = $plan[$item.TaskName].Definition.Action
        if ($item.Actions.Count -ne 1 -or $item.Actions[0].Execute -ne $target.Execute -or
            $item.Actions[0].Arguments -cne $target.Arguments) {
            throw "Saved action for $($item.TaskName) differs from the installer."
        }
        if ($item.State -ne 'Ready') {
            throw "Task $($item.TaskName) is $($item.State). Check Task Scheduler."
        }
    }
}

try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $account = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $account.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Administrator permission was not granted. Right-click this file and choose Run as administrator.'
    }
    if ($identity.Name -ne $user) {
        throw "Signed in as $($identity.Name). Run this installer as $user."
    }
    Install-UwUDisplayTasks
    exit 0
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    if ($_.InvocationInfo.PositionMessage) {
        Write-Host $_.InvocationInfo.PositionMessage
    }
    exit 1
}
