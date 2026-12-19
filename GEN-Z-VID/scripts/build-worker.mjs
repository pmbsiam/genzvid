import fs from 'node:fs/promises';import path from 'node:path';import {build} from 'esbuild';
const root=path.resolve(import.meta.dirname,'..'),dist=path.join(root,'dist'),assets={};
const types={'.vtt':'text/vtt; charset=utf-8','.xml':'application/xml; charset=utf-8','.html':'text/html; charset=utf-8','.css':'text/css; charset=utf-8','.js':'text/javascript; charset=utf-8','.json':'application/json; charset=utf-8','.png':'image/png','.svg':'image/svg+xml','.txt':'text/plain; charset=utf-8'};
async function walk(dir){for(const e of await fs.readdir(dir,{withFileTypes:true})){if(['server','.openai','_headers','_redirects'].includes(e.name))continue;const p=path.join(dir,e.name);if(e.isDirectory())await walk(p);else{const key='/'+path.relative(dist,p).replaceAll(path.sep,'/');assets[key]={type:types[path.extname(p)]||'application/octet-stream',body:(await fs.readFile(p)).toString('base64')};}}}await walk(dist);
const {release}=JSON.parse(await fs.readFile(path.join(dist,'build-info.json'),'utf8'));
const headerText=await fs.readFile(path.join(root,'web/_headers'),'utf8');
const csp=headerText.match(/^  Content-Security-Policy: (.+)$/m)[1],reportOnly=headerText.match(/^  Content-Security-Policy-Report-Only: (.+)$/m)?.[1]||'';
// The supported Worker artifact is self-contained; it has no platform asset binding.
const entry='import {createAppWorker} from "./router.js";\nexport default createAppWorker('+JSON.stringify(assets)+','+JSON.stringify({release,csp,reportOnly})+');';
await fs.mkdir(path.join(dist,'server'),{recursive:true});
await build({stdin:{contents:entry,resolveDir:path.join(root,'worker'),sourcefile:'generated-app-worker.js',loader:'js'},bundle:true,format:'esm',platform:'browser',target:'es2022',minify:true,outfile:path.join(dist,'server/index.js'),legalComments:'eof'});
await fs.mkdir(path.join(dist,'.openai'),{recursive:true});await fs.copyFile(path.join(root,'.openai/hosting.json'),path.join(dist,'.openai/hosting.json'));
console.log('Built self-contained HTTP worker with '+Object.keys(assets).length+' public assets, explicit SPA routes and response security headers.');
