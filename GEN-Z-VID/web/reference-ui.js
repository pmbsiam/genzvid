// Page presentation only. Never rebuild playback, Create, forms, or action nodes.
export function referenceScreen(doc) {
  const main = doc.querySelector('#main');
  const dialog = doc.querySelector('#dialog[open]');
  if (doc.querySelector('.zen-call-overlay')) return 'calls';
  if (dialog?.querySelector('.reference-customization')) return 'customization';
  if (dialog?.querySelector('.refresh-create')) return 'create';
  if (doc.body.classList.contains('zen-chat-open')) return 'chat';
  if (doc.body.classList.contains('zen-reels-open')) return 'shorts';
  if (main?.classList.contains('publisher-page')) return 'create';
  if (main?.classList.contains('studio-page')) return main.dataset.studioView === 'analytics' ? 'analytics' : 'studio';
  if (main?.classList.contains('library-hub')) return 'library';
  if (main?.classList.contains('channel-page')) return 'channel';
  if (main?.classList.contains('inbox-page')) return 'inbox';
  if (main?.classList.contains('watch-page')) return 'player';
  if (main?.classList.contains('search-page')) {
    const selected = main.querySelector('[data-magic-search].selected');
    return selected?.dataset.magicSearch === 'chapters' ? 'chapters' : 'search';
  }
  if (main?.classList.contains('reference-collections-page')) return 'collections';
  if (main?.classList.contains('reference-status-page')) return 'status';
  if (main?.classList.contains('r49-hub-page')) return 'workspace';
  if (main?.querySelector('#settings-center')) return 'settings';
  if (main?.dataset.referenceView === 'community') return 'community';
  if (doc.querySelector('#exp-miniplayer.whole-player-mini')) return 'miniplayer';
  if (main?.querySelector('.refresh-post') && !main.querySelector('.reference-video')) return 'community';
  return 'home';
}

export function installReferencePresentation({doc = document, win = window} = {}) {
  let scheduled = false, stopped = false;
  const paint = () => {
    scheduled = false;
    if (stopped) return;
    const screen = referenceScreen(doc);
    if (doc.body.dataset.referenceScreen !== screen) doc.body.dataset.referenceScreen = screen;
    const brand = doc.querySelector('body > header .rise-wordmark');
    const z=brand?.querySelector('.rise-z');
    if(brand&&!brand.parentElement.querySelector('.brand-credit')){const credit=doc.createElement('small');credit.className='brand-credit';credit.textContent='PMB SIAM';brand.after(credit)}
    if(z&&!z.querySelector('.r50-z-stroke'))for(const part of ['top','middle','bottom']){const stroke=doc.createElement('i');stroke.className='r50-z-stroke r50-z-'+part;stroke.setAttribute('aria-hidden','true');z.append(stroke)}
    if (brand && brand.dataset.brandView !== screen) {
      brand.dataset.brandView = screen;
      // Replay only the header's existing strokes/letters; never the splash or +.
      for (const child of brand.children) for (const animation of child.getAnimations?.() || []) {
        if (animation.animationName?.startsWith('rise-')) animation.currentTime = 0;
      }
    }
  };
  const schedule = () => {
    if (scheduled || stopped) return;
    scheduled = true;
    win.queueMicrotask(paint);
  };
  const observer = new win.MutationObserver(schedule);
  observer.observe(doc.body, {subtree: true, childList: true, attributes: true,
    attributeFilter: ['class', 'open', 'data-studio-view', 'data-reference-view']});
  doc.querySelector('#dialog')?.addEventListener('close', schedule);
  const resume = () => {if(doc.hidden)return;paint();for(const target of doc.querySelectorAll('body > header .rise-wordmark, [data-refresh-plus]'))for(const animation of target.getAnimations?.({subtree:true})||[])if(animation.playState==='paused')animation.play();};
  win.addEventListener('pageshow',resume);doc.addEventListener('visibilitychange',resume);
  paint();
  return () => { stopped = true;win.removeEventListener('pageshow',resume);doc.removeEventListener('visibilitychange',resume); observer.disconnect(); doc.querySelector('#dialog')?.removeEventListener('close', schedule); };
}
