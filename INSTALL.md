# Installation guide

Install with one command, then follow the guide for your situation. The panel has the same guides with your server's own values: **Maintenance → Connection guides**.

| Your situation | Guide |
|---|---|
| The server has its own public IP (rented or cloud server) | [A. One server](#a-one-server-with-a-public-ip) |
| The server is in the office behind a router or firewall | [B. Router or firewall](#b-behind-a-router-or-firewall) |
| A WAF, load balancer or reverse proxy receives web traffic | [C. WAF or reverse proxy](#c-behind-a-waf-or-reverse-proxy) |
| Several firewalls, or more than one internet line | [D. Several firewalls or lines](#d-several-firewalls-or-internet-lines) |
| Only the office and the VPN use it | [E. Office only](#e-office-only) |

Replace these names in the examples:

| Name | Meaning | Example |
|---|---|---|
| `<DOMAIN>` | Address people open | `meet.example.com` |
| `<SERVER-IP>` | The server's address in your network | `192.168.10.50` |
| `<PUBLIC-IP>` | Address the internet sees | `203.0.113.10` |

## Requirements

| | Minimum | Suggested for 15 people with video |
|---|---|---|
| System | Ubuntu 22.04 or 24.04, 64-bit (x86_64) | Ubuntu 24.04 |
| Processor | 2 cores | 4 cores |
| Memory | 2 GB | 4 GB |
| Disk | 10 GB | 20 GB |
| Internet line | 20 Mbit/s | 100 Mbit/s in both directions |

A physical or virtual machine works. Give it a fixed address. It needs the internet during installation; if it has none, see [Install without internet](#install-without-internet).

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
```

The installer sets everything up, opens the ports in the server's own firewall and starts the service. The service starts again after a reboot. At the end it prints the address and the first password of `admin`. That password is made for your server alone and is shown only until you choose your own. If you install again beside existing data, all accounts and passwords stay as they were and no password is shown.

## First sign-in

1. Open the address the installer printed, `https://<SERVER-IP>/`. A domain name is not needed. The browser warns because the server uses a certificate of its own; continue. All other ways are under [Ways to open the server](#ways-to-open-the-server).
2. The first page asks for your email address and organization. The license key for the 30 free days comes to that address; enter it on the same page. A server without internet shows a code to scan with a phone instead.
3. Sign in as `admin` with the password the installer printed.
4. **Maintenance → Quick setup** opens by itself. It shows the hardware it found, what was set for it, what you can also turn on and what is worth adding. For daily use answer **Few questions**: address, who joins, how many people. Everything else is chosen for you. You find this page in the menu at any time.
5. Choose your own password under **Account**. The first one is then forgotten by the server too.

If the password is lost, make a new one:

```bash
sudo fubs-meet password
```

## Ways to open the server

No way is compulsory. The safest stands first; take the first one that suits your network. The panel shows the same list with the addresses of your server under **Settings → Network → Ways in**.

| | Way | How | What to know |
|---|---|---|---|
| 1 | **A name with a trusted certificate** (recommended) | `https://<DOMAIN>/`; enter the domain and choose the certificate in the panel | Everything works everywhere, nobody sees a warning |
| 2 | **The IP address, or any name of your network** | `https://<SERVER-IP>/`, always on. More names and addresses (VPN, second line): **Also answers to**, or `sudo fubs-meet address add <name or IP>` | Encrypted, and everything works. Browsers warn until the authority file of the server is installed on the device (**Settings → Network → SSL certificate**). The programs for Android and Windows show a fingerprint and ask once |
| 3 | **Another port** | `https://<address>:8443/`; change it in the panel, or `sudo fubs-meet address https-port 8443` | For a server or a public address where 443 is taken. Some company networks let only 443 through |
| 4 | **Without encryption, inside your network** | `http://<SERVER-IP>/`; switch it on in the panel, or `sudo fubs-meet address plain on` | **Not safe:** whoever can listen in the network reads passwords and messages. Browsers give no camera and microphone on such an address. The programs for Android and Windows ask first and then do everything. From outside the network the server always asks for HTTPS |

- The encrypted ways stay open beside the ways without encryption. `sudo fubs-meet address plain off` closes those again.
- If another web server already uses port 80 or 443, a new installation takes free ports by itself and prints the addresses.
- In the programs, type what you have: a name, an IP address, or either with a port. They try the encrypted way first and never use the other one without asking.

## Ports

| Port | Protocol | Purpose | Needed |
|---|---|---|---|
| 443 | TCP | Web pages and meeting connection | Yes |
| 80 | TCP | Redirect to HTTPS, automatic certificate | For Let's Encrypt |
| 7882 | UDP | Audio and video, the fast path | Yes |
| 7881 | TCP | Audio and video where UDP is blocked | Yes |
| 3478 | UDP | Relay for strict networks | Yes |
| 5349 | TCP | Relay for networks that allow only HTTPS | Optional; needs a trusted certificate on this server |

Ports can be changed under **Settings → Network**. Never open 3000, 7880 or 2019: they are internal.

## Guides

### A. One server with a public IP

1. **DNS:** create an A record: `<DOMAIN>` → `<PUBLIC-IP>`.
2. **Panel:** under **Settings → Network → Address and HTTPS** enter the domain and the public IP, choose **Let's Encrypt** and save.
3. **Provider's firewall:** if there is one (security group), open the [ports](#ports).
4. [Check](#check).

Cloud servers often show a private address inside. Enter the public one.

### B. Behind a router or firewall

1. Give the server a fixed address in your network.
2. Forward the [ports](#ports) from `<PUBLIC-IP>` to `<SERVER-IP>`. **Maintenance → Connection guides → Ports** has ready commands for MikroTik, FortiGate and Linux, and a table for every other device.
3. If the firewall blocks forwarded traffic by default, allow these ports to the server.
4. Turn on **hairpin NAT** (NAT loopback) for the office networks, or let the office DNS answer `<DOMAIN>` with the local address. Without one of them the page opens outside but not inside. Audio, video and the relay do not need it.
5. Create the DNS record with the router's public IP, then enter domain, public IP and certificate in the panel as in guide A.
6. [Check](#check).

| Also | Do this |
|---|---|
| The address of the line changes | Leave the public IP empty in the panel and use a dynamic DNS name |
| The router has no public IP of its own | Ask the internet provider for one; without it only the office can use the server |
| SIP ALG or similar helpers | Turn them off for these ports |

### C. Behind a WAF or reverse proxy

Web traffic goes through the WAF. Audio and video go **directly** to the server, encrypted already. Only for people whose network lets nothing else through do the programs for Android and Windows send them through the WAF as well (`/door`).

1. In the panel: **Settings → Network → Reverse proxy / WAF**. Enter the address the WAF connects from. This is always needed: only from this address does the server believe who the visitor is. If the WAF holds the certificate and cannot forward HTTPS, also turn on **The WAF hands on plain HTTP** and keep port 8080.
2. On the WAF, create a site for `<DOMAIN>`:

| Setting | Value | If it is missing |
|---|---|---|
| Certificate | Trusted, for `<DOMAIN>` | Browsers warn and block the camera |
| Backend | `https://<SERVER-IP>:443`, or `http://<SERVER-IP>:8080` with plain HTTP turned on | The page does not open |
| Host header | Passed unchanged | Sign-in fails with "Invalid request" |
| X-Forwarded-For | The visitor's own address, for HTTPS and plain HTTP alike (often called "add client IP" or "preserve client address") | Everyone looks like one visitor: lists show the WAF only, everyone is locked out together, and allowed addresses of administrators cannot work |
| WebSocket | Allowed for `/rtc`, `/ring`, `/shell` and `/door` | Pages open, meetings do not connect |
| Idle timeout | At least 120 seconds | Meetings reconnect every few minutes |
| Request size | At least 1 MB | Uploading a logo or certificate fails |
| Cache | Off for `/`, `/rtc` and `/door` | Old pages are shown |
| Bot or JavaScript challenge | Off for `/rtc` and `POST /` | The app and meetings do not connect |

3. On the router, send public 443 and 80 to the WAF, and forward 7882/UDP, 7881/TCP and 3478/UDP directly to the server.
4. In DNS, `<DOMAIN>` points to the public address of the WAF. The public IP in the panel stays the address of the audio and video ports.
5. [Check](#check). The page of the setting says at once whether the server sees your own address. If it sees the same address for everybody, the **Troubleshooter** names the switch that is missing, on the WAF, on a firewall in front of it or here.

Separate the traffic by port on the router or edge firewall, not on the WAF. If the whole public address is translated to the WAF (one-to-one NAT), change that to forwarding single ports, or use a second public address for audio and video. Audio and video come from the visitors themselves, so allow these ports from every address.

A CDN works the same way, also in front of a WAF: it carries only the web pages. Its addresses must not be entered as the public IP. Turn WebSocket on there, and let the WAF keep the `X-Forwarded-For` it receives from the CDN.

### D. Several firewalls or internet lines

**Firewalls in a row**

1. Draw the path from the internet to the server, device by device.
2. The device with the public IP forwards the ports. A device behind it that also translates addresses forwards them again; one that only routes needs a rule that allows them.
3. On each device allow UDP without deep inspection and set the UDP session timeout to at least 60 seconds.
4. Test after each device. The first one where the test fails is the one to fix.

**Several lines**

- Choose one line for audio and video and enter its address in the panel.
- Replies must leave through the same line. Use policy routing or connection marks for this server, and do not balance its traffic packet by packet.
- As a reserve, prepare the same forwarding on the second line. When the first fails, change the DNS record and the public IP in the panel.

### E. Office only

1. Enter `<SERVER-IP>` as the public IP under **Settings → Network**.
2. Create the name in your local DNS.
3. Install a certificate your computers trust. Let's Encrypt does not work without access from the internet.
4. Let the [ports](#ports) pass between the office networks and the server. Forward nothing from the internet.

People outside connect through your VPN, which must carry UDP. The Android app rings inside your network, without internet. iPhones and browsers ring in the background only when the server and the device can reach the internet.

## DNS

| Situation | The name points to |
|---|---|
| Server with a public IP | The server |
| Behind a router | The router's public IP |
| Behind a WAF or CDN | The WAF or CDN |
| You also run a local DNS server | Optional: the same name with the local address of the server or WAF, which then needs a certificate for the name |
| No domain | Not needed: open the server by its IP, see [Ways to open the server](#ways-to-open-the-server) |

## Certificate

| Kind | When |
|---|---|
| Let's Encrypt | Free, renews itself. Port 80 must be reachable from the internet |
| Your own | Install the certificate, private key and chain file under **Settings → Network → SSL certificate** |
| Only on the WAF | Enough for the web. Install it here too for the relay on port 5349 |

**The certificate in between.** Most certificates are signed by a second one, which has to be sent along. Browsers often fetch it by themselves; phone apps do not and refuse the server. When you install a certificate here, the server adds the missing one by itself. If a WAF in front answers for the domain, that device must send the full chain: the troubleshooter finds the gap and offers **Download the complete chain**. Install that file on the WAF in place of the old certificate file.

**No public certificate.** The server then makes one of its own. Browsers warn. The Android app shows the fingerprint and asks once; compare it with the one under **Settings → Network → SSL certificate**.

Convert a `.pfx` file first:

```bash
openssl pkcs12 -in cert.pfx -clcerts -nokeys -out cert.crt
```

```bash
openssl pkcs12 -in cert.pfx -nocerts -nodes -out cert.key
```

```bash
openssl pkcs12 -in cert.pfx -cacerts -nokeys -out chain.crt
```

## Security software

On the server and on people's computers, allow the ports above. On the server, leave `/opt/fubs-meet` and `/var/lib/docker` out of live scanning.

## Check

1. **Monitoring → Troubleshooter → Check again.** Problems are listed by importance, with cause and solution.
2. On a phone **with Wi-Fi off**, sign in and press **Test from this device**. It connects like a real meeting, directly and through the relay.
3. Hold a test meeting with two people, then with five to ten.

| Symptom | Cause | Solution |
|---|---|---|
| The page does not open | Port 443, DNS or the WAF's backend is wrong | Check the guide for your situation |
| "Too many attempts" for everyone, or all people with the same address in **People → Who was here** | The WAF's address is not entered in the panel, or the WAF does not send `X-Forwarded-For` | Guide C, steps 1 and 2 |
| People behind a second router or modem get pages but no sound and picture | Their network lets through nothing but web pages | They install the program for Android or Windows; it has a last way over port 443. Browsers and iPhone cannot use it |
| The meeting stays at "Connecting" | WebSocket is blocked | Guide C, table |
| Connected, but no picture and sound | Audio and video ports are not forwarded | [Ports](#ports) |
| Works outside, not inside | Hairpin NAT is missing | Guide B, step 4 |
| Works on computers, not on phones | The chain file of the certificate is missing | [Certificate](#certificate) |
| Low quality for everyone | Line or processor is full | **Monitoring → Overview → Causes** |
| Low quality for one person | That person's own connection | **Monitoring → Troubleshooter** |

## Accounts of the organization

People can sign in with the account they already have at work. Set it up under **People → Organization accounts**; both ways can be on together, and nothing changes until you switch one on.

### Active Directory or another LDAP directory

Works without internet: the username and password of the computers are typed on the sign-in page of this server.

1. Make an ordinary account in the directory that may only read, for example `meet-reader`.
2. Open the encrypted port of the directory (TCP 636) from this server to it. The directory needs a certificate; an unencrypted connection is refused.
3. Enter the address (`ldaps://dc1.example.com`), where to look (`DC=example,DC=com`) and the reading account. If the certificate was made inside your organization, paste the certificate of your authority under **For both**.
4. Enter a username beside **Try**. When the person is found, switch it on and press **Save**.

With a group entered, only its members come in. In Active Directory this includes groups inside the group.

### A sign-in page: Keycloak, Entra ID, AD FS

For every service with OpenID Connect. The password is never typed on this server, and the second step of the organization is used as well.

1. Register a new web application there and enter the redirect URI that **Organization accounts** shows.
2. Enter the address of the service, the client ID and the client secret here. For Entra ID the address is `https://login.microsoftonline.com/<directory ID>/v2.0`, for Keycloak `https://login.example.com/realms/<name>`.
3. If only sign-ins with a second step may come in, enter the kinds your service reports for them (`acr` or `amr`, often `mfa`). Look up in its documentation what it sends: some services send nothing, and then nobody could sign in.
4. Press **Try**, switch it on and press **Save**.

This server must reach the service. On phones and in the Windows program the page opens in the browser and shows six digits to type in the program.

### Good to know

- An account is made at the first sign-in, as an ordinary one. You give roles under **People → Accounts**.
- If a name exists here already, its password is asked once; from then on both are one account.
- Whoever is removed or switched off in the directory is signed out within an hour. With a sign-in page, everybody signs in again after 30 days; you can change the number.
- Owners keep their password on this server as well, so that a directory that is down locks nobody out.
- **Reset password** gives an account a password of its own again and separates it from the organization.

## Install without internet

1. On any computer with internet, download the newest version as one file (about 900 MB): [main.zip](https://github.com/sorooshrahimi-codes/fubs-meet/archive/refs/heads/main.zip).
2. Copy the file to the server, for example on a USB disk. Docker must already be installed there.
3. On the server, run these commands in the folder of the file:

```bash
python3 -m zipfile -e main.zip . && cd fubs-meet-main/release
```

```bash
cat fubs-meet-6.3.0-amd64.tar.gz.part[0-9]* > fubs-meet-6.3.0-amd64.tar.gz
```

```bash
sudo bash install.sh --image fubs-meet-6.3.0-amd64.tar.gz
```

Nobody can change the file on the way: the server checks the signature of the maker and every part before it uses anything.

Send the server's ID to your vendor and import the license file you receive, also for the 30 free days ([License guide](LICENSE-GUIDE.md)).

## Commands

| Command | Purpose |
|---|---|
| `sudo fubs-meet status` | Is everything running |
| `sudo fubs-meet info` | Addresses and ports |
| `sudo fubs-meet address` | The ways to open the server, and changing them: name, IP, port, without encryption |
| `sudo fubs-meet logs` | Live output |
| `sudo fubs-meet password` | New password for `admin` |
| `sudo fubs-meet two-step-off <user>` | Turn two-step sign-in off when the phone and the backup codes are lost; without a name: `admin` |
| `sudo fubs-meet address-rules-off` | Owners and administrators may sign in from every address again, when nobody can reach the panel any more |
| `sudo fubs-meet users` | List of accounts |
| `sudo fubs-meet terminal on`, `off` | The command line of this server in the panel (**System → Command line**). It is there after every installation: an owner opens it with their password, and the two-step code if they use one, and works as root. `off` takes it away, and updates leave it off. Limit the addresses of owners and use two-step sign-in |
| `sudo fubs-meet recordings /mnt/disk2` | Write new recordings to another disk; `default` goes back. The server restarts |
| `sudo fubs-meet disks`, `prepare-disk <name>` | Show the disks; format an empty one for recordings ([details](#a-second-disk-for-recordings)) |
| `sudo fubs-meet grow-disk` | Let the server use the free rest of its own disk |

### Contents on the disk of your choice

**Maintenance → Storage → Places** shows where recordings, their films, files of the chats, backups and models lie. After an update nothing moves; it begins with your choice.

1. Press **Move…** beside a kind and choose the disk. The page first says whether there is enough room with a reserve, whether the disk can be written to, how fast it is and how long it will take.
2. Press **Move everything there**. The rest goes by itself, slowly during meetings, or not at all then if you want that. Meanwhile everything can be opened, recorded and deleted. **Pause** and **Back** are beside it.

- **Nothing is lost.** Each file is copied, read back from the new disk and compared before the old one goes. After a restart, a power cut, a full disk or a disk that is missing for a while, it goes on where it was.
- **When a disk is missing**, the page shows what lies on it; it comes back with the disk. New contents go to the disk of the server meanwhile, or are refused if you choose that. Backups are always made.
- **Restoring a backup that lies on the second disk:** give its whole path, `sudo fubs-meet restore <folder on the second disk>/backups/<file>`.
- **A full copy** (`sudo fubs-meet snapshot`) holds what lies on the disk of the server. Files of the chats on another disk are not in it.
- **Before the second disk is exchanged or taken out**, bring back what is not a recording; the panel asks for it.
| `sudo fubs-meet backup`, `backups`, `restore` | Back up the database, list backups, restore one |
| `sudo fubs-meet snapshot`, `restore-all` | Full copy with settings and certificates, restore it |
| `sudo fubs-meet update`, `rollback` | Install the newest version, go back to the previous one |

### A second disk for recordings

1. Add an empty disk to the server or the virtual machine. At least 10 GB; 200 GB hold roughly 100 hours of small meetings.
2. Open **Maintenance → Storage → Second disk**. The largest empty disk is recommended.
3. Press **Prepare**, type the name and size shown, then your password. The disk is formatted, connected and used at once. The server restarts, and running meetings pause for about 20 seconds.

- **Only empty disks are offered.** The disk of the system, and disks with partitions, files or other data, are shown with the reason but cannot be chosen. A disk that was used before counts as not empty.
- **Older recordings** on the server's own disk stay there and open as before. Recordings on a second disk can be opened only while that disk is in use.
- **If the disk is missing** after a restart, the server runs without it; new recordings go to the disk of the server until it is back, or are refused if you choose that under **Places**.
- **Without the panel** (for example without systemd): `sudo fubs-meet disks`, then `sudo fubs-meet prepare-disk <name>`.
- **A disk that already has files:** `sudo fubs-meet recordings <folder>`. Nothing is formatted.
- **The server's own disk was enlarged**, or the installation of Linux took only a part of it: the same page shows how much is not used, and **Use all of it** adds it. The server keeps running and nothing is deleted. Make a snapshot of a virtual machine first; without the panel: `sudo fubs-meet grow-disk`.

## Updates and backups

- **Update:** **Maintenance → Updates**. A full copy is made first, meetings pause for 10 to 30 seconds, and the previous version comes back by itself if the new one does not start. Every step is shown, also while the server is off for a moment; people in meetings are told and stay in. Choose a quiet hour.
- **By itself:** **Maintenance → Updates → By itself** sets three steps apart: look for a new version (every 30 minutes to once a day, or never), download it and keep it ready, and install it (at once, at a set hour, or by hand). At first the server looks and downloads by itself, and you install by hand. Nothing is downloaded or installed while people are in a meeting, and nothing is installed in the 30 minutes before a planned one. A version that did not start, or that you went back from, is not installed by itself again. On the server: `sudo fubs-meet update --ready` only downloads.
- **History and way back:** **Maintenance → Updates → Versions and way back** lists every update, its result and who started it, and the earlier versions that are still on the server. **Go back** keeps everything written since; **With the data of that day** also takes accounts, meetings, chats and settings back to that day. A full copy of now is made first in both cases. You choose how many earlier versions are kept.
- **Without internet:** open **Maintenance → Updates → Update from a file**. It offers two files, which any computer or phone with internet can download: *Only what changed*, made for the version that runs on your server and usually well under 100 MB, or *the whole version*, which is the same `main.zip` as above and fits every server. Choose the downloaded file on the same page. The rest goes by itself: it is sent, its signature and every part are checked, and it is installed as soon as nobody is in a meeting. If the line breaks or the page is closed, choose the same file again: it goes on where it stopped.
- **When GitHub cannot be reached:** the server takes the same signed files from meet.fubstech.com. To allow only GitHub, write `SECOND=no` in `/opt/fubs-meet/fubs-meet.conf`.
- **If an update fails** nothing is changed and the page says why: name not found (DNS), refused (firewall), cut or too slow (line or filter), disk full. Press the button again, or run `sudo fubs-meet update` on the server.
- **Size of an update:** only the parts that changed are downloaded, usually a small share of the whole version. **Maintenance → Updates** shows the size. If the connection breaks, start the update again: it continues with what it has.
- **From version 3.0:** run the install command once more. Accounts, passwords and settings stay.
- **Backups:** the database is saved every night. **Maintenance → Storage → Clean up** sets how many are kept.
- **Your own backup:** all data is in `/opt/fubs-meet/data`. Copy this folder, or the whole virtual machine, to another place.
- **Settings as one file:** **Maintenance → Storage → Settings as a file** saves settings, users, groups and the knowledge base in one file with a password, and brings chosen parts into this or another server.
- **Phone and computer apps:** they are told about a new version by themselves; one press installs it over the old one, and addresses and sign-ins stay.
- **Virtual machines:** keep the machine's UUID and network card address when you move it. The license is tied to them.

## Checklist

- [ ] `admin` password changed; two-step sign-in on for administrators (**People** > **Signing in**)
- [ ] Domain, public IP and certificate set in the panel
- [ ] Ports open or forwarded; hairpin NAT for the office
- [ ] With a WAF: its address in the panel, WebSocket, timeout, no cache
- [ ] Troubleshooter shows nothing critical
- [ ] Device test from a phone on mobile data succeeds
- [ ] Test meeting held

---
FUBS Meet 6.3.0
