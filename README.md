# FUBS Meet

**Video meetings and calls for your organization, on your own server.**

[![A meeting in FUBS Meet](pictures/en/meeting.webp)](CATALOGUE.md)

Your organization gets a complete meeting and calling service with its own name and logo in every meeting. Audio, video and meeting data pass through your server, not another company's service.

| Document | For |
|---|---|
| [Catalogue with pictures](CATALOGUE.md), also as [PDF](FUBS-Meet-Catalogue.pdf) | A first look at everything it can do |
| [Features](FEATURES.md) | Everyone who is choosing a meeting service |
| [Installation guide](INSTALL.md) | Network and server administrators |
| [User guide](USER-GUIDE.md) | Staff, hosts, admins and owners |
| [License and free trial](LICENSE-GUIDE.md) | Owners and purchasing |
| [History of versions](VERSIONS.md) | What each version brought; the newest one is offered for download |

## In short

- **Meetings:** invitation links, guests without accounts, waiting room, screen sharing, chat, full host controls
- **Chats:** one-to-one and groups, files, voice messages
- **Calls:** voice and video, ringing on phones even when the app is closed
- **After the meeting:** one small film with captions, text, summary and minutes, made on your server
- **Control:** groups and rights, two-step sign-in, live view of all meetings, history charts, troubleshooter, storage and email alerts, all in one panel
- **Yours:** your brand, your languages, your layout
- **Devices:** computers, Android, iPhone and iPad

## Free for 30 days, with every feature

The first page asks for an email address and the organization's name; the key for 30 days comes by email. To continue, enter a license; all data stays. [Details](LICENSE-GUIDE.md)

## Install

On Ubuntu 22.04 or 24.04 (64-bit; 4 cores, 4 GB memory and 20 GB disk suggested):

```bash
curl -fsSL https://raw.githubusercontent.com/sorooshrahimi-codes/fubs-meet/main/install.sh | sudo bash
```

The installer prints the address and the `admin` password. Then follow the [guide for your network](INSTALL.md#guides). It also works on a server without internet.

## Privacy

- Meetings, accounts and logs stay on your server.
- Starting the trial and entering a license key send the email address, the organization's name, the server's ID and version. Nothing about meetings or accounts is sent.
- The server asks GitHub whether a new version exists. Rings for a closed app pass through the notification service of the browser or phone.
- Observing meetings is off at first. While it is on, everyone sees a notice, and direct calls can never be observed.
- Passwords and messages are never written to the logs.

## Terms

FUBS Meet is commercial software. Use after the trial needs a license. The notices of the open-source components are included in the product.

---
FUBS Meet 5.5.1
