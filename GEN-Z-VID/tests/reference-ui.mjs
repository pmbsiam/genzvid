import assert from 'node:assert/strict';
import {JSDOM} from 'jsdom';
import {installReferencePresentation} from '../web/reference-ui.js';
const dom=new JSDOM('<body><header><a class="brand"><span class="rise-wordmark"><span>GEN</span><span>Z</span><span>VID</span></span></a></header><main id="main"></main><dialog id="dialog"></dialog><button id="create"><svg data-refresh-plus><path d="M12 5v14"/></svg></button></body>');
const {document:d}=dom.window,main=d.querySelector('main'),dialog=d.querySelector('dialog'),plus=d.querySelector('#create'),wordmark=d.querySelector('.rise-wordmark');
wordmark.children[1].classList.add('rise-z');const plusHTML=plus.innerHTML;let created=0;plus.onclick=()=>created++;const handler=plus.onclick;
const stop=installReferencePresentation({doc:d,win:dom.window});
assert.equal(wordmark.querySelectorAll('.r50-z-stroke').length,3);
const tick=()=>new Promise(r=>setTimeout(r,0));
for(const [classes,view] of [['magic-home','home'],['watch-page','player'],['search-page','search'],['channel-page','channel'],['library-hub','library'],['inbox-page','inbox'],['studio-page','studio'],['reference-collections-page','collections'],['reference-status-page','status']]) {
 main.className=classes;await tick();assert.equal(d.body.dataset.referenceScreen,view);assert.equal(wordmark.dataset.brandView,view);
}
main.className='studio-page';main.dataset.studioView='analytics';await tick();assert.equal(wordmark.dataset.brandView,'analytics');
main.className='magic-home';delete main.dataset.studioView;main.dataset.referenceView='community';await tick();assert.equal(wordmark.dataset.brandView,'community');
for(const [cls,view] of [['zen-chat-open','chat'],['zen-reels-open','shorts']]) {d.body.classList.add(cls);await tick();assert.equal(wordmark.dataset.brandView,view);d.body.classList.remove(cls);await tick()}
dialog.setAttribute('open','');dialog.innerHTML='<section class="reference-customization"><form><input name="name" value="Real channel"></form></section>';
await tick();assert.equal(wordmark.dataset.brandView,'customization');const input=dialog.querySelector('input');input.value='Unsaved edit';main.className='channel-page';await tick();assert.equal(input.value,'Unsaved edit');assert.equal(input,dialog.querySelector('input'),'presentation must not rebuild form nodes');
dialog.innerHTML='<section class="refresh-create"></section>';await tick();assert.equal(wordmark.dataset.brandView,'create');dialog.removeAttribute('open');await tick();assert.equal(wordmark.dataset.brandView,'channel');
main.className='magic-home';delete main.dataset.referenceView;const mini=d.createElement('section');mini.id='exp-miniplayer';mini.className='whole-player-mini';const media=d.createElement('video');mini.append(media);d.body.append(mini);await tick();assert.equal(wordmark.dataset.brandView,'miniplayer');assert.equal(media,mini.querySelector('video'));
const call=d.createElement('section');call.className='zen-call-overlay';d.body.append(call);await tick();assert.equal(wordmark.dataset.brandView,'calls');call.remove();mini.remove();await tick();
assert.equal(plus.onclick,handler);assert.equal(plus.innerHTML,plusHTML);plus.click();assert.equal(created,1);
Object.defineProperty(d,'hidden',{value:false,configurable:true});let resumed=0;const paused={playState:'paused',play(){resumed++}};wordmark.getAnimations=()=>[paused];dom.window.dispatchEvent(new dom.window.Event('pageshow'));assert.equal(resumed,1,'PWA return resumes existing paused brand animation');assert.equal(plus.onclick,handler);stop();dom.window.close();console.log('PASS page-aware wordmark, screen transitions, dialog close, Create unchanged, live form/video node identity preserved');
