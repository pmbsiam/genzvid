// Build substitutes the release digest. Only this explicit public offline shell is cached.
const CACHE='genzvid-public-shell-__RELEASE__';
const SHELL=['/offline.html','/offline.css','/icons/icon-192.png','/icons/icon-512.png','/icons/maskable-192.png','/icons/maskable-512.png','/icons/apple-touch-icon.png'];
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(cache=>cache.addAll(SHELL))));
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(key=>key.startsWith('genzvid-public-shell-')&&key!==CACHE).map(key=>caches.delete(key))))));
self.addEventListener('fetch',event=>{
 const request=event.request,url=new URL(request.url);
 if(request.method!=='GET'||url.origin!==self.location.origin||request.headers.has('Authorization'))return;
 // No index/app HTML, API, auth callback, media, private data or cross-origin caches.
 if(request.mode==='navigate'){
  event.respondWith(fetch(request).catch(()=>caches.open(CACHE).then(cache=>cache.match('/offline.html'))));return;
 }
 if(!SHELL.includes(url.pathname)||url.search)return;
 event.respondWith(fetch(request).catch(()=>caches.open(CACHE).then(cache=>cache.match(url.pathname))));
});
