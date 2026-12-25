// Xaded Unmask report relay, for Cloudflare Workers.
// The app sends a report here. This passes it on to a private Discord channel.
// The address of that channel is a secret called DISCORD_WEBHOOK. It is never in the app or in this repo.

const START = 'Xaded Unmask: this result looks wrong';
const recent = new Map(); // address -> times it sent something, only kept in memory

export default {
  async fetch(request, env) {
    if (request.method !== 'POST') return new Response('Xaded Unmask report relay is running.', { status: 200 });
    if (Number(request.headers.get('content-length') || 0) > 8000) return new Response('Too long', { status: 413 });

    // at most 3 reports in 10 minutes from one address
    const who = request.headers.get('cf-connecting-ip') || 'unknown', now = Date.now();
    const times = (recent.get(who) || []).filter(t => now - t < 600000);
    if (times.length >= 3) return new Response('Slow down', { status: 429 });

    let report = '';
    try { report = (await request.json()).report; } catch { return new Response('Not a report', { status: 400 }); }
    if (typeof report !== 'string' || report.length > 6000 || !report.startsWith(START)) return new Response('Not a report', { status: 400 });
    times.push(now); if (recent.size > 5000) recent.clear(); recent.set(who, times);

    // plain text only: no pings, no links that turn into previews
    const text = report.slice(START.length).trim().replace(/`/g, "'").slice(0, 3900);
    const sent = await fetch(env.DISCORD_WEBHOOK, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        username: 'Xaded Unmask',
        allowed_mentions: { parse: [] },
        embeds: [{ title: 'Someone says we got it wrong', description: '```\n' + text + '\n```', color: 0xe6467d, timestamp: new Date(now).toISOString() }],
      }),
    });
    if (sent.ok) return new Response('Thank you', { status: 200 });
    return new Response('Try again later', { status: sent.status === 429 ? 429 : 502 });
  },
};
