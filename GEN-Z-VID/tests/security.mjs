import {PGlite} from '@electric-sql/pglite';import fs from 'node:fs';import assert from 'node:assert/strict';
const db=new PGlite();await db.exec(`create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz);create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;grant usage on schema auth to anon,authenticated;grant execute on function auth.uid(),auth.jwt() to anon,authenticated;`);
let sql=fs.readFileSync(new URL('../backend/schema.sql',import.meta.url),'utf8');sql=sql.slice(0,sql.indexOf("do $$ begin if not exists(select 1 from pg_publication_tables"));
try{await db.exec(sql)}catch(e){console.error('SQL error:',e.message,'at',e.position,sql.slice(Number(e.position)-120,Number(e.position)+120));process.exit(1)}
console.log('PASS full schema compiles in PostgreSQL (PGlite); realtime publication excluded from local runtime');
const owner='11111111-1111-4111-8111-111111111111',other='22222222-2222-4222-8222-222222222222';
async function as(uid,fn){await db.exec('reset role');await db.query("select set_config('request.jwt.claim.sub',$1,false)",[uid||'']);await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify(uid?{sub:uid,email:uid===owner?'owner@example.com':'other@example.com',app_metadata:{provider:'google'}}:{})]);await db.exec('set role '+(uid?'authenticated':'anon'));try{return await fn()}finally{await db.exec('reset role')}}
async function commit(ops){return db.query('select public.gen_commit($1::jsonb)',[JSON.stringify(ops)])}
const set=(path,data)=>({path,op:'set',data}),ts={__op:'serverTimestamp'};
const channel={name:'Owner channel',handle:'owner',owner_uid:owner,visibility:'public',editors:[]};
await as(owner,()=>commit([set('channels/c1',channel),set('handles/owner',{channel_id:'c1',owner_uid:owner})]));
assert.equal((await as(null,()=>db.query("select public.gen_get('channels/c1') as v"))).rows[0].v.data.name,'Owner channel');
let denied=false;try{await as(other,()=>commit([set('channels/c1',{...channel,name:'Hijacked'})]))}catch(e){denied=e.code==='42501'}assert(denied);
await as(owner,()=>commit([set('users/'+owner,{active_channel:'c1'})]));
const video={title:'Sample',description:'Actor name',channel_id:'c1',channel_name:'Owner channel',owner_uid:owner,kind:'video',visibility:'public',publish_at:0,expires:0,poll:[],media_url:'https://youtu.be/abcdefghijk',poll_closed:false};
await as(owner,()=>commit([set('content/v1',video),set('catalog/v1',{channel_id:'c1',kind:'video',listed_at:0,search_terms:[]}),set('channels/c1/feed/v1',{channel_id:'c1',kind:'video',created:0})]));
assert((await as(null,()=>db.query("select public.gen_get('content/v1') as v"))).rows[0].v.data);
await as(owner,()=>commit([set('content/private',{...video,visibility:'only_you',media_url:''})]));assert.equal((await as(other,()=>db.query("select public.gen_get('content/private') as v"))).rows[0].v,null);
assert.equal((await as(other,()=>db.query("select count(*)::int as n from public.gen_documents where path='content/private'"))).rows[0].n,0);
denied=false;try{await as(other,()=>db.query("update public.gen_documents set data='{}' where path='channels/c1'"))}catch{denied=true}assert(denied);
await as(other,()=>commit([set('channels/c2',{...channel,name:'Second',handle:'second',owner_uid:other}),set('handles/second',{channel_id:'c2',owner_uid:other})]));
await as(other,()=>commit([set('users/'+other,{active_channel:'c2'})]));
await as(owner,()=>commit([set('links/c1__c2',{follower:'c1',target:'c2',mode:'all'})]));
denied=false;try{await as(owner,()=>commit([set('chats/c1__c2',{participants:['c1','c2'],created_at:ts})]))}catch{denied=true}assert(denied,'non-mutual direct chat must fail');
await as(other,()=>commit([set('links/c2__c1',{follower:'c2',target:'c1',mode:'all'})]));await as(owner,()=>commit([set('chats/c1__c2',{participants:['c1','c2'],created_at:ts})]));await as(owner,()=>commit([set('chats/c1__c2/messages/m1',{sender:'c1',text:'hello',kind:'text',created_at:ts})]));
assert((await as(other,()=>db.query("select public.gen_get('chats/c1__c2/messages/m1') as v"))).rows[0].v);
denied=false;try{await as(other,()=>commit([set('verification_badges/c2',{enabled:true,channel_id:'c2',owner_uid:other,updated_at:ts})]))}catch{denied=true}assert(denied);
const result=await as(null,()=>db.query("select public.gen_query('catalog',$1::jsonb) as v",[JSON.stringify([{kind:'order',field:'listed_at',direction:'desc'},{kind:'limit',value:10}])]));assert.equal(result.rows[0].v.length,1);

// Rejected batches must not leave even their otherwise valid writes behind.
denied=false;try{await as(owner,()=>commit([set('users/'+owner+'/library/should-rollback',{history:true}),set('channels/c2',{...channel,name:'stolen',owner_uid:owner})]))}catch{denied=true}assert(denied);
assert.equal((await db.query("select count(*)::int as n from public.gen_documents where path=$1",['users/'+owner+'/library/should-rollback'])).rows[0].n,0);
// Spoofed email/profile metadata cannot make a user an administrator.
await db.exec("insert into auth.users values ('"+other+"','other@example.com',now())");
await as(other,async()=>{await db.query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:other,email:'mirpurentertainmentnetwork@gmail.com',user_metadata:{provider:'google',role:'admin'},app_metadata:{provider:'email'}})]);let ok=false;try{await commit([set('verification_badges/c2',{enabled:true,channel_id:'c2',owner_uid:other,updated_at:ts})])}catch{ok=true}assert(ok)});
// Cursor pagination and full counts use database ACLs, not client filtering.
for(let i=0;i<205;i++)await db.query("insert into public.gen_documents(path,collection_path,document_id,data) values($1,'links',$2,$3::jsonb)",['links/test'+String(i).padStart(3,'0'),'test'+String(i).padStart(3,'0'),JSON.stringify({follower:'c1',target:'c2',mode:'all'})]);
assert.equal(Number((await as(null,()=>db.query("select public.gen_count('links') as n"))).rows[0].n),207);
const first=(await as(null,()=>db.query("select public.gen_query('links',$1::jsonb) as v",[JSON.stringify([{kind:'limit',value:10}])]))).rows[0].v;
const next=(await as(null,()=>db.query("select public.gen_query('links',$1::jsonb) as v",[JSON.stringify([{kind:'limit',value:10},{kind:'after',values:[{id:first.at(-1).path.split('/').at(-1),data:first.at(-1).data}]}])]))).rows[0].v;
assert(!first.some(x=>next.some(y=>x.path===y.path)));
denied=false;try{await as(owner,()=>db.query("select public.gen_commit($1::jsonb,$2::jsonb)",[JSON.stringify([set('users/'+owner+'/library/stale',{history:true})]),JSON.stringify([{path:'channels/c1',revision:'00000000-0000-4000-8000-000000000000'}])]))}catch(e){denied=e.code==='40001'}assert(denied);
console.log('PASS negative checks: batch rollback, forged metadata rejected, count >200, disjoint cursor pages, stale transaction rejection');
console.log('PASS PostgreSQL policies: atomic channel+handle, no owner hijack, private content hidden through RPC and direct RLS, no direct writes, mutual-only chat, no self verification, catalog query');
await db.close();
