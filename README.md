<div align="center">

<img src="assets/brand/netmind-256.png" alt="NetMind" width="112" height="112" />

# NetMind

**عیب‌یابی و تعمیر خودکار اینترنت ویندوز؛ وقتی پروکسی یا VPNِ جامانده اتصال را قطع کرده است.**

[![CI](https://github.com/ali-khodaie-work/netmind/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ali-khodaie-work/netmind/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-5B9DFF.svg)](LICENSE)
[![Windows](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-5B9DFF.svg)](#شروع-سریع)
[![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5B9DFF.svg)](#شروع-سریع)
[![No telemetry](https://img.shields.io/badge/telemetry-none-4CC38A.svg)](#حریم-خصوصی)

</div>

---

**NetMind** یک ابزار سبک و متن‌باز برای ویندوز است که وقتی اینترنت بعد از بستن یا قطع‌شدن یک VPN یا پروکسی (مثل V2RayN، Windscribe، آرمان VPN و مشابه آن) از کار می‌افتد، به‌طور خودکار علت را پیدا می‌کند و فقط همان خرابی را برمی‌دارد. همه‌چیز محلی است: بدون ارسال اطلاعات به بیرون، بدون نصب موتور اضافه و بدون نیاز به دسترسی مدیر مگر در موارد ضروری.

| آمادهٔ بررسی | گزارش پس از تعمیر |
| :---: | :---: |
| ![پنجرهٔ اصلی NetMind در حالت آماده](docs/screenshots/netmind-idle.png) | ![گزارش زنده پس از پایان بررسی](docs/screenshots/netmind-report.png) |

## چرا NetMind؟

- **دقیق و محافظه‌کار:** فقط پروکسی‌های مردهٔ loopback (مثل `127.0.0.1:10809` که هیچ سرویسی روی آن گوش نمی‌دهد)، PACهای محلیِ از کار افتاده و متغیرهای محیطی خراب را پاک می‌کند. به پروکسی یا VPN زندهٔ شما دست نمی‌زند.
- **قبل از هر تغییر، پشتیبان می‌گیرد:** تنظیمات فعلی در `%LOCALAPPDATA%\NetMind\backups` ذخیره می‌شود؛ اگر نوشتن پشتیبان ممکن نباشد، هیچ تغییری اعمال نمی‌شود.
- **درست آزمایش می‌کند:** سه چیز جداگانه سنجیده می‌شود: اتصال مستقیم، مسیر عادی تنظیمات سیستم (همان چیزی که برنامه‌ها تجربه می‌کنند) و حل نام دامنه (DNS).
- **دسترسی مدیر فقط در صورت نیاز:** اگر جامانده‌ای در سطح سیستم باشد (WinHTTP، DNS، فایروال Windscribe، آداپتور TUN جامانده)، فقط همان وظیفه با پنجرهٔ UAC اجرا می‌شود.
- **رابط کاربری فارسی و راست‌به‌چپ:** طراحی تیره و آرام، گزارش زندهٔ قابل کپی و پیمایش، بدون شلوغی و بدون ایموجی.
- **حالت آزمایشی:** با `-DryRun` می‌توانید فقط تشخیص را ببینید بدون آن‌که چیزی تغییر کند.

## امکانات

- پنجرهٔ گرافیکی فارسی (RTL) با نمایش وضعیت لحظه‌ای، سه شاخص اتصال و گزارش زنده.
- اجرای بدون پنجره برای اسکریپت‌نویسی (`-NoGui`) با خط خلاصهٔ ماشین‌خوان و کد خروج.
- تشخیص و رفع خرابی‌های سطح کاربر بدون UAC:
  - پروکسی سیستم کاربر که به یک loopback مرده یا آدرس خالی اشاره می‌کند.
  - PAC محلی از کار افتاده (`localhost`/`127.0.0.1` بدون listener یا فایل محلی ناموجود).
  - بلاب‌های اتصال ویندوز (`DefaultConnectionSettings`، `SavedLegacySettings` و …) شامل پروکسی/PAC مرده یا فلگ فعالِ بدون آدرس.
  - متغیرهای محیطی پروکسی کاربر (`http_proxy`، `https_proxy`، `all_proxy` و …).
  - بستن هسته‌های جاماندهٔ V2RayN (مثل `xray`، `sing-box`، `mihomo`) وقتی پنجرهٔ V2RayN باز نیست.
- اصلاحات سطح سیستم فقط در صورت نیاز و با تأیید UAC:
  - ریست پروکسی مردهٔ WinHTTP.
  - پاک‌سازی متغیرهای محیطی پروکسی در سطح سیستم.
  - برگرداندن DNS آداپتور فیزیکی به حالت خودکار وقتی DNS حل نمی‌شود و آدرس loopback روی آداپتور فعال مانده است.
  - خاموش‌کردن فایروال جاماندهٔ Windscribe وقتی اتصال قطع است و پنجرهٔ برنامه باز نیست.
  - غیرفعال‌سازی آداپتور TUN جامانده که هنوز مسیر پیش‌فرض می‌گیرد.
  - ری‌استارت سرویس Windscribe یا سرویس TUN آرمان وقتی هر دو مسیر مستقیم و سیستم ناموفق‌اند و VPN فعالی وجود ندارد.
- گزارش‌های متنی در `%LOCALAPPDATA%\NetMind\logs` و نسخه‌های پشتیبان در `%LOCALAPPDATA%\NetMind\backups`.
- نصب‌کنندهٔ تک‌کاربره بدون نیاز به دسترسی مدیر، همراه با میان‌بر دسکتاپ و منوی Start.

## شروع سریع

### ۱) نصب برای کاربر فعلی (پیشنهادی)

1. مخزن را دانلود کنید (Code → Download ZIP) و از حالت فشرده خارج کنید.
2. `Install.cmd` را دوبار کلیک کنید (یا در PowerShell: `powershell -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1`).

برنامه در `%LOCALAPPDATA%\NetMind\app` کپی می‌شود و میان‌برهای **NetMind** در دسکتاپ و منوی Start ساخته می‌شوند. برای نصب بدون باز کردن خودکار پنجره: `-NoLaunch`. برای حذف: `Uninstall.cmd` (گزارش‌ها و پشتیبان‌ها می‌مانند؛ برای پاک‌کردن همه‌چیز: `Uninstall.ps1 -PurgeData`).

### ۲) اجرا بدون نصب (مستقیم از مخزن)

```powershell
.\NetMind.cmd
```

یا اگر می‌خواهید پنجرهٔ کنسول باز بماند و خطاها را ببینید:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\src\NetMind.ps1
```

### ۳) اجرای خط فرمان

```powershell
# فقط تشخیص، بدون تغییر تنظیمات و بدون UAC
powershell -NoProfile -ExecutionPolicy Bypass -File .\src\NetMind.ps1 -NoGui -DryRun

# تشخیص و تعمیر کامل بدون پنجره
powershell -NoProfile -ExecutionPolicy Bypass -File .\src\NetMind.ps1 -NoGui
```

**پیش‌نیازها:** ویندوز 10 یا 11 (x64 یا ARM64) و Windows PowerShell 5.1 که به‌صورت پیش‌فرض روی ویندوز نصب است. هیچ ماژول یا موتور خارجی لازم نیست.

## NetMind چه چیزی را تعمیر می‌کند؟

| مشکل | چه زمانی؟ | دسترسی مدیر؟ |
| --- | --- | --- |
| پروکسی سیستم کاربر | `ProxyEnable=1` با آدرس خالی، یا `ProxyServer` که فقط به loopback بدون listener اشاره می‌کند | خیر |
| PAC محلی از کار افتاده | `AutoConfigURL` روی localhost/127.0.0.1 بدون listener، یا فایل محلی ناموجود | خیر |
| بلاب‌های اتصال | پروکسی/PAC مرده، یا فلگ فعال بدون آدرس در `Connections` (بایت‌های bypass و انتهایی حفظ می‌شوند) | خیر |
| متغیرهای محیطی کاربر | `http_proxy`، `https_proxy`، `all_proxy`، `socks_proxy` و … که به loopback مرده اشاره می‌کنند | خیر |
| هسته‌های جاماندهٔ V2RayN | `xray`/`v2ray`/`sing-box`/`mihomo`/… در پوشهٔ V2RayN، وقتی `v2rayN.exe` باز نیست | خیر |
| پروکسی WinHTTP | پروکسی loopback مرده در WinHTTP | بله |
| متغیرهای محیطی سیستم | `http_proxy` و مشابه در سطح Machine که مرده‌اند | بله |
| DNS آداپتور فیزیکی | DNS ناموفق است و آداپتور فعالِ دارای مسیر پیش‌فرض، DNS لوکال‌هاست/`0.0.0.0` دارد | بله |
| فایروال جاماندهٔ Windscribe | اتصال `Disconnected`، فایروال `On`، پنجرهٔ Windscribe باز نیست | بله |
| آداپتور TUN جامانده | آداپتور Arman/Windscribe/V2Ray/… بالا است، برنامه‌اش فعال نیست و مسیر پیش‌فرض دارد | بله |
| سرویس Windscribe / TUN آرمان | هر دو مسیر مستقیم و سیستم ناموفق‌اند و VPN فعالی نیست | بله |

اگر یک VPN یا پروکسی **واقعاً فعال** باشد، NetMind آن را تغییر نمی‌دهد و در پیام نهایی توضیح می‌دهد که مشکل از خود سرویس VPN است.

## مدل ایمنی

1. **تشخیص اولیه:** وضعیت فعلی پروکسی کاربر، بلاب‌های اتصال، WinHTTP، متغیرهای محیطی، DNS و VPNها در گزارش ثبت می‌شود.
2. **پشتیبان‌گیری قبل از تغییر:** پیش از اولین تغییر، یک فایل JSON و دو فایل `.reg` در `%LOCALAPPDATA%\NetMind\backups` ساخته می‌شود. اگر پشتیبان ساخته نشود، تغییرات متوقف می‌شوند.
3. **اصلاحات سطح کاربر:** بدون UAC انجام می‌شود و سپس کش‌های شبکه و WinINet تازه‌سازی می‌شوند.
4. **آزمایش واقعی اتصال:** اتصال مستقیم (بدون پروکسی)، مسیر عادی سیستم (با پروکسی سیستم) و DNS آزمایش می‌شوند.
5. **اصلاحات سطح سیستم (فقط در صورت نیاز):** اگر جاماندهٔ مشخصی وجود داشته باشد، یک فرزند PowerShell با دسترسی مدیر فقط همان وظایف را انجام می‌دهد. لغو UAC باعث خطا نمی‌شود؛ فقط آن بخش انجام نمی‌شود.
6. **آزمایش مجدد و نتیجهٔ نهایی:** وضعیت دوباره سنجیده می‌شود و پیام نهایی (سالم / برطرف شد / نیاز به توجه) همراه با کد خروج ثبت می‌شود.

هیچ تغییری در تنظیمات شبکه بدون پشتیبان‌گیری انجام نمی‌شود و تنظیمات فعالِ غیرمرده دست‌نخورده می‌مانند. با این حال این ابزار تنظیمات شبکهٔ ویندوز را تغییر می‌دهد؛ پیش از استفاده روی سیستم‌های حساس، نسخهٔ پشتیبان را بررسی کنید.

## رابط کاربری

- **دکمهٔ اصلی «تشخیص و تعمیر خودکار»:** شروع بررسی (کلید میان‌بر `F5`). پس از پایان، متن آن به «بررسی مجدد و تعمیر» تغییر می‌کند.
- **«پوشهٔ گزارش‌ها»:** باز کردن پوشهٔ گزارش‌ها در Explorer (`Ctrl+L`).
- **«بستن»:** بستن پنجره (`Esc`). تا وقتی بررسی در جریان است پنجره بسته نمی‌شود.
- **سه شاخص:** «اتصال مستقیم»، «مسیر تنظیمات سیستم» و «حل نام دامنه»؛ هر کدام در پایان بررسی به «برقرار/سالم» یا «ناموفق» به‌روز می‌شوند.
- **گزارش زنده:** با چرخ ماوس یا کلیدهای جهت/PageUp/PageDown/Home/End پیمایش می‌شود و با `Ctrl+C` کل متن در کلیپ‌بورد کپی می‌شود.
- پنجره با `-NoAuto` بدون شروع خودکار بررسی باز می‌شود؛ در حالت عادی بررسی بلافاصله پس از باز شدن پنجره آغاز می‌شود.

## گزینه‌های خط فرمان

| گزینه | توضیح |
| --- | --- |
| `-Version` | چاپ نسخه (`NetMind 2.0.0`) و خروج |
| `-NoGui` | اجرای بدون پنجره؛ گزارش روی کنسول و در فایل log |
| `-DryRun` | فقط تشخیص؛ هیچ تنظیمی تغییر نمی‌کند و UAC نمایش داده نمی‌شود |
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
SUMMARY exit=0 systemOk=True dnsOk=True directOk=True changedUser=False adminFix=False remaining=
```

## داده‌ها و حریم خصوصی

- **گزارش‌ها:** `%LOCALAPPDATA%\NetMind\logs\run-<تاریخ>.log`
- **پشتیبان‌ها:** `%LOCALAPPDATA%\NetMind\backups\backup-<تاریخ>.json` و فایل‌های `.reg`
- **تغییر مسیر داده‌ها:** با متغیر محیطی `NETMIND_HOME` (مثلاً برای تست یا اجرای قابل‌حمل).
- **بدون تله‌متری:** هیچ داده‌ای به سرورهای NetMind ارسال نمی‌شود. برای آزمایش اتصال، درخواست‌های HTTP به `www.msftconnecttest.com`، `www.cloudflare.com` و `chatgpt.com` فرستاده می‌شود و DNS نام همین دامنه‌ها بررسی می‌شود.
- گزارش‌ها ممکن است شامل آدرس‌های پروکسی محلی، نام آداپتورها و نام کاربری ویندوز در مسیرها باشند؛ پیش از اشتراک‌گذاری عمومی آن‌ها را مرور کنید.
- خود مخزن هیچ فایل log، پشتیبان، `.lnk` یا اطلاعات شخصی ندارد.

## ساختار پروژه

```text
netmind/
├─ src/
│  ├─ NetMind.ps1        # نقطهٔ ورود: GUI، حالت -NoGui و دستهٔ ادمین
│  ├─ Ui.ps1             # پنجرهٔ WinForms، چیدمان و به‌روزرسانی وضعیت
│  ├─ UiControls.cs      # کنترل‌های سفارشی تیره و RTL (هنگام اجرا کامپایل می‌شوند)
│  ├─ Workflow.ps1       # هماهنگی: اصلاح کاربر → آزمایش → اصلاح ادمین → نتیجه
│  ├─ Common.ps1         # گزارش، رجیستری، تجزیهٔ پروکسی/PAC، پشتیبان، تازه‌سازی WinINet
│  ├─ Diagnostics.ps1    # آزمایش‌های اتصال، تشخیص VPN/پروکسی، انتخاب وظایف ادمین
│  ├─ Repair.ps1         # اصلاحات سطح کاربر
│  └─ Admin.ps1          # اصلاحات سطح سیستم و راه‌انداز UAC
├─ assets/
│  ├─ brand/             # logo.svg، netmind.ico و PNGها
│  └─ fonts/             # فونت وزیرمتن (Vazirmatn) + مجوز OFL
├─ tests/Run-Tests.ps1   # مجموعهٔ تست بدون وابستگی
├─ docs/
│  ├─ screenshots/       # تصاویر رابط کاربری
│  └─ architecture/      # گزارش معماری (تولیدشده با graphify)
├─ .github/workflows/ci.yml
├─ Install.ps1 / Install.cmd
├─ Uninstall.ps1 / Uninstall.cmd
├─ NetMind.cmd           # اجرا از مخزن بدون نصب
├─ LICENSE، SECURITY.md، CONTRIBUTING.md
```

## تست‌ها و CI

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

تست‌ها بدون وابستگی خارجی اجرا می‌شوند و این موارد را بررسی می‌کنند: وجود فایل‌های لازم، صحت نحو PowerShell، داشتن BOM برای فایل‌های `.ps1`، بارگذاری دارایی‌های برند و فونت، کامپایل `UiControls.cs`، توابع خالص (تجزیهٔ پروکسی، بلاب اتصال، PAC محلی، خلاصهٔ وظایف) و یک اجرای کامل `-NoGui -DryRun` در پوشهٔ موقت. با `-SkipIntegration` می‌توان بخش شبکه‌ای را رد کرد.

گردش‌کار GitHub Actions در `.github/workflows/ci.yml` همین تست‌ها را روی Windows PowerShell 5.1 و PowerShell 7 اجرا می‌کند.

## مستندات معماری

گزارش معماری و نمودار وابستگی‌ها در [`docs/architecture/`](docs/architecture/) قرار دارد.

## مشارکت و امنیت

- راهنمای مشارکت: [`CONTRIBUTING.md`](CONTRIBUTING.md)
- گزارش آسیب‌پذیری: [`SECURITY.md`](SECURITY.md)

## اعتبارها

- فونت [وزیرمتن (Vazirmatn)](https://github.com/rastikerdar/vazirmatn) اثر صابر راستی‌کردار، با مجوز SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
- طراحی رابط کاربری و معماری مستندات با الهام از سه مخزن مهارتی `ui-ux-pro-max-skill`، `graphify` و `unslop` شکل گرفته است؛ هیچ کد یا دارایی‌ای از آن‌ها کپی نشده است.
- ساخته‌شده با Windows PowerShell 5.1، WinForms و .NET Framework که به‌صورت پیش‌فرض روی ویندوز موجودند.

## English summary

**NetMind** is a small, open-source Windows tool that diagnoses and automatically repairs internet connection failures left behind by stale proxies and VPN remnants (V2RayN, Windscribe, Arman VPN, etc.). It cleans dead loopback proxies, stale PAC files, connection blobs and proxy environment variables at user level without admin rights, verifies connectivity through the direct path, the Windows system path and DNS, and only then asks for UAC to fix system-level leftovers (WinHTTP, DNS, orphan TUN adapters, Windscribe firewall/service). A backup is written before any change, logs stay local in `%LOCALAPPDATA%\NetMind`, and there is no telemetry. The UI is a dark, right-to-left Persian WinForms window; a `-NoGui` mode and a `-DryRun` mode are available for scripting.

## سلب مسئولیت

NetMind تنظیمات شبکهٔ ویندوز را تغییر می‌دهد و «همان‌گونه که هست» ارائه می‌شود. پیش از هر تغییر نسخهٔ پشتیبان ساخته می‌شود، اما مسئولیت استفادهٔ نادرست یا پیامدهای آن بر عهدهٔ کاربر است. جزئیات مجوز در [`LICENSE`](LICENSE) آمده است.

## مجوز

[MIT](LICENSE) © NetMind contributors
