const user=document.querySelector('#user'),pass=document.querySelector('#pass')
desk.listen(s=>{document.querySelector('#site').textContent=s.id+'.carestack.com'
 document.querySelector('output').textContent=s.message||''
 document.querySelectorAll('button').forEach(b=>b.disabled=false)
})
function run(action){
 document.querySelectorAll('button').forEach(b=>b.disabled=true)
 document.querySelector('output').textContent='Waiting for the system wallet…'
 desk.send(action,action==='store'?{username:user.value.trim(),password:pass.value}:null)
 pass.value=''
}
document.querySelector('form').onsubmit=e=>{e.preventDefault();if(user.value.trim())run('store')}
document.querySelector('#forget').onclick=()=>run('clear')
