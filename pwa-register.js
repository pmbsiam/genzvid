"serviceWorker"in navigator&&window.isSecureContext&&window.addEventListener("load",()=>navigator.serviceWorker.register("/sw.js",{scope:"/",updateViaCache:"none",type:"module"}).catch(()=>{}));
