'use strict'
const {app,BrowserWindow,WebContentsView,ipcMain,session,dialog,Menu}=require('electron')
const path=require('node:path'), fs=require('node:fs')
const {practice,home,allowed}=require('./policy')
app.setName('CareStack Desktop')
app.setPath('userData',path.join(app.getPath('appData'),'carestack-desktop'))
const wallet=require('./wallet')
const managers=new Map()
function login(t){
 if(!t||t.view.webContents.isDestroyed())return false
 try{
  const u=new URL(t.view.webContents.getURL())
  return u.origin==='https://id.carestack.com' && /^\/account\/login\/?$/i.test(u.pathname)
 }catch{return false}
}
function manage(f){
 const key=f.win.id
 if(managers.has(key))return managers.get(key).focus()
 const practice=id
 const w=new BrowserWindow({parent:f.win,modal:true,width:530,height:620,minWidth:460,minHeight:500,
  icon,webPreferences:{preload:path.join(__dirname,'preload.js'),sandbox:true,contextIsolation:true,nodeIntegration:false}})
 managers.set(key,w)
 w.on('closed',()=>managers.delete(key))
 const wc=w.webContents
 wc.on('will-navigate',e=>e.preventDefault())
 wc.setWindowOpenHandler(()=>({action:'deny'}))
 const state=message=>{if(!w.isDestroyed())wc.send('state',{id:practice,message})}
 let busy=false
 wc.on('ipc-message',async(e,channel,action,data)=>{
  if(channel!=='desk'||e.senderFrame!==wc.mainFrame||busy||id!==practice||!['store','clear'].includes(action))return
  if(action==='store'&&(!data?.username||!data.password))return
  if(action==='clear'&&dialog.showMessageBoxSync(w,{message:'Forget the saved login for '+practice+'.carestack.com? This does not sign you out.',buttons:['Cancel','Forget'],defaultId:0,cancelId:0})!==1)return state('')
  busy=true
  try{
   await wallet(action,practice,data)
   if(!w.isDestroyed())w.close()
   notify(f,action==='clear'?'Saved login removed. Sign out to end your session.':'Login saved in the system wallet. Choose Fill login on the sign-in page.')
  }catch{state('Check that libsecret is installed and your Secret Service wallet is unlocked. No plaintext fallback is used.')}
  finally{busy=false}
 })
 w.loadFile(path.join(__dirname,'login.html')).then(()=>state(''))
}
async function fill(f){
 const t=f.active,practice=id
 if(!login(t)||t.pending)return
 const wc=t.view.webContents, target=wc.mainFrame, url=wc.getURL()
 t.pending=true
 try{
  const record=await wallet('lookup',practice)
  if(id===practice&&f.active===t&&t.owner===f&&login(t)&&wc.mainFrame===target&&wc.getURL()===url)target.send('fill-login',record)
 }catch{notify(f,'No accessible login. Use Manage login to save one, or unlock your system wallet.')}
 finally{t.pending=false}
}
const file=path.join(app.getPath('userData'),'config.json')
const managed='/etc/carestack/config.json'
const windows=new Map()
let id, profile, serial=0, locked=false
const icon=path.join(__dirname,process.platform==='win32'?'CS.ico':'CS.png')
if(!app.requestSingleInstanceLock()) app.quit()
else {
 app.on('second-instance',()=>{const w=[...windows.values()][0]?.win;w?.restore();w?.focus()})
 app.on('window-all-closed',()=>app.quit())
 app.whenReady().then(()=>{
   Menu.setApplicationMenu(null)
   locked=process.platform==='linux' && fs.existsSync(managed)
   const source=locked?managed:file
   if(fs.existsSync(source)){
     id=practice(JSON.parse(fs.readFileSync(source,'utf8')).subdomain)
     if(!id) throw Error('Invalid configuration')
   }
   if(id) start()
   else frame(true)
 }).catch(()=>{dialog.showErrorBox('CareStack Desktop','Check your configuration file and directory permissions.');app.quit()})
}
function start(){
 profile=session.fromPartition('persist:practice-'+id)
 profile.setPermissionRequestHandler((_wc,_perm,done)=>done(false))
 profile.setPermissionCheckHandler(()=>false)
 newTab(frame())
}
function frame(setup=false){
 const win=new BrowserWindow({width:setup?550:1240,height:setup?490:825,minWidth:480,minHeight:400,
   title:'CareStack Desktop',icon,show:false,backgroundColor:'#f4f7f6',
   webPreferences:{preload:path.join(__dirname,'preload.js'),sandbox:true,contextIsolation:true,nodeIntegration:false}})
 const f={win,setup,tabs:[],active:null,ready:false}
 windows.set(win.webContents.id,f)
 const key=win.webContents.id
 win.webContents.on('will-navigate',e=>e.preventDefault())
 win.webContents.setWindowOpenHandler(()=>({action:'deny'}))
 win.webContents.on('before-input-event',(e,i)=>shortcut(f,e,i))
 win.on('resize',()=>layout(f))
 win.on('closed',()=>{
   windows.delete(key)
   for(const t of f.tabs){t.owner=null;t.view.webContents.close()}
 })
 win.loadFile(path.join(__dirname,'shell.html')).then(()=>{
   f.ready=true;layout(f);win.show();f.active?.view.webContents.focus()
 })
 return f
}
function layout(f){
 if(!f?.ready||f.win.isDestroyed())return
 const {width,height}=f.win.getContentBounds()
 const y=f.tabs.length>1||login(f.active)?42:0
 f.active?.view.setBounds({x:0,y,width,height:height-y})
 f.win.webContents.send('state',{setup:f.setup,login:login(f.active),id:id||'',tabs:f.tabs.map(t=>t.num),active:f.active?.num})
}
function select(f,t){
 if(f.active) f.win.contentView.removeChildView(f.active.view)
 f.active=t;t.owner=f
 f.win.contentView.addChildView(t.view)
 layout(f);t.view.webContents.focus()
}
function remove(f,t,detach=false){
 if(detach && f.tabs.length<2)return
 const n=f.tabs.indexOf(t)
 if(n<0)return
 f.tabs.splice(n,1)
 if(f.active===t){
   f.win.contentView.removeChildView(t.view);f.active=null
   if(f.tabs.length)select(f,f.tabs[Math.min(n,f.tabs.length-1)])
 }
 t.owner=null
 if(detach){
   const dest=frame();dest.tabs.push(t);select(dest,t)
 }else t.view.webContents.close()
 if(!f.tabs.length)f.win.close()
 else layout(f)
}
function notify(f,message){
 if(f&&!f.win.isDestroyed())dialog.showMessageBox(f.win,{message,type:'info'})
}
function newTab(f,url=home(id)){
 const view=new WebContentsView({webPreferences:{session:profile,preload:path.join(__dirname,"fill.js"),nodeIntegration:false,contextIsolation:true,sandbox:true,webSecurity:true}})
 const t={num:++serial,view,owner:f}, wc=view.webContents
 f.tabs.push(t);select(f,t)
 const block=()=>notify(t.owner,'This preview blocked a destination outside your practice and CareStack sign-in, or an unsupported popup.')
 for(const event of ['will-navigate','will-redirect'])wc.on(event,(e,url)=>{
   if(!allowed(url,id)){e.preventDefault();block()}
 })
 wc.setWindowOpenHandler(details=>{
   if(t.owner&&allowed(details.url,id)&&!details.postBody)newTab(t.owner,details.url)
   else block()
   return {action:'deny'}
 })
 wc.on('before-input-event',(e,i)=>shortcut(t.owner,e,i))
 wc.on('did-fail-load',(_e,code,_msg,_url,main)=>{
   if(main&&code!==-3)notify(t.owner,'Could not load the practice page ('+code+'). Press Ctrl+R to retry or Ctrl+, to change practice.')
 })
 wc.on('did-finish-load',()=>layout(t.owner))
 wc.on('did-navigate',()=>layout(t.owner))
 wc.on('did-navigate-in-page',()=>layout(t.owner))
 wc.on('ipc-message',(e,channel,ok)=>{
  if(channel==='fill-status'&&e.senderFrame===wc.mainFrame&&!ok)notify(t.owner,'The form or practice did not match. Enter your login manually.')
 })
 wc.loadURL(url).catch(()=>{})
}
function shortcut(f,e,i){
 if(!f||f.setup||i.type!=='keyDown'||!i.control||i.alt)return
 const key=i.key.toLowerCase(),t=f.active
 if(!t)return
 const commands={
  l:()=>{if(i.shift)manage(f)},
  t:()=>newTab(f),n:()=>newTab(frame()),w:()=>remove(f,t),
  d:()=>{if(i.shift)remove(f,t,true)},
  tab:()=>select(f,f.tabs[(f.tabs.indexOf(t)+(i.shift?-1:1)+f.tabs.length)%f.tabs.length]),
  r:()=>i.shift?t.view.webContents.reloadIgnoringCache():t.view.webContents.reload(),
  ',':()=>{if(locked)return notify(f,'This practice is managed by your administrator.')
    const existing=[...windows.values()].find(x=>x.setup)
    if(existing)existing.win.focus();else frame(true)}
 }
 if(Object.hasOwn(commands,key)){e.preventDefault();if(!i.isAutoRepeat)commands[key]()}
}
ipcMain.on('desk',(event,action,val)=>{
 const f=windows.get(event.sender.id)
 if(!f||event.senderFrame!==event.sender.mainFrame)return
 if(f.setup){
   if(action!=='save'||locked)return
   const next=practice(val)
   if(!next)return notify(f,'Enter a practice name or its full HTTPS CareStack address, without a path.')
   if(id===next)return f.win.close()
   if(id&&dialog.showMessageBoxSync(f.win,{type:'warning',message:'Close all practice windows and switch? Save your work and sign out first. Previous site data will remain in its separate profile.',buttons:['Cancel','Switch'],defaultId:0,cancelId:0})!==1)return
   try{
     fs.writeFileSync(file+'.tmp',JSON.stringify({subdomain:next}),{mode:0o600})
     fs.renameSync(file+'.tmp',file)
   }catch{return notify(f,'Unable to save the practice configuration.')}
   for(const old of [...windows.values()])if(old!==f)old.win.destroy()
   id=next;start();f.win.close();return
 }
 if(action==='manage')return manage(f)
 if(action==='fill')return fill(f)
 if(action==='new')return newTab(f)
 const t=f.tabs.find(x=>x.num===val)
 if(!t)return
 if(action==='select')select(f,t)
 if(action==='close'||action==='detach')remove(f,t,action==='detach')
})
