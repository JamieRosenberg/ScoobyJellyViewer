// ScoobyJellyViewer: show the Jelly Star mirror and/or a second phone screen (scrcpy) on a chosen monitor.
// Docs: ../docs/architecture.md. Build: ./build.sh (installs into ~/Applications)
ObjC.import('AppKit');
ObjC.import('CoreGraphics');

const app = Application.currentApplication();
app.includeStandardAdditions = true;
const SE = Application('System Events');

const DIR = $.NSHomeDirectory().js + '/Library/Application Support/ScoobyJellyViewer';
const STATE = DIR + '/state.json';
const OPT_OFF = 'Turn phone screen off', OPT_DIM = 'Dim phone screen (minimum brightness)', OPT_KB = 'Physical keyboard mode', OPT_SAVE = 'Save as template…';
const NEW = 'New setup…', EDIT = 'Edit templates…';

// Apps get a bare PATH, so point at Homebrew's scrcpy/adb. Window titles have no spaces so $1/$2 split safely.
const sh = cmd => app.doShellScript('export PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; ' + cmd, { alteringLineEndings: false });
const q = s => "'" + String(s).replace(/'/g, "'\\''") + "'";

class Quit extends Error {}
function fail(msg) { app.displayAlert('ScoobyJellyViewer', { message: msg, as: 'critical' }); throw new Quit(); }

// The session itself runs in status.command (bundled in the app), opened in Terminal: it starts scrcpy,
// shows live status and shortcuts, and closing it ends the session. Tests can redefine statusCommand().
function statusCommand() { return $.NSBundle.mainBundle.resourcePath.js + '/status.command'; }

function loadState() {
  let st = {};
  try { st = JSON.parse(sh('cat ' + q(STATE))); } catch (e) {}
  return Object.assign({ answers: {}, templates: [] }, st);
}
function saveState(st) {
  sh('mkdir -p ' + q(DIR));
  $.NSString.alloc.initWithUTF8String(JSON.stringify(st, null, 2)).writeToFileAtomicallyEncodingError(STATE, true, $.NSUTF8StringEncoding, null);
}

// Monitors in top-left global coordinates (what scrcpy, System Events and CoreGraphics use).
function monitors() {
  const s = $.NSScreen.screens, mainH = s.objectAtIndex(0).frame.size.height, out = [];
  const tl = r => ({ x: r.origin.x, y: mainH - (r.origin.y + r.size.height), w: r.size.width, h: r.size.height });
  for (let i = 0; i < s.count; i++) {
    const sc = s.objectAtIndex(i), f = sc.frame;
    out.push({ label: `${sc.localizedName.js} — ${f.size.width}×${f.size.height}`, full: tl(f), vis: tl(sc.visibleFrame), scale: sc.backingScaleFactor });
  }
  return out;
}

function connect(kind, st) {
  const devs = sh('adb devices').split('\n').slice(1).map(l => l.split('\t')).filter(p => p[1] === 'device').map(p => p[0]);
  const usb = devs.find(d => !d.includes(':')), wifi = devs.find(d => d.includes(':'));
  if (kind === 'USB') return usb || fail('No phone found over USB.\n\nPlug in the cable and allow USB debugging on the phone.');
  if (wifi) return wifi;
  if (usb) {  // set up Wi-Fi through the cable; network mode lasts until the phone reboots
    const ip = (sh(`adb -s ${usb} shell ip -4 addr show wlan0`).match(/inet (\d+\.\d+\.\d+\.\d+)/) || [])[1];
    if (!ip) fail('The phone is not on Wi-Fi.');
    sh(`adb -s ${usb} tcpip 5555 >/dev/null; sleep 2`);
    st.wifiIp = ip;
  }
  if (!st.wifiIp) fail('Plug in USB once so Wi-Fi can be set up.');
  const target = st.wifiIp + ':5555';
  let r = sh(`adb connect ${target} 2>&1 || true`);
  if (/No route to host/.test(r)) {  // an adb server started before Local Network was granted stays blocked
    sh('adb kill-server; adb start-server >/dev/null 2>&1 || true');
    r = sh(`adb connect ${target} 2>&1 || true`);
  }
  if (!/connected to/.test(r)) fail(`Couldn't reach the phone over Wi-Fi (${r.trim()}).\n\nCheck the phone is on the same Wi-Fi, and that this app is allowed in System Settings › Privacy & Security › Local Network. Plugging in USB once also re-enables Wi-Fi mode after a phone reboot.`);
  return target;
}

// Rough on purpose: a 16 MB push plus 3 pings. The phone, not the link, limits fps (see design).
function speed(serial, kind) {
  const f = sh('mktemp -t jelly').trim();
  const out = sh(`head -c 16000000 /dev/urandom >${q(f)}; adb -s ${serial} push ${q(f)} /data/local/tmp/jelly-speed 2>&1; adb -s ${serial} shell rm -f /data/local/tmp/jelly-speed; rm -f ${q(f)}`);
  const r = { mbs: parseFloat((out.match(/([\d.]+) MB\/s/) || [])[1]) || 0, ping: 0 };
  if (kind === 'Wi-Fi') r.ping = parseFloat((sh(`ping -c 3 -q ${serial.split(':')[0]} 2>&1 || true`).match(/= [\d.]+\/([\d.]+)\//) || [])[1]) || 999;
  r.slow = r.mbs < 2 || r.ping >= 30;
  r.line = (kind === 'USB' ? `USB · ${r.mbs.toFixed(0)} MB/s` : `Wi-Fi · ${r.mbs.toFixed(0)} MB/s · ${r.ping.toFixed(0)} ms`) + (r.slow ? '  ⚠︎ slow link, may lag' : '');
  return r;
}
const recommend = (sp, mon) => (sp.mbs >= 8 && sp.ping < 30 && mon.scale > 1) ? 'High' : 'Standard';

function pick(items, prompt, def, opts = {}) {
  const defs = [].concat(def || []).filter(d => items.includes(d));
  const o = Object.assign({ withTitle: 'ScoobyJellyViewer', withPrompt: prompt, okButtonName: 'Next' }, opts);
  if (defs.length) o.defaultItems = defs; else if (!opts.multipleSelectionsAllowed) o.defaultItems = [items[0]];
  const r = app.chooseFromList(items, o);
  if (r === false) throw new Quit();
  return opts.multipleSelectionsAllowed ? r : r[0];
}

const tlabel = t => [t.name + ' —', t.connection, '· ' + t.monitor.split(' — ')[0], '· ' + t.show, '· ' + t.layout, '· ' + t.quality]
  .concat(t.options.map(o => '· ' + ({ [OPT_OFF]: 'Screen off', [OPT_DIM]: 'Dim', [OPT_KB]: 'Keyboard' }[o] || o))).join(' ');

// Pane sizes in points; second-screen pixels/density per quality (spec: Sizing).
function layoutPlan(a, mon) {
  let fr = mon.full;
  if (a.layout === 'Windows') {  // start below the menu bar, even where it auto-hides (visibleFrame then ignores it)
    const top = Math.max(mon.vis.y - mon.full.y, $.NSStatusBar.systemStatusBar.thickness);
    fr = { x: mon.vis.x, y: mon.full.y + top, w: mon.vis.w, h: mon.vis.y + mon.vis.h - (mon.full.y + top) };
  }
  const mirrorW = Math.round(fr.h * 480 / 854);
  const paneW = a.show === 'Both' ? fr.w - mirrorW : fr.w;
  let k = 1;
  if (a.quality === 'High') k = Math.min(mon.scale, 2560 / Math.max(paneW, fr.h), 1440 / Math.min(paneW, fr.h));  // encoder max 2560×1440
  const pw = Math.round(paneW * k / 8) * 8, ph = Math.round(fr.h * k / 8) * 8;  // scrcpy rounds the width anyway
  return { fr, mirrorW, paneW, pw, ph, dpi: Math.round(200 * pw / paneW), br: a.quality === 'High' ? (ph <= 1080 ? '16M' : '32M') : '8M' };
}

function scrcpyArgs(a, serial, p) {
  const both = a.show === 'Both';
  const base = ['-s', serial].concat(a.options.includes(OPT_KB) ? ['--keyboard=uhid'] : []);
  const geo = (x, w) => [`--window-x=${Math.round(p.fr.x + x)}`, `--window-y=${Math.round(p.fr.y)}`, `--window-width=${Math.round(w)}`, `--window-height=${Math.round(p.fr.h)}`];
  const style = a.layout === 'Windows' ? ['--window-borderless'] : both ? [] : ['--fullscreen'];  // Both + Full screen keeps title bars so Split View can tile them
  const out = [];
  if (a.show !== 'Second screen only')
    out.push(base.concat('--window-title=Jelly', geo(0, p.mirrorW), style));
  if (a.show !== 'Phone only')
    out.push(base.concat('--window-title=Jelly-desktop', `--new-display=${p.pw}x${p.ph}/${p.dpi}`, `--video-bit-rate=${p.br}`, geo(both ? p.mirrorW : 0, p.paneW), style, both ? ['--no-audio'] : []));
  // If the phone sleeps, the second screen switches off and unlocking doesn't wake it. These change a phone setting
  // and restore it on exit, so only the first instance gets them (two would restore each other's values).
  // --stay-awake only works while charging, so the timeout covers Wi-Fi sessions off the charger.
  out[0].push('--stay-awake', '--screen-off-timeout=86400');
  // Physical screen off, phone still awake: the mirror and the second screen keep running (tested in every mode).
  if (a.options.includes(OPT_OFF)) out[0].push('--turn-screen-off');
  return out.map(x => x.join(' '));
}

function waitFor(fn, secs) {
  for (let i = 0; i < secs * 5; i++) { try { const v = fn(); if (v) return v; } catch (e) {} delay(0.2); }
  return null;
}

function click(x, y) {  // a real mouse click; System Events' "click at" is ignored by the Split View picker
  for (const t of [$.kCGEventMouseMoved, $.kCGEventLeftMouseDown, $.kCGEventLeftMouseUp]) {
    $.CGEventPost($.kCGHIDEventTap, $.CGEventCreateMouseEvent(null, t, { x, y }, $.kCGMouseButtonLeft));
    delay(0.1);
  }
}

function splitView(p) {
  // System Events lumps both scrcpy processes together, so find the mirror by its title and raise it first.
  const found = waitFor(() => { for (const pr of SE.processes.whose({ name: 'scrcpy' })()) for (const w of pr.windows()) if (w.name() === 'Jelly') return [pr, w]; }, 5);
  if (!found) throw new Error('no "Jelly" window');
  const [pr, win] = found;
  for (let attempt = 1; ; attempt++) {
    try {
      win.actions['AXRaise'].perform(); pr.frontmost = true; delay(0.6);
      const proc = SE.processes.whose({ frontmost: true })[0];  // the lumped-together entry may have no menu bar; the frontmost one does
      const wm = proc.menuBars[0].menuBarItems.byName('Window');
      wm.click(); delay(0.3);
      const tile = wm.menus[0].menuItems.byName('Full Screen Tile');
      tile.click(); delay(0.3);
      tile.menus[0].menuItems.byName('Left of Screen').click(); delay(2);
      break;
    } catch (e) {
      if (attempt === 2) throw e;
      SE.keyCode(53); delay(1);  // Escape any half-open menu, then retry once
    }
  }
  click(p.fr.x + p.fr.w * 0.75, p.fr.y + p.fr.h * 0.45);  // scripts can't read the picker; our window's thumbnail sat here in testing
  delay(1.5);
  // No API sets the divider, and System Events mixes up the two scrcpy processes, so drag it like a person would.
  drag(p.fr.x + p.fr.w / 2, p.fr.y + p.fr.h / 2, p.fr.x + p.mirrorW);
}

function drag(x1, y, x2) {
  const ev = (t, x) => { $.CGEventPost($.kCGHIDEventTap, $.CGEventCreateMouseEvent(null, t, { x, y }, $.kCGMouseButtonLeft)); delay(0.03); };
  ev($.kCGEventMouseMoved, x1); delay(0.2);
  ev($.kCGEventLeftMouseDown, x1); delay(0.2);
  for (let i = 1; i <= 20; i++) ev($.kCGEventLeftMouseDragged, x1 + (x2 - x1) * i / 20);
  delay(0.2); ev($.kCGEventLeftMouseUp, x2);
}

function launch(a, serial, mon, mons, speedLine) {
  const p = layoutPlan(a, mon), cmds = scrcpyArgs(a, serial, p), pidf = DIR + '/pids';
  // Launching again stops the old session; wait for its status window to restore brightness before we read it.
  sh(`f=${q(pidf)}; if [ -f "$f" ]; then set -- $(cat "$f"); kill "$@" 2>/dev/null; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do kill -0 $1 2>/dev/null || break; sleep 0.1; done; fi; rm -f "$f"; true`);
  sh(`adb -s ${serial} shell input keyevent KEYCODE_WAKEUP || true`);
  const both = a.show === 'Both', name = mon.label.split(' — ')[0];
  const env = { SERIAL: serial, CONN: a.connection, SPEED: speedLine || '', DIM: a.options.includes(OPT_DIM) ? 1 : '',
    A: cmds[0], B: cmds[1] || '',
    MIRROR: a.show !== 'Second screen only' ? `${p.mirrorW}×${Math.round(p.fr.h)} · ${name}${both ? ' left' : ''}` : '',
    SECOND: a.show !== 'Phone only' ? `${p.pw}×${p.ph} @${p.dpi}dpi · ${p.br} · ${name}${both ? ' right' : ''}` : '' };
  sh('mkdir -p ' + q(DIR) + '; cat > ' + q(DIR + '/session.env') + ' <<\'EOF\'\n' + Object.entries(env).map(([k, v]) => `${k}=${q(v)}`).join('\n') + '\nEOF');
  sh(`open -a Terminal ${q(statusCommand())}`);
  const other = mons.find(m => m.label !== mon.label);  // keep the status window out of the way (and out of the Split View picker)
  if (other) try {
    const w = waitFor(() => SE.processes.byName('Terminal').windows().find(w => /ScoobyJellyViewer/.test(w.name())), 5);
    if (w) w.position = [other.vis.x + 30, other.vis.y + 30];
  } catch (e) {}
  const pids = waitFor(() => { const v = sh(`cat ${q(pidf)}`).trim().split(/\s+/).slice(1).map(Number); return v.length >= cmds.length && v; }, 15);
  // Still alive after 3 s = started. (scrcpy's file log only flushes on exit; System Events can't see borderless windows.)
  if (pids) delay(3);
  if (!pids || !waitFor(() => (sh(`kill -0 ${pids.join(' ')} && echo up || true`).includes('up')), 1))
    fail(`scrcpy didn't start. Logs are in:\n${DIR}`);
  if (a.show === 'Both' && a.layout === 'Full screen') {
    try {
      splitView(p);
      // The tiling clicks reach the phone as taps and wake its screen; scrcpy's MOD+o turns it off again.
      if (a.options.includes(OPT_OFF)) { delay(1); SE.keystroke('o', { using: 'command down' }); }
    }
    catch (e) { app.displayAlert('ScoobyJellyViewer', { message: `Couldn't switch to Split View (${e}).\n\nAllow "ScoobyJellyViewer" in System Settings › Privacy & Security › Accessibility, then launch again. The windows are open as normal windows for now.` }); }
  }
}

function main() {
  const st = loadState(), mons = monitors();
  let a, t = null;
  if (st.templates.length) {
    const labels = st.templates.map(tlabel), lastT = st.templates.find(x => x.name === st.last);
    const c = pick(labels.concat(NEW, EDIT), 'Pick a saved setup, or make a new one.', lastT ? tlabel(lastT) : NEW, { okButtonName: 'Launch' });
    if (c === EDIT) { sh(`open -e ${q(STATE)}`); return; }
    if (c !== NEW) t = st.templates[labels.indexOf(c)];
  }
  if (t) {
    a = Object.assign({}, t);
    if (!mons.some(m => m.label === a.monitor))  // the template itself stays unchanged
      a.monitor = mons.length === 1 ? mons[0].label : pick(mons.map(m => m.label), `"${t.name}" uses a monitor that isn't connected. Use which one?`);
    st.last = t.name;
    saveState(st);
    const serial = connect(a.connection, st);
    return launch(a, serial, mons.find(m => m.label === a.monitor), mons, speed(serial, a.connection).line);
  }
  const d = st.answers;
  a = { connection: pick(['USB', 'Wi-Fi'], 'Connect to the phone over?', d.connection) };
  const serial = connect(a.connection, st), sp = speed(serial, a.connection), head = sp.line + '\n\n';
  a.monitor = pick(mons.map(m => m.label), head + 'Which monitor?', d.monitor);
  const mon = mons.find(m => m.label === a.monitor), rec = recommend(sp, mon);
  a.show = pick(['Both', 'Phone only', 'Second screen only'], head + 'Show what?', d.show);
  a.layout = pick(['Full screen', 'Windows'], head + 'Layout? (Full screen = Split View when showing both)', d.layout);
  const ql = ['Standard', 'High'].map(x => x === rec ? x + ' (recommended)' : x);
  a.quality = pick(ql, head + 'Quality? (High is only sharper on Retina/5K screens)', ql.find(x => x.startsWith(d.quality || rec))).split(' ')[0];
  const opts = pick([OPT_OFF, OPT_DIM, OPT_KB, OPT_SAVE], head + 'Options (⌘-click for several, or none).\nScreen off = black, ⌘⇧O shows it again; Dim keeps it readable.', (d.options || []).filter(o => o !== OPT_SAVE),
    { multipleSelectionsAllowed: true, emptySelectionAllowed: true, okButtonName: 'Launch' });
  a.options = opts.filter(o => o !== OPT_SAVE);
  st.answers = Object.assign({}, a);
  if (opts.includes(OPT_SAVE)) {
    const name = app.displayDialog('Template name:', { defaultAnswer: st.last || '', buttons: ['Cancel', 'Save & Launch'], defaultButton: 'Save & Launch', withTitle: 'ScoobyJellyViewer' }).textReturned.trim();
    if (name) { st.templates = st.templates.filter(x => x.name !== name).concat(Object.assign({ name }, a)); st.last = name; }
  }
  saveState(st);
  launch(a, serial, mon, mons, sp.line);
}

function run() {
  try { main(); }
  catch (e) { if (!(e instanceof Quit) && e.errorNumber !== -128) app.displayAlert('ScoobyJellyViewer', { message: String(e), as: 'critical' }); }  // -128 = user pressed Cancel
}
