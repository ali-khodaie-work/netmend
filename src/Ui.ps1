# WinForms UI for Netmend. All functions are safe no-ops in -NoGui mode.
# The interface is right-to-left Persian, dark, and drawn by the owner-drawn controls in UiControls.cs.

$script:UiFonts = New-Object System.Collections.ArrayList
$script:UiFontCollection = $null
$script:UiScale = 1.0
$script:UiForm = $null
$script:UiBrandBar = $null
$script:UiStatusCard = $null
$script:UiChips = @{}
$script:UiLogCard = $null
$script:UiLogTitle = $null
$script:UiLogMeta = $null
$script:UiLogView = $null
$script:UiPrimaryButton = $null
$script:UiLogsButton = $null
$script:UiCloseButton = $null
$script:UiAutoTimer = $null
$script:UiToolTip = $null

function Set-UiStatus {
    param(
        [string]$Text = '',
        [string]$Detail = '',
        [ValidateSet('Info', 'Ok', 'Warn', 'Error')]
        [string]$Kind = 'Info',
        [int]$Progress = -1,
        [string]$Badge = ''
    )
    if ($script:NoGui) {
        $line = '[STATUS] {0}' -f $Text
        if ($Detail) { $line += ' | ' + $Detail }
        try { [Console]::Out.WriteLine($line) } catch { }
        return
    }
    try {
        $card = $script:UiStatusCard
        if ($card) {
            $state = 0
            switch ($Kind) {
                'Ok'    { $state = 1 }
                'Warn'  { $state = 2 }
                'Error' { $state = 3 }
                default { $state = 0 }
            }
            $card.State = $state
            if ($Text) { $card.Title = $Text }
            $card.Detail = $Detail
            $badgeText = $Badge
            if (-not $badgeText) {
                switch ($Kind) {
                    'Ok'    { $badgeText = 'سالم' }
                    'Warn'  { $badgeText = 'نیاز به توجه' }
                    'Error' { $badgeText = 'خطا' }
                    default { $badgeText = 'در حال بررسی' }
                }
            }
            $card.Badge = $badgeText
            if ($Progress -ge 0) {
                if ($Progress -gt 100) { $Progress = 100 }
                $card.Progress = $Progress
            }
        }
        [System.Windows.Forms.Application]::DoEvents()
    } catch { }
}

function Update-UiLog {
    if ($script:NoGui) { return }
    try {
        $view = $script:UiLogView
        if (-not $view) { return }
        $items = $script:UiBuffer
        if ($null -eq $items) { return }
        $arr = New-Object 'string[]' $items.Count
        for ($i = 0; $i -lt $items.Count; $i++) { $arr[$i] = [string]$items[$i] }
        $view.SetLines($arr)
        [System.Windows.Forms.Application]::DoEvents()
    } catch { }
}

function Reset-UiChecks {
    if ($script:NoGui) { return }
    try {
        foreach ($key in @('Direct', 'System', 'Dns')) {
            $chip = $script:UiChips[$key]
            if ($chip) { $chip.State = 0 }
        }
        $openChip = $script:UiChips['OpenCode']
        if ($openChip) {
            $openChip.ValueOk = 'سالم'
            $openChip.ValueWarn = 'نیاز به اصلاح'
            $openChip.ValueFail = 'ناموفق'
            $openChip.ValueNeutral = 'پیدا نشد'
            $openChip.State = 0
        }
        [System.Windows.Forms.Application]::DoEvents()
    } catch { }
}

function Set-UiChecks {
    param(
        [bool]$Direct = $false,
        [bool]$System = $false,
        [bool]$Dns = $false
    )
    if ($script:NoGui) { return }
    try {
        $chip = $script:UiChips['Direct']
        if ($chip) { $chip.State = $(if ($Direct) { 1 } else { 2 }) }
        $chip = $script:UiChips['System']
        if ($chip) { $chip.State = $(if ($System) { 1 } else { 2 }) }
        $chip = $script:UiChips['Dns']
        if ($chip) { $chip.State = $(if ($Dns) { 1 } else { 2 }) }
        [System.Windows.Forms.Application]::DoEvents()
    } catch { }
}

function Set-UiOpenCode {
    param(
        [ValidateSet('Pending', 'Ok', 'Clean', 'Fixed', 'DryRun', 'None', 'Warn')]
        [string]$State = 'Pending'
    )
    if ($script:NoGui) { return }
    try {
        $chip = $script:UiChips['OpenCode']
        if ($chip) {
            $chip.ValueOk = 'سالم'
            $chip.ValueWarn = 'نیاز به اصلاح'
            $chip.ValueFail = 'ناموفق'
            $chip.ValueNeutral = 'پیدا نشد'
            switch ($State) {
                'Ok'     { $chip.State = 1 }
                'Clean'  { $chip.ValueOk = 'بدون پروکسی'; $chip.State = 1 }
                'Fixed'  { $chip.ValueOk = 'اصلاح شد'; $chip.State = 1 }
                'DryRun' { $chip.State = 4 }
                'None'   { $chip.State = 3 }
                'Warn'   { $chip.ValueWarn = 'خطا در خواندن'; $chip.State = 4 }
                default  { $chip.State = 0 }
            }
            [System.Windows.Forms.Application]::DoEvents()
        }
    } catch { }
}

function Set-UiBusy {
    param([bool]$BusyValue)
    if ($script:NoGui) { return }
    try {
        if ($script:UiPrimaryButton) {
            $script:UiPrimaryButton.Enabled = (-not $BusyValue)
            if ($BusyValue) { $script:UiPrimaryButton.Text = 'در حال بررسی و تعمیر…' }
            else { $script:UiPrimaryButton.Text = 'بررسی مجدد و تعمیر' }
            $script:UiPrimaryButton.Invalidate()
        }
        if ($script:UiCloseButton) { $script:UiCloseButton.Enabled = (-not $BusyValue) }
        if ($script:UiLogsButton) { $script:UiLogsButton.Enabled = $true }
        [System.Windows.Forms.Application]::DoEvents()
    } catch { }
}

function Open-UiLogsFolder {
    try {
        if (-not (Test-Path -LiteralPath $script:LogDir)) {
            New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
        }
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $script:LogDir + '"') | Out-Null
    } catch { }
}

function Start-RepairFromUi {
    if ($script:Busy) { return }
    try {
        $summary = Invoke-RepairWorkflow
        if ($summary) { $script:LastSummary = $summary }
    } catch {
        $script:Busy = $false
        try { Set-UiBusy -BusyValue $false } catch { }
        try { Add-Report ("خطای غیرمنتظره در اجرای ابزار: " + $_.Exception.Message) 'WARN' } catch { }
        try { Set-UiStatus -Text 'خطای غیرمنتظره' -Detail $_.Exception.Message -Kind 'Error' -Progress 0 } catch { }
    }
}

function Initialize-UiRuntime {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch { }
    if (-not ('NetmendUI.Palette' -as [type])) {
        $csPath = Join-Path $PSScriptRoot 'UiControls.cs'
        if ($PSVersionTable.PSEdition -eq 'Core') {
            # PowerShell 7 (.NET): the default reference set omits WinForms/Drawing, so pass the .NET
            # reference assemblies plus the WinForms and Drawing assemblies that PowerShell 7 ships with.
            $refs = New-Object System.Collections.Generic.List[string]
            $refDir = Join-Path (Split-Path -Parent ([psobject].Assembly.Location)) 'ref'
            if (Test-Path -LiteralPath $refDir) {
                foreach ($dll in @(Get-ChildItem -LiteralPath $refDir -Filter '*.dll' -File)) { $refs.Add($dll.FullName) }
            }
            foreach ($p in @([System.Windows.Forms.Form].Assembly.Location, [System.Drawing.Graphics].Assembly.Location)) {
                if ($p -and -not $refs.Contains($p)) { $refs.Add($p) }
            }
            Add-Type -Path $csPath -ReferencedAssemblies $refs.ToArray() -ErrorAction Stop
        } else {
            Add-Type -Path $csPath -ReferencedAssemblies @('System.dll', 'System.Core.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll') -ErrorAction Stop
        }
    }
    [NetmendUI.Native]::EnableDpiAwareness()
}

function Initialize-UiFonts {
    $script:UiFontCollection = New-Object System.Drawing.Text.PrivateFontCollection
    $fontDir = Join-Path $script:AssetsDir 'fonts'
    foreach ($name in @('Vazirmatn-Regular.ttf', 'Vazirmatn-Medium.ttf', 'Vazirmatn-SemiBold.ttf', 'Vazirmatn-Bold.ttf')) {
        $fp = Join-Path $fontDir $name
        if (Test-Path -LiteralPath $fp) {
            try { $script:UiFontCollection.AddFontFile($fp) } catch { }
        }
    }
}

function New-UiFont {
    param(
        [string]$Family,
        [single]$Size,
        [string]$Fallback = 'Segoe UI',
        [System.Drawing.FontStyle]$FallbackStyle = [System.Drawing.FontStyle]::Regular
    )
    if ($script:UiFontCollection) {
        foreach ($f in $script:UiFontCollection.Families) {
            $n = ''
            try { $n = $f.GetName(1033) } catch { }
            if ($n -eq $Family -or $f.Name -eq $Family) {
                try {
                    $font = New-Object System.Drawing.Font($f, $Size, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point)
                    [void]$script:UiFonts.Add($font)
                    return $font
                } catch { }
            }
        }
    }
    $fb = New-Object System.Drawing.Font($Fallback, $Size, $FallbackStyle, [System.Drawing.GraphicsUnit]::Point)
    [void]$script:UiFonts.Add($fb)
    return $fb
}

function New-UiChip {
    param(
        [string]$Caption,
        [string]$Code,
        [string]$ValueOk,
        [string]$ValueFail,
        [string]$ValueWarn = '',
        [System.Drawing.Font]$CaptionFont,
        [System.Drawing.Font]$ValueFont,
        [System.Drawing.Font]$CodeFont
    )
    $chip = New-Object NetmendUI.MetricChip
    $chip.Caption = $Caption
    $chip.Code = $Code
    $chip.ValuePending = 'در انتظار بررسی'
    $chip.ValueOk = $ValueOk
    $chip.ValueFail = $ValueFail
    $chip.ValueWarn = $ValueWarn
    $chip.CaptionFont = $CaptionFont
    $chip.ValueFont = $ValueFont
    $chip.CodeFont = $CodeFont
    return $chip
}

function Invoke-UiLayout {
    $form = $script:UiForm
    if (-not $form) { return }
    $s = [double]$script:UiScale
    if ($s -le 0) { $s = 1.0 }
    $W = $form.ClientSize.Width
    $H = $form.ClientSize.Height
    $pad = [int][Math]::Round(24 * $s)
    $gap = [int][Math]::Round(12 * $s)
    $contentW = [Math]::Max(100, $W - 2 * $pad)

    if ($script:UiBrandBar) {
        $script:UiBrandBar.SetBounds(0, 0, $W, [int][Math]::Round(84 * $s))
    }

    $statusY = [int][Math]::Round(96 * $s)
    $statusH = [int][Math]::Round(160 * $s)
    if ($script:UiStatusCard) {
        $script:UiStatusCard.SetBounds($pad, $statusY, $contentW, $statusH)
    }

    $chipsY = $statusY + $statusH + $gap
    $chipH = [int][Math]::Round(92 * $s)
    $chipW = [int][Math]::Floor(($contentW - 3 * $gap) / 4)
    # RTL reading order from the right: direct connection, system path, DNS, then OpenCode at the left.
    $chipKeys = @('Direct', 'System', 'Dns', 'OpenCode')
    for ($i = 0; $i -lt $chipKeys.Count; $i++) {
        $chip = $script:UiChips[$chipKeys[$i]]
        if (-not $chip) { continue }
        $chipX = $W - $pad - $chipW - $i * ($chipW + $gap)
        if ($i -eq ($chipKeys.Count - 1)) { $chipX = $pad }
        $chip.SetBounds($chipX, $chipsY, $chipW, $chipH)
    }

    $logY = $chipsY + $chipH + $gap
    $btnH = [int][Math]::Round(44 * $s)
    $btnY = $H - $pad - $btnH
    $logH = [Math]::Max([int][Math]::Round(120 * $s), $btnY - [int][Math]::Round(16 * $s) - $logY)
    if ($script:UiLogCard) {
        $script:UiLogCard.SetBounds($pad, $logY, $contentW, $logH)
        $lp = [int][Math]::Round(16 * $s)
        $innerW = [Math]::Max(20, $contentW - 2 * $lp)
        $headY = [int][Math]::Round(12 * $s)
        $headH = [int][Math]::Round(24 * $s)
        $halfW = [int][Math]::Floor($innerW / 2)
        if ($script:UiLogTitle) { $script:UiLogTitle.SetBounds($lp + $innerW - $halfW, $headY, $halfW, $headH) }
        if ($script:UiLogMeta) { $script:UiLogMeta.SetBounds($lp, $headY, $halfW - [int][Math]::Round(8 * $s), $headH) }
        $boxY = [int][Math]::Round(44 * $s)
        $boxH = [Math]::Max([int][Math]::Round(40 * $s), $logH - $boxY - $lp)
        if ($script:UiLogView) { $script:UiLogView.SetBounds($lp, $boxY, $innerW, $boxH) }
    }

    $pW = [int][Math]::Round(232 * $s)
    $sW = [int][Math]::Round(132 * $s)
    $gW = [int][Math]::Round(108 * $s)
    $bGap = [int][Math]::Round(12 * $s)
    $x = $W - $pad
    if ($script:UiPrimaryButton) {
        $x -= $pW
        $script:UiPrimaryButton.SetBounds($x, $btnY, $pW, $btnH)
    }
    if ($script:UiLogsButton) {
        $x -= ($bGap + $sW)
        $script:UiLogsButton.SetBounds($x, $btnY, $sW, $btnH)
    }
    if ($script:UiCloseButton) {
        $x -= ($bGap + $gW)
        $script:UiCloseButton.SetBounds($x, $btnY, $gW, $btnH)
    }
}

function Show-MainWindow {
    Initialize-UiRuntime
    Initialize-UiFonts

    $fontWordmark = New-UiFont -Family 'Vazirmatn Bold' -Size 18
    $fontBrandSub = New-UiFont -Family 'Vazirmatn' -Size 9.25
    $fontVersion = New-UiFont -Family 'Consolas' -Size 8.75 -Fallback 'Consolas'
    $fontPrivacy = New-UiFont -Family 'Vazirmatn Medium' -Size 9
    $fontTitle = New-UiFont -Family 'Vazirmatn SemiBold' -Size 15.5
    $fontDetail = New-UiFont -Family 'Vazirmatn' -Size 10
    $fontBadge = New-UiFont -Family 'Vazirmatn Medium' -Size 8.75
    $fontPercent = New-UiFont -Family 'Consolas' -Size 8.75 -Fallback 'Consolas'
    $fontChipCaption = New-UiFont -Family 'Vazirmatn Medium' -Size 9.75
    $fontChipValue = New-UiFont -Family 'Vazirmatn SemiBold' -Size 11.25
    $fontChipCode = New-UiFont -Family 'Consolas' -Size 8 -Fallback 'Consolas'
    $fontLogTitle = New-UiFont -Family 'Vazirmatn SemiBold' -Size 10
    $fontSmall = New-UiFont -Family 'Vazirmatn' -Size 9
    $fontButton = New-UiFont -Family 'Vazirmatn SemiBold' -Size 9.75
    $fontLog = New-UiFont -Family 'Vazirmatn' -Size 9.25
    $fontKey = New-UiFont -Family 'Consolas' -Size 7.75 -Fallback 'Consolas'

    $pageColor = [NetmendUI.Palette]::Page
    $cardColor = [NetmendUI.Palette]::Card

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Netmend — تعمیر خودکار اینترنت'
    $form.RightToLeft = [System.Windows.Forms.RightToLeft]::No
    $form.RightToLeftLayout = $false
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $form.BackColor = $pageColor
    $form.Font = $fontDetail
    $form.KeyPreview = $true
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual

    $iconPath = Join-Path (Join-Path $script:AssetsDir 'brand') 'netmend.ico'
    if (Test-Path -LiteralPath $iconPath) {
        try { $form.Icon = New-Object System.Drawing.Icon($iconPath) } catch { }
    }

    # DPI awareness: fonts in points scale by themselves; layout and owner-drawn metrics use UiScale.
    [void]$form.Handle
    $scale = 1.0
    try {
        $probe = $form.CreateGraphics()
        $scale = [double]$probe.DpiX / 96.0
        $probe.Dispose()
    } catch { $scale = 1.0 }
    if ($scale -lt 1.0) { $scale = 1.0 }
    $script:UiScale = $scale
    [NetmendUI.Gfx]::Scale = [single]$scale

    $form.ClientSize = New-Object System.Drawing.Size([int][Math]::Round(980 * $scale), [int][Math]::Round(700 * $scale))

    # ---- Brand bar ----
    $brand = New-Object NetmendUI.BrandBar
    $brand.WordmarkFont = $fontWordmark
    $brand.SubtitleFont = $fontBrandSub
    $brand.MonoFont = $fontVersion
    $brand.PrivacyFont = $fontPrivacy
    $brand.Subtitle = 'تعمیر خودکار اینترنت ویندوز و پروکسی OpenCode'
    $brand.VersionText = 'v' + $script:AppVersion
    $brand.PrivacyText = 'بدون ارسال اطلاعات به بیرون'
    $form.Controls.Add($brand)
    $script:UiBrandBar = $brand

    # ---- Status hero card ----
    $statusCard = New-Object NetmendUI.StatusCard
    $statusCard.TitleFont = $fontTitle
    $statusCard.DetailFont = $fontDetail
    $statusCard.BadgeFont = $fontBadge
    $statusCard.PercentFont = $fontPercent
    $statusCard.Title = 'در حال آماده‌سازی…'
    $statusCard.Detail = ''
    $statusCard.Badge = 'در حال بررسی'
    $statusCard.Progress = 0
    $form.Controls.Add($statusCard)
    $script:UiStatusCard = $statusCard

    # ---- Four checks: connectivity (three) and OpenCode proxy settings ----
    $chipDirect = New-UiChip -Caption 'اتصال مستقیم' -Code 'DIRECT' -ValueOk 'برقرار' -ValueFail 'ناموفق' -CaptionFont $fontChipCaption -ValueFont $fontChipValue -CodeFont $fontChipCode
    $chipSystem = New-UiChip -Caption 'مسیر سیستم' -Code 'SYSTEM' -ValueOk 'برقرار' -ValueFail 'ناموفق' -CaptionFont $fontChipCaption -ValueFont $fontChipValue -CodeFont $fontChipCode
    $chipDns = New-UiChip -Caption 'حل نام دامنه' -Code 'DNS' -ValueOk 'سالم' -ValueFail 'ناموفق' -CaptionFont $fontChipCaption -ValueFont $fontChipValue -CodeFont $fontChipCode
    $chipOpenCode = New-UiChip -Caption 'OpenCode' -Code 'PROXY' -ValueOk 'سالم' -ValueFail 'ناموفق' -ValueWarn 'نیاز به اصلاح' -CaptionFont $fontChipCaption -ValueFont $fontChipValue -CodeFont $fontChipCode
    $chipOpenCode.ValueNeutral = 'پیدا نشد'
    $form.Controls.Add($chipDirect)
    $form.Controls.Add($chipSystem)
    $form.Controls.Add($chipDns)
    $form.Controls.Add($chipOpenCode)
    $script:UiChips = @{ Direct = $chipDirect; System = $chipSystem; Dns = $chipDns; OpenCode = $chipOpenCode }

    # ---- Live log card ----
    $logCard = New-Object NetmendUI.RoundedPanel
    $logCard.FillColor = $cardColor
    $logCard.BorderColor = [NetmendUI.Palette]::Hairline
    $logCard.CornerRadius = 16
    $logCard.BackColor = $pageColor

    $lblLogTitle = New-Object System.Windows.Forms.Label
    $lblLogTitle.Text = 'گزارش زنده'
    $lblLogTitle.Font = $fontLogTitle
    $lblLogTitle.ForeColor = [NetmendUI.Palette]::TextPrimary
    $lblLogTitle.BackColor = $cardColor
    $lblLogTitle.RightToLeft = [System.Windows.Forms.RightToLeft]::Yes
    # With RightToLeft = Yes, Label mirrors TextAlign; MiddleLeft draws at the visual right edge.
    $lblLogTitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $lblLogTitle.AutoSize = $false

    $lblLogMeta = New-Object System.Windows.Forms.Label
    $lblLogMeta.Text = 'ذخیرهٔ خودکار در پوشهٔ گزارش‌ها'
    $lblLogMeta.Font = $fontSmall
    $lblLogMeta.ForeColor = [NetmendUI.Palette]::TextMuted
    $lblLogMeta.BackColor = $cardColor
    $lblLogMeta.RightToLeft = [System.Windows.Forms.RightToLeft]::Yes
    $lblLogMeta.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
    $lblLogMeta.AutoSize = $false

    $logView = New-Object NetmendUI.LogView
    $logView.TextFont = $fontLog
    $logView.BackColor = $cardColor
    $logView.TabIndex = 3

    $logCard.Controls.Add($lblLogTitle)
    $logCard.Controls.Add($lblLogMeta)
    $logCard.Controls.Add($logView)
    $form.Controls.Add($logCard)

    $script:UiLogCard = $logCard
    $script:UiLogTitle = $lblLogTitle
    $script:UiLogMeta = $lblLogMeta
    $script:UiLogView = $logView

    # ---- Footer actions ----
    $btnPrimary = New-Object NetmendUI.PillButton
    $btnPrimary.StyleKind = 0
    $btnPrimary.CornerRadius = 10
    $btnPrimary.Text = 'تشخیص و تعمیر خودکار'
    $btnPrimary.Font = $fontButton
    $btnPrimary.Hint = 'F5'
    $btnPrimary.HintFont = $fontKey
    $btnPrimary.BackColor = $pageColor
    $btnPrimary.TabIndex = 0

    $btnLogs = New-Object NetmendUI.PillButton
    $btnLogs.StyleKind = 1
    $btnLogs.CornerRadius = 10
    $btnLogs.Text = 'پوشهٔ گزارش‌ها'
    $btnLogs.Font = $fontButton
    $btnLogs.BackColor = $pageColor
    $btnLogs.TabIndex = 1

    $btnClose = New-Object NetmendUI.PillButton
    $btnClose.StyleKind = 2
    $btnClose.CornerRadius = 10
    $btnClose.Text = 'بستن'
    $btnClose.Font = $fontButton
    $btnClose.Hint = 'Esc'
    $btnClose.HintFont = $fontKey
    $btnClose.BackColor = $pageColor
    $btnClose.TabIndex = 2

    $form.Controls.Add($btnPrimary)
    $form.Controls.Add($btnLogs)
    $form.Controls.Add($btnClose)

    $script:UiForm = $form
    $script:UiPrimaryButton = $btnPrimary
    $script:UiLogsButton = $btnLogs
    $script:UiCloseButton = $btnClose

    $tip = New-Object System.Windows.Forms.ToolTip
    $tip.InitialDelay = 350
    $tip.ReshowDelay = 100
    $tip.AutoPopDelay = 6000
    $tip.ShowAlways = $true
    $tip.SetToolTip($btnPrimary, 'بررسی مجدد و تعمیر خودکار (F5)')
    $tip.SetToolTip($btnLogs, 'باز کردن پوشهٔ گزارش‌ها (Ctrl+L)')
    $tip.SetToolTip($btnClose, 'بستن پنجره (Esc)')
    $tip.SetToolTip($logView, 'پیمایش با چرخ ماوس؛ کپی کل گزارش با Ctrl+C')
    $tip.SetToolTip($chipDirect, 'آزمایش اتصال مستقیم به اینترنت، بدون عبور از پروکسی تنظیمات سیستم')
    $tip.SetToolTip($chipSystem, 'آزمایش اتصال از مسیر عادی ویندوز؛ همان مسیری که مرورگرها و برنامه‌ها استفاده می‌کنند')
    $tip.SetToolTip($chipDns, 'آزمایش تبدیل نام دامنه‌ها به نشانی IP؛ خرابی DNS یعنی نام سایت‌ها پیدا نمی‌شود')
    $tip.SetToolTip($chipOpenCode, 'پروکسی ذخیره‌شده در تنظیمات OpenCode؛ اگر در دسترس نباشد حذف می‌شود و با پروکسی فعال یا اتصال مستقیم هماهنگ می‌گردد')
    $script:UiToolTip = $tip

    # ---- Behaviour ----
    $btnPrimary.Add_Click({ Start-RepairFromUi })
    $btnLogs.Add_Click({ Open-UiLogsFolder })
    $btnClose.Add_Click({
        if (-not $script:Busy) { try { $script:UiForm.Close() } catch { } }
    })

    $form.Add_Resize({
        try { Invoke-UiLayout } catch { }
    })

    $form.Add_FormClosing({
        param($sender, $e)
        if ($script:Busy) {
            $e.Cancel = $true
            try { [Console]::Beep(750, 110) } catch { }
            try {
                if ($script:UiToolTip -and $script:UiForm) {
                    $s = [double]$script:UiScale
                    $x = [int](($script:UiForm.ClientSize.Width - 300 * $s) / 2)
                    $script:UiToolTip.Show('تا پایان بررسی و تعمیر صبر کنید؛ سپس پنجره را ببندید.', $script:UiForm, $x, [int](92 * $s), 2800)
                }
            } catch { }
        }
    })

    $form.Add_KeyDown({
        param($sender, $e)
        try {
            if ($e.KeyCode -eq [System.Windows.Forms.Keys]::F5) {
                $e.Handled = $true
                $e.SuppressKeyPress = $true
                if (-not $script:Busy) { Start-RepairFromUi }
            } elseif ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) {
                if (-not $script:Busy) {
                    $e.Handled = $true
                    $script:UiForm.Close()
                }
            } elseif ($e.Control -and $e.KeyCode -eq [System.Windows.Forms.Keys]::L) {
                $e.Handled = $true
                $e.SuppressKeyPress = $true
                Open-UiLogsFolder
            }
        } catch { }
    })

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 450
    $script:UiAutoTimer = $timer
    $timer.Add_Tick({
        try { $script:UiAutoTimer.Stop() } catch { }
        Start-RepairFromUi
    })

    $form.Add_Shown({
        try {
            $f = $script:UiForm
            if ($f) {
                try { [NetmendUI.Native]::StyleWindow($f.Handle) } catch { }
            }
            if ($script:NoAutoRun) {
                if ($script:UiAutoTimer) { $script:UiAutoTimer.Stop() }
            } else {
                if ($script:UiAutoTimer) { $script:UiAutoTimer.Start() }
            }
        } catch { }
    })

    # ---- Initial state and placement ----
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $maxW = [Math]::Max(420, $wa.Width - 16)
    $maxH = [Math]::Max(320, $wa.Height - 16)
    $borderW = [Math]::Max(0, $form.Width - $form.ClientSize.Width)
    $borderH = [Math]::Max(0, $form.Height - $form.ClientSize.Height)
    $minW = [Math]::Min([int][Math]::Round(820 * $scale) + $borderW, $maxW)
    $minH = [Math]::Min([int][Math]::Round(600 * $scale) + $borderH, $maxH)
    $form.MinimumSize = New-Object System.Drawing.Size($minW, $minH)
    $wantW = [Math]::Min([int][Math]::Round(980 * $scale) + $borderW, $maxW)
    $wantH = [Math]::Min([int][Math]::Round(700 * $scale) + $borderH, $maxH)
    if ($wantW -lt $minW) { $wantW = $minW }
    if ($wantH -lt $minH) { $wantH = $minH }
    $form.Size = New-Object System.Drawing.Size($wantW, $wantH)
    $form.Location = New-Object System.Drawing.Point([int]($wa.Left + ($wa.Width - $wantW) / 2), [int]($wa.Top + ($wa.Height - $wantH) / 2))

    Invoke-UiLayout

    if ($script:NoAutoRun) {
        Set-UiStatus -Text 'آمادهٔ بررسی' -Detail 'برای شروع، دکمهٔ «تشخیص و تعمیر خودکار» را بزنید. هر بار اجرا، همهٔ آدرس‌ها و پورت‌های پروکسی قدیمی ویندوز (WinINET، اتصال‌ها، WinHTTP، متغیرهای محیطی و پورت‌پروکسی) پاک می‌شود و تنظیمات OpenCode هم با اتصال فعلی هماهنگ می‌گردد.' -Kind 'Info' -Progress 0 -Badge 'آماده'
    } else {
        Set-UiStatus -Text 'در حال شروع بررسی…' -Detail 'پاک‌سازی کامل پروکسی‌های قدیمی ویندوز و هماهنگ‌سازی OpenCode با اتصال فعلی…' -Kind 'Info' -Progress 5 -Badge 'در حال بررسی'
    }
    [void]$script:UiBuffer.Add('Netmend هر بار همهٔ آدرس‌ها و پورت‌های پروکسی قدیمی ویندوز را پاک می‌کند و تنظیمات OpenCode، اتصال‌ها، WinHTTP، DNS و وضعیت VPNها را بررسی می‌کند.')
    Update-UiLog

    [void][System.Windows.Forms.Application]::Run($form)

    # ---- Cleanup after the window closes ----
    $script:UiForm = $null
    $script:UiBrandBar = $null
    $script:UiStatusCard = $null
    $script:UiChips = @{}
    $script:UiLogCard = $null
    $script:UiLogTitle = $null
    $script:UiLogMeta = $null
    $script:UiLogView = $null
    $script:UiPrimaryButton = $null
    $script:UiLogsButton = $null
    $script:UiCloseButton = $null
    $script:UiAutoTimer = $null
    $script:UiToolTip = $null
    foreach ($f in $script:UiFonts) { try { $f.Dispose() } catch { } }
    $script:UiFonts.Clear()
    if ($script:UiFontCollection) { try { $script:UiFontCollection.Dispose() } catch { }; $script:UiFontCollection = $null }
}
