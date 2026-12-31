# Graph Report - netmind  (2026-12-31)

## Corpus Check
- cluster-only mode — file stats not available

## Summary
- 247 nodes · 515 edges · 11 communities (8 shown, 3 thin omitted)
- Extraction: 79% EXTRACTED · 21% INFERRED · 0% AMBIGUOUS · INFERRED: 106 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `7664ff0e`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- Custom drawing & log view
- Brand bar, status card & chips
- Proxy helpers, repairs & tests
- Connectivity diagnostics & admin repairs
- CI workflow
- UI state & workflow orchestration
- Button states & focus
- Win32 interop
- Rounded panel surface

## God Nodes (most connected - your core abstractions)
1. `LogView` - 36 edges
2. `Invoke-RepairWorkflow()` - 24 edges
3. `Write-Log()` - 22 edges
4. `StatusCard` - 19 edges
5. `Ensure-Backup()` - 15 edges
6. `MetricChip` - 14 edges
7. `PillButton` - 14 edges
8. `BrandBar` - 12 edges
9. `Write-InitialDiagnostics()` - 12 edges
10. `Invoke-AdminTaskBatch()` - 12 edges

## Surprising Connections (you probably didn't know these)
- `Add-Report()` --calls--> `Update-UiLog()`  [INFERRED]
  src/Common.ps1 → src/Ui.ps1
- `Start-RepairFromUi()` --calls--> `Add-Report()`  [INFERRED]
  src/Ui.ps1 → src/Common.ps1
- `Invoke-RepairWorkflow()` --calls--> `Add-Report()`  [INFERRED]
  src/Workflow.ps1 → src/Common.ps1
- `Write-ConnectivityReport()` --calls--> `Add-Report()`  [INFERRED]
  src/Workflow.ps1 → src/Common.ps1
- `Invoke-AdminArmanTunRestart()` --calls--> `Ensure-Backup()`  [INFERRED]
  src/Admin.ps1 → src/Common.ps1

## Import Cycles
- None detected.

## Communities (11 total, 3 thin omitted)

### Community 0 - "Custom drawing & log view"
Cohesion: 0.08
Nodes (10): Gfx, LogView, Block, GeomMax, MaxScroll, PadTop, PadX, ScrollReserve (+2 more)

### Community 1 - "Brand bar, status card & chips"
Cohesion: 0.05
Nodes (30): NetMindUI, BrandBar, MonoFont, PrivacyFont, PrivacyText, Subtitle, SubtitleFont, VersionText (+22 more)

### Community 2 - "Proxy helpers, repairs & tests"
Cohesion: 0.13
Nodes (32): Add-Report(), ConvertFrom-ConnectionBlob(), Ensure-Backup(), Get-ConnectionsValues(), Get-DeadLoopbackProxyInfo(), Get-InetValue(), Get-ListenerPorts(), Get-ProxyEndpoints() (+24 more)

### Community 3 - "Connectivity diagnostics & admin repairs"
Cohesion: 0.18
Nodes (28): Invoke-AdminArmanTunRestart(), Invoke-AdminBatch(), Invoke-AdminDnsReset(), Invoke-AdminMachineEnv(), Invoke-AdminOrphanTun(), Invoke-AdminTaskBatch(), Invoke-AdminWindscribeCleanup(), Invoke-AdminWindscribeServiceRestart() (+20 more)

### Community 4 - "CI workflow"
Cohesion: 0.09
Nodes (24): jobs, test, test-pwsh, name, on, pull_request, push, workflow_dispatch (+16 more)

### Community 5 - "UI state & workflow orchestration"
Cohesion: 0.20
Nodes (17): Invoke-WinInetRefresh(), Send-EnvironmentChange(), Initialize-UiFonts(), Initialize-UiRuntime(), Invoke-UiLayout(), New-UiChip(), New-UiFont(), Open-UiLogsFolder() (+9 more)

### Community 6 - "Button states & focus"
Cohesion: 0.14
Nodes (3): PillButton, CornerRadius, StyleKind

### Community 8 - "Rounded panel surface"
Cohesion: 0.29
Nodes (5): RoundedPanel, BorderColor, CornerRadius, DrawBorder, FillColor

## Knowledge Gaps
- **33 isolated node(s):** `GeomMax`, `MaxScroll`, `ViewHeight`, `MonoFont`, `PrivacyFont` (+28 more)
  These have ≤1 connection - possible missing edges. (Counts symbols only; 74 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **3 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `LogView` connect `Custom drawing & log view` to `Brand bar, status card & chips`, `Button states & focus`?**
  _High betweenness centrality (0.107) - this node is a cross-community bridge._
- **Are the 21 inferred relationships involving `Invoke-RepairWorkflow()` (e.g. with `NetMind.ps1` and `Start-RepairFromUi()`) actually correct?**
  _`Invoke-RepairWorkflow()` has 21 INFERRED edges - model-reasoned connections that need verification._
- **What connects `GeomMax`, `MaxScroll`, `ViewHeight` to the rest of the system?**
  _33 weakly-connected nodes found - possible missing edges._
- **Should `Custom drawing & log view` be split into smaller, more focused modules?**
  _Cohesion score 0.08295625942684766 - nodes in this community are weakly interconnected._
- **Why does `StatusCard` connect `Brand bar, status card & chips` to `Custom drawing & log view`, `Button states & focus`?**
  _High betweenness centrality (0.060) - this node is a cross-community bridge._
- **Are the 17 inferred relationships involving `Write-Log()` (e.g. with `Invoke-AdminBatch()` and `Invoke-AdminDnsReset()`) actually correct?**
  _`Write-Log()` has 17 INFERRED edges - model-reasoned connections that need verification._
- **Should `Brand bar, status card & chips` be split into smaller, more focused modules?**
  _Cohesion score 0.04830917874396135 - nodes in this community are weakly interconnected._