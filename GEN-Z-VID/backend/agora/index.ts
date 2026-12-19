import gateway from './gateway.mjs';
Deno.serve(request=>{const url=new URL(request.url);url.pathname=url.pathname.replace(/^\/(?:functions\/v1\/)?gen-agora(?=\/|$)/,'')||'/';return gateway.fetch(new Request(url,request),{...Deno.env.toObject(),ALLOWED_ORIGINS:'https://genzvid.pmbsiamofficial.com,https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site'});});
