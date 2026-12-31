# Security Policy

## Supported versions

| Version | Supported |
| --- | --- |
| 2.x | Yes |
| < 2.0 | No |

## Reporting a vulnerability

Please report security or privacy issues **privately** using GitHub's
[private vulnerability reporting](https://github.com/ali-khodaie-work/netmind/security/advisories/new)
(Security → Report a vulnerability). If that is unavailable, open an issue that
contains no sensitive details and ask for a private channel.

Helpful details:

- NetMind version (`NetMind.ps1 -Version`) and Windows build
- Which part is affected (installer, workflow, admin batch, UI)
- Steps to reproduce and the expected impact
- A redacted excerpt of the run log from `%LOCALAPPDATA%\NetMind\logs`
  (logs can contain local proxy addresses, adapter names and Windows user paths)

Please do not publish a proof of concept before a fix is available.

## What NetMind does with privileges

- Normal runs use the current user's token and only write under `HKCU` and
  `%LOCALAPPDATA%\NetMind`.
- When system-level leftovers are detected, NetMind starts a second
  `powershell.exe` process with `-Verb RunAs` (one UAC prompt) and passes it a
  temporary JSON request file in `%TEMP%`. The elevated child runs
  `src\NetMind.ps1 -AdminTask` with the same script files that are installed
  under `%LOCALAPPDATA%\NetMind\app`.
- Admin tasks are limited to: `netsh winhttp reset proxy`, deleting dead
  loopback proxy environment variables at Machine scope, resetting DNS on
  physical adapters that point to loopback, disabling orphan TUN adapters,
  turning off a stale Windscribe firewall via `windscribe-cli.exe`, and
  restarting the `WindscribeService` or `ArmanVPNTun` services.
- No downloaded code is executed; NetMind has no auto-update mechanism.

## Handling untrusted input

- Registry values, connection blobs, adapter names and command output are
  parsed as data. Connection blobs are validated before being rebuilt and
  re-parsed before being written back.
- PowerShell scripts and `UiControls.cs` are loaded from the installed
  application folder. Keep that folder writable only by the current user.

## Scope

In scope: privilege escalation through the elevated admin batch, arbitrary
file writes or command execution caused by crafted registry/network values,
unexpected network changes, and leaks of local data from the repository.
Out of scope: issues that require an attacker to already control the user's
profile or an administrator account.
