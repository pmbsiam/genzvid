// Separate native <dialog> keeps the underlying editor and its event handlers intact.
let tail = Promise.resolve();
function ask(message, {prompt = false, initial = '', doc = document} = {}) {
  const task = () => new Promise(resolve => {
    const previous = doc.activeElement;
    const dialog = doc.createElement('dialog');
    dialog.className = 'app-question';
    dialog.setAttribute('aria-labelledby', 'app-question-title');
    const form = doc.createElement('form');
    form.method = 'dialog';
    const title = doc.createElement('h2');title.id = 'app-question-title';title.textContent = prompt ? 'Write a reply' : 'Confirm action';
    const text = doc.createElement('p');text.textContent = String(message);
    form.append(title, text);
    const input = doc.createElement('textarea');
    if (prompt) {input.value=initial;input.setAttribute('aria-label', String(message));form.append(input);}
    const actions=doc.createElement('div');actions.className='app-question-actions';
    const cancel=doc.createElement('button');cancel.type='button';cancel.textContent='Cancel';
    const ok=doc.createElement('button');ok.type='submit';ok.className='gold';ok.textContent=prompt?'Done':'Continue';
    actions.append(cancel,ok);form.append(actions);dialog.append(form);doc.body.append(dialog);
    let result=prompt?null:false;
    cancel.onclick=()=>dialog.close();
    form.onsubmit=e=>{e.preventDefault();result=prompt?input.value:true;dialog.close();};
    dialog.addEventListener('close',()=>{dialog.remove();if(previous?.isConnected)previous.focus();resolve(result);},{once:true});
    dialog.showModal();(prompt?input:cancel).focus();
  });
  const pending=tail.then(task);tail=pending.catch(()=>{});return pending;
}
export const appConfirm = message => ask(message);
export const appPrompt = (message, initial='') => ask(message,{prompt:true,initial});
