import worker from './zego-status-worker.mjs';
const configured={"ZEGO_APP_ID": "1252363566", "ZEGO_PRIVILEGES_READY": "true", "CLOUDINARY_CLOUD_NAME": "ve6an2aw", "CLOUDINARY_API_KEY": "196217894986179", "ALLOWED_ORIGINS": "https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site,https://genzvid.pmbsiamofficial.com", "ZEN_SITE_ORIGIN": "https://genzvid.pmbsiamofficial.com"};
Deno.serve(async request=>{
 const env={...Deno.env.toObject(),...configured};
 // New deployment gets its own domain-separated receipt key; old Firebase media stays isolated.
 if(env.CLOUDINARY_API_SECRET){const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode('gen-z-vid-supabase-media-v1:'+env.CLOUDINARY_API_SECRET));env.MEDIA_RECEIPT_KEY=Array.from(new Uint8Array(bytes),b=>b.toString(16).padStart(2,'0')).join('')}
 const url=new URL(request.url);url.pathname=url.pathname.replace(/^\/(?:functions\/v1\/)?gen-media(?=\/|$)/,'')||'/';
 return worker.fetch(new Request(url,request),env,{});
});
