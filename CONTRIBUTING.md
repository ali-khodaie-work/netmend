# Contributing to Netmend

Thanks for helping improve Netmend! Issues and pull requests are welcome.

## Ground rules

- Full Windows proxy cleanup on every run is **intentional** (stale WinINET
  proxy/PAC, all connection blobs, user proxy env vars, and via UAC any
  non-direct WinHTTP proxy, machine proxy env vars and portproxy rules), because
  old VPN/proxy addresses and ports break internet access after tunnels close.
  What must stay conservative: never kill an active VPN/proxy application, never
  disable an active TUN adapter, and never write outside the scoped keys/tasks.
- Always take a backup before the first change (`Ensure-Backup`, and for
  OpenCode the `opencode-service-<stamp>.json` backup in `Repair-OpenCodeProxy`),
  and do not change anything in `-DryRun` mode. Dry-run wording must never claim
  that something was removed.
- OpenCode changes are limited to proxy variables inside `env` of
  `service.json`. Preserve the service password, `NO_PROXY`/`no_proxy`,
  unrelated fields and variables, key order and formatting; validate before
  replacing the live file; never log the service password or unmasked proxy
  credentials. Only reuse a proxy that passes a real probe (the final probe
  after an update is part of the required flow), and include healthy local
  loopback listeners such as `127.0.0.1:10810` as candidates.
- Do not add external dependencies. Netmend must keep working with Windows
  PowerShell 5.1 and the .NET Framework that ships with Windows 10/11.
- Keep the UI right-to-left Persian, dark, flat and calm: one accent blue
  (`#5B9DFF`), no gradients, no emojis, Western digits in the interface.
- Never commit personal data, logs, backups, `.lnk` files, tokens or local
  paths (for example `C:\Users\<name>`).

## Encoding rules

- Every `.ps1` file that contains Persian (or any non-ASCII) text **must be
  UTF-8 with BOM**, so Windows PowerShell 5.1 reads it correctly.
- `UiControls.cs` and `OpenCodeJson.cs` must stay C# 5 compatible (no string
  interpolation, no null-conditional operators, no expression-bodied members)
  because they are compiled by the .NET Framework compiler inside PowerShell
  5.1, and by the compiler under PowerShell 7. They are stored as UTF-8 without
  BOM.
- `service.json` must be parsed and written with `Netmend.OpenCodeJson`, not
  with `ConvertFrom-Json`/`ConvertTo-Json`: the real file contains keys that
  differ only by case (`NO_PROXY` and `no_proxy`), which Windows PowerShell 5.1
  refuses to load, and its key order and formatting must be preserved.
- New `.ps1` files are checked by the test suite for syntax, UTF-8 validity and
  a BOM.

## Development setup

```powershell
git clone https://github.com/ali-khodaie-work/netmend.git
cd netmend

# Run the GUI straight from the repository
.\Netmend.cmd

# Run the workflow without a window (read-only)
powershell -NoProfile -ExecutionPolicy Bypass -File .\src\Netmend.ps1 -NoGui -DryRun

# Run the tests
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

To test with isolated logs and backups, set `NETMEND_HOME` to a temporary
folder before running. Point OpenCode's config at a temporary folder too, and
disable the service restart so a development run never touches your real
OpenCode configuration or restarts its background service:

```powershell
$env:NETMEND_HOME = Join-Path $env:TEMP 'netmend-dev'
$env:NETMEND_OPENCODE_DIR = Join-Path $env:TEMP 'netmend-dev\opencode'
$env:NETMEND_OPENCODE_NO_RESTART = '1'
```

## What to test

- `tests/Run-Tests.ps1` must pass (it runs on Windows PowerShell 5.1 and
  PowerShell 7 in CI). Add unit tests for any new pure helper function and
  extend the blob/proxy/PAC and OpenCode cases when you change parsing.
- For OpenCode changes, test with an isolated temp config directory and a fake
  probe (`Repair-OpenCodeProxy -ConfigDir ... -Probe ... -NoServiceRestart`);
  do not restart the real OpenCode service from a development run.
- Windscribe GUI cleanup must only close `Windscribe` processes that did not
  exist before the run/task; never stop `WindscribeService` or `windscribe-cli`
  this way.
- Test the GUI manually (`Netmend.cmd`, `-NoAuto`, `-DryRun`) at 100% and
  125%/150% display scaling if you change layout or owner-drawn controls.
- Test `-NoGui -DryRun` and `-NoGui` before opening a pull request that touches
  the workflow, diagnostics or repairs.
- Update `README.md` (and the relevant docs under `docs/`) when behavior,
  flags or requirements change.

## Pull request checklist

- [ ] The change is focused and the description explains the "why".
- [ ] `tests\Run-Tests.ps1` passes on Windows PowerShell 5.1.
- [ ] New or changed `.ps1` files are UTF-8 with BOM; `UiControls.cs` and `OpenCodeJson.cs` stay C# 5.
- [ ] OpenCode tests use an isolated `service.json` and never log the service password.
- [ ] No logs, backups, `.lnk`, secrets or personal information were added.
- [ ] User-facing text is Persian (RTL) and consistent with the existing tone.

## Reporting bugs

Open an issue with the Netmend version, Windows version, what you expected,
what happened, and a redacted run log if possible. For security issues follow
[`SECURITY.md`](SECURITY.md) instead of opening a public issue with details.
