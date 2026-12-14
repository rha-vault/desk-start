# RHA desk starter

Puts an RHA desk kit on a new PC without a USB stick.

On the PC that is getting the desk, open PowerShell and run:

```powershell
irm https://raw.githubusercontent.com/rha-vault/desk-start/main/start.ps1 | iex
```

A window shows a QR code and a short code. An RHA admin scans the QR code with a phone, signs in to GitHub with their own two-factor code, types the short code and taps Authorize. The PC then downloads its own desk kit to `%USERPROFILE%\RHA-Desk-Kit` and starts its installer.

Every PC gets its own install. A kit is set up for one computer, by name, from that computer's RHA Desk Ready report. The starter downloads only the kit that names the PC it is running on. A PC with no install on file gets nothing.

## Readiness check, before install day

On the PC that is getting an install, open PowerShell and run:

```powershell
irm https://raw.githubusercontent.com/rha-vault/desk-start/main/ready.ps1 | iex
```

It looks at the PC and writes a short text report to the Desktop: the computer's name, its Windows version and hardware, which programs the install needs are already there, and which web addresses the PC can reach. Nothing is installed, nothing is changed and nothing is sent anywhere. The person emails the report in, and the computer's name is what puts that PC's install on file.

## What is and is not in here

| | |
|---|---|
| Keys, passwords, tokens | None. The Client ID in the script is a public identifier, not a secret. |
| The desk kit | Not here. It is in a private repository that only the approved sign-in can read. |
| What the sign-in can reach | Only the repositories the GitHub app "RHA Desk Install" is installed on, read-only. |
| How long the sign-in lasts | Up to 8 hours. It is held in memory only and never written to the PC. |

Without the approval on the phone, the script does nothing but show GitHub's sign-in code.

## If it stops

| It says | Do |
|---|---|
| The code ran out | Run the line again for a new code. Codes last 15 minutes. |
| No custom install is on file for this PC | Run RHA Desk Ready on the PC and send the report in. The line works once that PC's install has been set up. |
| It cannot see a desk kit | The GitHub app must be installed on the kit's repository, and the person who signed in needs access to that repository. |
| An earlier kit was there | Nothing is lost. The earlier folder is renamed `RHA-Desk-Kit.old-<date>-<time>`. |
