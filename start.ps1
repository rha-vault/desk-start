# RHA desk starter  (Windows 10/11, Windows PowerShell 5.1)
#
# Run on the PC that is getting a desk:
#     irm https://raw.githubusercontent.com/rha-vault/desk-start/main/start.ps1 | iex
#
# It shows a QR code and a short code. An RHA admin scans the QR code with a phone, signs in to GitHub
# (with their own two-factor code) and types the short code. That approval lets this PC download its
# own desk kit, once: the one set up for this exact computer from its RHA Desk Ready report. A PC with
# no install on file gets nothing. The kit's own installer then starts. A laptop that only uses a desk PC (listed under
# "pc_clients" in the kit's desk.json, e.g. Bob's Surface Pro) is found the same way and gets the client install.
#
# This file holds no keys and no passwords. The sign-in can read only the desk kit, it is never written
# to disk, and it stops working by itself after 8 hours.

function Start-RhaDesk {
    $ErrorActionPreference = "Stop"
    $ProgressPreference = "SilentlyContinue"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $ClientId = "Iv23liv2jGPurX7KZqUo"          # the GitHub app "RHA Desk Install". Public by design: it is not a secret.
    $Web      = "https://github.com"
    $Api      = "https://api.github.com"
    $KitDir   = Join-Path $env:USERPROFILE "RHA-Desk-Kit"
    $Entry    = "Install-Desk.cmd"            # what to start, at the top of the kit
    $Agent    = "rha-desk-start"

    # The QR code for https://github.com/login/device (version 3, error level M). It never changes.
    $Qr = @(
    "11111110110010101001001111111"
    "10000010111000110111101000001"
    "10111010111100100010001011101"
    "10111010111110000011101011101"
    "10111010100001101011001011101"
    "10000010010101000011101000001"
    "11111110101010101010101111111"
    "00000000110100011101000000000"
    "01101011001101110101101011111"
    "11110001000110111000111000101"
    "11100110101000100010100101111"
    "10101101010001101101111001010"
    "01110010001011101100101100000"
    "10110100100010100010111100011"
    "00010111100111001010000100111"
    "01000001011110001110100100001"
    "01001110110011011100111001010"
    "00111100001101110100111000111"
    "10111110101110001000010101011"
    "01000100011101010110101010001"
    "10010011001010101101111110010"
    "00000000111001101101100010011"
    "11111110101000001111101010111"
    "10000010010010101110100010001"
    "10111010111011011100111111001"
    "10111010000100110100110010100"
    "10111010111111000111000110101"
    "10000010111010111101101100010"
    "11111110011011001110100010011"
    )

    function Say($t) { Write-Host ("  " + $t) }
    function Stop-WithMessage($t) {
        Write-Host ""
        Write-Host ("  STOPPED: " + $t) -ForegroundColor Red
        Write-Host ""
        throw "rha-desk-start-stopped"
    }
    function Get-Api($path, $token) {
        $h = @{ Authorization = "Bearer $token"; Accept = "application/vnd.github+json"; "X-GitHub-Api-Version" = "2022-11-28" }
        return Invoke-RestMethod -Method Get -Uri ($Api + $path) -Headers $h -UserAgent $Agent -TimeoutSec 30
    }

    Write-Host ""
    Write-Host "  RHA DESK - starter" -ForegroundColor White
    if ($ClientId -notmatch "^[A-Za-z0-9._-]{12,}$" -or $ClientId -like "PUT-*") {
        Stop-WithMessage "this starter is not finished yet: the GitHub app's Client ID has not been filled in."
    }

    # ------------------------------------------------------------ 1. ask GitHub for a sign-in code
    try {
        $dev = Invoke-RestMethod -Method Post -Uri "$Web/login/device/code" -Headers @{ Accept = "application/json" } `
                 -Body @{ client_id = $ClientId } -UserAgent $Agent -TimeoutSec 30
    } catch { Stop-WithMessage ("GitHub could not be reached. Check the internet connection. (" + $_.Exception.Message + ")") }
    if (-not $dev.device_code -or -not $dev.user_code) {
        Stop-WithMessage ("GitHub did not give a sign-in code. It said: " + ("" + $dev.error_description + " " + $dev.error).Trim())
    }
    $wait = 5; if ($dev.interval) { $wait = [int]$dev.interval }
    $deadline = (Get-Date).AddSeconds(900); if ($dev.expires_in) { $deadline = (Get-Date).AddSeconds([int]$dev.expires_in - 5) }

    # ------------------------------------------------------------ 2. the window: QR code and short code
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $n = $Qr.Count; $quiet = 4; $cell = 9
    $side = ($n + 2 * $quiet) * $cell
    $bmp = New-Object System.Drawing.Bitmap($side, $side)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::White)
    for ($y = 0; $y -lt $n; $y++) {
        $row = $Qr[$y]
        for ($x = 0; $x -lt $n; $x++) {
            if ($row[$x] -eq "1") { $g.FillRectangle([System.Drawing.Brushes]::Black, ($x + $quiet) * $cell, ($y + $quiet) * $cell, $cell, $cell) }
        }
    }
    $g.Dispose()

    $W = 480
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "RHA Desk - sign in"
    $form.ClientSize = New-Object System.Drawing.Size($W, 690)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.BackColor = [System.Drawing.Color]::White
    $form.TopMost = $true
    function Add-Line($text, $top, $height, $size, $style, $color, $family) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $text
        $l.SetBounds(10, $top, $W - 20, $height)
        $l.TextAlign = "MiddleCenter"
        $l.Font = New-Object System.Drawing.Font($family, $size, $style)
        $l.ForeColor = $color
        $form.Controls.Add($l)
        return $l
    }
    $black = [System.Drawing.Color]::Black
    $gray = [System.Drawing.Color]::FromArgb(90, 90, 90)
    [void](Add-Line "Sign in to download the desk" 14 36 15 ([System.Drawing.FontStyle]::Bold) $black "Segoe UI")
    [void](Add-Line "1.  Scan this with your phone camera." 56 28 11 ([System.Drawing.FontStyle]::Regular) $black "Segoe UI")
    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.SetBounds([int](($W - $side) / 2), 90, $side, $side)
    $pic.Image = $bmp
    $form.Controls.Add($pic)
    $below = 90 + $side
    [void](Add-Line "2.  Sign in to GitHub. When it asks for a code, type:" ($below + 8) 28 11 ([System.Drawing.FontStyle]::Regular) $black "Segoe UI")
    [void](Add-Line ("" + $dev.user_code) ($below + 40) 70 34 ([System.Drawing.FontStyle]::Bold) $black "Consolas")
    [void](Add-Line "3.  Tap Continue, then Authorize." ($below + 114) 28 11 ([System.Drawing.FontStyle]::Regular) $black "Segoe UI")
    $status = Add-Line "Waiting for the approval on the phone..." ($below + 150) 26 10 ([System.Drawing.FontStyle]::Italic) $gray "Segoe UI"
    [void](Add-Line "No camera? Open  github.com/login/device  on any phone or PC." ($below + 180) 24 9 ([System.Drawing.FontStyle]::Regular) $gray "Segoe UI")
    [void](Add-Line "Close this window to cancel." ($below + 204) 22 9 ([System.Drawing.FontStyle]::Regular) $gray "Segoe UI")

    Say "A window with a QR code is open. Scan it, sign in to GitHub, and type the code:  $($dev.user_code)"
    $form.Show()
    $form.Activate()
    # the window is up; the loop below keeps it alive while it waits

    # ------------------------------------------------------------ 3. wait for the approval
    $token = $null
    $why = ""
    $next = (Get-Date).AddSeconds($wait)
    while ($form.Visible -and -not $token -and -not $why) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 80
        if ((Get-Date) -gt $deadline) { $why = "the code ran out before it was approved. Run the starter again for a new one."; break }
        if ((Get-Date) -lt $next) { continue }
        $r = $null
        try {
            $r = Invoke-RestMethod -Method Post -Uri "$Web/login/oauth/access_token" -Headers @{ Accept = "application/json" } `
                   -Body @{ client_id = $ClientId; device_code = $dev.device_code; grant_type = "urn:ietf:params:oauth:grant-type:device_code" } `
                   -UserAgent $Agent -TimeoutSec 20
        } catch { $status.Text = "Could not reach GitHub just now. Trying again..." }
        $next = (Get-Date).AddSeconds($wait)
        if (-not $r) { continue }
        if ($r.access_token) { $token = "" + $r.access_token; break }
        switch ("" + $r.error) {
            "authorization_pending" { $status.Text = "Waiting for the approval on the phone..." }
            "slow_down"             { $wait += 5; $next = (Get-Date).AddSeconds($wait) }
            "expired_token"         { $why = "the code ran out before it was approved. Run the starter again for a new one." }
            "access_denied"         { $why = "the sign-in was cancelled on the phone." }
            default                 { $why = "GitHub refused the sign-in: " + ("" + $r.error_description + " (" + $r.error + ")").Trim() }
        }
    }
    $closedByHand = (-not $form.Visible) -and (-not $token) -and (-not $why)
    $form.Close(); $form.Dispose(); $bmp.Dispose()
    if ($closedByHand) { Stop-WithMessage "the sign-in window was closed. Nothing was downloaded." }
    if (-not $token) { Stop-WithMessage $why }
    Say "Approved."

    # ------------------------------------------------------------ 4. the custom install on file for THIS PC
    # Every PC gets its own install, set from its RHA Desk Ready report. A kit records the PC it was set for
    # in team\<desk>\desk.json ("pc": { "computer": ... }). Only the kit that names this PC is downloaded.
    # A laptop that only USES a desk PC is listed in the same file under "pc_clients" (an array of the same kind of block,
    # with "role": "client"); it is found the same way, and the kit's own installer then runs in client mode.
    $pcName = ("" + $env:COMPUTERNAME).Trim()
    $repo = $null; $desk = $null; $pcBlock = $null; $seen = 0
    try {
        foreach ($inst in @((Get-Api "/user/installations?per_page=100" $token).installations)) {
            foreach ($r in @((Get-Api ("/user/installations/" + $inst.id + "/repositories?per_page=100") $token).repositories)) {
                if (-not $r -or -not $r.full_name) { continue }
                $seen++
                $folders = @()
                try {
                    # GitHub answers with a list; it arrives as one object, so it is walked item by item here
                    $listing = Get-Api ("/repos/" + $r.full_name + "/contents/team") $token
                    $folders = @(foreach ($e in @($listing)) { if ($e -and ("" + $e.type) -eq "dir") { $e } })
                } catch { }       # no team folder: not a desk kit
                foreach ($f in $folders) {
                    $d = $null
                    try {
                        $file = Get-Api ("/repos/" + $r.full_name + "/contents/team/" + [uri]::EscapeDataString("" + $f.name) + "/desk.json") $token
                        $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((("" + $file.content) -replace "\s", "")))
                        $d = $json.TrimStart([char]0xFEFF) | ConvertFrom-Json
                    } catch { }
                    $hit = $null
                    if ($d -and $pcName) {
                        foreach ($b in (@($d.pc) + @($d.pc_clients))) {      # "pc" first: a desk PC is found exactly as before
                            if ($b -and (("" + $b.computer).Trim() -ieq $pcName)) { $hit = $b; break }
                        }
                    }
                    if ($hit) { $repo = $r; $desk = $d; $pcBlock = $hit; break }
                }
                if ($repo) { break }
            }
            if ($repo) { break }
        }
    } catch { $token = $null; Stop-WithMessage ("the sign-in worked, but GitHub would not list the desk kit. (" + $_.Exception.Message + ")") }
    if ($seen -eq 0) {
        $token = $null
        Stop-WithMessage "the sign-in worked, but it cannot see a desk kit. The GitHub app has to be installed on the kit's repository, and the person who signed in needs access to it."
    }
    if (-not $repo) {
        $token = $null
        Stop-WithMessage ("no custom install is on file for this PC (" + $pcName + "). Each PC gets its own: run RHA Desk Ready on this PC, send its report in, and run the starter again once its install is set up.")
    }
    $branch = "" + $repo.default_branch; if (-not $branch) { $branch = "main" }
    Say ("This PC: " + $pcName)
    Say ("Custom install on file: " + ("" + $desk.person) + ", readiness check of " + ("" + $pcBlock.checked) + ".")
    if (("" + $pcBlock.role).Trim().ToLower() -eq "client") {
        Say "This PC is a client of the desk PC: it gets the tools only. Transcription and the desk server stay on the desk PC."
    }
    if ($pcBlock.speech -and $pcBlock.speech.model) {
        $where = if (("" + $pcBlock.speech.device) -eq "cpu") { "on the processor" } elseif (("" + $pcBlock.speech.device) -eq "cuda") { "on the graphics card" } else { "" }
        Say (("Call transcription for this PC: " + $pcBlock.speech.model + " " + $where).Trim() + ".")
    }

    # ------------------------------------------------------------ 5. download and unpack
    $id = [guid]::NewGuid().ToString("N").Substring(0, 8)
    $zip = Join-Path $env:TEMP ("rhak-" + $id + ".zip")
    $tmp = Join-Path $env:TEMP ("rhak-" + $id)
    function Clear-Download {      # this run's own temporary files, also when it stops early
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
    Say "Downloading (about 75 MB)..."
    try {
        Invoke-WebRequest -UseBasicParsing -Uri ($Api + "/repos/" + $repo.full_name + "/zipball/" + $branch) -OutFile $zip -UserAgent $Agent `
            -Headers @{ Authorization = "Bearer $token"; Accept = "application/vnd.github+json"; "X-GitHub-Api-Version" = "2022-11-28" }
    } catch { $token = $null; Clear-Download; Stop-WithMessage ("the download failed. (" + $_.Exception.Message + ")") }
    $token = $null        # not needed again, and never written anywhere
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    try { [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $tmp) }
    catch { Clear-Download; Stop-WithMessage ("the download could not be unpacked. (" + $_.Exception.Message + ")") }
    $top = @(Get-ChildItem -LiteralPath $tmp -Directory)
    if ($top.Count -ne 1 -or -not (Test-Path -LiteralPath (Join-Path $top[0].FullName $Entry))) {
        Clear-Download
        Stop-WithMessage "the download does not look like a desk kit (no $Entry at the top). Nothing was installed."
    }
    if (Test-Path -LiteralPath $KitDir) {
        # keep the earlier copy, moved aside: nothing is deleted
        $aside = $KitDir + ".old-" + (Get-Date -Format "yyyyMMdd-HHmmss")
        Move-Item -LiteralPath $KitDir -Destination $aside
        Say ("An earlier kit was there. It is now at " + $aside)
    }
    Move-Item -LiteralPath $top[0].FullName -Destination $KitDir
    Clear-Download
    Say ("The desk kit is at " + $KitDir)

    # ------------------------------------------------------------ 6. hand over to the kit's installer
    Say "Starting the installer..."
    Write-Host ""
    & (Join-Path $KitDir $Entry)
}

try { Start-RhaDesk }
catch {
    if ("" + $_.Exception.Message -ne "rha-desk-start-stopped") {
        Write-Host ""
        Write-Host ("  STOPPED: " + $_.Exception.Message) -ForegroundColor Red
    }
    Write-Host "  Nothing else was changed on this PC. Close this window, or run the starter again."
}
