# Get reports in your own Discord channel

The app's code is public, so a Discord webhook inside it could be taken by anyone and used to spam your channel or delete the webhook. This small relay keeps it secret. It is free and takes about 5 minutes.

## 1. Make the webhook

1. In your Discord server, make a private channel, like `#wrong-results`.
2. Open **Server Settings > Integrations > Webhooks** and create one for that channel.
3. Press **Copy Webhook URL**. Do not post it anywhere.

## 2. Make the relay

1. Make a free account at [dash.cloudflare.com](https://dash.cloudflare.com) and open **Workers & Pages**.
2. Choose **Create application**, create a Worker (the Hello World one is fine), name it `xaded-reports` and press **Deploy**.
3. Open the Worker's code editor, delete what is there, paste everything from `worker.js`, then press **Deploy**.
4. Go to the Worker's **Settings > Variables and Secrets > Add**. Pick the type **Secret**, name it `DISCORD_WEBHOOK`, paste your webhook URL and press **Deploy**.

Open the Worker's address, which ends in `.workers.dev`. It should say "Xaded Unmask report relay is running."

## 3. Tell the app

Put that address in `$reportUrl` in `src/pc_safety_check.bat`, then run `build.ps1`:

    $reportUrl = 'https://xaded-reports.YOURNAME.workers.dev'

## Good to know

- People read the whole report first, and it is only sent when they press Send.
- It holds the file's name, size and fingerprint, what the app found, and their note. Never the file itself.
- The relay does not save anything. It lets one address send 3 reports every 10 minutes.
