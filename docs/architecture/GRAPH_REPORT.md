# Graph Report - netmend  (2027-01-01)

## Corpus Check
- cluster-only mode — file stats not available

## Summary
- 326 nodes · 743 edges · 17 communities (13 shown, 4 thin omitted)
- Extraction: 78% EXTRACTED · 22% INFERRED · 0% AMBIGUOUS · INFERRED: 167 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `f7371cd`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- Custom drawing & log view
- Ordered JSON helper for OpenCode
- Proxy helpers, connection blobs & repairs
- Connectivity diagnostics & admin repairs
- OpenCode proxy repair & tests
- CI workflow
- Button states & focus
- UI layout, state & workflow glue
- Status card & progress
- Status chips
- Brand bar
- UI palette & namespaces
- Win32 interop
- Rounded panel surface
- User installer

## God Nodes (most connected - your core abstractions)
1. `LogView` - 36 edges
2. `Write-Log()` - 27 edges
3. `Invoke-RepairWorkflow()` - 27 edges
4. `StatusCard` - 19 edges
5. `PillButton` - 17 edges
6. `MetricChip` - 16 edges
7. `Ensure-Backup()` - 16 edges
8. `Invoke-UserProxyCleanup()` - 15 edges
9. `Invoke-AdminTaskBatch()` - 13 edges
10. `Write-InitialDiagnostics()` - 13 edges

## Surprising Connections (you probably didn't know these)
- `Invoke-RepairWorkflow()` --calls--> `Invoke-AdminBatch()`  [INFERRED]
  src/Workflow.ps1 → src/Admin.ps1
- `Invoke-AdminMachineEnv()` --calls--> `Add-ProxyEnvFindings()`  [INFERRED]
  src/Admin.ps1 → src/Cleanup.ps1
- `Invoke-AdminMachineEnv()` --calls--> `Get-ProxyEnvVars()`  [INFERRED]
  src/Admin.ps1 → src/Common.ps1
- `Invoke-AdminMachineEnv()` --calls--> `Remove-ProxyEnvVar()`  [INFERRED]
  src/Admin.ps1 → src/Common.ps1
- `Invoke-AdminMachineEnv()` --calls--> `Send-EnvironmentChange()`  [INFERRED]
  src/Admin.ps1 → src/Common.ps1

## Import Cycles
- None detected.

## Communities (17 total, 4 thin omitted)

### Community 0 - "Custom drawing & log view"
Cohesion: 0.09
Nodes (11): Gfx, LogView, Block, GeomMax, MaxScroll, PadTop, PadX, ScrollReserve (+3 more)

### Community 1 - "Ordered JSON helper for OpenCode"
Cohesion: 0.17
Nodes (35): Invoke-AdminArmanTunRestart(), Invoke-AdminBatch(), Invoke-AdminDnsReset(), Invoke-AdminMachineEnv(), Invoke-AdminOrphanTun(), Invoke-AdminPortProxyReset(), Invoke-AdminTaskBatch(), Invoke-AdminWindscribeCleanup() (+27 more)

### Community 2 - "Proxy helpers, connection blobs & repairs"
Cohesion: 0.12
Nodes (6): Netmend, JsonNumber, JsonObject, JsonPair, OpenCodeJson, Parser

### Community 3 - "Connectivity diagnostics & admin repairs"
Cohesion: 0.15
Nodes (21): Add-PortProxyCleanupFindings(), Add-ProxyCleanupAddress(), Add-ProxyCleanupNote(), Add-ProxyEnvFindings(), Add-WinHttpCleanupFindings(), Clear-InheritedProxyEnv(), ConvertFrom-PortProxyShowOutput(), Format-ProxyHostPort() (+13 more)

### Community 4 - "OpenCode proxy repair & tests"
Cohesion: 0.09
Nodes (24): jobs, test, test-pwsh, name, on, pull_request, push, workflow_dispatch (+16 more)

### Community 5 - "CI workflow"
Cohesion: 0.19
Nodes (24): Invoke-UserProxyCleanup(), ConvertFrom-ConnectionBlob(), Get-ConnectionsValues(), Get-DeadLoopbackProxyInfo(), Get-InetValue(), Get-ListenerPorts(), Get-ProxyEndpoints(), Get-ProxyEnvVars() (+16 more)

### Community 6 - "Button states & focus"
Cohesion: 0.11
Nodes (5): PillButton, CornerRadius, Hint, HintFont, StyleKind

### Community 7 - "UI layout, state & workflow glue"
Cohesion: 0.18
Nodes (19): Add-Report(), Reset-DiagnosticsCache(), Repair-OrphanV2RayCores(), Initialize-UiFonts(), Initialize-UiRuntime(), Invoke-UiLayout(), New-UiChip(), New-UiFont() (+11 more)

### Community 8 - "Status card & progress"
Cohesion: 0.32
Nodes (13): ConvertTo-OpenCodeProxyUrl(), Find-OpenCodeCli(), Get-OpenCodeActiveProxy(), Get-OpenCodeConfigDir(), Get-OpenCodeLocalProxyCandidates(), Get-OpenCodeProxyEntries(), Get-OpenCodeProxyState(), Initialize-OpenCodeJson() (+5 more)

### Community 9 - "Status chips"
Cohesion: 0.15
Nodes (10): StatusCard, Badge, BadgeFont, Detail, DetailFont, PercentFont, Progress, State (+2 more)

### Community 10 - "Brand bar"
Cohesion: 0.15
Nodes (12): MetricChip, Caption, CaptionFont, Code, CodeFont, State, ValueFail, ValueFont (+4 more)

### Community 11 - "UI palette & namespaces"
Cohesion: 0.18
Nodes (8): BrandBar, MonoFont, PrivacyFont, PrivacyText, Subtitle, SubtitleFont, VersionText, WordmarkFont

### Community 14 - "User installer"
Cohesion: 0.29
Nodes (5): RoundedPanel, BorderColor, CornerRadius, DrawBorder, FillColor

## Knowledge Gaps
- **37 isolated node(s):** `GeomMax`, `MaxScroll`, `ViewHeight`, `Caption`, `CaptionFont` (+32 more)
  These have ≤1 connection - possible missing edges. (Counts symbols only; 85 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **4 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `LogView` connect `Custom drawing & log view` to `Proxy helpers, connection blobs & repairs`, `Button states & focus`, `UI palette & namespaces`, `Win32 interop`?**
  _High betweenness centrality (0.110) - this node is a cross-community bridge._
- **Are the 22 inferred relationships involving `Write-Log()` (e.g. with `Invoke-AdminDnsReset()` and `Invoke-AdminWindscribeCleanup()`) actually correct?**
  _`Write-Log()` has 22 INFERRED edges - model-reasoned connections that need verification._
- **What connects `GeomMax`, `MaxScroll`, `ViewHeight` to the rest of the system?**
  _37 weakly-connected nodes found - possible missing edges._
- **Should `Custom drawing & log view` be split into smaller, more focused modules?**
  _Cohesion score 0.09061224489795919 - nodes in this community are weakly interconnected._
- **Why does `StatusCard` connect `Status chips` to `Custom drawing & log view`, `Button states & focus`, `UI palette & namespaces`, `Win32 interop`?**
  _High betweenness centrality (0.045) - this node is a cross-community bridge._
- **Are the 24 inferred relationships involving `Invoke-RepairWorkflow()` (e.g. with `Get-PendingAdminTasks()` and `Add-Report()`) actually correct?**
  _`Invoke-RepairWorkflow()` has 24 INFERRED edges - model-reasoned connections that need verification._
- **Should `Proxy helpers, connection blobs & repairs` be split into smaller, more focused modules?**
  _Cohesion score 0.11587301587301588 - nodes in this community are weakly interconnected._