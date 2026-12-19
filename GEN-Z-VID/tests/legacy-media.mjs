import assert from 'node:assert/strict';import fs from 'node:fs';
import worker from '../backend/media/zego-media-worker.mjs';
const source=process.env.GEN_LEGACY_ASSETS;if(!source)throw Error('GEN_LEGACY_ASSETS fixture path required');
const assets=JSON.parse(fs.readFileSync(source,'utf8'));const uid='11111111-1111-4111-8111-111111111111';
const origin='https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site';
const env={SUPABASE_URL:'https://test.supabase.co',SUPABASE_ANON_KEY:'public-test',ALLOWED_ORIGINS:origin,CLOUDINARY_CLOUD_NAME:'test',CLOUDINARY_API_KEY:'public-test',CLOUDINARY_API_SECRET:'new-secret',MEDIA_RECEIPT_KEY:'new-receipt-key'};
let asset,owner=uid,downloads=0;
globalThis.fetch=async(url,options={})=>{
 if(String(url).endsWith('/auth/v1/user'))return options.headers.Authorization==='Bearer valid-token'?Response.json({id:uid}):Response.json({}, {status:401});
 if(String(url).endsWith('/rpc/gen_get')){const p=JSON.parse(options.body).document_path;return Response.json({data:p.startsWith('channels/')?{owner_uid:owner,editors:[]}:{chat_wallpapers:{test:asset}}})}
 if(String(url).startsWith('https://res.cloudinary.com/')){downloads++;return new Response('fixture-image',{headers:{'Content-Type':'image/webp'}})}
 throw Error('Unexpected network request');
};
const req=(channel,token='valid-token')=>new Request('https://test.example/cloud-media',{method:'POST',headers:{Origin:origin,Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify({channelId:channel,kind:'preference',slot:'chat_wallpaper',chatId:'test'})});
for(const original of assets){
 asset=original;owner=uid;assert.equal((await worker.fetch(req(original.channel),env)).status,200);
 for(const change of [{proof:'0'.repeat(64)},{bytes:original.bytes+1},{public_id:original.public_id+'-forged'},{channel:'other-channel'}]){
  asset={...original,...change};assert.equal((await worker.fetch(req(original.channel),env)).status,403);
 }
 asset=original;owner='other';assert.equal((await worker.fetch(req(original.channel),env)).status,403);
 owner=uid;assert.equal((await worker.fetch(req(original.channel,'invalid'),env)).status,401);
}
assert.equal(downloads,assets.length);console.log('PASS imported private media: exact receipt allowed for current channel owner, modified receipts/paths/bytes, other owner and invalid session rejected');
