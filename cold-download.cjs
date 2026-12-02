'use strict';
const http = require('node:http');
const fs = require('node:fs');
const fsp = require('node:fs/promises');
const path = require('node:path');
const {pipeline} = require('node:stream');
const NAME = 'friendly-git-2026-12-01.tar.gz.age';
const HASH = 'aa83c12fdf4d5fa259d8bfc858b71c7d91360ea68325d102a30ce21212b1b807';
const MARKER = '<meta name="friendly-cold-download-owner" content="authorized-owner-v1">';
const HOST = 'friendly-git-production.up.railway.app';
const ROOT = '/cold-storage';
const HOP = ['connection','proxy-connection','keep-alive','transfer-encoding','upgrade','te','trailer','proxy-authenticate','proxy-authorization'];
function stripHop(headers) {
  const out = {...headers};
  for (const key of String(out.connection || '').split(',').map(s=>s.trim().toLowerCase()).filter(Boolean)) delete out[key];
  for (const key of HOP) delete out[key];
  return out;
}
function secure(res) {
  res.setHeader('Cache-Control','private, no-store, max-age=0');
  res.setHeader('X-Content-Type-Options','nosniff');
  res.setHeader('Referrer-Policy','no-referrer');
  res.setHeader('X-Frame-Options','DENY');
  res.setHeader('Content-Security-Policy',"default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'");
}
function respond(req,res,status,body,type='text/plain; charset=utf-8') {
  secure(res);res.statusCode=status;res.setHeader('Content-Type',type);
  res.setHeader('Content-Length',Buffer.byteLength(body));
  res.end(req.method==='HEAD' ? undefined : body);
}
function page(meta) {
  const size = (meta.bytes/1e9).toFixed(2);
  return '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Cold storage · Friendly Git</title><style>body{margin:0;background:#f6f8fa;color:#1f2328;font:16px system-ui,sans-serif}main{max-width:720px;margin:48px auto;padding:24px}section{background:white;border:1px solid #d0d7de;border-radius:12px;padding:32px}h1{font-size:30px;margin:12px 0}p{line-height:1.55;color:#57606a}.ready{color:#1a7f37;font-weight:650}.download{display:block;background:#1f883d;color:white;text-align:center;padding:17px 20px;border-radius:8px;font-weight:650;text-decoration:none;margin:24px 0 12px}.secondary{color:#0969da}.small{font-size:14px;overflow-wrap:anywhere}code{overflow-wrap:anywhere}a{color:#0969da}hr{border:0;border-top:1px solid #d8dee4;margin:24px 0}</style></head><body><main><a href="/">← Friendly Git dashboard</a><section><div class="ready">Encrypted archive verified</div><h1>Download your full backup</h1><p>86 imported GitHub repositories, plus the Friendly Git data captured in this snapshot. '+size+' GB · December 1, 2026.</p><a class="download" href="/cold-storage/download">Download encrypted backup ('+size+' GB)</a><a class="secondary" href="/cold-storage/checksum">Download SHA-256 checksum</a><p>Select your external hard drive as the save location, or move the downloaded file there. Keep your recovery key on a separate secure device. No terminal or Railway sign-in is required.</p><hr><strong>Backup file</strong><p class="small"><code>'+NAME+'</code></p><strong>SHA-256</strong><p class="small"><code>'+meta.sha256+'</code></p><p class="small">This archive has passed server-side checksum verification. Download and restore verification remain your responsibility. Your original GitHub and Friendly Git repositories will not be changed.</p></section></main></body></html>';
}
function ownerSession(req,port,host) {
  if (!req.headers.cookie) return Promise.resolve(false);
  return new Promise(resolve=>{
    let done=false; const finish=v=>{if(!done){done=true;resolve(v)}};
    // The native Gitea admin page authenticates its session cookie. No client-supplied
    // authorization, forwarded user, Sudo, query parameters, or redirect is trusted.
    const q=http.request({hostname:'127.0.0.1',port,path:'/-/admin',method:'GET',headers:{host,cookie:req.headers.cookie,'x-forwarded-proto':'https','accept':'text/html','accept-encoding':'identity','cache-control':'no-cache'}}, a=>{
      if(a.statusCode!==200||!String(a.headers['content-type']||'').includes('text/html')) {a.resume();finish(false);return;}
      let body='',size=0;
      a.setEncoding('utf8');a.on('data',chunk=>{
        size+=Buffer.byteLength(chunk);
        if(size>2*1024*1024){a.destroy();finish(false);return;}
        body+=chunk;
      });
      a.on('end',()=>{
        const end=body.indexOf('</head>');
        finish(end>0 && body.slice(0,end).includes(MARKER));
      });
      a.on('error',()=>finish(false));
      a.on('aborted',()=>finish(false));
    });
    q.setTimeout(10000,()=>{q.destroy();finish(false)});
    q.on('error',()=>finish(false));q.end();
  });
}
function parseRange(header,size) {
  if(!header) return {start:0,end:size-1,status:200};
  const m=/^bytes=(\d*)-(\d*)$/.exec(header);
  if(!m||(!m[1]&&!m[2]))return null;
  let start,end;
  if(!m[1]){const n=Number(m[2]);if(!Number.isSafeInteger(n)||n<1)return null;start=Math.max(0,size-n);end=size-1;}
  else{start=Number(m[1]);end=m[2]?Math.min(Number(m[2]),size-1):size-1;}
  if(!Number.isSafeInteger(start)||!Number.isSafeInteger(end)||start<0||start>=size||end<start)return null;
  return {start,end,status:206};
}
function createServer({port=3000,host=HOST,archiveDir='/data/cold-archives',receiptPath='/data/gitea/public/assets/github-snapshot-cold-status.json',expectedHash=HASH}={}) {
  const archive=path.join(archiveDir,NAME);
  async function metadata() {
    const receipt=JSON.parse(await fsp.readFile(receiptPath,'utf8'));
    const digest=(await fsp.readFile(archive+'.sha256','utf8')).trim().split(/\s+/)[0];
    const st=await fsp.lstat(archive);
    if(!st.isFile()||st.isSymbolicLink()||!st.size||receipt.stage!=='ciphertext_verified'||receipt.repositories!==86||receipt.archive!==NAME||receipt.sha256!==expectedHash||digest!==expectedHash||receipt.checksum_matches!==true||receipt.bytes!==st.size) throw Error('archive not verified');
    await fsp.access(archive,fs.constants.R_OK);
    return {bytes:st.size,sha256:digest,mtime:st.mtime,etag:'"sha256-'+digest+'"'};
  }
  function proxy(req,res) {
    const up=http.request({hostname:'127.0.0.1',port,path:req.url,method:req.method,headers:stripHop(req.headers)}, upstream=>{
      res.writeHead(upstream.statusCode,stripHop(upstream.headers));
      pipeline(upstream,res,()=>{});
    });
    up.on('error',()=>{if(!res.headersSent)respond(req,res,502,'Friendly Git is temporarily unavailable.');else res.destroy();});
    req.on('aborted',()=>up.destroy());
    res.on('close',()=>{if(!res.writableFinished)up.destroy()});
    req.pipe(up);
  }
  const server=http.createServer({requestTimeout:0,headersTimeout:60000},async(req,res)=>{
    if(!req.url||!req.url.startsWith('/')||req.url.startsWith('//'))return respond(req,res,400,'Invalid request.');
    const raw=req.url.split('?')[0];
    if(raw==='/cold-storage' || raw==='/cold-storage/' || raw.startsWith('/cold-storage/')) {
      if(!['GET','HEAD'].includes(req.method)){res.setHeader('Allow','GET, HEAD');return respond(req,res,405,'Method not allowed.');}
      if(![ROOT,ROOT+'/',ROOT+'/download',ROOT+'/checksum'].includes(raw))return respond(req,res,404,'Not found.');
      if(!req.headers.cookie){secure(res);res.statusCode=303;res.setHeader('Location','/user/login?redirect_to=%2Fcold-storage');res.end();return;}
      if(!await ownerSession(req,port,host))return respond(req,res,403,'Sign in as the Friendly Git owner (customerservice-prog), then open Cold storage again.');
      let meta;
      try{meta=await metadata()}catch{return respond(req,res,503,'The verified encrypted archive is unavailable. The original repositories have not been changed.')}
      if(raw===ROOT||raw===ROOT+'/')return respond(req,res,200,page(meta),'text/html; charset=utf-8');
      if(raw===ROOT+'/checksum'){res.setHeader('Content-Disposition','attachment; filename="'+NAME+'.sha256"');return respond(req,res,200,meta.sha256+'  '+NAME+'\n');}
      const ifRange=req.headers['if-range'];
      const rangeHeader=ifRange && ifRange!==meta.etag && ifRange!==meta.mtime.toUTCString()?undefined:req.headers.range;
      const range=parseRange(rangeHeader,meta.bytes);
      secure(res);res.setHeader('Accept-Ranges','bytes');res.setHeader('ETag',meta.etag);res.setHeader('Last-Modified',meta.mtime.toUTCString());
      if(!range){res.setHeader('Content-Range','bytes */'+meta.bytes);return respond(req,res,416,'Requested range is not available.');}
      let fd;
      try{fd=await fsp.open(archive,fs.constants.O_RDONLY|fs.constants.O_NOFOLLOW);
        const st=await fd.stat();if(!st.isFile()||st.size!==meta.bytes)throw Error('archive changed');
      }catch{if(fd)await fd.close().catch(()=>{});return respond(req,res,503,'Archive temporarily unavailable.');}
      res.statusCode=range.status;res.setHeader('Content-Type','application/octet-stream');
      res.setHeader('Content-Disposition','attachment; filename="'+NAME+'"');
      res.setHeader('Content-Length',range.end-range.start+1);
      if(range.status===206)res.setHeader('Content-Range','bytes '+range.start+'-'+range.end+'/'+meta.bytes);
      if(req.method==='HEAD'){await fd.close();return res.end();}
      const stream=fd.createReadStream({start:range.start,end:range.end,autoClose:true});
      res.on('close',()=>stream.destroy());pipeline(stream,res,()=>{});return;
    }
    // Safe aggregate probe: never reads or sends archive bytes or authentication material.
    if(raw==='/friendly-cold-download-health.json') {
      try{const m=await metadata();return respond(req,res,200,JSON.stringify({stage:'download_route_ready',archive:NAME,bytes:m.bytes,sha256:m.sha256,authentication:'native_owner_session',range_supported:true}),'application/json');}
      catch{return respond(req,res,503,JSON.stringify({stage:'archive_unavailable'}),'application/json');}
    }
    proxy(req,res);
  });
  server.keepAliveTimeout=65000;
  // Preserve native upgraded connections without permitting a download-route upgrade.
  server.on('upgrade',(req,socket,head)=>{
    if(!req.url||!req.url.startsWith('/')||req.url.startsWith('//')||req.url.split('?')[0].startsWith(ROOT)){socket.destroy();return;}
    const headers=stripHop(req.headers);headers.connection='Upgrade';headers.upgrade=req.headers.upgrade;
    const up=http.request({hostname:'127.0.0.1',port,path:req.url,method:req.method,headers});
    up.on('upgrade',(incoming,remote,first)=>{
      let response='HTTP/1.1 '+incoming.statusCode+' '+incoming.statusMessage+'\r\n';
      for(let i=0;i<incoming.rawHeaders.length;i+=2)response+=incoming.rawHeaders[i]+': '+incoming.rawHeaders[i+1]+'\r\n';
      socket.write(response+'\r\n');if(first.length)socket.write(first);if(head.length)remote.write(head);
      socket.on('error',()=>remote.destroy());remote.on('error',()=>socket.destroy());remote.pipe(socket);socket.pipe(remote);
    });
    up.on('response',a=>{a.resume();socket.destroy();});up.on('error',()=>socket.destroy());up.end();
  });
  return server;
}
if(require.main===module)createServer().listen(3001,'0.0.0.0',()=>console.log('Friendly Git protected download gateway listening on port 3001'));
module.exports={createServer,parseRange,NAME,MARKER};
