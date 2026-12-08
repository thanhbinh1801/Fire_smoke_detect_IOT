// Exercise dashboard/login interactions without hardware or browser dependencies.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

function harness(script, admin = true) {
  const elements = new Map();
  const get = id => {
    if (!elements.has(id)) elements.set(id, {
      id, value:'', disabled:false, dataset:{}, style:{}, listeners:{},
      classList:{toggle(){},add(){}},
      addEventListener(name, callback){ this.listeners[name] = callback; },
      removeAttribute(name){ delete this[name]; }
    });
    return elements.get(id);
  };
  const calls = [], locations = [];
  const context = {
    document:{getElementById:get, querySelectorAll:selector => selector === '[data-servo]' ? [] : [get('pump-on'),get('nozzle-dry')]},
    window:{location:{replace:url => locations.push(url)}},
    Headers, setInterval(){}, setTimeout(){},
    fetch: async (url, options = {}) => {
      calls.push({url, options});
      return {ok:true, status:200, json:async () => ({ok:true,status:'running',servo:{},pump:{}})};
    }
  };
  vm.createContext(context);
  script = script.replace(/const isAdmin = .*;/, `const isAdmin = ${admin};`)
    .replace(/const csrfToken = .*;/, 'const csrfToken = "test-csrf";');
  vm.runInContext(script, context);
  return {context, get, calls, locations};
}

function script(filename) {
  return [...fs.readFileSync(path.join(__dirname,'../templates',filename),'utf8')
    .matchAll(/<script>([\s\S]*?)<\/script>/g)][0][1];
}

(async () => {
  const admin = harness(script('index.html'));
  await admin.context.postJson('/api/pump', {action:'stop'});
  const call = admin.calls.find(call => call.url === '/api/pump');
  assert.equal(call.options.headers.get('X-CSRF-Token'), 'test-csrf');
  assert.equal(call.options.method, 'POST');
  await admin.get('logout').listeners.click();
  assert(admin.calls.some(call => call.url === '/api/auth/logout'));
  assert(admin.locations.includes('/login'));

  const viewer = harness(script('index.html'), false);
  assert(viewer.get('pump-on').disabled);
  const before = viewer.calls.length;
  assert.equal(await viewer.context.postJson('/api/pump', {action:'on'}), null);
  assert.equal(viewer.calls.length, before);
  viewer.context.fetch = async () => ({status:401,ok:false});
  await viewer.context.authFetch('/api/status');
  assert(viewer.locations.includes('/login'));

  const login = harness(script('login.html'));
  login.get('username').value = 'admin'; login.get('password').value = 'private-password';
  await login.get('login-form').listeners.submit({preventDefault(){}});
  assert.equal(JSON.parse(login.calls[0].options.body).username,'admin');
  assert.equal(login.get('password').value,'');
  assert(login.locations.includes('/'));
  login.context.fetch = async () => ({ok:false,json:async () => ({message:'Wait before retrying'})});
  await login.get('login-form').listeners.submit({preventDefault(){}});
  assert.equal(login.get('error').textContent,'Wait before retrying');
  assert.equal(login.get('submit').disabled,false);
  console.log('Auth UI: CSRF, viewer controls, session expiry, logout and login errors passed');
})().catch(error => { console.error(error); process.exitCode = 1; });
