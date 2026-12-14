# Readiness check  (Windows 10/11, Windows PowerShell 5.1)
#
# Run on the PC that is getting an install, before install day:
#     irm https://raw.githubusercontent.com/rha-vault/desk-start/main/ready.ps1 | iex
#
# It looks at this PC and writes a short text report to the Desktop. Nothing is installed, nothing is
# changed, no Administrator rights are needed, and nothing is sent anywhere: you email the report yourself.
# The report holds the computer's name, its Windows version and hardware, which programs the install needs
# are already there, and which web addresses the PC can reach. No files, no passwords, no account names.

function Start-ReadyCheck {
    $ErrorActionPreference = "SilentlyContinue"
    $ProgressPreference = "SilentlyContinue"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $rows = New-Object System.Collections.ArrayList
    $problems = New-Object System.Collections.ArrayList
    function Row($k, $v) { [void]$rows.Add(("{0,-28} {1}" -f $k, $v)) }
    function Problem($t) { [void]$problems.Add($t) }

    Write-Host ""
    Write-Host "  READINESS CHECK - looking at this PC (about 20 seconds)..." -ForegroundColor White

    # ------------------------------------------------------------ the PC
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $disk = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='" + $env:SystemDrive + "'")
    $ramGb = 0; if ($cs.TotalPhysicalMemory) { $ramGb = [math]::Round($cs.TotalPhysicalMemory / 1GB) }
    $freeGb = 0; if ($disk.FreeSpace) { $freeGb = [math]::Round($disk.FreeSpace / 1GB) }
    Row "Computer name" $env:COMPUTERNAME
    Row "Checked" (Get-Date -Format "yyyy-MM-dd HH:mm")
    Row "Windows" (("" + $os.Caption + " " + $os.Version + " " + $os.OSArchitecture).Trim())
    Row "Make and model" (("" + $cs.Manufacturer + " " + $cs.Model).Trim())
    Row "Processor" (("" + $cpu.Name).Trim() + " (" + $cpu.NumberOfLogicalProcessors + " threads)")
    Row "Memory" ("$ramGb GB")
    Row ("Free on " + $env:SystemDrive) ("$freeGb GB")
    Row "On a company domain" $(if ($cs.PartOfDomain) { "yes" } else { "no" })
    if ($os.OSArchitecture -notmatch "64") { Problem "Windows is not 64-bit." }
    if ($ramGb -lt 8) { Problem "Less than 8 GB of memory." }
    if ($freeGb -lt 10) { Problem "Less than 10 GB free on the system drive." }
    if ([int]("" + $os.BuildNumber) -lt 19041) { Problem "Windows is older than Windows 10 version 2004." }

    # ------------------------------------------------------------ what PowerShell is allowed to do
    $mode = "" + $ExecutionContext.SessionState.LanguageMode
    Row "PowerShell" ("" + $PSVersionTable.PSVersion + ", language mode " + $mode)
    Row "Script policy" (((Get-ExecutionPolicy -List | ForEach-Object { "" + $_.Scope + "=" + $_.ExecutionPolicy }) -join ", "))
    if ($mode -ne "FullLanguage") { Problem "PowerShell is in a restricted language mode. The installer needs IT to allow it on this PC." }
    $admin = $false
    try { $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) } catch {}
    $inAdmins = $false
    try { $inAdmins = [bool](([Security.Principal.WindowsIdentity]::GetCurrent()).Groups | Where-Object { $_.Value -eq "S-1-5-32-544" }) } catch {}
    Row "Administrator sign-in" $(if ($admin -or $inAdmins) { "yes" } else { "not seen: Windows may ask for an administrator once, for Git for Windows" })

    # ------------------------------------------------------------ programs the install uses
    function Have($name) { $g = Get-Command $name -ErrorAction SilentlyContinue; if ($g) { return $g.Source } return "" }
    $winget = Have "winget"
    Row "winget (app installer)" $(if ($winget) { "present" } else { "missing" })
    $py = ""
    if (Have "py") { $py = ("" + (& py -3 --version 2>$null)).Trim() }
    if (-not $py) { $p = Have "python"; if ($p -and $p -notlike "*WindowsApps*") { $py = ("" + (& python --version 2>$null)).Trim() } }
    Row "Python" $(if ($py) { $py } else { "not installed (the installer adds it)" })
    $git = Have "git"
    Row "Git for Windows" $(if ($git) { ("" + (& git --version 2>$null)).Trim() } else { "not installed (the installer adds it; Windows asks to allow it)" })
    $claude = Join-Path $env:USERPROFILE ".local\bin\claude.exe"
    if (-not (Test-Path $claude)) { $claude = Have "claude" }
    Row "Claude Code" $(if ($claude) { "installed" } else { "not installed (the installer adds it)" })
    $app = $null
    try { $app = Get-AppxPackage -Name "Claude" | Where-Object { $_.Publisher -match "Anthropic" } | Select-Object -First 1 } catch {}
    Row "Claude desktop app" $(if ($app) { "installed, version " + $app.Version } else { "not installed (the installer adds it)" })
    if (-not $winget) { Problem "winget is missing. Python, Git and the Claude app are then installed by hand." }

    # ------------------------------------------------------------ what this PC can reach
    $proxy = ""
    try { $u = [Uri]"https://github.com"; $px = [Net.WebRequest]::GetSystemWebProxy().GetProxy($u); if ($px -and $px.Host -ne $u.Host) { $proxy = "" + $px.Host } } catch {}
    Row "Web proxy" $(if ($proxy) { "yes (" + $proxy + ")" } else { "none seen" })
    $sites = @(
        @("github.com", "the install is downloaded from here"),
        @("api.github.com", "the sign-in for the download"),
        @("raw.githubusercontent.com", "the starter"),
        @("pypi.org", "program libraries"),
        @("files.pythonhosted.org", "program libraries"),
        @("claude.ai", "Claude"),
        @("api.anthropic.com", "Claude"),
        @("api.hcssapps.com", "HCSS, only for installs that read HCSS")
    )
    foreach ($s in $sites) {
        $ok = $false
        try {
            $c = New-Object Net.Sockets.TcpClient
            $a = $c.BeginConnect($s[0], 443, $null, $null)
            if ($a.AsyncWaitHandle.WaitOne(5000)) { $c.EndConnect($a); $ok = $c.Connected }
            $c.Close()
        } catch {}
        Row ("Reach " + $s[0]) $(if ($ok) { "yes" } else { "NO  (" + $s[1] + ")" })
        if (-not $ok -and $s[0] -ne "api.hcssapps.com") { Problem ("This PC cannot reach " + $s[0] + " (" + $s[1] + "). IT may be blocking it.") }
        if (-not $ok -and $s[0] -eq "api.hcssapps.com") { Problem "This PC cannot reach api.hcssapps.com. That matters only for an install that reads HCSS." }
    }

    # ------------------------------------------------------------ the report
    $verdict = if ($problems.Count -eq 0) { "READY: nothing found that would stop an install." } else { "" + $problems.Count + " thing(s) to sort out first (listed below)." }
    $text = New-Object System.Collections.ArrayList
    [void]$text.Add("READINESS REPORT")
    [void]$text.Add("")
    [void]$text.Add("Result: " + $verdict)
    [void]$text.Add("")
    foreach ($r in $rows) { [void]$text.Add($r) }
    if ($problems.Count -gt 0) {
        [void]$text.Add("")
        [void]$text.Add("To sort out first:")
        foreach ($p in $problems) { [void]$text.Add("  - " + $p) }
    }
    [void]$text.Add("")
    [void]$text.Add("Nothing was installed or changed on this PC, and this report was not sent anywhere.")
    $desktop = [Environment]::GetFolderPath("Desktop")
    if (-not $desktop -or -not (Test-Path $desktop)) { $desktop = $env:USERPROFILE }
    if ($env:READY_OUT -and (Test-Path $env:READY_OUT)) { $desktop = $env:READY_OUT }      # for testing: save somewhere else
    $file = Join-Path $desktop ("Readiness-" + $env:COMPUTERNAME + ".txt")
    try { [IO.File]::WriteAllLines($file, [string[]]$text, [Text.Encoding]::ASCII) } catch { $file = "" }

    Write-Host ""
    foreach ($l in $text) { Write-Host ("  " + $l) }
    Write-Host ""
    if ($file) {
        Write-Host ("  The report is on the Desktop: " + $file) -ForegroundColor Green
        Write-Host "  Email that file to the person setting up your install. That is all."
    } else {
        Write-Host "  The report could not be saved. Copy the lines above into an email instead." -ForegroundColor Yellow
    }
    Write-Host ""
}

Start-ReadyCheck
