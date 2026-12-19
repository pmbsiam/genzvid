from pathlib import Path
import re,json
root=Path(__file__).resolve().parents[1];src=root/'reference/server';out=root/'backend/media';out.mkdir(exist_ok=True)
for f in ['zego-call-worker.mjs','zego-media-worker.mjs','zego-social-worker.mjs','zego-status-worker.mjs']:
 s=(src/f).read_text()
 if f=='zego-call-worker.mjs':
  old="await fetch('https://identitytoolkit.googleapis.com/v1/accounts:lookup?key='+encodeURIComponent(env.FIREBASE_API_KEY),{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({idToken:token})})"
  assert old in s;s=s.replace(old,'await lookupIdentity(token,env)')
  a=s.index("  const base='https://firestore.googleapis.com/");b=s.index("\n  const call=",a)
  s=s[:a]+"  const read=async path=>asFirestore(await readDoc(path,bearer,env));"+s[b:]
 elif f=='zego-media-worker.mjs':
  old="await fetch('https://identitytoolkit.googleapis.com/v1/accounts:lookup?key='+encodeURIComponent(env.FIREBASE_API_KEY),{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({idToken:bearer.slice(7)})})"
  assert old in s;s=s.replace(old,'await lookupIdentity(bearer.slice(7),env)')
  a=s.index('  const read=async p=>');b=s.index('\n  const channelId=',a)
  s=s[:a]+'  const read=p=>readDoc(p,bearer,env);'+s[b:]
  s="import {importedReceipt} from './imported-receipts.mjs';\n"+s
  s=s.replace("a.owner_uid!==uid||a.channel!==channelId||!same(a.proof,await mediaProof(a,env.MEDIA_RECEIPT_KEY))", "(a.owner_uid!==uid&&!await importedReceipt(a,proofData))||a.channel!==channelId||(!same(a.proof,await mediaProof(a,env.MEDIA_RECEIPT_KEY))&&!await importedReceipt(a,proofData))")
  s=s.replace("!asset||asset.owner_uid!==uid||asset.channel!==channelId", "!asset||(asset.owner_uid!==uid&&!await importedReceipt(asset,proofData))||asset.channel!==channelId")
  s=s.replace("!same(asset.proof,await mediaProof(asset,env.MEDIA_RECEIPT_KEY))", "(!same(asset.proof,await mediaProof(asset,env.MEDIA_RECEIPT_KEY))&&!await importedReceipt(asset,proofData))")
 elif f=='zego-social-worker.mjs':
  a=s.index('const read=async(collection,key)=>');b=s.index(';let v;',a)
  s=s[:a]+"const read=(collection,key)=>readDoc(collection+'/'+key,'',env)"+s[b:]
 s="import {lookupIdentity,readDoc,asFirestore} from './auth-bridge.mjs';\n"+s
 s=s.replace('ZEN G VID','GEN Z VID').replace('https://gen-z-vid.web.app','https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site')
 assert 'identitytoolkit.googleapis.com' not in s and 'firestore.googleapis.com' not in s
 (out/f).write_text(s)
(out/'auth-bridge.mjs').write_text((root/'backend/auth-bridge.mjs').read_text())
config=json.loads((src/'zego-call-worker.json').read_text())['vars'];public={k:config[k] for k in ['ZEGO_APP_ID','ZEGO_PRIVILEGES_READY','CLOUDINARY_CLOUD_NAME','CLOUDINARY_API_KEY'] if k in config}
public.update(ALLOWED_ORIGINS='https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site',ZEN_SITE_ORIGIN='https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site')
entry="""import worker from './zego-status-worker.mjs';
const configured=CONFIG;
Deno.serve(async request=>{
 const env={...Deno.env.toObject(),...configured};
 // New deployment gets its own domain-separated receipt key; old Firebase media stays isolated.
 if(env.CLOUDINARY_API_SECRET){const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode('gen-z-vid-supabase-media-v1:'+env.CLOUDINARY_API_SECRET));env.MEDIA_RECEIPT_KEY=Array.from(new Uint8Array(bytes),b=>b.toString(16).padStart(2,'0')).join('')}
 const url=new URL(request.url);url.pathname=url.pathname.replace(/^\\/(?:functions\\/v1\\/)?gen-media(?=\\/|$)/,'')||'/';
 return worker.fetch(new Request(url,request),env,{});
});
""".replace('CONFIG',json.dumps(public))
(out/'index.ts').write_text(entry)
print('Independent Supabase media/call backend prepared; no Firebase auth or Firestore network calls remain.')
