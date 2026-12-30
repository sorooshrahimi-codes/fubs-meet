# License and free trial

| State | What works |
|---|---|
| **Trial** (30 days) | Everything |
| **Active license** | The features and limits written in the license |
| **Grace period** after the end (usually 14 days) | As before, with a warning |
| **Ended** | No new meetings or calls. The owner can sign in to import a license or update. All data stays |

A running meeting is not cut off when a license ends. Only a license with a limit of minutes per day stops meetings until the next day when the limit is reached.

## Free trial

- The first page of a new server asks for your email address and the organization's name, before anybody can sign in. The server sends its ID by itself, and the license key comes to your email. The 30 days start when you enter the key on the same page, or with `sudo fubs-meet license <key>`.
- **A server without internet:** the page shows a code. Scan it with a phone that has internet, enter your email address there, and import the license you receive.
- The key works for 7 days and only on this server. Not there after a few minutes: look in the spam folder, or send it again from the same page.
- **Sent:** the email address, the organization's name, the server's ID and version. The license service also sees the server's internet address. Nothing about meetings, accounts or passwords is sent.
- Until the key is entered, nothing else opens.
- The days left always stand in the owner's menu.
- One trial per server. Installing again does not restart the days.

## Buy a license

Under **Maintenance → License** fill in **Ask for a license** with your email and the length. The vendor receives the request and sends the license to your email: a key, and a file for a server without internet.

## Activate

**With a key (server with internet):** enter it under **Maintenance → License** and press **Activate online**. The key is then tied to this server.

**With a file (server without internet):**

1. Open **Maintenance → License** as the owner.
2. Copy **This server's ID** (`FM-XXXX-XXXX-XXXX-XXXX`) and send it to your vendor.
3. Import the `.lic` file you receive on the same page.

No restart is needed. If you activate before the trial ends, the days left are added to a license with a fixed length, unless the license has a set end date.

## Kinds of license

- **For a period:** for example one, two or three years
- **Perpetual:** no end date

A license can limit meetings at the same time, people per meeting, accounts and minutes per day. The license page shows the limits and the days left.

## Renew

A warning appears 14 days before the end. Enter the new key or file as before. The days left are not lost.

**A server without internet** has its license renewed with a code every six months. The server itself never connects:

1. One month before the day, **Maintenance → License** shows a code and a picture of it.
2. Point the camera of a phone with internet at the picture, or open the address shown there and enter the code. Enter the email address the license was made for and save the file.
3. Import the file on the same page of the server.

After the day everything works for 30 more days with a warning. A late renewal counts from its own day. A code belongs to one server and one renewal: if a backup was restored in between, enter the code the server shows now.

## Change the server

- **One part replaced:** the license knows the server by its ID, network cards, disks and processor. If one of them changes, it stays valid.
- **Another server:** the service keeps working for 7 days. Send the new server's ID to your vendor and import the replacement.
- **Virtual machine:** keep its UUID and network card address when you move it.

## Name of the organization

The menu of administrators and the sign-in page show who the license was made for. The sign-in page can be switched off under **Maintenance → License**.

## Questions

**Our server has no internet.** Send the server's ID to your vendor and import the license file you receive. This works for the 30 free days and for a bought license. After that the server needs no internet; a bought license for such a server is renewed with a code (see Renew).

**Is data deleted when the license ends?** No. Everything continues with a new license.

**"This license is for another server."** Copy the ID from this server's license page and send it to your vendor.

**"The server's clock was set back."** Correct the server's date and time.

---
FUBS Meet 5.3.6
