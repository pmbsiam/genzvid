// Do not interrupt a playing video, call or unsaved form when a new worker arrives.
if ('serviceWorker' in navigator && window.isSecureContext) {
  window.addEventListener('load',()=>navigator.serviceWorker.register('/sw.js',{scope:'/',updateViaCache:'none'}).catch(()=>{}));
}
