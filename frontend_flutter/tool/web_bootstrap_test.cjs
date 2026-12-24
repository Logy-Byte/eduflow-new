// Source-level startup behavior with mocked DOM and loader; not browser QA.
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const status = fs.readFileSync(path.join(__dirname, '../web/boot_status.js'), 'utf8');
const bootstrap = fs.readFileSync(path.join(__dirname, '../web/flutter_bootstrap.js'), 'utf8')
  .replace('{{flutter_js}}', '').replace('{{flutter_build_config}}', '');
function fixture() {
  let timer, removed = false, reloaded = 0;
  const elements = {};
  for (const id of ['loading', 'boot-phase', 'boot-fallback', 'boot-reload']) {
    elements[id] = {
      hidden: id.includes('fallback') || id.includes('reload'),
      textContent: '',
      addEventListener(event, handler) { this[event] = handler; },
      remove() { removed = true; delete elements.loading; }
    };
  }
  const window = {
    location: { reload() { reloaded++; } },
    setTimeout(fn) { timer = fn; return 1; },
    clearTimeout() { timer = null; }
  };
  const context = {window, document: {getElementById: id => elements[id] || null}, Promise};
  vm.createContext(context); vm.runInContext(status, context);
  return {context, elements, tick: () => timer?.(), get removed() {return removed;},
    get reloaded() {return reloaded;}};
}
const settle = () => new Promise(resolve => setImmediate(resolve));
(async () => {
  const a = fixture(); a.tick();
  assert.equal(a.elements['boot-reload'].hidden, false);
  a.elements['boot-reload'].click(); assert.equal(a.reloaded, 1);
  const b = fixture(); b.context._flutter = {loader: {load: opts => opts.onEntrypointLoaded({
    initializeEngine: async () => ({runApp: async () => {}})
  })}};
  vm.runInContext(bootstrap, b.context); await settle(); assert.equal(b.removed, true);
  const c = fixture(); c.context._flutter = {loader: {load: opts => opts.onEntrypointLoaded({
    initializeEngine: async () => { throw Error('<img src=x onerror=malicious>'); }
  })}};
  vm.runInContext(bootstrap, c.context); await settle();
  assert.equal(c.elements['boot-phase'].textContent, 'EduFlow could not start.');
  assert.equal(c.elements['boot-reload'].hidden, false); assert.equal(c.removed, false);
  const d = fixture(); d.context._flutter = {loader: {load: () => Promise.reject(Error('secret'))}};
  vm.runInContext(bootstrap, d.context); await settle();
  assert.equal(d.elements['boot-phase'].textContent, 'EduFlow could not start.');
  assert.ok(!status.includes('innerHTML'));
  const e = fixture();
  e.context.document.baseURI = 'https://sample.example.invalid/review-28-stage/app/';
  e.context.URL = URL;
  let config;
  e.context._flutter = {loader: {load: opts => {
    config = opts.config;
    return opts.onEntrypointLoaded({initializeEngine: async () => ({runApp: async () => {}})});
  }}};
  vm.runInContext(bootstrap, e.context); await settle();
  assert.equal(config.canvasKitBaseUrl, '/review-25-release/app/canvaskit/');
  assert.equal(e.removed, true);
  console.log('5/5 mocked startup and isolated staging resource checks pass; no real browser verified.');
})().catch(error => {console.error(error); process.exitCode = 1;});
