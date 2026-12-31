# Contributing to NetMind

Thanks for helping improve NetMind! Issues and pull requests are welcome.

## Ground rules

- Keep the repair logic **conservative**: only touch settings that are proven
  dead (for example a loopback proxy with no listening socket) and never modify
  an active VPN or proxy path.
- Always take a backup before the first change (`Ensure-Backup`), and do not
  change behavior in `-DryRun` mode.
- Do not add external dependencies. NetMind must keep working with Windows
  PowerShell 5.1 and the .NET Framework that ships with Windows 10/11.
- Keep the UI right-to-left Persian, dark, flat and calm: one accent blue
  (`#5B9DFF`), no gradients, no emojis, Western digits in the interface.
- Never commit personal data, logs, backups, `.lnk` files, tokens or local
  paths (for example `C:\Users\<name>`).

## Encoding rules

- Every `.ps1` file that contains Persian (or any non-ASCII) text **must be
  UTF-8 with BOM**, so Windows PowerShell 5.1 reads it correctly.
- `UiControls.cs` must stay C# 5 compatible (no string interpolation, no
  null-conditional operators, no expression-bodied members) because it is
  compiled by the .NET Framework compiler inside PowerShell 5.1.
- New `.ps1` files are checked by the test suite for syntax, UTF-8 validity and
  a BOM.

## Development setup

```powershell
git clone https://github.com/ali-khodaie-work/netmind.git
cd netmind

# Run the GUI straight from the repository
.\NetMind.cmd

# Run the workflow without a window (read-only)
powershell -NoProfile -ExecutionPolicy Bypass -File .\src\NetMind.ps1 -NoGui -DryRun

# Run the tests
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

To test with isolated logs and backups, set `NETMIND_HOME` to a temporary
folder before running:

```powershell
$env:NETMIND_HOME = Join-Path $env:TEMP 'netmind-dev'
```

## What to test

- `tests/Run-Tests.ps1` must pass. Add unit tests for any new pure helper
  function and extend the blob/proxy/PAC cases when you change parsing.
- Test the GUI manually (`NetMind.cmd`, `-NoAuto`, `-DryRun`) at 100% and
  125%/150% display scaling if you change layout or owner-drawn controls.
- Test `-NoGui -DryRun` and `-NoGui` before opening a pull request that touches
  the workflow, diagnostics or repairs.
- Update `README.md` (and the relevant docs under `docs/`) when behavior,
  flags or requirements change.

## Pull request checklist

- [ ] The change is focused and the description explains the "why".
- [ ] `tests\Run-Tests.ps1` passes on Windows PowerShell 5.1.
- [ ] New or changed `.ps1` files are UTF-8 with BOM; `UiControls.cs` stays C# 5.
- [ ] No logs, backups, `.lnk`, secrets or personal information were added.
- [ ] User-facing text is Persian (RTL) and consistent with the existing tone.

## Reporting bugs

Open an issue with the NetMind version, Windows version, what you expected,
what happened, and a redacted run log if possible. For security issues follow
[`SECURITY.md`](SECURITY.md) instead of opening a public issue with details.
