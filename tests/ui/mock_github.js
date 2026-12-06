// TEST ONLY: a stand-in for api.github.com / github.com releases, so the update tests never touch the internet.
//   node mock_github.js PORT DIR LOGFILE
// DIR holds kindleos-X.Y.Z.zip / .json files (the newest json is "the latest release").
// A file DIR/_mode can switch on a problem: ratelimit | badurl | nojson | badtag
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';

const [port, dir, logfile] = [Number(process.argv[2]), process.argv[3], process.argv[4]];
const log = (line) => fs.appendFileSync(logfile, line + '\n');
const mode = () => { try { return fs.readFileSync(path.join(dir, '_mode'), 'utf8').trim(); } catch { return ''; } };
const cmp = (a, b) => { const x = a.split('.').map(Number), y = b.split('.').map(Number); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] - y[i]; return 0; };

http.createServer((req, res) => {
  const auth = req.headers.authorization ? 'yes' : 'no';
  const ua = req.headers['user-agent'] ? 'yes' : 'no';
  log(`${req.method} ${req.url} auth=${auth} ua=${ua}`);
  const m = mode();
  if (req.url === '/repos/alaaabukhamseen/kindleos/releases/latest') {
    if (ua === 'no') { res.writeHead(403); return res.end('{"message":"Request forbidden by administrative rules. Please make sure your request has a User-Agent header"}'); }
    if (m === 'ratelimit') { res.writeHead(403); return res.end('{"message":"API rate limit exceeded"}'); }
    const versions = fs.readdirSync(dir).map((f) => /^kindleos-(\d+\.\d+\.\d+)\.json$/.exec(f)?.[1]).filter(Boolean).sort(cmp);
    if (!versions.length) { res.writeHead(404); return res.end('{"message":"Not Found"}'); }
    const v = versions[versions.length - 1];
    const base = m === 'badurl' ? 'http://evil.example/dl/' : `http://127.0.0.1:${port}/dl/`;
    const assets = [];
    for (const name of [`kindleos-${v}.zip`, `kindleos-${v}.json`]) {
      if (m === 'nojson' && name.endsWith('.json')) continue;
      assets.push({ name, size: fs.statSync(path.join(dir, name)).size, browser_download_url: base + name });
    }
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify({ tag_name: m === 'badtag' ? 'latest' : `v${v}`, assets }));
  }
  const dl = /^\/dl\/([A-Za-z0-9._-]+)$/.exec(req.url);
  if (dl) { res.writeHead(302, { Location: `/blob/${dl[1]}` }); return res.end(); } // like GitHub: a redirect to another host
  const blob = /^\/blob\/([A-Za-z0-9._-]+)$/.exec(req.url);
  if (blob && fs.existsSync(path.join(dir, blob[1]))) {
    const data = fs.readFileSync(path.join(dir, blob[1]));
    res.writeHead(200, { 'Content-Length': data.length });
    return res.end(data);
  }
  res.writeHead(404); res.end('nope');
}).listen(port, '127.0.0.1');
