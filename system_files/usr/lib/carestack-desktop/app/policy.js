'use strict'
function practice(input) {
  const m = typeof input === 'string' && input.trim().toLowerCase().match(
    /^(?:https:\/\/)?([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)(?:\.carestack\.com)?\/?$/)
  if (!m || (/^https:/i.test(input.trim()) && !/\.carestack\.com\/?$/i.test(input.trim()))) return null
  return m[1]
}
function home(id) { return 'https://' + id + '.carestack.com/' }
function allowed(url,id) {
  try {
    const u = new URL(url)
    return (u.origin === new URL(home(id)).origin || u.origin === 'https://id.carestack.com') && u.protocol==='https:' && !u.username && !u.password
  } catch { return false }
}
module.exports = {practice,home,allowed}
