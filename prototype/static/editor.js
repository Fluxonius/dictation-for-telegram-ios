import {Dictation} from './dictation.js';

const $ = s => document.querySelector(s);
const editor = $('article');
const idle = $('#idle'), record = $('#record'), stop = $('#stop'), example = $('#example');
const key = 'telegram-dictation.draft.v1';
try { const stored = localStorage.getItem(key); if (stored) editor.innerHTML = stored; } catch {}
const history = [editor.innerHTML];
let index = 0, range = null, active = null, timer;
function remember() {
  const value = editor.innerHTML;
  if (history[index] !== value) {
    history.splice(++index); history.push(value);
    if (history.length > 100) { history.shift(); index--; }
  }
  $('#undo').disabled = index === 0;
  $('#redo').disabled = index === history.length - 1;
  try {localStorage.setItem(key, value);} catch {}
}
function restore(n) {
  if (active || n < 0 || n >= history.length) return;
  index = n; editor.innerHTML = history[n]; range = null; remember();
}
remember();
$('#undo').onclick = () => restore(index-1);
$('#redo').onclick = () => restore(index+1);
editor.oninput = remember;
editor.addEventListener('paste', e => {
  e.preventDefault();
  document.execCommand('insertText', false, e.clipboardData.getData('text/plain'));
});
editor.addEventListener('keydown', e => {
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') {
    e.preventDefault(); restore(index + (e.shiftKey ? 1 : -1));
  }
});
function inEditor(r) { return r && editor.contains(r.commonAncestorContainer); }
document.addEventListener('selectionchange', () => {
  const sel = getSelection();
  if (!active && sel.rangeCount && inEditor(sel.getRangeAt(0))) range = sel.getRangeAt(0).cloneRange();
});
function insertionPoint() {
  if (inEditor(range)) { const r = range.cloneRange(); r.collapse(false); return r; }
  const r = document.createRange();
  const blank = [...editor.querySelectorAll('p')].find(p => !p.textContent.trim());
  r.selectNodeContents(blank || editor); r.collapse(Boolean(blank)); return r;
}
function notice(text) {
  clearTimeout(timer);
  $('#notice').textContent = text; $('#notice').hidden = !text;
  if (text) timer = setTimeout(() => {$('#notice').hidden = true;}, 6000);
}
function display(s) {
  const entries = [...s.words.values()].filter(x => x.text);
  const text = entries.map(x => x.text).join(' ');
  s.marker.replaceChildren();
  if (text) {
    const prefix = /[\p{L}\p{N}]$/u.test(s.before) && /^[\p{L}\p{N}]/u.test(text) ? ' ' : '';
    const words = text.match(/^(.*?)(\S+)$/s);
    const latest = document.createElement('span');
    latest.className = 'latest'; latest.textContent = words?.[2] || '';
    s.marker.append(document.createTextNode(prefix+(words?.[1] || text)),latest);
  }
  const caret = document.createElement('span'); caret.className = 'at-cursor'; s.marker.append(caret);
  if (s.marker.getBoundingClientRect().bottom > $('#scroll').getBoundingClientRect().bottom - 4)
    s.marker.scrollIntoView({block:'nearest'});
}
function animate(s) {
  const bars = [...record.querySelectorAll('b')];
  let prev = performance.now(), phase = 0, smoothed = 0;
  const heights = [3.5,3.5,3.5], velocities = [0,0,0];
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  function tick(now) {
    if (active !== s) return;
    const dt = Math.min(.035,(now-prev)/1000); prev = now;
    smoothed += (s.level-smoothed)*Math.min(1,dt*(s.level>smoothed?10:4));
    phase += dt*7;
    bars.forEach((b,i) => {
      const sway = .5+.5*Math.sin(phase*[1,1.37,.83][i]+2.1*i);
      const target = 3.5 + 18.5*Math.pow(smoothed,.7)*[.78,1,.68][i]*(.45+.55*sway);
      velocities[i] += (260*(target-heights[i])-22*velocities[i])*dt;
      heights[i] += velocities[i]*dt;
      b.style.height = (reduced ? 7 : heights[i])+'px';
    });
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
}

async function start(useExample) {
  if (active) return;
  if (!window.AudioContext || (!useExample && !navigator.mediaDevices?.getUserMedia)) {
    notice('Open the prototype on localhost in Chrome or Safari to use your microphone.'); return;
  }
  const r = insertionPoint();
  const line = (r.startContainer.nodeType === 1 ? r.startContainer : r.startContainer.parentElement).closest('p,h1,li,div') || editor;
  const before = r.cloneRange(), after = r.cloneRange();
  before.selectNodeContents(line); before.setEnd(r.startContainer,r.startOffset);
  after.selectNodeContents(line); after.setStart(r.startContainer,r.startOffset);
  const s = {marker:document.createElement('span'),before:before.toString(),after:after.toString(),words:new Map(),level:0};
  try {
    s.voice = new Dictation({update(id,text,final) {
      if (s !== active) return;
      if (text || !final) s.words.set(id,{text});
      display(s);
    },level(v){s.level=v;},error:notice});
  } catch {notice('The browser could not start an audio session.');return;}
  active = s; notice(''); r.insertNode(s.marker);
  editor.contentEditable = 'false';
  idle.hidden = true; record.hidden = false; stop.disabled = false;
  example.disabled = $('#undo').disabled = $('#redo').disabled = true;
  display(s); animate(s);
  try {await s.voice.start(useExample, () => {if (active === s) finish();});}
  catch (e) {
    if (active !== s || s.finishing) return;
    notice(e.name==='NotAllowedError' ? 'Allow microphone access in your browser or try the voice sample.' :
      e.name==='NotFoundError' ? 'No microphone found. Try the voice sample.' : 'Audio could not start. Try again.');
    await finish();
  }
}
async function finish() {
  const s = active;
  if (!s || s.finishing) return;
  s.finishing = true; stop.disabled = true; record.setAttribute('aria-busy','true');
  try {await s.voice.stop();} finally {
    let value = s.marker.textContent;
    const pad = value && /[\p{L}\p{N}]/u.test(s.after[0] || '') ? ' ' : '';
    const node = document.createTextNode(value + pad);
    s.marker.replaceWith(node);
    const r = document.createRange(); r.setStart(node,value.length); r.collapse(true);
    active = null; range = r.cloneRange();
    editor.contentEditable = 'true';
    idle.hidden = false; record.hidden = true; record.removeAttribute('aria-busy');
    example.disabled = false; remember();
    editor.focus({preventScroll:true}); const sel = getSelection();sel.removeAllRanges();sel.addRange(r);
  }
}
for (const el of [$('#mic'),example,stop]) el.addEventListener('mousedown', e => e.preventDefault());
$('#mic').onclick = () => start(false);
example.onclick = () => start(true);
stop.onclick = finish;
document.addEventListener('keydown',e=>{if(e.key==='Escape' && active)finish();});
document.addEventListener('visibilitychange',()=>{if(document.hidden && active)finish();});
$('#send').onclick = () => {
  if (active) return;
  $('#previewText').innerHTML = editor.innerHTML;
  $('#preview').showModal();
};
$('#back').onclick = () => $('#preview').close();
function viewport() {
  if (window.visualViewport) document.documentElement.style.setProperty('--usable',visualViewport.height+'px');
}
window.visualViewport?.addEventListener('resize',viewport); viewport();
