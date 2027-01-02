// The invite page. It shows the code that is in the address and hands it to the app.
// It never asks a server about the code: the page is the same for a code that exists
// and for one that does not, so it tells nobody which codes are real.

// Empty until the app is public. Then: the App Store or TestFlight address.
const STORE_URL = ''
// The app's own address scheme, for a phone that has the app but did not open it from the link.
const APP_SCHEME = 'fantasysnowfall://j/'

// The same shape the API accepts (backend/src/game.ts): six characters, no 0, O, 1, I or L.
const typed = decodeURIComponent(location.pathname.split('/')[2] || '').toUpperCase().replace(/[^A-Z0-9]/g, '')
const code = /^[2-9A-HJKMNP-Z]{6}$/.test(typed) ? typed : null

if (code) {
  const box = document.getElementById('code')
  for (const letter of code) box.appendChild(document.createElement('span')).textContent = letter
  box.setAttribute('aria-label', code.split('').join(' '))
  document.getElementById('code-block').hidden = false
  document.getElementById('how').hidden = false
  document.getElementById('open').href = APP_SCHEME + code
}
if (STORE_URL) {
  const store = document.getElementById('store')
  store.href = STORE_URL
  store.hidden = false
  document.getElementById('soon').hidden = true
}
