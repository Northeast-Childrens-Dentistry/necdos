// CareStack sends message alerts through Chrome's push service, which Electron doesn't have. While its page is
// visible it shows its own pop-up instead (.oc-toast, Office Chat), so tell the app when one appears.
// ponytail: tied to CareStack's class names; if alerts stop, check those first.
const {ipcRenderer}=require('electron')
const seen=new WeakSet(),toasts=document.getElementsByClassName('oc-toast')
new MutationObserver(()=>{
 for(const el of toasts){
  if(seen.has(el))continue
  seen.add(el)
  ipcRenderer.send('chat-message',el.querySelector('.oc-toast__name')?.textContent.replace(/\s+/g,' ').trim()||'')
 }
}).observe(document,{childList:true,subtree:true})
