# Where a report goes

When someone presses **Did we get this wrong? Tell us** and then **Send**, the app sends the report to this small program. It runs on Cloudflare Workers and passes the report on to a private Discord channel, where xadedd reads it.

It exists so that the address of that channel is not inside the app, where anyone could take it and misuse it.

## What is in a report

- The file's name, size and fingerprint (SHA-256)
- What the app found, and why. This can include the folder the file was in
- Who signed the file, if anyone did, and the version of the app
- The note you typed, if you typed one

**Never the file itself.** You see the whole report before it is sent, and your Windows user name is taken out of it.

## What happens to it

- This program does not save reports. It only passes them on.
- It keeps the sender's internet address in memory for a short time, to stop someone from sending too many. The address is not passed on.
- Offline mode in the app turns reports off.

All of the code is in [worker.js](worker.js).
