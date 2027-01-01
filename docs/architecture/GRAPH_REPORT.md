# Graph Report - netmend  (2027-01-01)

## Corpus Check
- cluster-only mode — file stats not available

## Summary
- 303 nodes · 642 edges · 16 communities (12 shown, 4 thin omitted)
- Extraction: 81% EXTRACTED · 19% INFERRED · 0% AMBIGUOUS · INFERRED: 120 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `48bbfb3b`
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

## God Nodes (most connected - your core abstractions)
1. `LogView` - 36 edges
2. `Invoke-RepairWorkflow()` - 26 edges
3. `Write-Log()` - 23 edges
4. `StatusCard` - 19 edges
5. `PillButton` - 17 edges
6. `MetricChip` - 16 edges
7. `Ensure-Backup()` - 15 edges
8. `Parser` - 12 edges
9. `BrandBar` - 12 edges
10. `Write-InitialDiagnostics()` - 12 edges

## Surprising Connections (you probably didn't know these)
- `Invoke-RepairWorkflow()` --calls--> `Reset-UiChecks()`  [INFERRED]
  src/Workflow.ps1 → src/Ui.ps1
- `Invoke-RepairWorkflow()` --calls--> `Set-UiChecks()`  [INFERRED]
  src/Workflow.ps1 → src/Ui.ps1
- `Invoke-RepairWorkflow()` --calls--> `Set-UiOpenCode()`  [INFERRED]
  src/Workflow.ps1 → src/Ui.ps1
- `Write-InitialDiagnostics()` --calls--> `Write-Log()`  [INFERRED]
  src/Diagnostics.ps1 → src/Common.ps1
- `Fix-TopLevelProxy()` --calls--> `Ensure-Backup()`  [INFERRED]
  src/Repair.ps1 → src/Common.ps1

## Import Cycles
- None detected.

## Communities (16 total, 4 thin omitted)

### Community 0 - "Custom drawing & log view"
Cohesion: 0.09
Nodes (10): Gfx, LogView, Block, GeomMax, MaxScroll, PadTop, PadX, ScrollReserve (+2 more)

### Community 1 - "Ordered JSON helper for OpenCode"
Cohesion: 0.12
Nodes (6): Netmend, JsonNumber, JsonObject, JsonPair, OpenCodeJson, Parser

### Community 2 - "Proxy helpers, connection blobs & repairs"
Cohesion: 0.15
Nodes (31): Add-Report(), ConvertFrom-ConnectionBlob(), Get-ConnectionsValues(), Get-DeadLoopbackProxyInfo(), Get-InetValue(), Get-ListenerPorts(), Get-ProxyEndpoints(), Get-ProxyEnvVars() (+23 more)

### Community 3 - "Connectivity diagnostics & admin repairs"
Cohesion: 0.19
Nodes (29): Invoke-AdminArmanTunRestart(), Invoke-AdminBatch(), Invoke-AdminDnsReset(), Invoke-AdminMachineEnv(), Invoke-AdminOrphanTun(), Invoke-AdminTaskBatch(), Invoke-AdminWindscribeCleanup(), Invoke-AdminWindscribeServiceRestart() (+21 more)

### Community 4 - "OpenCode proxy repair & tests"
Cohesion: 0.14
Nodes (16): Get-AdminTaskPersianSummary(), ConvertTo-OpenCodeProxyUrl(), Find-OpenCodeCli(), Get-OpenCodeActiveProxy(), Get-OpenCodeConfigDir(), Get-OpenCodeProxyEntries(), Get-OpenCodeProxyState(), Initialize-OpenCodeJson() (+8 more)

### Community 5 - "CI workflow"
Cohesion: 0.09
Nodes (24): jobs, test, test-pwsh, name, on, pull_request, push, workflow_dispatch (+16 more)

### Community 6 - "Button states & focus"
Cohesion: 0.11
Nodes (5): PillButton, CornerRadius, Hint, HintFont, StyleKind

### Community 7 - "UI layout, state & workflow glue"
Cohesion: 0.24
Nodes (14): Initialize-UiFonts(), Initialize-UiRuntime(), Invoke-UiLayout(), New-UiChip(), New-UiFont(), Open-UiLogsFolder(), Reset-UiChecks(), Set-UiBusy() (+6 more)

### Community 8 - "Status card & progress"
Cohesion: 0.15
Nodes (10): StatusCard, Badge, BadgeFont, Detail, DetailFont, PercentFont, Progress, State (+2 more)

### Community 9 - "Status chips"
Cohesion: 0.15
Nodes (12): MetricChip, Caption, CaptionFont, Code, CodeFont, State, ValueFail, ValueFont (+4 more)

### Community 10 - "Brand bar"
Cohesion: 0.18
Nodes (8): BrandBar, MonoFont, PrivacyFont, PrivacyText, Subtitle, SubtitleFont, VersionText, WordmarkFont

### Community 13 - "Rounded panel surface"
Cohesion: 0.29
Nodes (5): RoundedPanel, BorderColor, CornerRadius, DrawBorder, FillColor

## Knowledge Gaps
- **37 isolated node(s):** `GeomMax`, `MaxScroll`, `ViewHeight`, `MonoFont`, `PrivacyFont` (+32 more)
  These have ≤1 connection - possible missing edges. (Counts symbols only; 84 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **4 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `LogView` connect `Custom drawing & log view` to `Ordered JSON helper for OpenCode`, `Button states & focus`, `Brand bar`, `UI palette & namespaces`?**
  _High betweenness centrality (0.127) - this node is a cross-community bridge._
- **Are the 23 inferred relationships involving `Invoke-RepairWorkflow()` (e.g. with `Add-Report()` and `Get-PendingAdminTasks()`) actually correct?**
  _`Invoke-RepairWorkflow()` has 23 INFERRED edges - model-reasoned connections that need verification._
- **What connects `GeomMax`, `MaxScroll`, `ViewHeight` to the rest of the system?**
  _37 weakly-connected nodes found - possible missing edges._
- **Should `Custom drawing & log view` be split into smaller, more focused modules?**
  _Cohesion score 0.0935374149659864 - nodes in this community are weakly interconnected._
- **Why does `StatusCard` connect `Status card & progress` to `Custom drawing & log view`, `Button states & focus`, `Brand bar`, `UI palette & namespaces`?**
  _High betweenness centrality (0.052) - this node is a cross-community bridge._
- **Are the 18 inferred relationships involving `Write-Log()` (e.g. with `Invoke-AdminWindscribeCleanup()` and `Invoke-AdminOrphanTun()`) actually correct?**
  _`Write-Log()` has 18 INFERRED edges - model-reasoned connections that need verification._
- **Should `Ordered JSON helper for OpenCode` be split into smaller, more focused modules?**
  _Cohesion score 0.11587301587301588 - nodes in this community are weakly interconnected._