# FUBS Meet

**جلسهٔ تصویری و تماس سازمانی، روی سرور خودتان.**
Video meetings and calls for your organization, on your own server. [English below](#english)

<div dir="rtl">

سازمان شما یک سامانهٔ کامل جلسه و تماس با نام و لوگوی خودش دارد. صدا، تصویر و اطلاعات جلسه‌ها از سرور خودتان می‌گذرد، نه از سرویس یک شرکت دیگر.

| سند | برای چه کسی |
|---|---|
| [راهنمای کاربر](USER-GUIDE-FA.md) | همهٔ کارکنان، میزبان‌ها و مدیران |
| [لایسنس و دورهٔ رایگان](LICENSE-GUIDE-FA.md) | مالک سامانه و واحد خرید |
| [راهنمای کامل نصب](INSTALL-FA.md) | مسئول شبکه و سرور |

## امکانات

**جلسه**
- جلسهٔ زمان‌بندی‌شده با پیوند دعوت و رمز اختیاری
- ورود مهمان با پیوند، بدون ساخت حساب
- اتاق انتظار: مهمان تا اجازهٔ میزبان وارد نمی‌شود
- اشتراک صفحه، گفتگوی متنی، بالا بردن دست و واکنش‌ها
- چیدمان شبکه‌ای یا سخنران، با ۹، ۱۶ یا ۲۰ نفر در هر صفحه

**تماس**
- تماس صوتی و تصویری مستقیم با همکاران
- زنگ خوردن روی گوشی، حتی وقتی برنامه بسته است
- فهرست مخاطبان با وضعیت حضور، و تماس‌های اخیر

**اختیارات میزبان**
- بستن میکروفون همه و دادن اجازهٔ صحبت به هر نفر
- خاموش کردن دوربین، قفل کردن جلسه، بیرون کردن و جلوگیری از بازگشت
- تعیین اینکه چه کسی صفحه یا پیام بفرستد
- نمایش یک نفر برای همه، و واگذاری میزبانی

**مدیریت سازمان**
- سه نقش مالک، مدیر و کاربر
- برند سازمان: نام، لوگو و آیکون خودتان
- داشبورد زندهٔ مالک: همهٔ جلسه‌ها در یک صفحه، کیفیت اتصال هر نفر و کنترل از راه دور
- مشاهدهٔ جلسهٔ گروهی توسط مالک، با اطلاعیه به کاربران و ثبت هر بار استفاده
- عیب‌یاب خودکار که علت مشکل و راه حل را می‌گوید
- گزارش رویدادها و اعلان ایمیلی با قانون‌های دلخواه
- تغییر رمز فراموش‌شده با پیوند یک‌بارمصرف در ایمیل
- پشتیبان‌گیری هرشب، و به‌روزرسانی از داخل پنل با بازگشت خودکار

**دستگاه‌ها:** مرورگر رایانه، اندروید، آیفون و آیپد. رابط کاربری فارسی و انگلیسی است.

## ۳۰ روز رایگان، با همهٔ امکانات

- بعد از نصب، مالک در اولین ورود ایمیل و نام سازمان را ثبت می‌کند و ۳۰ روز همان لحظه شروع می‌شود.
- همهٔ امکانات باز است و روزهای باقی‌مانده بالای پنل نوشته می‌شود.
- برای ادامه، یک فایل لایسنس در پنل وارد می‌کنید. اطلاعات شما سر جایش می‌ماند.

جزئیات: [لایسنس و دورهٔ رایگان](LICENSE-GUIDE-FA.md)

## شروع

روی یک سرور Ubuntu 22.04 یا 24.04 (پیشنهاد: ۴ هسته، ۴ گیگابایت حافظه، ۲۰ گیگابایت دیسک):

```bash
curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
```

در پایان، آدرس سامانه و رمز کاربر `admin` نمایش داده می‌شود. دامنه، گواهی و تنظیم شبکه در [راهنمای نصب](INSTALL-FA.md) آمده است. نصب بدون اینترنت روی سرور هم ممکن است.

## حریم خصوصی

- جلسه‌ها، حساب‌ها و گزارش‌ها روی سرور شما می‌مانند.
- فقط شروع دورهٔ رایگان و وارد کردن کلید به اینترنت نیاز دارد. ایمیل، نام سازمان، شناسه و نسخهٔ سرور فرستاده می‌شود؛ از جلسه‌ها و حساب‌ها چیزی ارسال نمی‌شود.
- سرور برای دیدن نسخهٔ جدید به GitHub سر می‌زند. زنگ تماس وقتی برنامه بسته است، از سرویس اعلان مرورگر یا گوشی می‌گذرد.
- مشاهدهٔ جلسه توسط مالک از ابتدا خاموش است. اگر روشن شود، همه اطلاعیه می‌بینند. تماس مستقیم قابل مشاهده نیست.
- رمزها و متن پیام‌ها در گزارش رویدادها نوشته نمی‌شوند.

</div>

---

## English

FUBS Meet gives your organization its own meeting and calling service, under its own name and logo. Audio, video and meeting data pass through your server, not another company's service.

- **Meetings:** scheduling, invitation links, guests without accounts, waiting room, screen sharing, chat, raised hands and reactions
- **Calls:** direct voice and video calls that ring on phones even when the app is closed
- **Host controls:** mute everyone and allow people to speak, turn cameras off, lock, remove, spotlight, hand over
- **Administration:** owner, admin and user roles, your branding, a live dashboard with remote control (the owner can observe group meetings only while everyone is shown a notice, and each use is recorded), troubleshooter, event log, email alerts, nightly backups, updates from the panel
- **Devices:** desktop browsers, Android, iPhone and iPad, in English and Persian

### Free for 30 days, with every feature

At the first sign-in the owner registers an email address and the organization's name, and the 30 days start right away. The server needs internet access for this. It sends those two, the server ID and the version, and nothing about meetings or accounts. A server without internet access is activated with a license file.

The panel shows the days left. To continue, enter a license key or import a license file under **System → License**. When a trial or license ends, new meetings and calls stop. The owner can still sign in to import a license, and all data stays.

### Install

On Ubuntu 22.04 or 24.04 (x86_64; 4 cores, 4 GB RAM and 20 GB disk suggested):

```bash
curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
```

The installer prints the address and the `admin` password. Then set the domain and certificate under **System → Settings**. **System → Help & apps** shows the ports to open, and **System → Troubleshooter** checks them.

### Terms

FUBS Meet is commercial software. Use after the trial needs a license. The notices of the open-source components are included in the product.
