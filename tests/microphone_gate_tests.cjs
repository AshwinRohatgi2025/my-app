const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../src/microphone-gate.js'), 'utf8');
let passed = 0;
class Track extends EventTarget {
  constructor(kind = 'audio') { super(); this.kind = kind; this.readyState = 'live'; this.enabled = true; }
  stop() { this.readyState = 'ended'; }
  clone() { const t = new Track(this.kind); t.enabled = this.enabled; return t; }
}
class Stream {
  constructor(tracks) { this.tracks = tracks; }
  getTracks() { return [...this.tracks]; }
  getAudioTracks() { return this.tracks.filter(t => t.kind === 'audio'); }
  getVideoTracks() { return this.tracks.filter(t => t.kind === 'video'); }
}
function fixture(options = {}) {
  const captured = [], gains = [], contexts = [];
  let failResume = false;
  let resumeWait = null;
  let captureWait = null;
  class AudioContext {
    constructor() { this.state = 'suspended'; this.currentTime = 0; contexts.push(this); }
    createGain() {
      const param = {value: undefined, setValueAtTime(v) { this.value = v; }};
      const gain = {gain: param, connect() {}, disconnect() {}}; gains.push(gain); return gain;
    }
    createMediaStreamSource() { return {connect() {}, disconnect() {}}; }
    createMediaStreamDestination() { return {stream: new Stream([new Track()])}; }
    async resume() {
      if (resumeWait) await resumeWait;
      if (failResume) throw new Error('audio context refused');
      this.state = 'running';
    }
    async close() { this.state = 'closed'; }
  }
  const original = async ({audio = true, video = false} = {}) => {
    if (captureWait) await captureWait;
    const stream = new Stream([...(audio ? [new Track()] : []), ...(video ? [new Track('video')] : [])]);
    captured.push(stream); return stream;
  };
  const peers = options.parent ? options.parent.channelGroup : new Set();
  class BroadcastChannel {
    constructor() { peers.add(this); }
    postMessage(data) { for (const peer of peers) if (peer !== this) queueMicrotask(() => peer.onmessage?.({data})); }
    close() { peers.delete(this); }
  }
  const sandbox = {location: {hostname: options.host ?? 'discord.com', protocol: 'https:'},
    window: {AudioContext, frames: [], channelGroup: peers}, BroadcastChannel, navigator: {mediaDevices: {getUserMedia: original}}, MediaStream: Stream};
  sandbox.window.top = options.parent || sandbox.window;
  vm.runInNewContext(`(function(initial){${source}\n})(${JSON.stringify({enabled: !!options.enabled, held: !!options.held})})`, sandbox);
  return {sandbox, original, captured, gains, contexts,
    gate: sandbox.window.__lazycordMicrophoneGate,
    capture: (...args) => sandbox.navigator.mediaDevices.getUserMedia(...args),
    refuseAudio() { failResume = true; }, waitForCapture(p) { captureWait = p; }, waitForResume(p) { resumeWait = p; }};
}
async function test(name, work) { await work(); ++passed; process.stdout.write(`PASS ${name}\n`); }
(async () => {
  await test('disabled mode returns the original capture unchanged', async () => {
    const f = fixture(); const result = await f.capture({audio: true});
    assert.equal(result, f.captured[0]); assert.equal(f.gains.length, 0);
  });
  await test('an active raw microphone prevents late activation', async () => {
    const f = fixture(); const stream = await f.capture({audio: true});
    assert.equal(f.gate.canEnable(), false); assert.equal(f.gate.configure(true, false), false);
    stream.getAudioTracks()[0].stop();
    assert.equal(f.gate.canEnable(), true); assert.equal(f.gate.configure(true, false), true);
  });
  await test('pending raw capture also prevents late activation', async () => {
    const f = fixture(); let release;
    f.waitForCapture(new Promise(r => { release = r; })); const pending = f.capture({audio: true});
    assert.equal(f.gate.configure(true, false), false); release();
    assert.equal(await pending, f.captured[0]);
  });
  await test('enabled capture starts muted, opens only on hold, and mutes on release', async () => {
    const f = fixture({enabled: true}); await f.capture({audio: true});
    assert.equal(f.gains[0].gain.value, 0);
    f.gate.configure(true, true); assert.equal(f.gains[0].gain.value, 1);
    f.gate.configure(true, false); assert.equal(f.gains[0].gain.value, 0);
  });
  await test('Discord mute remains authoritative while the hotkey is held', async () => {
    const f = fixture({enabled: true}); const stream = await f.capture({audio: true});
    const track = stream.getAudioTracks()[0]; track.enabled = false;
    f.gate.configure(true, true); assert.equal(track.enabled, false);
    f.gate.configure(true, false); assert.equal(track.enabled, false);
  });
  await test('camera tracks are preserved and video-only capture is unchanged', async () => {
    const f = fixture({enabled: true}); const combined = await f.capture({audio: true, video: true});
    assert.equal(combined.getVideoTracks()[0], f.captured[0].getVideoTracks()[0]);
    const video = await f.capture({audio: false, video: true}); assert.equal(video, f.captured[1]);
  });
  await test('stopping a clone last releases the original microphone and context', async () => {
    const f = fixture({enabled: true}); const stream = await f.capture({audio: true});
    const track = stream.getAudioTracks()[0]; const clone = track.clone(); track.stop();
    assert.equal(f.captured[0].getAudioTracks()[0].readyState, 'live');
    clone.stop(); assert.equal(f.captured[0].getAudioTracks()[0].readyState, 'ended');
    assert.equal(f.contexts[0].state, 'closed'); assert.equal(f.gate.inspect().gated, 0);
  });
  await test('an audio processing failure rejects rather than returning raw audio', async () => {
    const f = fixture({enabled: true}); f.refuseAudio();
    await assert.rejects(() => f.capture({audio: true, video: true}), /refused/);
    assert(f.captured[0].getTracks().every(t => t.readyState === 'ended'));
    assert.equal(f.gate.inspect().gated, 0);
  });
  await test('a release during audio initialization still mutes the result', async () => {
    const f = fixture({enabled: true, held: true}); let resume;
    f.waitForResume(new Promise(r => { resume = r; })); const pending = f.capture({audio: true});
    await new Promise(r => setImmediate(r)); f.gate.configure(true, false); resume(); await pending;
    assert.equal(f.gains[0].gain.value, 0);
  });
  await test('disabling the mode restores gain without overriding Discord mute', async () => {
    const f = fixture({enabled: true}); const stream = await f.capture({audio: true});
    stream.getAudioTracks()[0].enabled = false; f.gate.configure(false, false);
    assert.equal(f.gains[0].gain.value, 1); assert.equal(stream.getAudioTracks()[0].enabled, false);
  });
  await test('existing microphones in first-party child frames prevent activation', async () => {
    const parent = fixture(); const child = fixture({parent: parent.sandbox.window});
    parent.sandbox.window.frames.push(child.sandbox.window);
    await child.capture({audio: true});
    assert.equal(parent.gate.canEnable(), false);
    assert.equal(parent.gate.configure(true, false), false);
  });
  await test('new first-party frames inherit gating and receive hold/release updates', async () => {
    const parent = fixture({enabled: true}); const child = fixture({parent: parent.sandbox.window});
    parent.sandbox.window.frames.push(child.sandbox.window);
    await child.capture({audio: true}); assert.equal(child.gains[0].gain.value, 0);
    parent.gate.configure(true, true); assert.equal(child.gains[0].gain.value, 1);
    parent.gate.configure(true, false); assert.equal(child.gains[0].gain.value, 0);
    parent.gate.configure(false, false); assert.equal(child.gains[0].gain.value, 1);
  });
  await test('an inaccessible first-party descendant receives release updates', async () => {
    const parent = fixture({enabled: true}); const descendant = fixture({parent: parent.sandbox.window});
    await descendant.capture({audio: true});
    parent.gate.configure(true, true); await Promise.resolve(); assert.equal(descendant.gains[0].gain.value, 1);
    parent.gate.configure(true, false); await Promise.resolve(); assert.equal(descendant.gains[0].gain.value, 0);
  });
  await test('a hidden raw microphone is stopped when mode activation reaches it', async () => {
    const parent = fixture(); const descendant = fixture({parent: parent.sandbox.window});
    const raw = await descendant.capture({audio: true});
    parent.gate.configure(true, false); await Promise.resolve();
    assert.equal(raw.getAudioTracks()[0].readyState, 'ended');
    assert.equal(descendant.gate.inspect().enabled, true);
  });
  await test('external account providers are never modified', async () => {
    const f = fixture({host: 'accounts.example.test'});
    assert.equal(f.gate, undefined); assert.equal(f.sandbox.navigator.mediaDevices.getUserMedia, f.original);
  });
  process.stdout.write(`Totals: ${passed} passed, 0 failed\n`);
})().catch(error => { process.stderr.write(`${error.stack}\n`); process.exitCode = 1; });
