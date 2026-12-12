# Sets up Raspberry Pis as kiosk displays for FTC events. It copies the shell scripts in
# pi\ to each Pi with scp, runs pi/setup.sh there and shows its output. On each Pi that:
#   - turns on desktop autologin and turns off screen blanking
#   - installs a launcher that waits for the scoring system, then opens Chromium
#     full screen (kiosk) at http://<scoring>/event/<code>/display and restarts it
#     if it closes or crashes
#   - adds it to desktop autostart, then reboots the Pi
#   - optionally gives the Pi a new hostname (for Pis all imaged with the same name)
# Safe to run more than once (e.g. to change the event code).
#
# After each Pi it asks whether there is another one to set up: give its hostname or IP,
# a new hostname if it needs one, its event code, and whether its password differs from the last one.
#
# Usage: .\setup_display_pi.ps1 [-PiHost display1,display2] [-ScoringIp 192.168.6.198] [-EventCode ustxcensm2] [-User ftc] [-NoReboot]
#        .\setup_display_pi.ps1 -PiHost display2 -NewHostname display4 [...]
# Anything not given is asked for. Pis listed in -PiHost all get -EventCode and the same password.
# -NewHostname works with one -PiHost only. The password is asked for (or read from $env:PI_PASS if set).
param(
    [string[]]$PiHost,
    [string]$ScoringIp,
    [string]$EventCode,
    [string]$User,
    [string]$NewHostname,
    [switch]$NoReboot
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

function Read-Value($prompt, $default) {
    $v = Read-Host $(if ($default) { "$prompt [$default]" } else { $prompt })
    if (-not $v) { $v = $default }
    if (-not $v) { Write-Host "$prompt is required." -ForegroundColor Red; exit 1 }
    return $v.Trim()
}
function Read-YesNo($prompt, [bool]$default) {
    $v = Read-Host "$prompt $(if ($default) { '[Y/n]' } else { '[y/N]' })"
    if (-not $v) { return $default }
    return $v.Trim() -match '^y'
}
function Read-Password($who) {
    $sec = Read-Host "Password for $who" -AsSecureString
    return [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
}
function Read-EventCode($default) {
    if ($cfg.events) { $cfg.events.PSObject.Properties | ForEach-Object { Write-Host "  $($_.Name) = $($_.Value)" } }
    $code = (Read-Value "Event code" $default).ToLower()
    if ($code -notmatch '^[a-z0-9_-]+$') { Write-Host "Bad event code: $code" -ForegroundColor Red; exit 1 }
    if ($script:scoringEvents -and ($script:scoringEvents -notcontains $code)) {
        Write-Host "Warning: $code is not one of the scoring system's events: $($script:scoringEvents -join ', ')" -ForegroundColor Yellow
    }
    return $code
}

# Defaults for the scoring IP and event list. Only used when this folder sits inside
# FTC_Display_Manager (the OBS switcher), which keeps a config.json one folder up.
# On its own, it just asks.
$cfg = $null
$cfgFile = Join-Path $PSScriptRoot "..\config.json"
if (Test-Path $cfgFile) { $cfg = Get-Content $cfgFile -Raw | ConvertFrom-Json }

# --- Settings shared by every Pi ---------------------------------------------
$interactive = -not $PiHost   # given hosts on the command line, the username defaults to ftc without asking
if (-not $ScoringIp) { $ScoringIp = Read-Value "Scoring system IP" $cfg.ftc_host }
$ScoringIp = $ScoringIp.Trim() -replace '^https?://', '' -replace '/+$', ''
if ($ScoringIp -notmatch '^[A-Za-z0-9.:-]+$') { Write-Host "Bad scoring IP: $ScoringIp" -ForegroundColor Red; exit 1 }

$scoringEvents = $null
try {
    $scoringEvents = (Invoke-RestMethod -TimeoutSec 5 "http://$ScoringIp/api/v1/events/").eventCodes
} catch {
    Write-Host "Warning: can't reach the scoring system at $ScoringIp from this computer. Continuing anyway." -ForegroundColor Yellow
}
if (-not $User) { $User = if ($interactive) { Read-Value "Pi username" "ftc" } else { "ftc" } }

# --- Running the setup on a Pi ----------------------------------------------
# pi\setup.sh does the work on the Pi (with the launcher and templates next to it).
# The folder is copied to ~/ftc-pi-setup on the Pi with scp, setup.sh is started in the
# background there (so a dropped connection doesn't stop it), and this script follows its
# log until it writes its exit code.
$piDir = Join-Path $PSScriptRoot "pi"
if (-not (Test-Path (Join-Path $piDir "setup.sh"))) { Write-Host "Missing $piDir\setup.sh" -ForegroundColor Red; exit 1 }
$sshOpts = @("-o", "StrictHostKeyChecking=accept-new", "-o", "ConnectTimeout=10")

function Write-SetupFailed($piHost, $why) {
    Write-Host "Setup of $piHost failed: $why" -ForegroundColor Red
    Write-Host "Check it's on and reachable (try its IP if the name doesn't work) and the password is right." -ForegroundColor Red
    Write-Host "If SSH said the host identification changed: another device may be using the name $piHost. If you're sure this Pi was re-imaged, run: ssh-keygen -R $piHost" -ForegroundColor Red
}

# Sets up one Pi (renaming it to $newName if given); returns $true if it worked
function Install-Pi($piHost, $newName, $eventCode, $pass) {
    $url = "http://$ScoringIp/event/$eventCode/display"
    $rename = if ($newName) { ", renaming it to $newName" } else { "" }
    Write-Host "`n=== Setting up $User@$piHost to show $url$rename" -ForegroundColor Cyan
    $target = "$User@$piHost"
    $env:PI_PASS = $pass   # read by the askpass helper when ssh/scp ask for the password

    # 1. Copy the pi folder over, replacing any copy from an earlier run
    & ssh -n @sshOpts $target "rm -rf ~/ftc-pi-setup && mkdir ~/ftc-pi-setup"
    if ($LASTEXITCODE -ne 0) { Write-SetupFailed $piHost "couldn't connect (ssh exit $LASTEXITCODE)"; return $false }
    & scp -q -r @sshOpts @((Get-ChildItem $piDir).FullName) "${target}:ftc-pi-setup/"
    if ($LASTEXITCODE -ne 0) { Write-SetupFailed $piHost "couldn't copy the setup scripts (scp exit $LASTEXITCODE)"; return $false }

    # 2. Start setup.sh in the background. The password goes over ssh's input, never on a command line.
    #    (sed drops Windows line endings, in case git or an editor added them.)
    $reboot = if ($NoReboot) { "0" } else { "1" }
    $start = "read -r PW; export PW; cd ~/ftc-pi-setup && sed -i 's/\r$//' *.sh templates/* && " +
             "setsid nohup bash setup.sh '$url' '$ScoringIp' '$newName' '$reboot' </dev/null >setup.log 2>&1 &"
    try {
        [IO.File]::WriteAllText($passFile, "$pass`n")
        $p = Start-Process ssh -NoNewWindow -Wait -PassThru -RedirectStandardInput $passFile `
            -ArgumentList (($sshOpts -join " ") + " $target `"$start`"")
    } finally {
        Remove-Item $passFile -ErrorAction SilentlyContinue
    }
    if ($p.ExitCode -ne 0) { Write-SetupFailed $piHost "couldn't start the setup script (ssh exit $($p.ExitCode))"; return $false }

    # 3. Follow its log until it writes its exit code. Only complete lines are shown until it's done.
    $shown = 0; $misses = 0; $status = ""
    while (-not $status) {
        Start-Sleep -Seconds 2
        $from = $shown + 1
        $poll = "s=`$(cat ~/ftc-pi-setup/status 2>/dev/null); " +
                "if [ -z `$s ]; then e=`$(wc -l < ~/ftc-pi-setup/setup.log); else e='`$'; fi; " +
                "{ [ `$e = '`$' ] || [ `$e -ge $from ]; } && sed -n $from,`${e}p ~/ftc-pi-setup/setup.log; " +
                "echo @@STATUS=`$s"
        $out = & ssh -n @sshOpts $target $poll   # -n: never read this script's input (the prompts' answers)
        if ($LASTEXITCODE -ne 0) {
            if (++$misses -ge 15) { Write-SetupFailed $piHost "lost contact with the Pi for 30 seconds"; return $false }
            continue
        }
        $misses = 0
        foreach ($line in $out) {
            if ($line -like "@@STATUS=*") { $status = $line.Substring(9).Trim() }
            else { Write-Host $line; $shown++ }
        }
    }
    if ($status -ne "0") { Write-SetupFailed $piHost "the setup script stopped with an error (exit $status); see its output above, or ~/ftc-pi-setup/setup.log on the Pi"; return $false }

    if ($newName -and $newName -ne $piHost) {
        # The old name now belongs to no Pi (or to the next freshly imaged one): forget its SSH key,
        # so connecting to that name later doesn't fail with "host identification has changed"
        if ($piHost -notmatch '^[0-9.]+$|:') { ssh-keygen -R $piHost 2>&1 | Out-Null }
        Write-Host "Done: $piHost is now called $newName and will show $url" -ForegroundColor Green
    } else {
        Write-Host "Done: $piHost will show $url" -ForegroundColor Green
    }
    return $true
}

function Read-NewHostname($current) {
    $v = (Read-Host "New hostname for this Pi (Enter to keep '$current')").Trim()
    if ($v -and $v -notmatch '^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$') {
        Write-Host "Bad hostname: $v (letters, digits and dashes only)" -ForegroundColor Red; exit 1
    }
    if ($v -eq $current) { $v = "" }
    return $v
}

# --- Set up each Pi -----------------------------------------------------------
$askpass    = Join-Path $env:TEMP "ftc_askpass_$PID.cmd"
$passFile   = Join-Path $env:TEMP "ftc_pipass_$PID.txt"
Set-Content -Path $askpass -Encoding ascii -Value '@powershell -NoProfile -Command "[Console]::Out.Write($env:PI_PASS)"'
$env:SSH_ASKPASS = $askpass
$env:SSH_ASKPASS_REQUIRE = "force"
$pass = $env:PI_PASS
$results = @()
try {
    # Pis given on the command line share the event code and password
    $queue = @($PiHost | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($NewHostname) {
        if ($queue.Count -ne 1) { Write-Host "-NewHostname needs exactly one -PiHost." -ForegroundColor Red; exit 1 }
        if ($NewHostname -notmatch '^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$') { Write-Host "Bad hostname: $NewHostname" -ForegroundColor Red; exit 1 }
        if ($NewHostname -eq $queue[0]) { $NewHostname = "" }
    }
    $newName = $NewHostname
    if (-not $queue) {
        $queue = @(Read-Value "Pi hostname or IP" "")
        $newName = Read-NewHostname $queue[0]
    }
    if (-not $EventCode) { $EventCode = Read-EventCode "" } else { $EventCode = $EventCode.ToLower() }
    if (-not $pass) { $pass = Read-Password "$User@$($queue[0])" }

    while ($true) {
        foreach ($h in $queue) {
            $ok = Install-Pi $h $newName $EventCode $pass
            $results += [pscustomobject]@{
                Pi = $h; "Now called" = $(if ($newName) { $newName } else { $h }); Event = $EventCode
                Result = $(if ($ok) { "OK" } else { "FAILED" })
            }
        }
        Write-Host ""
        if (-not (Read-YesNo "Set up another Pi?" $false)) { break }
        $queue = @(Read-Value "Pi hostname or IP" "")
        $newName = Read-NewHostname $queue[0]
        $EventCode = Read-EventCode $EventCode
        if (Read-YesNo "Does $($queue[0]) have a different password than the last Pi?" $false) {
            $pass = Read-Password "$User@$($queue[0])"
        }
    }
} finally {
    Remove-Item $askpass, $passFile -ErrorAction SilentlyContinue
    Remove-Item Env:PI_PASS, Env:SSH_ASKPASS, Env:SSH_ASKPASS_REQUIRE -ErrorAction SilentlyContinue
}

Write-Host "`n=== Summary"
$results | Format-Table -AutoSize | Out-String | Write-Host
if (-not $NoReboot -and ($results.Result -contains "OK")) {
    Write-Host "The Pis that worked are rebooting; each display opens about a minute after its desktop appears."
}
if ($results | Where-Object { $_.Result -eq "OK" -and $_."Now called" -ne $_.Pi }) {
    Write-Host "Renamed Pis use their new name after they restart; it can take a minute or two before the name works on the network."
}
if ($results.Result -contains "FAILED") { exit 1 }
