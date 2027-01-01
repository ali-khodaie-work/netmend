# Security Policy

## Supported versions

| Version | Supported |
| --- | --- |
| 2.x (including 2.2.x) | Yes |
| < 2.0 | No |

## Reporting a vulnerability

Please report security or privacy issues **privately** using GitHub's
[private vulnerability reporting](https://github.com/ali-khodaie-work/netmend/security/advisories/new)
(Security → Report a vulnerability). If that is unavailable, open an issue that
contains no sensitive details and ask for a private channel.

Helpful details:

- Netmend version (`Netmend.ps1 -Version`) and Windows build
- Which part is affected (installer, workflow, admin batch, UI)
- Steps to reproduce and the expected impact
- A redacted excerpt of the run log from `%LOCALAPPDATA%\Netmend\logs`
  (logs can contain local proxy addresses, adapter names and Windows user paths)

Please do not publish a proof of concept before a fix is available.

## What Netmend does with privileges

- Normal runs use the current user's token and only write under `HKCU`,
  `%LOCALAPPDATA%\Netmend`, and OpenCode's `service.json` (by default
  `%USERPROFILE%\.config\opencode\service.json`; overridable with
  `OPENCODE_CONFIG_DIR`, `XDG_CONFIG_HOME` or `NETMEND_OPENCODE_DIR`).
- On **every** run (including opening the app) Netmend intentionally purges
  all old Windows proxy settings: user WinINET `ProxyServer`/`ProxyEnable`/
  `AutoConfigURL`, every connection blob under `Connections`, and user proxy
  environment variables (`HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `FTP_PROXY`,
  `SOCKS_PROXY`, `WS_PROXY`, `WSS_PROXY` and lowercase forms). Proxy variables
  inherited from the launching shell are cleared in the Netmend process only,
  never in the parent shell. `NO_PROXY`, bypass lists, blob trailing bytes and
  the AutoDetect bit are preserved.
- For OpenCode, only proxy environment variables (`HTTP_PROXY`, `HTTPS_PROXY`,
  `ALL_PROXY`, `FTP_PROXY` and their lowercase spellings) inside `env` are
  changed. The service `password`, `NO_PROXY`/`no_proxy`, unrelated fields,
  variables, key order and formatting are preserved. The original file is
  backed up to `%LOCALAPPDATA%\Netmend\backups\opencode-service-<stamp>.json`
  before any change, the rewritten JSON is validated in memory and in a
  temporary file before it replaces the original, and any failure leaves the
  original file untouched. A candidate proxy is accepted only after a real
  HTTP probe confirms it forwards traffic; candidates include WinINET, WinHTTP,
  inherited environment variables and listening loopback ports.
- After a real OpenCode change, Netmend may run `opencode-cli.exe service
  restart` (discovered from the running `--service` process, the Rune CLI
  folder or the desktop app folder) to reload OpenCode's background service.
  This never runs elevated, is skipped in `-DryRun`, and can be disabled with
  `NETMEND_OPENCODE_NO_RESTART=1`. The command arguments are fixed and never
  include data from `service.json`. A final HTTP probe through the newly
  persisted proxy is then run and the result is logged/reported.
- OpenCode's service password is never written to logs or reports, and
  credentials embedded in proxy URLs are masked (`scheme://***@host:port`)
  before any logging.
- When system-level leftovers are detected, Netmend starts a second
  `powershell.exe` process with `-Verb RunAs` (one UAC prompt) and passes it a
  temporary JSON request file in `%TEMP%`. The elevated child runs
  `src\Netmend.ps1 -AdminTask` with the same script files that are installed
  under `%LOCALAPPDATA%\Netmend\app`.
- Admin tasks are limited to: `netsh winhttp reset proxy` for any non-direct
  WinHTTP proxy, deleting non-empty proxy environment variables at Machine
  scope, deleting all `netsh interface portproxy` rules, resetting DNS on
  physical adapters that point to loopback, disabling orphan TUN adapters,
  turning off a stale Windscribe firewall via `windscribe-cli.exe`, and
  restarting the `WindscribeService` or `ArmanVPNTun` services. Active VPN or
  proxy applications are never killed, and active TUN adapters are not
  disabled.
- Restarting `WindscribeService` can relaunch the Windscribe GUI. Netmend
  records which Windscribe GUI processes already existed before the run/task
  and closes only newly spawned `Windscribe` GUI processes (`WindscribeService`
  and `windscribe-cli` are never stopped).
- Before the first write, Netmend backs up user WinINET settings, machine
  `Connections` and the `PortProxy` registry key as JSON plus three `.reg`
  files. If the backup cannot be written, no changes are applied.
- No downloaded code is executed; Netmend has no auto-update mechanism.

## Handling untrusted input

- Registry values, connection blobs, adapter names and command output are
  parsed as data. Connection blobs are validated before being rebuilt and
  re-parsed before being written back.
- `service.json` is parsed with the strict, depth-limited ordered JSON helper in
  `OpenCodeJson.cs` (it handles keys that differ only by case, such as
  `NO_PROXY` and `no_proxy`, which Windows PowerShell 5.1's `ConvertFrom-Json`
  rejects). Proxy values are never executed; they are parsed as URLs, probed
  over the network, and written back only as JSON strings through the helper.
- PowerShell scripts, `UiControls.cs` and `OpenCodeJson.cs` are loaded from the
  installed application folder. Keep that folder writable only by the current
  user.

## Scope

In scope: privilege escalation through the elevated admin batch, arbitrary
file writes or command execution caused by crafted registry/network values or
a crafted OpenCode `service.json`, unexpected network changes, unintended
modification of non-proxy OpenCode settings, and leaks of local data or
credentials from the repository or logs.
Out of scope: issues that require an attacker to already control the user's
profile or an administrator account.
