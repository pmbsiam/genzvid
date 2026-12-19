from pathlib import Path
import re,json
root=Path(__file__).resolve().parents[1];s=Path('upload/spark-app.js').read_text();lines=s.splitlines();names=[]
for line in lines[:3]:names.extend(x.strip() for x in re.search(r'\{([^}]+)\}',line).group(1).split(','))
s="import {"+','.join(names)+"} from './supabase-adapter.js';\nimport {supabaseConfig as firebaseConfig} from './supabase-config.js';\n"+'\n'.join(lines[4:])+'\n'
s=s.replace('function settings(){','function settingsBeforeSupabase(){',1)
s+='''
// GEN_SUPABASE_SETTINGS: same app, independent database and authentication.
function settings(){clean();main.innerHTML='<h1>Settings</h1><div class="panel"><p>GEN Z VID</p><div class="you-controls"><button id="supabase-account">Your channel</button><button id="supabase-theme">Light / Dark</button><button id="supabase-language">বাংলা / English</button><button id="supabase-logout">Sign out</button></div></div>';$('#supabase-account').onclick=run(channelEntryOpen);$('#supabase-theme').onclick=()=>$('#theme').click();$('#supabase-language').onclick=()=>$('#language').click();$('#supabase-logout').onclick=run(()=>signOut(auth))}
// OAuth callback cleanup happens after adapter session recovery.
'''
(root/'web/spark-app.js').write_text(s)
h=(root/'web/index.html').read_text();h=re.sub(r'spark-app\.js(?:\?[^"\s>]*)?','spark-app.js?v=supabase-1',h);(root/'web/index.html').write_text(h)
(root/'web/sw.js').write_text("// No media, private data or API responses are cached by this worker.\n")
print('Frontend imports only Supabase data/auth adapter. Original Firebase source remains untouched.')
