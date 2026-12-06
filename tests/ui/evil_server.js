// A deliberately malicious "website" for testing the Kindle's defences. Test only.
import http from 'node:http';
import fs from 'node:fs';

const port = Number(process.argv[2]);
const reports = process.argv[3];
const manifest = {
  revision: 'evil1',
  settings: { night_mode: true, evil_setting: 1, full_refresh_count: 9999, home_dir: '/', language: 'klingon' },
  wallpaper: { mode: 'single', single: '../../../etc/passwd' },
  files: [
    { shelf: 'books', name: '../../../../tmp/kindleos_evil_probe', size: 4, url: 'http://evil.example/x' },
    { shelf: 'apps', name: 'tool.zip', size: 3 },
    { shelf: 'books', name: 'good.epub', size: 8 },
    { shelf: 'books', name: 'short.epub', size: 100 },
    { shelf: 'books', name: 'missing.epub', size: 5 },
    { shelf: 'books', name: 'huge.epub', size: 99999999999 },
    { shelf: '../etc', name: 'x', size: 1 },
    { shelf: 'books', name: 'dot/dot.epub', size: 3 },
    { shelf: 'books', name: '.hidden', size: 3 },
    'garbage',
    5,
  ],
};
http.createServer((req, res) => {
  const auth = req.headers.authorization || '';
  if (!auth.startsWith('Basic ')) { res.writeHead(401); return res.end('no'); }
  if (req.url === '/api/sync/manifest') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(manifest));
  }
  if (req.url === '/api/files/books/good.epub') { res.writeHead(200, { 'Content-Length': 8 }); return res.end('GOODBOOK'); }
  if (req.url === '/api/files/books/short.epub') { res.writeHead(200, { 'Content-Length': 10 }); return res.end('0123456789'); }
  if (req.url === '/api/sync/report' && req.method === 'POST') {
    let b = ''; req.on('data', (c) => (b += c)); req.on('end', () => { fs.writeFileSync(reports, b); res.writeHead(200); res.end('{"ok":true}'); });
    return;
  }
  res.writeHead(404); res.end('nope');
}).listen(port, '127.0.0.1');
