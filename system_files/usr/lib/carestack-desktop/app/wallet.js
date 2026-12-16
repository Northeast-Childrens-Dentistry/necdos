'use strict'
const {spawn}=require('node:child_process')
function wallet(action,practice,data){
 return new Promise((resolve,reject)=>{
  const args=action==='store'?['store','--label=CareStack Desktop • '+practice]:[action]
  const child=spawn('/usr/bin/secret-tool',[...args,'application','carestack-desktop','practice',practice],
    {stdio:['pipe','pipe','ignore'],timeout:45000})
  let out=''
  child.on('error',()=>reject(Error('wallet unavailable')))
  child.stdin.on('error',()=>reject(Error('wallet unavailable')))
  child.stdout.setEncoding('utf8')
  child.stdout.on('data',chunk=>{out+=chunk;if(out.length>65536)child.kill()})
  child.on('close',code=>{
   if(code!==0)return reject(Error('wallet unavailable'))
   if(action!=='lookup')return resolve()
   try{
    const v=JSON.parse(out)
    if(v.practice!==practice||typeof v.username!=='string'||typeof v.password!=='string'||!v.username||!v.password)throw Error()
    resolve(v)
   }catch{reject(Error('invalid entry'))}
  })
  child.stdin.end(action==='store'?JSON.stringify({practice,username:data.username,password:data.password}):'')
 })
}
module.exports=wallet
