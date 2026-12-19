# FUBS Meet: server

Private calls and meetings for your organization on your own server: web, iPhone/iPad (Home Screen app), Android, audio and video calls, meetings with a waiting room, screen sharing, chat, and your company's name, logo and icon.

[فارسی](#فارسی)

## Install

On a fresh **Ubuntu** (22.04 or later) or **Debian** server (x86_64) with internet access:

```bash
curl -fsSL https://github.com/sorooshrahimi-codes/fubs-meet/releases/latest/download/install.sh | sudo bash
```

The installer:
- installs Docker if needed
- downloads the image and checks its sha256
- tunes UDP buffers and opens the ports in ufw if it is on
- starts the server

When it finishes, it prints the address and the first sign-in (`admin` and a random password).

Open `https://<server IP>/`, sign in, and change the password (Account). Then go to **System**:
- **Company branding**: your name, logo and app icon.
- **Server**: domain, public IP, HTTPS (self-signed, Let's Encrypt or your own certificate), reverse proxy/WAF, ports, TURN and capacity.
- **Network setup guide**: DNS, port forwarding (ready-to-paste MikroTik commands), WAF backend and firewall, built from your settings.

## Server size

| People at once | vCPU | RAM | Disk | Bandwidth |
|---|---|---|---|---|
| up to 10 | 2 | 4 GB | 20 GB | 50 Mbit/s |
| 10–20 | 4 | 8 GB | 20 GB | 100 Mbit/s |

Video uses the server's upload most: about 1.5–2.5 Mbit/s for each person who receives each video.

## Ports (defaults, changeable in the panel)

| Port | Use | Through a WAF? |
|---|---|---|
| 443/tcp | web and meeting signalling (WebSocket) | yes |
| 80/tcp | Let's Encrypt, redirect to HTTPS | yes |
| 7882/udp | audio and video | no, forward directly |
| 7881/tcp | audio and video when UDP is blocked | no, forward directly |
| 3478/udp | TURN relay | no, forward directly |
| 5349/tcp | TURN over TLS (needs a trusted certificate) | no, forward directly |

## Commands

```
sudo fubs-meet status             version and health
sudo fubs-meet info               address and first sign-in
sudo fubs-meet logs               follow the log
sudo fubs-meet password [user]    new random password (default: admin)
sudo fubs-meet update             back up, then install the latest version
sudo fubs-meet rollback <version> go back to an earlier version
sudo fubs-meet backup | backups   make / list database backups (kept: 14, nightly at 03:30)
sudo fubs-meet restore <file>     restore a backup
sudo fubs-meet uninstall          remove the container (data stays)
```

Data, settings, certificates and backups are kept in `/opt/fubs-meet/data`.

## Without access to GitHub

1. Download `install.sh`, `SHA256SUMS` and `fubs-meet-<version>-amd64.tar.gz` from [Releases](https://github.com/sorooshrahimi-codes/fubs-meet/releases).
2. Copy them into one folder on the server.
3. Run:

```bash
sudo bash install.sh --image fubs-meet-<version>-amd64.tar.gz
```

To update later:

```bash
sudo fubs-meet update --image fubs-meet-<version>-amd64.tar.gz
```

Or put the files on an internal web server and install with:

```bash
curl -fsSL http://<mirror>/install.sh | sudo FUBS_MIRROR=http://<mirror>/ bash
```

---

<div dir="rtl">

## فارسی

**FUBS Meet** سرویس تماس و جلسه خصوصی سازمان شما، روی سرور خودتان است. روی وب، آیفون/آیپد (برنامه صفحه اصلی) و اندروید کار می‌کند. نام، لوگو و آیکون سازمان خودتان را می‌گیرد.

### نصب

روی سرور Ubuntu (۲۲٫۰۴ یا بالاتر) یا Debian (x86_64) با اینترنت اجرا کنید:

</div>

```bash
curl -fsSL https://github.com/sorooshrahimi-codes/fubs-meet/releases/latest/download/install.sh | sudo bash
```

<div dir="rtl">

نصب‌کننده Docker را (اگر نباشد) نصب می‌کند، ایمیج را دانلود و sha256 آن را بررسی می‌کند و سرویس را بالا می‌آورد. در پایان آدرس و نام کاربری و رمز اولیه مدیر (`admin`) را نشان می‌دهد.

بعد از ورود، رمز را از بخش «حساب» عوض کنید. سپس به بخش «سیستم» بروید:
- **برند سازمان:** نام، لوگو و آیکون.
- **سرور:** دامنه، IP عمومی، HTTPS، پراکسی/WAF، پورت‌ها و ظرفیت.
- **راهنمای تنظیم شبکه:** دقیقاً می‌گوید روی DNS، میکروتیک (دستورهای آماده)، WAF و فایروال چه تنظیم کنید.

### منابع سرور

- تا ۱۰ نفر هم‌زمان: ۲ هسته، ۴ گیگ رم، ۲۰ گیگ دیسک، ۵۰ مگابیت.
- ۱۰ تا ۲۰ نفر: ۴ هسته، ۸ گیگ رم، ۱۰۰ مگابیت.

### به‌روزرسانی و پشتیبان

- به‌روزرسانی: `sudo fubs-meet update`. پیش از به‌روزرسانی خودکار پشتیبان می‌گیرد.
- پشتیبان: هر شب خودکار انجام می‌شود و ۱۴ نسخه آخر نگه داشته می‌شود.
- بازگردانی: `sudo fubs-meet restore <file>`.
- همه داده‌ها در `/opt/fubs-meet/data` هستند.

### بدون دسترسی به GitHub

فایل‌های Release (`install.sh`، `SHA256SUMS` و ایمیج) را روی سرور کپی کنید و اجرا کنید:

</div>

```bash
sudo bash install.sh --image fubs-meet-<version>-amd64.tar.gz
```
