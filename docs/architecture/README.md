# معماری Netmend

این سند نمای کلی معماری Netmend را توضیح می‌دهد. گزارش و نمودار تولیدشده توسط [graphify](https://github.com/safishamsi/graphify) در همین پوشه قرار دارد:

- [`GRAPH_REPORT.md`](GRAPH_REPORT.md) — گزارش خام graphify (گره‌های اصلی، جوامع، ارتباطات غافلگیرکننده)
- [`graph.html`](graph.html) — نمودار تعاملی گراف (در مرورگر باز کنید)

## نمای کلی

Netmend از سه بخش مستقل تشکیل شده است:

1. **هستهٔ تعمیر (PowerShell 5.1):** ماژول‌های `Common`، `Diagnostics`، `Cleanup`، `Repair`، `Admin`، `OpenCode` و `Workflow` که منطق تشخیص و اصلاح را انجام می‌دهند و هیچ وابستگی‌ای به رابط گرافیکی ندارند. همهٔ آن‌ها در حالت `-NoGui` نیز کار می‌کنند.
2. **رابط کاربری (WinForms + C#):** فایل‌های `Ui.ps1` و `UiControls.cs` که پنجرهٔ تیره و راست‌به‌چپ را می‌سازند. رابط فقط از طریق توابع `Set-Ui*` / `Update-UiLog` / `Reset-UiChecks` با هسته ارتباط می‌گیرد و در `-NoGui` این توابع بدون اثر هستند.
3. **کمک‌کنندهٔ JSON (C#):** فایل `OpenCodeJson.cs` که پارسر و نویسندهٔ JSON مرتب برای فایل `service.json` اوپن‌کد است؛ ترتیب کلیدها، کلیدهای هم‌نام با حروف بزرگ/کوچک (`NO_PROXY` و `no_proxy`) و قالب‌بندی فایل را حفظ می‌کند.

```mermaid
flowchart TD
    Entry["src/Netmend.ps1<br/>ورودی: GUI / -NoGui / -AdminTask"] -->|GUI| Ui["Ui.ps1 + UiControls.cs<br/>پنجره، چیدمان، گزارش زنده"]
    Entry -->|-NoGui| Wf["Workflow.ps1<br/>Invoke-RepairWorkflow"]
    Ui -->|دکمه یا F5| Wf
    Wf --> Diag["Diagnostics.ps1<br/>آزمایش اتصال، تشخیص VPN، انتخاب وظایف"]
    Wf --> Cleanup["Cleanup.ps1<br/>پاک‌سازی کامل پروکسی ویندوز"]
    Wf --> Repair["Repair.ps1<br/>بستن هسته‌های جاماندهٔ V2RayN"]
    Wf --> Common["Common.ps1<br/>رجیستری، پروکسی/PAC، پشتیبان، WinINet"]
    Repair --> Common
    Cleanup --> Common
    Diag --> Common
    Admin --> Cleanup
    Wf --> OpenCode["OpenCode.ps1<br/>بررسی و هماهنگ‌سازی پروکسی OpenCode"]
    OpenCode --> OpenCodeJson["OpenCodeJson.cs<br/>خواندن/نوشتن JSON مرتب"]
    OpenCode --> Common
    OpenCode -.->|در صورت تغییر واقعی| Service["opencode-cli service restart"]
    Wf -->|نیاز به دسترسی مدیر| Admin["Admin.ps1<br/>Invoke-AdminBatch (RunAs / UAC)"]
    Admin -->|فرآیند فرزند با -AdminTask| Entry
    Admin --> Common
```

## مسئولیت ماژول‌ها

| فایل | مسئولیت | نکات کلیدی |
| --- | --- | --- |
| `src/Netmend.ps1` | نقطهٔ ورود | مسیر داده‌ها (`%LOCALAPPDATA%\Netmend` یا `NETMEND_HOME`)، مسیر assets، بارگذاری ماژول‌ها، حالت‌های `-NoGui`، `-AdminTask`، `-Version` |
| `src/Common.ps1` | زیرساخت مشترک | نوشتن گزارش، دسترسی رجیستری، تجزیهٔ پروکسی و بلاب اتصال، تشخیص پروکسی/PAC مردهٔ loopback، متغیرهای محیطی، تازه‌سازی WinINet، ساخت پشتیبان |
| `src/Diagnostics.ps1` | تشخیص | آزمایش اتصال مستقیم/سیستم/DNS، وضعیت Windscribe و آرمان VPN، آداپتورهای TUN، هسته‌های V2RayN، کش نتایج، بستن پنجرهٔ تازه‌بازشدهٔ Windscribe، انتخاب وظایف ادمین (`Get-PendingAdminTasks` و `Get-PendingProxyAdminTasks`) |
| `src/Cleanup.ps1` | پاک‌سازی کامل پروکسی ویندوز | توابع خالص برنامه‌ریزی/گزارش (`Get-UserProxyCleanupPlan`، `Get-ProxyCleanupReportLines`، `Get-ProxyCleanupLogLines`، `ConvertFrom-PortProxyShowOutput`)، اعمال پاک‌سازی کاربر (`Invoke-UserProxyCleanup`)، پیش‌نمایش ادمین (`Get-ProxyCleanupPreviewLines`)، پاک‌کردن env ارث‌بری‌شده (`Clear-InheritedProxyEnv`) |
| `src/Repair.ps1` | اصلاحات سطح کاربر | بستن هسته‌های جاماندهٔ V2RayN (بدون کشتن VPN/پروکسی فعال) |
| `src/Admin.ps1` | اصلاحات سطح سیستم | `Invoke-AdminBatch` (اجرای فرزند با `RunAs`)، `Invoke-AdminTaskBatch` (داخل فرزند)، وظایف WinHTTP (`winhttp_reset`)، env ماشین (`machine_env`)، portproxy (`portproxy_reset`)، DNS، فایروال Windscribe، TUN جامانده، ری‌استارت سرویس‌ها، انتقال خطوط گزارش پاک‌سازی به والد |
| `src/OpenCode.ps1` | هماهنگ‌سازی پروکسی OpenCode | یافتن مسیر تنظیمات OpenCode، خواندن `service.json`، پیدا کردن پروکسی فعال فعلی (WinINET ← WinHTTP ← env ارث‌بری‌شده ← پورت‌های محلی LISTEN با اولویت پورت‌های رایج) با آزمایش واقعی، حذف پروکسی مرده یا به‌روزرسانی به پروکسی فعال، پشتیبان‌گیری، اعتبارسنجی پیش از جایگزینی، پوشاندن رمز در لاگ، راه‌اندازی مجدد سرویس در صورت نیاز و آزمایش نهایی اتصال |
| `src/OpenCodeJson.cs` | کمکی JSON برای OpenCode | پارسر/نویسندهٔ C# 5 با حفظ ترتیب کلیدها، کلیدهای هم‌نام با حروف بزرگ/کوچک، مقادیر غیرمرتبط، قالب‌بندی دو-فاصله‌ای و خط‌پایانی؛ سقف عمق تودرتویی |
| `src/Workflow.ps1` | هماهنگی | توالی «پاک‌کردن env ارث‌بری‌شده → تشخیص اولیه/هسته‌های V2RayN → پاک‌سازی کامل کاربر → آزمایش اتصال → اصلاح ادمین/آزمایش مجدد → هماهنگ‌سازی OpenCode → نتیجهٔ نهایی»، ساخت `summary` (شامل `opencode=` و `proxyCleanup=`) و کد خروج |
| `src/Ui.ps1` | رابط WinForms | ساخت پنجره، چیدمان دستی مقیاس‌پذیر با DPI، بارگذاری فونت‌ها، به‌روزرسانی وضعیت/چهار شاخص/گزارش، میان‌برها، راهنمای ابزار شاخص‌ها، کلیدهای میان‌بر روی دکمه‌ها |
| `src/UiControls.cs` | کنترل‌های سفارشی | `Palette`، `Gfx`، `RoundedPanel`، `PillButton` (با کلید میان‌بر)، `MetricChip` (پنج حالت رنگ مقدار)، `StatusCard` (حلقهٔ وضعیت، برچسب مرکزی، نوار پیشرفت)، `BrandBar`، `LogView`، `Native` (DPI و عنوان تیره) |
| `Install.ps1` / `Uninstall.ps1` | نصب و حذف | کپی `src` و `assets` به `%LOCALAPPDATA%\Netmend\app`، ساخت/حذف میان‌برهای دسکتاپ و Start Menu |
| `tests/Run-Tests.ps1` | تست | بررسی ساختار، نحو، BOM، کامپایل کنترل‌ها و `OpenCodeJson.cs`، توابع خالص، تست‌های OpenCode با پوشهٔ ایزوله و پروکسی ساختگی، و اجرای سرتاسری `-NoGui -DryRun` |

## توالی اجرای بررسی

1. `Invoke-RepairWorkflow` وضعیت `$script:Busy` و شناسهٔ پنجره‌های Windscribe موجود را ثبت می‌کند، بافر گزارش رابط را پاک می‌کند و `Clear-InheritedProxyEnv` را اجرا می‌کند (فقط پردازش فعلی).
2. `Write-InitialDiagnostics` وضعیت اولیه (پورت‌های LISTEN، WinINet، بلاب‌های اتصال، WinHTTP، متغیرهای محیطی، Windscribe، آرمان) را با پوشاندن رمز پروکسی در گزارش ثبت می‌کند.
3. `Repair-OrphanV2RayCores` هسته‌های جاماندهٔ V2RayN را می‌بندد و سپس `Invoke-UserProxyCleanup` پاک‌سازی کامل سطح کاربر (WinINet، PAC، همهٔ بلاب‌ها، env کاربر) را در یک پاس انجام می‌دهد: یک بار پشتیبان، یک تازه‌سازی WinINet، یک اطلاع‌رسانی env و ۱۲۰ میلی‌ثانیه صبر. در `-DryRun` فقط گزارش می‌دهد.
4. `Get-ConnectivitySnapshot` سه آزمایش مستقل انجام می‌دهد و شاخص‌های رابط به‌روزرسانی می‌شوند.
5. در `-DryRun` پیش‌نمایش وظایف ادمین با `Get-ProxyCleanupPreviewLines` گزارش می‌شود؛ در اجرای واقعی تا دو دور وظایف ادمین (WinHTTP، env ماشین، portproxy، DNS، Windscribe، TUN، ری‌استارت سرویس‌ها) با UAC اجرا و پس از هر دور اتصال دوباره آزمایش می‌شود. خطوط پاک‌سازی برگشتی از فرزند ادمین در گزارش والد تکرار می‌شوند و در پایان `Stop-NewWindscribeGui` پنجرهٔ تازه‌بازشدهٔ Windscribe را می‌بندد.
6. `Repair-OpenCodeProxy` تنظیمات پروکسی ذخیره‌شدهٔ OpenCode را با اتصال فعلی هماهنگ می‌کند (در `-DryRun` با `-IgnoreSystemProxy` فقط گزارش می‌دهد)، پشتیبان می‌گیرد، سرویس در حال اجرا را یک بار ری‌استارت می‌کند و اتصال نهایی را آزمایش می‌کند. نتیجه در شاخص OpenCode و فیلد `opencode=` خلاصه ثبت می‌شود.
7. `Get-PendingAdminTasks` باقی‌مانده‌ها را مشخص می‌کند و بر اساس `systemOk`، `dnsOk`، `remaining`، `activeVpnExpected`، تغییر OpenCode و حالت آزمایشی، عنوان/توضیح/نشان/کد خروج نهایی انتخاب و به رابط و گزارش ارسال می‌شود.

## مرزهای اعتماد و دسترسی

- **بدون دسترسی مدیر:** همهٔ نوشتن‌ها در `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings` (و زیرکلید `Connections`)، متغیرهای محیطی کاربر، `%LOCALAPPDATA%\Netmend`، فایل `%USERPROFILE%\.config\opencode\service.json` (فقط متغیرهای پروکسی داخل `env`) و بستن هسته‌های V2RayN که پنجرهٔ V2RayN ندارد.
- **با دسترسی مدیر:** فقط از طریق `Invoke-AdminBatch`؛ درخواست به‌صورت JSON در `%TEMP%` نوشته می‌شود (`netmend-req-*.json`)، فرزند ارتقایافته `src\Netmend.ps1 -AdminTask` را با همان فایل‌های نصب‌شده اجرا می‌کند و نتیجه (شامل خطوط گزارش پاک‌سازی) در `netmend-res-*.json` برمی‌گردد. فایل‌های موقت در `finally` حذف می‌شوند.
- **پشتیبان:** `Ensure-Backup` پیش از اولین تغییر، `backup-*.json` و سه فایل `.reg` (WinINet کاربر، Connections ماشین، PortProxy) می‌سازد؛ در صورت خطا، استثنا پرتاب می‌شود تا تغییری بدون پشتیبان اعمال نشود. OpenCode پیش از هر تغییر نسخهٔ پشتیبان خود را در `opencode-service-<تاریخ>.json` ذخیره می‌کند.
- **ورودی نامعتمد:** مقادیر رجیستری و خروجی فرمان‌ها فقط به‌عنوان داده پردازش می‌شوند؛ بلاب اتصال پیش از نوشتن دوباره تجزیه و اعتبارسنجی می‌شود. `service.json` با پارسر سخت‌گیرانه و محدود از نظر عمق در `OpenCodeJson.cs` خوانده می‌شود، مقدار پروکسی هرگز اجرا نمی‌شود و فایل جدید پیش از جایگزینی در حافظه و فایل موقت اعتبارسنجی می‌شود. مسیر `EntryScript` از `$PSCommandPath` گرفته می‌شود و در آرگومان‌های نقل‌قول‌شده به فرزند ادمین داده می‌شود.
- **رمزها:** رمز سرویس OpenCode هرگز در گزارش یا لاگ نوشته نمی‌شود و نام کاربری/رمز داخل آدرس پروکسی پیش از ثبت لاگ پوشانده می‌شود (`scheme://***@host:port`).

## رابط کاربری

`UiControls.cs` هنگام راه‌اندازی با `Add-Type` کامپایل می‌شود و باید سازگار با C# 5 (کامپایلر .NET Framework در PowerShell 5.1) بماند.

- `Gfx` مقیاس DPI را نگه می‌دارد و ابزارهای رسم (گردی گوشه‌ها، ترکیب رنگ وضعیت، تبدیل پیکسل منطقی) را فراهم می‌کند.
- `Palette` رنگ‌های ثابت طراحی را نگه می‌دارد: پس‌زمینهٔ `#0A0E14`، کارت `#101720`، سطح `#131D29`، خطوط مویی `#1E2A38`/`#2A3A4C`، متن اصلی `#EEF0F5`، متن ثانویه `#A5ADBC`، متن کم‌رنگ `#7C8799`، رنگ تأکید `#5B9DFF` و وضعیت‌های `#4CC38A` / `#E0A43A` / `#F87171`.
- `StatusCard` وضعیت اصلی، نشان مرکزی، حلقهٔ وضعیت (همان نشان مسیر لوگو)، نوار پیشرفت و درصد را نشان می‌دهد و برای انیمیشن نرم پیشرفت یک تایمر داخلی دارد.
- `MetricChip` چهار شاخص «اتصال مستقیم»، «مسیر سیستم»، «حل نام دامنه» و «OpenCode» را با کد یک‌حرفی و پنج حالت رنگ مقدار (`Pending`، `Ok`، `Fail`، `Warn`، `Neutral`) رسم می‌کند.
- `PillButton` دکمه‌های کپسولی با حالت‌های hover/focus/pressed و کلید میان‌بر کوچک (`F5`، `Esc`) است.
- `BrandBar` نشان، نام و زیرعنوان برنامه را نشان می‌دهد و زیرخط مویی جداکننده دارد.
- `LogView` کنترل سفارشی گزارش است: متن را با جهت راست‌به‌چپ رسم می‌کند، خطوط را بر اساس محتوا رنگ می‌کند، اسکرول‌بار باریک سمت چپ دارد، با چرخ ماوس/کلیدها/کشیدن جابه‌جا می‌شود، تا خطوط جدید را دنبال کند و با `Ctrl+C` کل گزارش را کپی می‌کند.
- `Ui.ps1` چیدمان را به‌صورت دستی و بر اساس اندازهٔ واقعی پنجره (`Invoke-UiLayout`) محاسبه می‌کند تا در مقیاس‌های مختلف DPI و اندازه‌های پنجره درست بماند؛ برای هر شاخص راهنمای ابزار نمایش می‌دهد.
- فونت‌ها از `assets/fonts` با `PrivateFontCollection` بارگذاری می‌شوند (وزیرمتن برای فارسی و Consolas برای کدها/درصد/نسخه).

## داده‌ها و پیکربندی

| مسیر | محتوا |
| --- | --- |
| `%LOCALAPPDATA%\Netmend\logs\run-*.log` | گزارش متنی هر اجرا (شامل RUN START / RUN END) |
| `%LOCALAPPDATA%\Netmend\backups\` | `backup-*.json`، فایل‌های `.reg` و `opencode-service-*.json` |
| `%LOCALAPPDATA%\Netmend\app\` | نسخهٔ نصب‌شدهٔ برنامه (`src` و `assets`) |
| `%USERPROFILE%\.config\opencode\service.json` | تنظیمات سرویس OpenCode (فقط متغیرهای پروکسی `env` خوانده/اصلاح می‌شوند) |
| `$env:NETMEND_HOME` | تغییر مسیر داده‌ها (برای توسعه و تست) |
| `$env:NETMEND_OPENCODE_DIR` | تغییر مسیر پوشهٔ تنظیمات OpenCode (برای تست؛ در نبودش `OPENCODE_CONFIG_DIR` و سپس `XDG_CONFIG_HOME`) |
| `$env:NETMEND_OPENCODE_NO_RESTART` | مقدار `1` راه‌اندازی مجدد سرویس OpenCode را غیرفعال می‌کند |

## گراف تولیدشده با graphify

graphify با استخراج ساختاری AST (بدون LLM، `--code-only`) روی ۱۴ فایل کد اجرا شد و گراف زیر را ساخت:

- **۳۲۶ گره، ۷۴۳ یال، ۱۷ جامعه** (۱۳ جامعه در گزارش نمایش داده شده؛ ۴ جامعهٔ کم‌عضو کمتر از ۳ گره پنهان است) — ۷۸٪ روابط استخراج‌شده، ۲۲٪ استنتاجی
- **گره‌های اصلی:** `LogView` (۳۶ یال)، `Write-Log()` (۲۷)، `Invoke-RepairWorkflow()` (۲۷)، `StatusCard` (۱۹)، `PillButton` (۱۷)، `MetricChip` (۱۶)، `Ensure-Backup()` (۱۶)، `Invoke-UserProxyCleanup()` (۱۵)، `Invoke-AdminTaskBatch()` (۱۳)، `Write-InitialDiagnostics()` (۱۳)
- **جامعه‌ها:** رسم سفارشی و گزارش زنده؛ کمک‌کنندهٔ JSON مرتب برای OpenCode؛ توابع کمکی پروکسی، بلاب‌ها و اصلاحات؛ تشخیص اتصال و اصلاحات ادمین؛ تعمیر پروکسی OpenCode و تست‌ها؛ گردش‌کار CI؛ حالت‌های دکمه؛ چیدمان/وضعیت رابط و اتصال workflow؛ کارت وضعیت و پیشرفت؛ شاخص‌های وضعیت؛ نوار برند؛ پالت رابط و فضای‌نام‌ها؛ interop ویندوز؛ پنل گردگوشه؛ نصب‌کننده؛ حذف‌کننده؛ ورودی حذف‌کننده
- **بدون چرخهٔ وابستگی** بین فایل‌ها

بازتولید گزارش (نیازمند نصب `graphifyy` با Python):

```powershell
python -m graphify extract . --code-only
python -m graphify cluster-only . --no-label
# برچسب‌های جامعه‌ها در graphify-out/.graphify_labels.json نگهداری می‌شوند؛
# پس از ویرایش دستی برچسب‌ها، گزارش و graph.html با graphify.report.generate / to_html بازتولید می‌شوند.
```

خروجی‌های graphify در `graphify-out/` نوشته می‌شوند (در `.gitignore` قرار دارد) و نسخهٔ منتخب آن‌ها در همین پوشه نگهداری می‌شود.
