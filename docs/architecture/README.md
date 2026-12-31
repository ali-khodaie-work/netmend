# معماری NetMind

این سند نمای کلی معماری NetMind را توضیح می‌دهد. گزارش و نمودار تولیدشده توسط [graphify](https://github.com/safishamsi/graphify) در همین پوشه قرار دارد:

- [`GRAPH_REPORT.md`](GRAPH_REPORT.md) — گزارش خام graphify (گره‌های اصلی، جوامع، ارتباطات غافلگیرکننده)
- [`graph.html`](graph.html) — نمودار تعاملی گراف (در مرورگر باز کنید)

## نمای کلی

NetMind از دو لایهٔ مستقل تشکیل شده است:

1. **هستهٔ تعمیر (PowerShell 5.1):** ماژول‌های `Common`، `Diagnostics`، `Repair`، `Admin` و `Workflow` که منطق تشخیص و اصلاح را انجام می‌دهند و هیچ وابستگی‌ای به رابط گرافیکی ندارند. همهٔ آن‌ها در حالت `-NoGui` نیز کار می‌کنند.
2. **رابط کاربری (WinForms + C#):** فایل‌های `Ui.ps1` و `UiControls.cs` که پنجرهٔ تیره و راست‌به‌چپ را می‌سازند. رابط فقط از طریق توابع `Set-Ui*` / `Update-UiLog` / `Reset-UiChecks` با هسته ارتباط می‌گیرد و در `-NoGui` این توابع بدون اثر هستند.

```mermaid
flowchart TD
    Entry["src/NetMind.ps1<br/>ورودی: GUI / -NoGui / -AdminTask"] -->|GUI| Ui["Ui.ps1 + UiControls.cs<br/>پنجره، چیدمان، گزارش زنده"]
    Entry -->|-NoGui| Wf["Workflow.ps1<br/>Invoke-RepairWorkflow"]
    Ui -->|دکمه یا F5| Wf
    Wf --> Diag["Diagnostics.ps1<br/>آزمایش اتصال، تشخیص VPN، انتخاب وظایف"]
    Wf --> Repair["Repair.ps1<br/>اصلاحات سطح کاربر"]
    Wf --> Common["Common.ps1<br/>رجیستری، پروکسی/PAC، پشتیبان، WinINet"]
    Repair --> Common
    Diag --> Common
    Wf -->|نیاز به دسترسی مدیر| Admin["Admin.ps1<br/>Invoke-AdminBatch (RunAs / UAC)"]
    Admin -->|فرآیند فرزند با -AdminTask| Entry
    Admin --> Common
```

## مسئولیت ماژول‌ها

| فایل | مسئولیت | نکات کلیدی |
| --- | --- | --- |
| `src/NetMind.ps1` | نقطهٔ ورود | مسیر داده‌ها (`%LOCALAPPDATA%\NetMind` یا `NETMIND_HOME`)، مسیر assets، بارگذاری ماژول‌ها، حالت‌های `-NoGui`، `-AdminTask`، `-Version` |
| `src/Common.ps1` | زیرساخت مشترک | نوشتن گزارش، دسترسی رجیستری، تجزیهٔ پروکسی و بلاب اتصال، تشخیص پروکسی/PAC مردهٔ loopback، متغیرهای محیطی، تازه‌سازی WinINet، ساخت پشتیبان |
| `src/Diagnostics.ps1` | تشخیص | آزمایش اتصال مستقیم/سیستم/DNS، وضعیت Windscribe و آرمان VPN، آداپتورهای TUN، هسته‌های V2RayN، انتخاب وظایف ادمین (`Get-PendingAdminTasks`) |
| `src/Repair.ps1` | اصلاحات سطح کاربر | پاک‌سازی پروکسی/PAC/بلاب‌ها/متغیرهای محیطی مرده، بستن هسته‌های جاماندهٔ V2RayN؛ همه با احترام به `-DryRun` |
| `src/Admin.ps1` | اصلاحات سطح سیستم | `Invoke-AdminBatch` (اجرای فرزند با `RunAs`)، `Invoke-AdminTaskBatch` (داخل فرزند)، وظایف WinHTTP، env ماشین، DNS، فایروال Windscribe، TUN جامانده، ری‌استارت سرویس‌ها |
| `src/Workflow.ps1` | هماهنگی | توالی «اصلاح کاربر → آزمایش → اصلاح ادمین → آزمایش مجدد → نتیجهٔ نهایی»، ساخت `summary` و کد خروج |
| `src/Ui.ps1` | رابط WinForms | ساخت پنجره، چیدمان دستی مقیاس‌پذیر با DPI، بارگذاری فونت‌ها، به‌روزرسانی وضعیت/شاخص‌ها/گزارش، میان‌برها |
| `src/UiControls.cs` | کنترل‌های سفارشی | `Palette`، `Gfx`، `RoundedPanel`، `PillButton`، `MetricChip`، `StatusCard`، `BrandBar`، `LogView`، `Native` (DPI و عنوان تیره) |
| `Install.ps1` / `Uninstall.ps1` | نصب و حذف | کپی `src` و `assets` به `%LOCALAPPDATA%\NetMind\app`، ساخت/حذف میان‌برهای دسکتاپ و Start Menu |
| `tests/Run-Tests.ps1` | تست | بررسی ساختار، نحو، BOM، کامپایل کنترل‌ها، توابع خالص و اجرای سرتاسری `-NoGui -DryRun` |

## توالی اجرای بررسی

1. `Invoke-RepairWorkflow` وضعیت `$script:Busy` را تنظیم می‌کند و بافر گزارش رابط را پاک می‌کند.
2. `Write-InitialDiagnostics` وضعیت اولیه (پورت‌های LISTEN، WinINet، بلاب‌های اتصال، WinHTTP، متغیرهای محیطی، Windscribe، آرمان) را در گزارش ثبت می‌کند.
3. اصلاحات سطح کاربر اجرا می‌شوند: `Repair-OrphanV2RayCores`، `Fix-TopLevelProxy`، `Repair-ConnectionBlobs`، `Repair-ProxyEnv -Scope User`. اگر تغییری لازم باشد و `DryRun` فعال نباشد: تازه‌سازی WinINet، اطلاع‌رسانی تغییر متغیر محیطی، پاک‌سازی کش DNS و ریست snapshot شنودکننده‌ها.
4. `Get-ConnectivitySnapshot` سه آزمایش مستقل انجام می‌دهد و شاخص‌های رابط به‌روزرسانی می‌شوند.
5. اگر `DryRun` فعال نباشد، تا دو دور وظایف ادمین بررسی و در صورت وجود، با یک پنجرهٔ UAC اجرا می‌شوند و پس از هر دور اتصال دوباره آزمایش می‌شود.
6. `Get-PendingAdminTasks` باقی‌مانده‌ها را مشخص می‌کند و بر اساس `systemOk`، `dnsOk`، `remaining`، `activeVpnExpected` و حالت آزمایشی، عنوان/توضیح/کد خروج نهایی انتخاب و به رابط و گزارش ارسال می‌شود.

## مرزهای اعتماد و دسترسی

- **بدون دسترسی مدیر:** همهٔ نوشتن‌ها در `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings` (و زیرکلید `Connections`)، متغیرهای محیطی کاربر، `%LOCALAPPDATA%\NetMind` و بستن هسته‌های V2RayN که پنجرهٔ V2RayN باز ندارند.
- **با دسترسی مدیر:** فقط از طریق `Invoke-AdminBatch`؛ درخواست به‌صورت JSON در `%TEMP%` نوشته می‌شود (`netmind-req-*.json`)، فرزند ارتقایافته `src\NetMind.ps1 -AdminTask` را با همان فایل‌های نصب‌شده اجرا می‌کند و نتیجه در `netmind-res-*.json` برمی‌گردد. فایل‌های موقت در `finally` حذف می‌شوند.
- **پشتیبان:** `Ensure-Backup` پیش از اولین تغییر، `backup-*.json` و دو فایل `.reg` می‌سازد؛ در صورت خطا، استثنا پرتاب می‌شود تا تغییری بدون پشتیبان اعمال نشود.
- **ورودی نامعتمد:** مقادیر رجیستری و خروجی فرمان‌ها فقط به‌عنوان داده پردازش می‌شوند؛ بلاب اتصال پیش از نوشتن دوباره تجزیه و اعتبارسنجی می‌شود. مسیر `EntryScript` از `$PSCommandPath` گرفته می‌شود و در آرگومان‌های نقل‌قول‌شده به فرزند ادمین داده می‌شود.

## رابط کاربری

`UiControls.cs` هنگام راه‌اندازی با `Add-Type` کامپایل می‌شود و باید سازگار با C# 5 (کامپایلر .NET Framework در PowerShell 5.1) بماند.

- `Gfx` مقیاس DPI را نگه می‌دارد و ابزارهای رسم (گردی گوشه‌ها، ترکیب رنگ وضعیت، تبدیل پیکسل منطقی) را فراهم می‌کند.
- `Palette` رنگ‌های ثابت طراحی را نگه می‌دارد: پس‌زمینهٔ `#0A0E14`، کارت `#101720`، سطح `#131D29`، خطوط مویی `#1E2A38`/`#2A3A4C`، متن اصلی `#EEF0F5`، متن ثانویه `#A5ADBC`، متن کم‌رنگ `#7C8799`، رنگ تأکید `#5B9DFF` و وضعیت‌های `#4CC38A` / `#E0A43A` / `#F87171`.
- `StatusCard` وضعیت اصلی، نوار پیشرفت و برچسب را نشان می‌دهد و برای انیمیشن نرم پیشرفت یک تایمر داخلی دارد.
- `LogView` کنترل سفارشی گزارش است: متن را با جهت راست‌به‌چپ رسم می‌کند، خطوط را بر اساس محتوا رنگ می‌کند، اسکرول‌بار باریک سمت چپ دارد، با چرخ ماوس/کلیدها/کشیدن جابه‌جا می‌شود، تا خطوط جدید را دنبال کند و با `Ctrl+C` کل گزارش را کپی می‌کند.
- `Ui.ps1` چیدمان را به‌صورت دستی و بر اساس اندازهٔ واقعی پنجره (`Invoke-UiLayout`) محاسبه می‌کند تا در مقیاس‌های مختلف DPI و اندازه‌های پنجره درست بماند.
- فونت‌ها از `assets/fonts` با `PrivateFontCollection` بارگذاری می‌شوند (وزیرمتن برای فارسی و Consolas برای کدها/درصد/نسخه).

## داده‌ها و پیکربندی

| مسیر | محتوا |
| --- | --- |
| `%LOCALAPPDATA%\NetMind\logs\run-*.log` | گزارش متنی هر اجرا (شامل RUN START / RUN END) |
| `%LOCALAPPDATA%\NetMind\backups\` | `backup-*.json` و فایل‌های `.reg` |
| `%LOCALAPPDATA%\NetMind\app\` | نسخهٔ نصب‌شدهٔ برنامه (`src` و `assets`) |
| `$env:NETMIND_HOME` | تغییر مسیر داده‌ها (برای توسعه و تست) |

## گراف تولیدشده با graphify

graphify با استخراج ساختاری AST (بدون LLM، `--code-only`) روی ۱۲ فایل کد اجرا شد و گراف زیر را ساخت:

- **۲۴۷ گره، ۵۱۵ یال، ۱۱ جامعه** (۷۹٪ روابط استخراج‌شده، ۲۱٪ استنتاجی)
- **گره‌های اصلی:** `LogView` (۳۶ یال)، `Invoke-RepairWorkflow()` (۲۴)، `Write-Log()` (۲۲)، `StatusCard` (۱۹)، `Ensure-Backup()` (۱۵)، `MetricChip` (۱۴)، `PillButton` (۱۴)، `BrandBar` (۱۲)
- **جامعه‌ها:** رسم سفارشی و گزارش زنده؛ نوار برند/کارت وضعیت/شاخص‌ها؛ توابع کمکی پروکسی و تست‌ها؛ تشخیص اتصال و اصلاحات ادمین؛ گردش‌کار CI؛ وضعیت رابط و هماهنگی workflow؛ حالت‌های دکمه؛ interop ویندوز؛ پنل گردگوشه؛ نصب‌کننده؛ حذف‌کننده
- **بدون چرخهٔ وابستگی** بین فایل‌ها

بازتولید گزارش (نیازمند نصب `graphifyy` با Python):

```powershell
python -m graphify extract . --code-only
python -m graphify cluster-only . --no-label
# پس از ویرایش دستی .graphify_labels.json در صورت نیاز:
python -m graphify cluster-only .
```

خروجی‌های graphify در `graphify-out/` نوشته می‌شوند (در `.gitignore` قرار دارد) و نسخهٔ منتخب آن‌ها در همین پوشه نگهداری می‌شود.
