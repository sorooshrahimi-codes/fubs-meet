# License and free trial

| State | What works |
|---|---|
| **Trial** (30 days) | Everything |
| **Active license** | The features and limits written in the license |
| **Grace period** after the end (usually 14 days) | As before, with a warning |
| **Ended** | No new meetings or calls. The owner can sign in to import a license or update. All data stays |

A running meeting is not cut off when a license ends. Only a license with a limit of minutes per day stops meetings until the next day when the limit is reached.

## Free trial

- The installer asks for your email address and the organization's name, and the server sends its ID by itself. The license key comes to your email. The 30 days start when you enter the key, on the server's page or with `sudo fubs-meet license <key>`. You can also register later, after signing in as the owner. The server needs the internet for this.
- The key works for 7 days and only on this server. Not there after a few minutes: look in the spam folder, or send it again from the same page.
- **Sent:** the email address, the organization's name, the server's ID and version. The license service also sees the server's internet address. Nothing about meetings, accounts or passwords is sent.
- Meetings and calls start only after registration.
- The panel shows the days left.
- One trial per server. Installing again does not restart the days.

## Buy a license

Under **System → License** fill in **Ask for a license** with your email and the length. The vendor receives the request and sends the license to your email: a key, and a file for a server without internet.

## Activate

**With a key (server with internet):** enter it under **System → License** and press **Activate online**. The key is then tied to this server.

**With a file (server without internet):**

1. Open **System → License** as the owner.
2. Copy **This server's ID** (`FM-XXXX-XXXX-XXXX-XXXX`) and send it to your vendor.
3. Import the `.lic` file you receive on the same page.

No restart is needed. If you activate before the trial ends, the days left are added to a license with a fixed length, unless the license has a set end date.

## Kinds of license

- **For a period:** for example one, two or three years
- **Perpetual:** no end date

A license can limit meetings at the same time, people per meeting, accounts and minutes per day. The license page shows the limits and the days left.

## Renew

A warning appears 14 days before the end. Enter the new key or file as before. The days left are not lost.

## Change the server

- **One part replaced:** if only the network card or only the machine's ID changes, the license stays valid.
- **Another server:** the service keeps working for 7 days. Send the new server's ID to your vendor and import the replacement.
- **Virtual machine:** keep its UUID and network card address when you move it.

## Questions

**Our server has no internet.** Send the server's ID to your vendor and import the license file you receive. This works for the 30 free days and for a bought license. After that no internet is needed.

**Is data deleted when the license ends?** No. Everything continues with a new license.

**"This license is for another server."** Copy the ID from this server's license page and send it to your vendor.

**"The server's clock was set back."** Correct the server's date and time.

---
FUBS Meet 3.11.0
