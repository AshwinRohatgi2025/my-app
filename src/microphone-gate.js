// The surrounding function supplies initial.enabled and initial.held.
// Ordinary capture is returned unchanged until the user enables this mode.
if (location.hostname !== "discord.com" && location.protocol !== "qrc:") return;
if (window.__lazycordMicrophoneGate) return;
const devices = navigator.mediaDevices;
const Context = window.AudioContext || window.webkitAudioContext;
if (!devices || typeof devices.getUserMedia !== "function" || !Context || typeof BroadcastChannel !== "function") return;
const originalCapture = devices.getUserMedia.bind(devices);
const rawTracks = new Set();
const gates = new Set();
const channel = new BroadcastChannel("lazycord-microphone-gate");
let inherited = initial;
try {
    if (window.top && window.top !== window && window.top.__lazycordMicrophoneGate)
        inherited = window.top.__lazycordMicrophoneGate.inspect();
} catch (_) {}
let enabled = Boolean(inherited.enabled);
let held = Boolean(inherited.held);
let pending = 0;
function rawCount() {
    for (const track of rawTracks) if (track.readyState === "ended") rawTracks.delete(track);
    return rawTracks.size;
}
function applyGate(gate) {
    // Change the gain only: Discord retains control of track.enabled/mute.
    const value = enabled && !held ? 0 : 1;
    gate.gain.gain.setValueAtTime(value, gate.context.currentTime);
}
function childControllers() {
    const controllers = [];
    for (const frame of Array.from(window.frames || [])) {
        try { if (frame.__lazycordMicrophoneGate) controllers.push(frame.__lazycordMicrophoneGate); }
        catch (_) { /* Different-origin frames retain normal browser isolation. */ }
    }
    return controllers;
}
window.__lazycordMicrophoneGate = Object.freeze({
    canEnable() {
        return pending === 0 && rawCount() === 0 && childControllers().every(child => child.canEnable());
    },
    configure(nextEnabled, nextHeld) {
        if (nextEnabled && !enabled && !this.canEnable()) return false;
        enabled = Boolean(nextEnabled);
        held = Boolean(nextHeld);
        for (const gate of gates) applyGate(gate);
        for (const child of childControllers()) child.configure(enabled, held);
        if (window.top === window) channel.postMessage({enabled, held});
        return true;
    },
    inspect() { return {enabled, held, raw: rawCount(), gated: gates.size, pending}; }
});
// BroadcastChannel reaches same-origin frames even through a different-origin
// ancestor. Such a frame cannot retain a raw microphone when gating is enabled.
channel.onmessage = ({data}) => {
    if (!data || typeof data.enabled !== "boolean" || typeof data.held !== "boolean") return;
    if (data.enabled && !enabled) {
        for (const track of rawTracks) track.stop();
        rawTracks.clear();
    }
    enabled = data.enabled;
    held = data.held;
    for (const gate of gates) applyGate(gate);
};
devices.getUserMedia = async function(...args) {
    ++pending;
    let captured;
    try { captured = await originalCapture(...args); }
    finally { --pending; }
    const audio = captured.getAudioTracks();
    if (!audio.length) return captured;
    if (!enabled) {
        for (const track of audio) rawTracks.add(track);
        return captured;
    }
    let context;
    let gate;
    let cleanup;
    try {
        context = new Context({latencyHint: "interactive"});
        const source = context.createMediaStreamSource(new MediaStream(audio));
        const gain = context.createGain();
        const destination = context.createMediaStreamDestination();
        gate = {context, gain};
        gates.add(gate);
        applyGate(gate);
        source.connect(gain);
        gain.connect(destination);
        const outputs = new Set();
        let closed = false;
        cleanup = () => {
            if (closed) return;
            closed = true;
            gates.delete(gate);
            for (const output of [...outputs]) output.stop();
            for (const track of audio) track.stop();
            source.disconnect(); gain.disconnect();
            context.close().catch(() => {});
        };
        function manageOutput(track) {
            outputs.add(track);
            const stop = track.stop.bind(track);
            const clone = track.clone.bind(track);
            track.stop = () => {
                stop(); outputs.delete(track);
                if (!outputs.size) cleanup();
            };
            track.clone = () => manageOutput(clone());
            track.addEventListener("ended", () => {
                outputs.delete(track);
                if (!outputs.size) cleanup();
            }, {once: true});
            return track;
        }
        for (const track of audio) track.addEventListener("ended", () => cleanup(), {once: true});
        const output = new MediaStream([
            ...destination.stream.getAudioTracks().map(manageOutput),
            ...captured.getVideoTracks()
        ]);
        await context.resume();
        if (context.state !== "running") throw new Error("The microphone gate could not start.");
        // A key release during asynchronous initialization must take effect.
        applyGate(gate);
        return output;
    } catch (error) {
        // Never return the raw microphone as a fallback while this mode is on.
        if (cleanup) cleanup();
        else {
            if (gate) gates.delete(gate);
            if (context) context.close().catch(() => {});
        }
        for (const track of captured.getTracks()) track.stop();
        throw error;
    }
};
