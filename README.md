# Meet server — private meetings and calls for your organization

**راهنمای کامل فارسی نصب، WAF، HTTPS و میکروتیک: [INSTALL-FA.md](INSTALL-FA.md)**

Video meetings, voice and video calls, screen sharing, a waiting room and an admin panel. Everything runs on **your own server**. Audio and video never leave your network.

## Install with one command

On an Ubuntu 22.04 / 24.04 server (x86_64, 4 CPU cores, 4 GB RAM, 20 GB disk):

```bash
curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
```

The installer:

- installs Docker
- downloads the server and checks its checksum
- opens the ports in ufw
- starts the server

When it finishes, it prints the address and the admin password. Then open `https://<server IP>/` and sign in as `admin`. Everything else is set in **System** inside the web panel:

- **Troubleshooter:** checks ports, DNS, the certificate and the WAF path, and lists the causes of disconnects.
- **Logs:** searchable, by category.
- **Settings:** domain, certificate, ports and company branding.
- **Help & apps:** the Android app download, commands and WAF steps.

## Ports

| Port | Protocol | Purpose | Where |
|---|---|---|---|
| 443 | TCP | Web pages and meeting signalling (HTTPS, WebSocket `/rtc`) | Router → server, or through the WAF |
| 80 | TCP | Redirect to HTTPS, Let's Encrypt | Router → server, or through the WAF |
| 8080 | TCP | Plain HTTP from the WAF (only in WAF mode) | WAF → server (LAN only) |
| **7882** | **UDP** | Audio and video (main path) | **Router → server directly, never through the WAF** |
| **7881** | **TCP** | Audio and video when UDP is blocked | **Router → server directly** |
| **3478** | **UDP** | TURN relay for strict networks | **Router → server directly** |
| 5349 | TCP | TURN over TLS (optional, needs a certificate installed on the server) | Router → server directly |

Never forward 3000, 7880 or 2019: they are internal and listen on 127.0.0.1 only.

## Behind a WAF that holds the SSL certificate

1. In the panel go to **System → Settings** and turn on *Reverse proxy / WAF*. Plain HTTP port: `8080`. Add the WAF IP under *WAF / proxy IP addresses*.
2. On the WAF:
   - set the backend to `http://<server LAN IP>:8080`
   - send `X-Forwarded-For` and `X-Forwarded-Proto`
   - **allow WebSocket on `/rtc`**
   - set the idle timeout to at least 120 s
   - allow request bodies of at least 1 MB
   - do not cache `/` or `/rtc`
   - turn off bot or JavaScript challenges for `/rtc` and for `POST /`
3. On the router (MikroTik), forward UDP 7882, TCP 7881 and UDP 3478 from the public IP **directly** to the server. The panel shows the exact MikroTik commands.
4. Go to **System → Troubleshooter**, press *Check again*, then press *Test from this device* on a phone using mobile data.

## Apps

- **Android:** download it from the server itself at `https://<your address>/download/FUBS-Meet.apk`. The link is also under **Help & apps**, and the file is in [`release/`](release/). The app asks for the server address and lets you change it later.
- **iPhone / iPad:** open the address in Safari, tap Share, then *Add to Home Screen*.
- **Computers:** any modern browser.

## Commands

```bash
sudo fubs-meet status
```

```bash
sudo fubs-meet logs
```

```bash
sudo fubs-meet password
```

```bash
sudo fubs-meet backup
```

```bash
sudo fubs-meet update
```

`status` checks that the server is running and `logs` shows its output. `password` creates a new admin password. `backup` saves the database. `update` backs up and installs the newest version; `sudo fubs-meet rollback` goes back. Data is kept in `/opt/fubs-meet/data`.

**Server without internet:** download every `release/fubs-meet-*.part*` file. Join the parts in order with `cat fubs-meet-3.0.0-amd64.tar.gz.part* > fubs-meet-3.0.0-amd64.tar.gz`. Copy that file and `install.sh` to the server, then run:

```bash
sudo bash install.sh --image fubs-meet-3.0.0-amd64.tar.gz
```

---

## نصب با یک دستور (فارسی)

روی سرور Ubuntu (۴ هسته، ۴ گیگ رم) این را بزنید:

```bash
curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
```

در پایان، آدرس و رمز کاربر `admin` نمایش داده می‌شود. بقیه کارها در پنل وب، بخش **سیستم**، انجام می‌شود:

- **عیب‌یاب:** پورت‌ها، DNS، گواهی و مسیر WAF را بررسی می‌کند و علت قطعی‌ها را به ترتیب اهمیت نشان می‌دهد.
- **لاگ‌ها:** دسته‌بندی‌شده، با جستجو و فیلتر.
- **تنظیمات:** دامنه، گواهی SSL، پورت‌ها و برند سازمان.
- **راهنما و برنامه‌ها:** دانلود اپ اندروید و دستورها.

**پورت‌هایی که باید باز باشند:**

- وب:
  - ۴۴۳ و ۸۰ از راه WAF.
  - اگر WAF گواهی را نگه می‌دارد، WAF به پورت ۸۰۸۰ سرور وصل می‌شود.
- صدا و تصویر: روی میکروتیک **مستقیم** به سرور فوروارد شوند، نه از راه WAF.
  - UDP 7882
  - TCP 7881
  - UDP 3478
  - TCP 5349 (اختیاری)

**روی WAF این‌ها لازم است:**

- وب‌سوکت روی `/rtc` باز باشد.
- idle timeout دست‌کم ۱۲۰ ثانیه باشد.
- هدر `X-Forwarded-For` فرستاده شود.
- `/rtc` کش نشود.
