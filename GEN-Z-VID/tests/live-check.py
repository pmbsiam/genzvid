import json,urllib.request,urllib.error
from pathlib import Path
c=json.loads(Path('gen-z-vid-supabase/web/supabase-config.js').read_text().split('=',1)[1].rstrip(';\n'));base=c['url'];origin='https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site'
checks=[('public_query',base+'/rest/v1/rpc/gen_query',{'collection_path':'channels','constraints':[]},{'apikey':c['publishableKey']}),('anonymous_write',base+'/rest/v1/rpc/gen_commit',{'operations':[]},{'apikey':c['publishableKey']}),('call_health',base+'/functions/v1/gen-media/health',None,{'Origin':origin}),('media_health',base+'/functions/v1/gen-media/cloudinary-health',None,{'Origin':origin}),('invalid_session',base+'/functions/v1/gen-media/token',{'callId':'test','channelId':'test'},{'Origin':origin,'Authorization':'Bearer invalid-token'})]
for label,url,data,headers in checks:
 req=urllib.request.Request(url,data=json.dumps(data).encode() if data is not None else None,headers={**headers,'Content-Type':'application/json'})
 try:
  with urllib.request.urlopen(req,timeout=25) as r:status=r.status;body=r.read().decode()
 except urllib.error.HTTPError as e:status=e.code;body=e.read().decode()
 except Exception as e:print(label,type(e).__name__);continue
 try:
  d=json.loads(body)
  print(label,status,{'ready':d.get('ready'),'error':d.get('error') or d.get('message')} if isinstance(d,dict) else {'rows':len(d) if isinstance(d,list) else None})
 except:print(label,status,body[:100])
