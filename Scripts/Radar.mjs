// Keep Wrangler credentials inside this short-lived process. Only percentages go to the app.
import { execFileSync } from 'node:child_process';

const [wrangler, asn] = process.argv.slice(2);
if (!/^[1-9][0-9]{0,9}$/.test(asn) || Number(asn) > 4294967295) process.exit(1);

try {
    const { token } = JSON.parse(execFileSync(process.execPath, [wrangler, 'auth', 'token', '--json'], {
        encoding: 'utf8', timeout: 10000, stdio: ['ignore', 'pipe', 'ignore'],
        env: { ...process.env, WRANGLER_SEND_METRICS: 'false', CI: 'true' }
    }));
    if (!token) process.exit(1);
    const url = new URL('https://api.cloudflare.com/client/v4/radar/http/summary/BOT_CLASS');
    url.searchParams.set('asn', asn);
    url.searchParams.set('dateRange', '7d');
    const response = await fetch(url, {
        headers: { Authorization: 'Bearer ' + token },
        signal: AbortSignal.timeout(6000), redirect: 'error'
    });
    if (!response.ok) process.exit(1);
    const { result, success } = await response.json();
    const { human, bot } = result.summary_0;
    if (!success || ![human, bot].every(value => /^\d+(\.\d+)?$/.test(String(value)))) process.exit(1);
    console.log(JSON.stringify({ human: Number(human), bot: Number(bot) }));
} catch {
    process.exit(1);
}
