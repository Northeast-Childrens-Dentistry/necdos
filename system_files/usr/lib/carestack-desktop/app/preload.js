const {contextBridge,ipcRenderer}=require('electron')
contextBridge.exposeInMainWorld('desk',{
  send:(action,value)=>ipcRenderer.send('desk',action,value),
  listen:callback=>ipcRenderer.on('state',(_,state)=>callback(state))
})
