import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import {transform,build} from 'esbuild';
const root=path.resolve(import.meta.dirname,'..'),web=path.join(root,'web'),dist=path.join(root,'dist');
await fs.mkdir(path.join(web,'vendor'),{recursive:true});
await build({stdin:{contents:'export {createClient} from "@supabase/supabase-js";',resolveDir:root,loader:'js'},bundle:true,platform:'browser',format:'esm',target:'es2022',minify:true,legalComments:'eof',outfile:path.join(web,'vendor/supabase.js')});
await build({stdin:{contents:'export {sha256} from "@noble/hashes/sha256";',resolveDir:root,loader:'js'},bundle:true,platform:'browser',format:'esm',target:'es2022',minify:true,legalComments:'eof',outfile:path.join(web,'vendor/hashes.js')});
await build({stdin:{contents:'export {default} from "agora-rtc-sdk-ng";',resolveDir:root,loader:'js'},bundle:true,platform:'browser',format:'esm',target:'es2022',minify:true,legalComments:'eof',outfile:path.join(web,'vendor/agora.js')});
const qrBuild=await build({stdin:{contents:'export {default} from "qrcode";',resolveDir:root,loader:'js'},bundle:true,platform:'browser',format:'esm',target:'es2022',minify:true,legalComments:'eof',metafile:true,outfile:path.join(web,'vendor/qrcode.js')});
const qrPackages=[...new Set(Object.keys(qrBuild.metafile.inputs).map(f=>f.match(/node_modules\/((?:@[^/]+\/)?[^/]+)/)?.[1]).filter(Boolean))],notices=[];
for(const name of qrPackages){const folder=path.join(root,'node_modules',name),pkg=JSON.parse(await fs.readFile(path.join(folder,'package.json'),'utf8'));for(const filename of ['LICENSE','LICENSE.md','LICENSE.txt','license','License']){try{notices.push(name+'@'+pkg.version+'\n'+await fs.readFile(path.join(folder,filename),'utf8'));break}catch{}}}
await fs.writeFile(path.join(web,'vendor/qrcode.LICENSE.txt'),notices.join('\n\n'));
const files=[];async function walk(dir){for(const e of await fs.readdir(dir,{withFileTypes:true})){const p=path.join(dir,e.name);if(e.isDirectory())await walk(p);else files.push(path.relative(web,p));}}await walk(web);files.sort();
const originals=new Map(await Promise.all(files.map(async f=>[f,await fs.readFile(path.join(web,f))])));
const hash=crypto.createHash('sha256');for(const [f,b] of originals)hash.update(f).update(b);
const release=hash.digest('hex').slice(0,16);
await fs.mkdir(dist,{recursive:true});
// Remove only prior generated assets, never source.
for(const f of await fs.readdir(dist))if(/^app\.[a-f0-9]+\.css$/.test(f))await fs.unlink(path.join(dist,f));
let inputJS=0,outputJS=0;
for(const [f,b] of originals){
 let data=b;
 if(f.endsWith('.js')&&f!=='zego-call-sdk.js'){
  let code=b.toString().replace(/((?:from\s*|import\s*\(|import\s*)['"])(\.\.?\/[^'"?]+\.js)(?:\?[^'"]*)?(['"])/g,'$1$2?v='+release+'$3');
  if(f==='sw.js')code=code.replaceAll('__RELEASE__',release);
  if(f==='settings-center.js')code=code.replaceAll('__APP_RELEASE__',release);
  const imports=f==='spark-app.js'?(code.match(/^import .*;\n/gm)||[]).join(''):'';
  if(imports)code=code.replace(/^import .*;\n/gm,'');
  const result=await transform(code,{loader:'js',target:'es2022',minify:true,keepNames:true,legalComments:'eof'});data=Buffer.from(imports+result.code);inputJS+=b.length;outputJS+=data.length;
 }
 if(f.endsWith('.html')&&f!=='index.html')data=Buffer.from(b.toString().replace(/((?:src|href)=["'])(\/[^"'?#]+\.(?:js|css))(?:\?[^"']*)?(["'])/g,'$1$2?v='+release+'$3'));
 await fs.mkdir(path.dirname(path.join(dist,f)),{recursive:true});await fs.writeFile(path.join(dist,f),data);
}
let html=originals.get('index.html').toString();const sheets=[...html.matchAll(/<link rel="stylesheet" href="\/([^"?]+\.css)(?:\?[^\"]*)?">/g)].map(m=>m[1]);
const combined=sheets.map(f=>originals.get(f).toString()).join('\n');
const css=await transform(combined,{loader:'css',minify:true,target:'es2022',legalComments:'eof'});
const cssName='app.'+release+'.css';await fs.writeFile(path.join(dist,cssName),css.code);
let first=true;html=html.replace(/<link rel="stylesheet" href="\/([^"?]+\.css)(?:\?[^\"]*)?">/g,()=>{if(!first)return '';first=false;return '<link rel="stylesheet" href="/'+cssName+'">';});
html=html.replace(/src="\/(spark-app|pwa-register)\.js(?:\?[^\"]*)?"/g,'src="/$1.js?v='+release+'"');
await fs.writeFile(path.join(dist,'index.html'),html);
await fs.writeFile(path.join(dist,'build-info.json'),JSON.stringify({release,styles:sheets,css:cssName,js_before:inputJS,js_after:outputJS,css_before:Buffer.byteLength(combined),css_after:Buffer.byteLength(css.code)},null,2)+'\n');
console.log(JSON.stringify({release,js_before:inputJS,js_after:outputJS,css_before:Buffer.byteLength(combined),css_after:Buffer.byteLength(css.code)}));
