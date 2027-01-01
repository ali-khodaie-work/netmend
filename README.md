<div align="center">

<img src="assets/brand/netmend-256.png" alt="Netmend" width="112" height="112" />

# Netmend

**عیب‌یابی و تعمیر خودکار اینترنت ویندوز و پروکسی OpenCode؛ وقتی پروکسی یا VPNِ جامانده اتصال را قطع کرده است.**

[![CI](https://github.com/ali-khodaie-work/netmend/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ali-khodaie-work/netmend/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-5B9DFF.svg)](LICENSE)
[![Windows](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-5B9DFF.svg)](#شروع-سریع)
[![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5B9DFF.svg)](#شروع-سریع)
[![No telemetry](https://img.shields.io/badge/telemetry-none-4CC38A.svg)](#حریم-خصوصی)

</div>

---

**Netmend** یک ابزار سبک و متن‌باز برای ویندوز است که وقتی اینترنت بعد از بستن یا قطع‌شدن یک VPN یا پروکسی (مثل V2RayN، Windscribe، آرمان VPN و مشابه آن) از کار می‌افتد، به‌طور خودکار علت را پیدا می‌کند و تنظیمات پروکسی قدیمی را پاک می‌کند. از نسخهٔ **2.2.0**، در **هر اجرا** (از جمله باز شدن پنجرهٔ برنامه) همهٔ آدرس‌ها و پورت‌های قدیمی پروکسی در تنظیمات ویندوز پاک می‌شوند و سپس تنظیمات پروکسی **OpenCode** با پروکسی فعال و سالم هماهنگ می‌شود: شناسایی پروکسی فعال (از جمله پروکسی محلیِ در حال گوش‌دادن مثل `127.0.0.1:10810`) با آزمایش واقعی عبور ترافیک، جایگزینی IP و پورت در `service.json`، راه‌اندازی مجدد سرویس و آزمایش نهایی اتصال. همه‌چیز محلی است: بدون ارسال اطلاعات به بیرون، بدون نصب موتور اضافه و بدون نیاز به دسترسی مدیر مگر در موارد ضروری.

| آمادهٔ بررسی | گزارش پس از بررسی (حالت آزمایشی) |
| :---: | :---: |
| ![پنجرهٔ اصلی Netmend در حالت آماده](docs/screenshots/netmend-idle.png) | ![گزارش زنده پس از پایان بررسی](docs/screenshots/netmend-report.png) |

## چرا Netmend؟

- **پاک‌سازی کامل و سریع در هر اجرا:** همهٔ آدرس‌ها، پورت‌ها و تنظیمات قدیمی پروکسی (پروکسی کاربر، PAC، همهٔ بلاب‌های اتصال، متغیرهای محیطی کاربر) بدون نیاز به UAC پاک می‌شوند و خطی مانند `آدرس پروکسی قدیمی 127.0.0.1:10810 از تنظیمات ویندوز پاک شد.` در گزارش می‌آید. VPN یا پروکسی فعال را نمی‌کشد و آداپتور TUN فعال را غیرفعال نمی‌کند.
- **OpenCode همیشه هم‌تراز با اتصال فعلی:** اگر OpenCode پروکسی جامانده‌ای مثل `http://127.0.0.1:40111` در `service.json` داشته باشد، Netmend پروکسی فعال و سالم را پیدا می‌کند (WinINET ← WinHTTP ← متغیرهای محیطی ← پروکسی‌های محلیِ در حال گوش‌دادن)، IP و پورت را با آزمایش واقعی تأیید می‌کند، تنظیمات را به‌روزرسانی می‌کند، سرویس را ری‌استارت می‌کند و اتصال نهایی را آزمایش می‌کند؛ اگر پروکسی سالمی نباشد، پروکسی مرده حذف می‌شود تا OpenCode مستقیم وصل شود.
- **قبل از هر تغییر، پشتیبان می‌گیرد:** تنظیمات فعلی در `%LOCALAPPDATA%\Netmend\backups` ذخیره می‌شود؛ اگر نوشتن پشتیبان ممکن نباشد، هیچ تغییری اعمال نمی‌شود. برای OpenCode هم پیش از هر تغییر، نسخهٔ پشتیبان `service.json` در همان پوشه ساخته می‌شود.
- **درست آزمایش می‌کند:** سه چیز جداگانه سنجیده می‌شود: اتصال مستقیم، مسیر عادی تنظیمات سیستم (همان چیزی که برنامه‌ها تجربه می‌کنند) و حل نام دامنه (DNS). برای OpenCode هم فقط پروکسی‌ای «فعال» حساب می‌شود که آزمایش عبور واقعی ترافیک از آن موفق باشد و پس از تغییر، اتصال نهایی دوباره بررسی می‌شود.
- **دسترسی مدیر فقط در صورت نیاز:** اگر جامانده‌ای در سطح سیستم باشد (WinHTTP، متغیرهای محیطی سیستم، قاعده‌های پورت‌پروکسی، DNS، فایروال Windscribe، آداپتور TUN جامانده)، فقط همان وظیفه با پنجرهٔ UAC اجرا می‌شود. اگر ری‌استارت سرویس Windscribe پنجرهٔ Windscribe را باز کند، Netmend فقط همان پنجرهٔ تازه‌بازشده را می‌بندد.
- **رابط کاربری فارسی و راست‌به‌چپ:** طراحی تیره و آرام، چهار شاخص وضعیت (اتصال مستقیم، مسیر سیستم، DNS و OpenCode)، گزارش زندهٔ قابل کپی و پیمایش، کلیدهای میان‌بر روی دکمه‌ها، بدون شلوغی و بدون ایموجی.
- **حالت آزمایشی:** با `-DryRun` می‌توانید فقط تشخیص را ببینید بدون آن‌که چیزی تغییر کند (از جمله فایل تنظیمات OpenCode). در حالت آزمایشی هرگز ادعا نمی‌شود چیزی پاک شده است.

## امکانات

- پنجرهٔ گرافیکی فارسی (RTL) با نمایش وضعیت لحظه‌ای، چهار شاخص (سه شاخص اتصال + شاخص پروکسی OpenCode) و گزارش زنده.
- اجرای بدون پنجره برای اسکریپت‌نویسی (`-NoGui`) با خط خلاصهٔ ماشین‌خوان و کد خروج.
- پاک‌سازی کامل تنظیمات پروکسی ویندوز در هر اجرا (سطح کاربر، بدون UAC):
  - پاک‌کردن `ProxyServer`، `ProxyEnable` و `AutoConfigURL` کاربر.
  - PAC از کار افتاده یا قدیمی.
  - همهٔ بلاب‌های اتصال ویندوز (`DefaultConnectionSettings`، `SavedLegacySettings` و …): حذف پروکسی/PAC و فلگ‌های آن‌ها با حفظ بایت‌های bypass، انتهایی و بیت AutoDetect.
  - حذف همهٔ متغیرهای محیطی پروکسی کاربر (`http_proxy`، `https_proxy`، `all_proxy`، `socks_proxy`، `ws_proxy` و …).
  - نادیده‌گرفتن متغیرهای پروکسی ارث‌بری‌شده از شلِ والد فقط برای همین اجرا (بدون دست‌زدن به شل والد).
  - بستن هسته‌های جاماندهٔ V2RayN (مثل `xray`، `sing-box`، `mihomo`) وقتی پنجرهٔ V2RayN باز نیست.
- هماهنگ‌سازی پروکسی OpenCode بدون UAC (جزئیات در بخش [پروکسی OpenCode](#پروکسی-opencode)):
  - خواندن `service.json` از `%USERPROFILE%\.config\opencode` (یا مسیرهای `OPENCODE_CONFIG_DIR`/`XDG_CONFIG_HOME`) و بررسی متغیرهای `HTTP_PROXY`، `HTTPS_PROXY`، `ALL_PROXY`، `FTP_PROXY` و شکل‌های کوچک‌نویسی‌شدهٔ آن‌ها.
  - شناسایی پروکسی فعال و سالم از طریق WinINET، WinHTTP، متغیرهای محیطی و پروکسی‌های محلیِ در حال گوش‌دادن (مثل `127.0.0.1:10810`) همراه با آزمایش واقعی عبور ترافیک.
  - جایگزینی IP و پورت در تنظیمات OpenCode، راه‌اندازی مجدد سرویس در صورت تغییر واقعی و آزمایش نهایی اتصال؛ یا حذف پروکسی مرده برای اتصال مستقیم.
  - حفظ رمز سرویس، `NO_PROXY`/`no_proxy`، سایر متغیرها و فیلدها، ترتیب کلیدها و قالب‌بندی فایل؛ پشتیبان‌گیری و اعتبارسنجی فایل پیش از جایگزینی.
- اصلاحات سطح سیستم فقط در صورت نیاز و با تأیید UAC:
  - ریست کامل WinHTTP اگر مستقیم نباشد (هر پروکسی غیرمستقیم، نه فقط loopback مرده).
  - پاک‌سازی متغیرهای محیطی پروکسی در سطح سیستم.
  - حذف همهٔ قاعده‌های `netsh interface portproxy`.
  - برگرداندن DNS آداپتور فیزیکی به حالت خودکار وقتی DNS حل نمی‌شود و آدرس loopback روی آداپتور فعال مانده است.
  - خاموش‌کردن فایروال جاماندهٔ Windscribe وقتی اتصال قطع است و پنجرهٔ برنامه باز نیست.
  - غیرفعال‌سازی آداپتور TUN جامانده که هنوز مسیر پیش‌فرض می‌گیرد.
  - ری‌استارت سرویس Windscribe یا سرویس TUN آرمان وقتی هر دو مسیر مستقیم و سیستم ناموفق‌اند و VPN فعالی وجود ندارد؛ پنجرهٔ Windscribe که در اثر این ری‌استارت باز شود بسته می‌شود.
- گزارش‌های متنی در `%LOCALAPPDATA%\Netmend\logs` و نسخه‌های پشتیبان در `%LOCALAPPDATA%\Netmend\backups`.
- نصب‌کنندهٔ تک‌کاربره بدون نیاز به دسترسی مدیر، همراه با میان‌بر دسکتاپ و منوی Start.

## شروع سریع

### ۱) نصب برای کاربر فعلی (پیشنهادی)

1. مخزن را دانلود کنید (Code → Download ZIP) و از حالت فشرده خارج کنید.
2. `Install.cmd` را دوبار کلیک کنید (یا در PowerShell: `powershell -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1`).

برنامه در `%LOCALAPPDATA%\Netmend\app` کپی می‌شود و میان‌برهای **Netmend** در دسکتاپ و منوی Start ساخته می‌شوند. برای نصب بدون باز کردن خودکار پنجره: `-NoLaunch`. برای حذف: `Uninstall.cmd` (گزارش‌ها و پشتیبان‌ها می‌مانند؛ برای پاک‌کردن همه‌چیز: `Uninstall.ps1 -PurgeData`).

### ۲) اجرا بدون نصب (مستقیم از مخزن)

```powershell
.\Netmend.cmd
```

یا اگر می‌خواهید پنجرهٔ کنسول باز بماند و خطاها را ببینید:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\src\Netmend.ps1
```

### ۳) اجرای خط فرمان

```powershell
# فقط تشخیص، بدون تغییر تنظیمات و بدون UAC
powershell -NoProfile -ExecutionPolicy Bypass -File .\src\Netmend.ps1 -NoGui -DryRun

# تشخیص و تعمیر کامل بدون پنجره
powershell -NoProfile -ExecutionPolicy Bypass -File .\src\Netmend.ps1 -NoGui
```

**پیش‌نیازها:** ویندوز 10 یا 11 (x64 یا ARM64) و Windows PowerShell 5.1 که به‌صورت پیش‌فرض روی ویندوز نصب است. هیچ ماژول یا موتور خارجی لازم نیست.

## Netmend چه چیزی را تعمیر می‌کند؟

| مشکل | چه زمانی؟ | دسترسی مدیر؟ |
| --- | --- | --- |
| پروکسی سیستم کاربر | هر `ProxyServer`/`ProxyEnable`/`AutoConfigURL` ثبت‌شده (قدیمی، مرده یا فعال) | خیر |
| PAC | هر `AutoConfigURL` ثبت‌شده در تنظیمات کاربر و بلاب‌ها | خیر |
| بلاب‌های اتصال | هر پروکسی/PAC یا فلگ فعال در `Connections` (بایت‌های bypass، انتهایی و بیت AutoDetect حفظ می‌شوند) | خیر |
| متغیرهای محیطی کاربر | هر `http_proxy`، `https_proxy`، `all_proxy`، `socks_proxy`، `ws_proxy` و مشابه | خیر |
| هسته‌های جاماندهٔ V2RayN | `xray`/`v2ray`/`sing-box`/`mihomo`/… در پوشهٔ V2RayN، وقتی `v2rayN.exe` باز نیست | خیر |
| پروکسی ذخیره‌شدهٔ OpenCode | پروکسی مرده حذف می‌شود؛ اگر پروکسی فعالی باشد همهٔ متغیرها به آن به‌روزرسانی می‌شوند، سرویس ری‌استارت و اتصال نهایی آزمایش می‌شود | خیر |
| پروکسی WinHTTP | هر پروکسی غیرمستقیم در WinHTTP | بله |
| متغیرهای محیطی سیستم | هر متغیر پروکسی غیرخالی در سطح Machine | بله |
| قاعده‌های پورت‌پروکسی | هر قاعدهٔ `netsh interface portproxy` (IPv4/IPv6) | بله |
| DNS آداپتور فیزیکی | DNS ناموفق است و آداپتور فعالِ دارای مسیر پیش‌فرض، DNS لوکال‌هاست/`0.0.0.0` دارد | بله |
| فایروال جاماندهٔ Windscribe | اتصال `Disconnected`، فایروال `On`، پنجرهٔ Windscribe باز نیست | بله |
| آداپتور TUN جامانده | آداپتور Arman/Windscribe/V2Ray/… بالا است، برنامه‌اش فعال نیست و مسیر پیش‌فرض دارد | بله |
| سرویس Windscribe / TUN آرمان | هر دو مسیر مستقیم و سیستم ناموفق‌اند و VPN فعالی نیست | بله |

اگر یک VPN یا پروکسی **واقعاً فعال** باشد، Netmend برنامهٔ آن را نمی‌کشد و آداپتور TUN فعال را غیرفعال نمی‌کند؛ در پیام نهایی توضیح می‌دهد که مشکل از خود سرویس VPN است. پنجرهٔ Windscribe که در اثر ری‌استارت سرویس باز شود بسته می‌شود، اما پنجره‌ای که از قبل باز بوده دست‌نخورده می‌ماند.

## پروکسی OpenCode

OpenCode (نسخهٔ دسکتاپ/CLI) متغیرهای پروکسی سرویس پس‌زمینهٔ خود را در فایل زیر نگه می‌دارد:

```text
%USERPROFILE%\.config\opencode\service.json
```

اگر این فایل پروکسی‌ای مثل `http://127.0.0.1:40111` را نگه داشته باشد که دیگر روی آن گوش داده نمی‌شود، OpenCode با خطای `ECONNREFUSED` از کار می‌افتد؛ حتی اگر اینترنت ویندوز سالم باشد. Netmend در **هر اجرا** (گرافیکی یا `-NoGui`) این فایل را بررسی می‌کند:

1. **بدون پروکسی ذخیره‌شده:** اگر `env` هیچ‌کدام از متغیرهای `HTTP_PROXY`/`HTTPS_PROXY`/`ALL_PROXY`/`FTP_PROXY` (یا شکل کوچک‌نویسی‌شده) را نداشته باشد، OpenCode مستقیم وصل است و چیزی تغییر نمی‌کند (شاخص: «بدون پروکسی»).
2. **پیدا کردن پروکسی فعال فعلی:** Netmend به این ترتیب دنبال پروکسی‌ای می‌گردد که همین حالا کار می‌کند: پروکسی سیستم کاربر در ویندوز (WinINET) ← پروکسی WinHTTP ← متغیرهای محیطی ارث‌بری‌شده ← پروکسی‌های محلیِ در حال گوش‌دادن روی loopback (اول پورت‌های رایج مثل `10810`، `10809`، `10808`، `7890` و سپس سایر پورت‌های LISTEN). هر کاندید باید در آزمایش واقعی (یک درخواست HTTP کوچک از طریق همان پروکسی با مهلت ۲٫۵ ثانیه) ترافیک را عبور دهد. برای پروکسی‌های SOCKS، دست‌کم باز بودن پورت TCP بررسی می‌شود.
3. **تصمیم:**
   - اگر پروکسی فعالی پیدا شود: همهٔ متغیرهای پروکسی موجود در `service.json` به همان پروکسی به‌روزرسانی می‌شوند (اگر از قبل با آن هماهنگ باشند، تغییری لازم نیست).
   - اگر پروکسی فعالی پیدا نشود: پروکسی ذخیره‌شده آزمایش می‌شود؛ اگر خودش هنوز کار کند دست‌نخورده می‌ماند، وگرنه همهٔ متغیرهای پروکسی حذف می‌شوند تا OpenCode مستقیم وصل شود.
4. **تغییر امن:** پیش از نوشتن، نسخهٔ پشتیبان در `%LOCALAPPDATA%\Netmend\backups\opencode-service-<تاریخ>.json` ساخته می‌شود. فایل جدید ابتدا در یک فایل موقت نوشته و اعتبارسنجی می‌شود (همهٔ فیلدهای دیگر و متغیرهای غیرپروکسی باید بیت‌به‌بیت معادل بمانند) و فقط پس از موفقیت جایگزین می‌شود. رمز سرویس، `NO_PROXY`/`no_proxy` (هر دو کلید با حروف بزرگ و کوچک)، ترتیب کلیدها، قالب‌بندی دو-فاصله‌ای و خط‌پایانی فایل حفظ می‌شوند.
5. **راه‌اندازی مجدد سرویس:** فقط اگر تغییری واقعی رخ داده باشد و سرویس `opencode-cli.exe --service` در حال اجرا باشد، با `opencode-cli.exe service restart` سرویس دوباره راه‌اندازی می‌شود. در حالت `-DryRun` یا وقتی OpenCode بسته است، این کار انجام نمی‌شود.
6. **آزمایش نهایی اتصال:** پس از تغییر و ری‌استارت، اتصال از طریق همان پروکسیِ ذخیره‌شده دوباره با یک درخواست واقعی آزمایش می‌شود و نتیجهٔ آن (موفق/ناموفق) در گزارش و لاگ ثبت می‌شود.

نمونهٔ قبل و بعد (اتصال مستقیم):

```json
{
  "password": "<service-password>",
  "env": {
    "HTTP_PROXY": "http://127.0.0.1:40111",
    "HTTPS_PROXY": "http://127.0.0.1:40111",
    "NO_PROXY": "127.0.0.1,localhost,::1",
    "no_proxy": "127.0.0.1,localhost,::1"
  }
}
```

```json
{
  "password": "<service-password>",
  "env": {
    "NO_PROXY": "127.0.0.1,localhost,::1",
    "no_proxy": "127.0.0.1,localhost,::1"
  }
}
```

نکات:

- فقط متغیرهای پروکسی داخل `env` تغییر می‌کنند. رمز سرویس، فیلدهای دیگر `service.json`، متغیرهای غیرپروکسی، و `opencode.json` هرگز تغییر نمی‌کنند.
- مقادیر پروکسیِ دارای نام کاربری/رمز در گزارش‌ها و لاگ‌ها پوشانده می‌شوند (`scheme://***@host:port`) و رمز سرویس OpenCode هرگز در گزارش یا لاگ نوشته نمی‌شود.
- اگر پوشهٔ OpenCode وجود نداشته باشد یا `service.json` نباشد، یا فایل قابل خواندن نباشد، هیچ تغییری انجام نمی‌شود و نتیجه در شاخص OpenCode («پیدا نشد» یا «خطا در خواندن») و گزارش می‌آید.
- برای تست یا اجرای قابل‌حمل، مسیر تنظیمات OpenCode با `NETMEND_OPENCODE_DIR` و مسیر داده‌ها با `NETMEND_HOME` قابل تغییر است؛ مقدار `NETMEND_OPENCODE_NO_RESTART=1` راه‌اندازی مجدد سرویس را غیرفعال می‌کند.

## مدل ایمنی

1. **نادیده‌گرفتن پروکسی ارث‌بری‌شده:** متغیرهای پروکسی ارث‌بری‌شده از شلِ والد فقط برای همین اجرا از پردازش حذف می‌شوند تا آزمایش‌ها مستقیم باشند؛ شل والد تغییر نمی‌کند.
2. **تشخیص اولیه:** وضعیت فعلی پروکسی کاربر، بلاب‌های اتصال، WinHTTP، متغیرهای محیطی، DNS و VPNها در گزارش ثبت می‌شود (مقادیر پروکسی دارای رمز پوشانده می‌شوند).
3. **پشتیبان‌گیری قبل از تغییر:** پیش از اولین تغییر، یک فایل JSON و سه فایل `.reg` (WinINET کاربر، Connections ماشین و PortProxy) در `%LOCALAPPDATA%\Netmend\backups` ساخته می‌شود. اگر پشتیبان ساخته نشود، تغییرات متوقف می‌شوند. برای OpenCode نیز پیش از هر تغییر، نسخهٔ پشتیبان `opencode-service-<تاریخ>.json` ساخته می‌شود.
4. **پاک‌سازی کامل سطح کاربر:** بدون UAC انجام می‌شود: حذف پروکسی/PAC کاربر، همهٔ بلاب‌های اتصال و متغیرهای محیطی پروکسی کاربر، سپس یک تازه‌سازی WinINet و اطلاع‌رسانی تغییر متغیر محیطی.
5. **آزمایش واقعی اتصال:** اتصال مستقیم (بدون پروکسی)، مسیر عادی سیستم و DNS آزمایش می‌شوند.
6. **اصلاحات سطح سیستم (فقط در صورت نیاز):** اگر جاماندهٔ مشخصی وجود داشته باشد (WinHTTP غیرمستقیم، متغیر محیطی سیستم، قاعدهٔ portproxy، DNS، فایروال Windscribe، TUN جامانده)، یک فرزند PowerShell با دسترسی مدیر فقط همان وظایف را انجام می‌دهد. لغو UAC باعث خطا نمی‌شود؛ فقط آن بخش انجام نمی‌شود. پنجرهٔ Windscribe که در اثر ری‌استارت سرویس باز شود بسته می‌شود.
7. **هماهنگ‌سازی OpenCode:** فایل `service.json` فقط پس از پشتیبان‌گیری، نوشتن موقت و اعتبارسنجی کامل جایگزین می‌شود؛ در صورت خطا نسخهٔ قبلی دست‌نخورده می‌ماند. سپس سرویس در صورت نیاز ری‌استارت و اتصال نهایی آزمایش می‌شود.
8. **آزمایش مجدد و نتیجهٔ نهایی:** وضعیت دوباره سنجیده می‌شود و پیام نهایی (سالم / برطرف شد / نیاز به توجه) همراه با کد خروج ثبت می‌شود.

هیچ تغییری در تنظیمات شبکه بدون پشتیبان‌گیری انجام نمی‌شود. پاک‌سازی کامل پروکسی‌های ویندوز در هر اجرا عمدی است تا آدرس‌ها و پورت‌های قدیمیِ جامانده از VPNها و پروکسی‌ها باعث خرابی اینترنت نشوند؛ با این حال Netmend برنامه‌های VPN/پروکسی فعال را نمی‌کشد و آداپتور TUN فعال را غیرفعال نمی‌کند. این ابزار تنظیمات شبکهٔ ویندوز را تغییر می‌دهد؛ پیش از استفاده روی سیستم‌های حساس، نسخهٔ پشتیبان را بررسی کنید.

## رابط کاربری

- **دکمهٔ اصلی «تشخیص و تعمیر خودکار»:** شروع بررسی (کلید میان‌بر `F5` که به‌صورت کلید کوچک روی دکمه نشان داده می‌شود). پس از پایان، متن آن به «بررسی مجدد و تعمیر» تغییر می‌کند.
- **«پوشهٔ گزارش‌ها»:** باز کردن پوشهٔ گزارش‌ها در Explorer (`Ctrl+L`).
- **«بستن»:** بستن پنجره (`Esc`). تا وقتی بررسی در جریان است پنجره بسته نمی‌شود.
- **چهار شاخص:** «اتصال مستقیم»، «مسیر سیستم»، «حل نام دامنه» و «OpenCode». سه شاخص اول در پایان بررسی به «برقرار/سالم» یا «ناموفق» به‌روز می‌شوند. شاخص OpenCode یکی از این حالت‌ها را نشان می‌دهد: «سالم»، «بدون پروکسی»، «اصلاح شد»، «نیاز به اصلاح»، «پیدا نشد»، «خطا در خواندن» یا «ناموفق». با نگه‌داشتن نشانگر ماوس روی هر شاخص، توضیح کوتاه آن نمایش داده می‌شود.
- **کارت وضعیت:** عنوان نتیجه، توضیح، نشان وضعیت، حلقهٔ وضعیت و نوار پیشرفت؛ نوار پیشرفت در چیدمان راست‌به‌چپ از سمت راست پر می‌شود.
- **گزارش زنده:** با چرخ ماوس یا کلیدهای جهت/PageUp/PageDown/Home/End پیمایش می‌شود و با `Ctrl+C` کل متن در کلیپ‌بورد کپی می‌شود.
- **دسترسی با صفحه‌کلید:** `Tab` بین دکمه‌ها و گزارش جابه‌جا می‌شود و حلقهٔ تمرکز روی کنترل فعال نمایش داده می‌شود؛ `Enter`/`Space` دکمهٔ انتخاب‌شده را اجرا می‌کند.
- پنجره با `-NoAuto` بدون شروع خودکار بررسی باز می‌شود؛ در حالت عادی بررسی بلافاصله پس از باز شدن پنجره آغاز می‌شود.

## گزینه‌های خط فرمان

| گزینه | توضیح |
| --- | --- |
| `-Version` | چاپ نسخه (`Netmend 2.2.0`) و خروج |
| `-NoGui` | اجرای بدون پنجره؛ گزارش روی کنسول و در فایل log |
| `-DryRun` | فقط تشخیص؛ هیچ تنظیمی (از جمله `service.json` مربوط به OpenCode) تغییر نمی‌کند و UAC نمایش داده نمی‌شود |
| `-NoAuto` | در حالت گرافیکی، پنجره بدون شروع خودکار بررسی باز می‌شود |
| `-AdminTask` | داخلی: اجرای دستهٔ وظایف در فرزند ارتقایافتهٔ PowerShell |
| `-RequestFile` / `-ResultFile` / `-LogFile` | داخلی: فایل‌های ورودی/خروجی/گزارش برای `-AdminTask` |

### کد خروج در حالت `-NoGui`

| کد | معنا |
| --- | --- |
| `0` | اینترنت سالم است یا مشکل برطرف شد |
| `1` | اتصال سیستم یا DNS هنوز مشکل دارد، یا جامانده‌ای باقی مانده است |
| `2` | خطای غیرمنتظره |

در پایان اجرای `-NoGui` خطی مانند زیر چاپ می‌شود:

```
SUMMARY exit=0 systemOk=True dnsOk=True directOk=True changedUser=False adminFix=False remaining= opencode=clean proxyCleanup=clean
```

مقدار `opencode=` یکی از این‌هاست: `clean` (پروکسی ذخیره‌شده‌ای نبود)، `ok` (پروکسی ذخیره‌شده سالم یا هماهنگ بود)، `fixed` (اصلاح شد)، `dryrun-update` / `dryrun-clear` (در حالت آزمایشی نیاز به اصلاح دیده شد)، `notfound` (OpenCode پیدا نشد)، `noconfig` (فایل `service.json` نبود) یا `error` (خواندن/نوشتن ناموفق بود). مقدار `proxyCleanup=` یکی از `clean` (چیزی پیدا نشد)، `fixed` (پاک‌سازی انجام شد) یا `needs-fix` (در حالت آزمایشی موردی برای پاک‌سازی پیدا شد) است.

## داده‌ها و حریم خصوصی

- **گزارش‌ها:** `%LOCALAPPDATA%\Netmend\logs\run-<تاریخ>.log`
- **پشتیبان‌ها:** `%LOCALAPPDATA%\Netmend\backups\backup-<تاریخ>.json`، سه فایل `.reg` (WinINet کاربر، Connections ماشین، PortProxy) و `opencode-service-<تاریخ>.json` (نسخهٔ پشتیبان `service.json` قبل از تغییر)
- **تغییر مسیر داده‌ها:** با متغیر محیطی `NETMEND_HOME` (مثلاً برای تست یا اجرای قابل‌حمل).
- **بدون تله‌متری:** هیچ داده‌ای به سرورهای Netmend ارسال نمی‌شود. برای آزمایش اتصال، درخواست‌های HTTP به `www.msftconnecttest.com`، `www.cloudflare.com` و `chatgpt.com` فرستاده می‌شود و DNS نام همین دامنه‌ها بررسی می‌شود. آزمایش پروکسی OpenCode هم فقط یک درخواست HTTP به `www.msftconnecttest.com` از طریق پروکسی کاندید می‌فرستد.
- گزارش‌ها ممکن است شامل آدرس‌های پروکسی محلی، نام آداپتورها و نام کاربری ویندوز در مسیرها باشند؛ رمز سرویس OpenCode هرگز در گزارش‌ها و لاگ‌ها نوشته نمی‌شود و نام کاربری/رمز داخل آدرس پروکسی پوشانده می‌شود. با این حال پیش از اشتراک‌گذاری عمومی گزارش‌ها، آن‌ها را مرور کنید.
- خود مخزن هیچ فایل log، پشتیبان، `.lnk` یا اطلاعات شخصی ندارد.

## ساختار پروژه

```text
netmend/
├─ src/
│  ├─ Netmend.ps1        # نقطهٔ ورود: GUI، حالت -NoGui و دستهٔ ادمین
│  ├─ Ui.ps1             # پنجرهٔ WinForms، چیدمان و به‌روزرسانی وضعیت
│  ├─ UiControls.cs      # کنترل‌های سفارشی تیره و RTL (هنگام اجرا کامپایل می‌شوند)
│  ├─ Workflow.ps1       # هماهنگی: پاک‌سازی کامل کاربر → آزمایش → اصلاح ادمین → هماهنگ‌سازی OpenCode → نتیجه
│  ├─ Common.ps1         # گزارش، رجیستری، تجزیهٔ پروکسی/PAC، پشتیبان، تازه‌سازی WinINet
│  ├─ Cleanup.ps1        # پاک‌سازی کامل پروکسی ویندوز: پروکسی/PAC کاربر، بلاب‌ها، env، WinHTTP/portproxy helpers
│  ├─ Diagnostics.ps1    # آزمایش‌های اتصال، تشخیص VPN/پروکسی، بستن پنجرهٔ Windscribe، انتخاب وظایف ادمین
│  ├─ Repair.ps1         # بستن هسته‌های جاماندهٔ V2RayN
│  ├─ Admin.ps1          # اصلاحات سطح سیستم (WinHTTP، env ماشین، portproxy، DNS، Windscribe، TUN) و راه‌انداز UAC
│  ├─ OpenCode.ps1       # بررسی و هماهنگ‌سازی پروکسی ذخیره‌شدهٔ OpenCode + آزمایش نهایی اتصال
│  └─ OpenCodeJson.cs    # خواندن/نوشتن JSON مرتب برای service.json (سازگار با C# 5 و کلیدهای هم‌نام با حروف کوچک/بزرگ)
├─ assets/
│  ├─ brand/             # logo.svg، netmend.ico و PNGها
│  └─ fonts/             # فونت وزیرمتن (Vazirmatn) + مجوز OFL
├─ tests/Run-Tests.ps1   # مجموعهٔ تست بدون وابستگی
├─ docs/
│  ├─ screenshots/       # تصاویر رابط کاربری
│  └─ architecture/      # گزارش معماری (تولیدشده با graphify)
├─ .github/workflows/ci.yml
├─ Install.ps1 / Install.cmd
├─ Uninstall.ps1 / Uninstall.cmd
├─ Netmend.cmd           # اجرا از مخزن بدون نصب
├─ LICENSE، SECURITY.md، CONTRIBUTING.md
```

## تست‌ها و CI

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

تست‌ها بدون وابستگی خارجی اجرا می‌شوند و این موارد را بررسی می‌کنند: وجود فایل‌های لازم، صحت نحو PowerShell، داشتن BOM برای فایل‌های `.ps1`، بارگذاری دارایی‌های برند و فونت، کامپایل `UiControls.cs` و `OpenCodeJson.cs`، توابع خالص (تجزیهٔ پروکسی، بلاب اتصال، PAC محلی، خلاصهٔ وظایف، پاک‌سازی کامل پروکسی/PAC/بلاب/env، تجزیهٔ portproxy، پوشاندن رمز، انتخاب وظایف ادمین، خطوط دقیق گزارش و لاگ)، بخش OpenCode (تشخیص پروکسی مرده، حذف برای اتصال مستقیم، به‌روزرسانی به پروکسی فعال، انتخاب پروکسی محلی، حفظ رمز/`NO_PROXY`/`no_proxy`/سایر فیلدها، پشتیبان‌گیری، اعتبارسنجی، حالت آزمایشی، آزمایش نهایی اتصال، پوشاندن رمز در لاگ) و یک اجرای کامل `-NoGui -DryRun` در پوشهٔ موقت با پوشهٔ OpenCode ایزوله. با `-SkipIntegration` می‌توان بخش شبکه‌ای را رد کرد.

گردش‌کار GitHub Actions در `.github/workflows/ci.yml` همین تست‌ها را روی Windows PowerShell 5.1 و PowerShell 7 اجرا می‌کند.

## مستندات معماری

گزارش معماری و نمودار وابستگی‌ها در [`docs/architecture/`](docs/architecture/) قرار دارد.

## مشارکت و امنیت

- راهنمای مشارکت: [`CONTRIBUTING.md`](CONTRIBUTING.md)
- گزارش آسیب‌پذیری: [`SECURITY.md`](SECURITY.md)

## اعتبارها

- فونت [وزیرمتن (Vazirmatn)](https://github.com/rastikerdar/vazirmatn) اثر صابر راستی‌کردار، با مجوز SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
- طراحی رابط کاربری و معماری مستندات با الهام از سه مخزن مهارتی `ui-ux-pro-max-skill`، `graphify` و `unslop` شکل گرفته است؛ هیچ کد یا دارایی‌ای از آن‌ها کپی نشده است. راهنمای بازبینی طراحی `unslop` اثر Damir Sokolovsky ([@heydamir](https://x.com/heydamir)) با مجوز CC BY 4.0 است و تنها به‌عنوان چارچوب بازبینی طراحی استفاده شده است.
- ساخته‌شده با Windows PowerShell 5.1، WinForms و .NET Framework که به‌صورت پیش‌فرض روی ویندوز موجودند.

## English summary

**Netmend** is a small, open-source Windows tool that diagnoses and automatically repairs internet connection failures left behind by stale proxies and VPN remnants (V2RayN, Windscribe, Arman VPN, etc.). Since version 2.2.0 every run (including opening the app) performs a fast full purge of old Windows proxy settings: user WinINET proxy/PAC, every connection blob, user proxy environment variables, and — after UAC — any non-direct WinHTTP proxy, machine proxy variables and `netsh interface portproxy` rules. It then reconciles **OpenCode's** persisted proxy settings in `%USERPROFILE%\.config\opencode\service.json`: it finds the proxy that actually works right now (Windows system proxy, WinHTTP, inherited environment variables, or a healthy local proxy listening on loopback such as `127.0.0.1:10810`), replaces the stored IP/port after a real traffic probe, restarts the OpenCode background service only if it is running and something changed, and runs a final connectivity check. If no healthy proxy exists, stale entries such as `http://127.0.0.1:40111` are removed so OpenCode connects directly. The service password, `NO_PROXY`/`no_proxy`, unrelated variables, fields and formatting are preserved; a backup is written before any change and the new file is validated before it replaces the original.

Connectivity is verified through the direct path, the Windows system path and DNS. A backup (JSON plus three `.reg` exports including PortProxy) is written before any change, logs stay local in `%LOCALAPPDATA%\Netmend`, credentials are masked in logs, and there is no telemetry. Active VPN/proxy applications are never killed and active TUN adapters are left alone; if restarting `WindscribeService` opens the Windscribe GUI window, Netmend closes only that newly opened window. The UI is a dark, right-to-left Persian WinForms window with four status checks (direct, system, DNS, OpenCode); a `-NoGui` mode and a `-DryRun` mode are available for scripting.

## سلب مسئولیت

Netmend تنظیمات شبکهٔ ویندوز را تغییر می‌دهد و «همان‌گونه که هست» ارائه می‌شود. پیش از هر تغییر نسخهٔ پشتیبان ساخته می‌شود، اما مسئولیت استفادهٔ نادرست یا پیامدهای آن بر عهدهٔ کاربر است. جزئیات مجوز در [`LICENSE`](LICENSE) آمده است.

## مجوز

[MIT](LICENSE) © Netmend contributors
