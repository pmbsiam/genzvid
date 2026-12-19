export function applyAppLanguage(language, doc=document) {
  doc.documentElement.lang='en-US';
}
export function installAppPlatform({doc=document,win=window}={}) {
  win.localStorage.removeItem('language');applyAppLanguage('en-US',doc);
  const address=new URL(win.location.href);if(address.searchParams.has('lang')){address.searchParams.delete('lang');win.history.replaceState({},'',address.pathname+address.search+address.hash)}
  let installEvent=null;
  const buttons=()=>doc.querySelectorAll('[data-install-app]');
  const available=()=>{for(const b of buttons()){b.hidden=!installEvent;b.disabled=!installEvent;}};
  const before=e=>{e.preventDefault();installEvent=e;available();};
  const installed=()=>{installEvent=null;available();};
  win.addEventListener('beforeinstallprompt',before);win.addEventListener('appinstalled',installed);
  const click=async e=>{const b=e.target.closest?.('[data-install-app]');if(!b||!installEvent)return;
    b.disabled=true;const pending=installEvent;installEvent=null;try{await pending.prompt();await pending.userChoice;}finally{available();}};
  doc.addEventListener('click',click);
  const observer=new win.MutationObserver(records=>{for(const record of records)for(const node of record.addedNodes){if(node.nodeType!==1)continue;if(node.matches('[data-install-app]')){node.hidden=!installEvent;node.disabled=!installEvent;}else if(node.matches('#main,#modal,.panel,.you-controls'))for(const b of node.querySelectorAll('[data-install-app]')){b.hidden=!installEvent;b.disabled=!installEvent;}}});observer.observe(doc.querySelector('#main')||doc.body,{childList:true,subtree:true});available();
  return()=>{observer.disconnect();win.removeEventListener('beforeinstallprompt',before);win.removeEventListener('appinstalled',installed);doc.removeEventListener('click',click);};
}
