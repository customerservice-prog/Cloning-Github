'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const http=require('node:http');
const fs=require('node:fs/promises');
const os=require('node:os');
const path=require('node:path');
const crypto=require('node:crypto');
const {createServer,NAME,MARKER,parseRange}=require('./cold-download.cjs');
const listen=server=>new Promise(resolve=>server.listen(0,'127.0.0.1',()=>resolve(server.address().port)));
const close=server=>new Promise(resolve=>{server.closeAllConnections();server.close(resolve)});
test('strict single-byte ranges',()=>{
 assert.deepEqual(parseRange('bytes=2-4',10),{start:2,end:4,status:206});
 assert.deepEqual(parseRange('bytes=-3',10),{start:7,end:9,status:206});
 assert.deepEqual(parseRange('bytes=8-',10),{start:8,end:9,status:206});
 for(const x of ['bytes=10-','bytes=5-2','bytes=0-1,3-4','bytes=-0','other=1-2','bytes=9007199254740999-'])assert.equal(parseRange(x,10),null);
});
test('native owner authorization, protected archive, resume, checksum and proxy',async()=>{
 const dir=await fs.mkdtemp(path.join(os.tmpdir(),'friendly-cold-test-'));
 const content=Buffer.from('test encrypted archive content');
 const digest=crypto.createHash('sha256').update(content).digest('hex');
 const receipt=path.join(dir,'receipt.json');
 await fs.writeFile(path.join(dir,NAME),content);
 await fs.writeFile(path.join(dir,NAME+'.sha256'),digest+'  '+NAME+'\n');
 await fs.writeFile(receipt,JSON.stringify({stage:'ciphertext_verified',repositories:86,archive:NAME,sha256:digest,bytes:content.length,checksum_matches:true}));
 const upstream=http.createServer((req,res)=>{
  if(req.url==='/-/admin'){if(req.headers.cookie==='session=owner'){res.setHeader('Content-Type','text/html');res.end('<html><head>'+MARKER+'</head><body>Owner</body></html>');}
   else if(req.headers.cookie==='session=other-admin'){res.setHeader('Content-Type','text/html');res.end('<html><head></head><body>Other admin</body></html>');}
   else{res.statusCode=302;res.setHeader('Location','/user/login');res.end();}return;}
  res.setHeader('Content-Type','text/plain');res.setHeader('Set-Cookie',['a=b; HttpOnly','c=d; Secure']);res.end(req.url);
 });
 const upPort=await listen(upstream);
 const gateway=createServer({port:upPort,host:'localhost',archiveDir:dir,receiptPath:receipt,expectedHash:digest});
 const gwPort=await listen(gateway);const origin='http://127.0.0.1:'+gwPort;
 const owner={cookie:'session=owner'};
 try{
  for(const route of ['/cold-storage','/cold-storage/download','/cold-storage/checksum']){
   const guest=await fetch(origin+route,{redirect:'manual',headers:{range:'bytes=0-0'}});
   assert.equal(guest.status,303);assert.equal(guest.headers.get('content-disposition'),null);
   const other=await fetch(origin+route,{headers:{cookie:'session=other-admin'}});assert.equal(other.status,403);
  }
  const forged=await fetch(origin+'/cold-storage/download',{redirect:'manual',headers:{authorization:'token fake','x-forwarded-user':'customerservice-prog',sudo:'customerservice-prog'}});assert.equal(forged.status,303);
  const landing=await fetch(origin+'/cold-storage',{headers:owner});assert.equal(landing.status,200);assert.match(await landing.text(),/Download encrypted backup/);
  const full=await fetch(origin+'/cold-storage/download',{headers:owner});assert.equal(full.status,200);assert.equal(full.headers.get('cache-control'),'private, no-store, max-age=0');assert.deepEqual(Buffer.from(await full.arrayBuffer()),content);
  const range=await fetch(origin+'/cold-storage/download',{headers:{...owner,range:'bytes=2-5'}});assert.equal(range.status,206);assert.equal(range.headers.get('content-range'),'bytes 2-5/'+content.length);assert.deepEqual(Buffer.from(await range.arrayBuffer()),content.subarray(2,6));
  const head=await fetch(origin+'/cold-storage/download',{method:'HEAD',headers:owner});assert.equal(head.status,200);assert.equal(Number(head.headers.get('content-length')),content.length);
  const checksum=await fetch(origin+'/cold-storage/checksum',{headers:owner});assert.equal(await checksum.text(),digest+'  '+NAME+'\n');
  const invalid=await fetch(origin+'/cold-storage/download',{headers:{...owner,range:'bytes=999-'}});assert.equal(invalid.status,416);
  const probe=await fetch(origin+'/friendly-cold-download-health.json');assert.equal((await probe.json()).stage,'download_route_ready');
  const proxied=await fetch(origin+'/api/healthz?test=1');assert.equal(await proxied.text(),'/api/healthz?test=1');assert.equal(proxied.headers.getSetCookie().length,2);
  await fs.appendFile(path.join(dir,NAME),'tampered');
  const unavailable=await fetch(origin+'/cold-storage/download',{headers:owner});assert.equal(unavailable.status,503);
 }finally{await close(gateway);await close(upstream);await fs.rm(dir,{recursive:true,force:true});}
});
