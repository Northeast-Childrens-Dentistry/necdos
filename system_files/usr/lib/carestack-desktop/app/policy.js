'use strict'
function practice(input) {
  const m = typeof input === 'string' && input.trim().toLowerCase().match(
    /^(?:https:\/\/)?([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)(?:\.carestack\.com)?\/?$/)
  if (!m || (/^https:/i.test(input.trim()) && !/\.carestack\.com\/?$/i.test(input.trim()))) return null
  return m[1]
}
function home(id) { return 'https://' + id + '.carestack.com/' }
// CareStack serves documents by redirecting to its Azure storage account.
// Exact host on purpose: anyone can register other *.blob.core.windows.net names.
const FILES = 'https://stcsprod003.blob.core.windows.net'
function allowed(url,id) {
  try {
    const u = new URL(url)
    const own = new URL(home(id)).origin
    if (u.protocol === 'blob:') return u.origin === own // pages and PDFs the practice site builds itself
    return [own,'https://id.carestack.com',FILES].includes(u.origin) && u.protocol==='https:' && !u.username && !u.password
  } catch { return false }
}
module.exports = {practice,home,allowed}
