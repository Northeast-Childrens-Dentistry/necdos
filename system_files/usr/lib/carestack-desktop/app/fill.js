// Isolated sandbox preload. No API is exposed to the website.
const {ipcRenderer}=require('electron')
if(process.isMainFrame)ipcRenderer.on('fill-login',(_,record)=>{
 let ok=false
 try{
  if(location.origin!=='https://id.carestack.com'||!/^\/account\/login\/?$/i.test(location.pathname))return
  const form=document.querySelector('form#loginForm')
  if(!form||form.method!=='post'||new URL(form.action).origin!==location.origin)return
  const domain=form.querySelector('input#Domain')?.value.toLowerCase()
  if(domain!==record.practice)return
  const user=form.querySelector('input[autocomplete="username"]')
  const pass=form.querySelector('input#password[type="password"][autocomplete="current-password"]')
  if(!user||!pass||[user,pass].some(x=>x.disabled||x.readOnly||!x.getClientRects().length))return
  user.value=record.username;pass.value=record.password
  for(const el of [user,pass])for(const type of ['input','change'])el.dispatchEvent(new Event(type,{bubbles:true}))
  ok=true
 }finally{ipcRenderer.send('fill-status',ok)}
})
