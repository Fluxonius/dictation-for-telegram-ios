// Recognition of one utterance at a time. Interim guesses replace each other.
// A final decode is queued after all preceding work, including on manual stop.
export class Dictation {
  constructor({update, level, error}) {
    Object.assign(this, {update, level, error});
    this.context = new AudioContext();
    this.parts = [];
    this.lead = [];
    this.queue = Promise.resolve();
    this.serial = 0;
    this.busy = 0;
    this.pending = null;
  }

  async start(example, ended) {
    const ctx = this.context;
    await ctx.resume();
    if (this.stopping) return;
    if (example) {
      const response = await fetch('example.wav');
      const buffer = await ctx.decodeAudioData(await response.arrayBuffer());
      if (this.stopping) return;
      this.source = ctx.createBufferSource();
      this.source.buffer = buffer;
    } else {
      const stream = await navigator.mediaDevices.getUserMedia({audio: {channelCount: 1, echoCancellation: true}});
      if (this.stopping) { stream.getTracks().forEach(track => track.stop()); return; }
      this.stream = stream;
      stream.getAudioTracks()[0].onended = ended;
      this.source = ctx.createMediaStreamSource(stream);
    }
    await ctx.audioWorklet.addModule('capture.js');
    if (this.stopping) return;
    this.node = new AudioWorkletNode(ctx, 'voice-capture');
    this.node.port.onmessage = ({data}) => {
      if (data === 'flushed') this.flushed?.();
      else this.consume(data);
    };
    this.source.connect(this.node);
    this.node.connect(ctx.destination); // The worklet outputs silence.
    if (example) {
      this.source.connect(ctx.destination);
      this.source.onended = ended;
      this.source.start();
    }
  }

  consume(packet) {
    let squares = 0;
    for (const sample of packet) squares += (sample / 32768) ** 2;
    const db = 10 * Math.log10(squares / packet.length + 1e-10);
    this.level(Math.max(0, Math.min(1, (db + 50) / 40)));
    const voiced = db > -49;
    if (!this.parts.length && !voiced) {
      this.lead.push(packet);
      if (this.lead.length > 3) this.lead.shift();
      return;
    }
    if (!this.parts.length) {
      this.parts.push(...this.lead); this.lead = [];
      this.voiced = this.quiet = 0;
    }
    this.parts.push(packet);
    if (voiced) { this.voiced++; this.quiet = 0; } else this.quiet++;
    if (this.quiet >= 8 || this.parts.length >= 145) this.seal();
    else if (this.voiced >= 5 && this.parts.length % 10 === 0 && !this.busy)
      this.decode(false);
  }

  seal() {
    if (this.voiced >= 3 && this.parts.length) this.decode(true);
    this.parts = []; this.serial++;
  }

  decode(final) {
    const id = this.serial;
    const samples = new Int16Array(this.parts.reduce((n, p) => n + p.length, 0));
    let offset = 0;
    for (const p of this.parts) { samples.set(p, offset); offset += p.length; }
    this.busy++;
    this.queue = this.queue.then(async () => {
      const response = await fetch('/transcribe', {method:'POST',
        headers:{'Content-Type':'application/octet-stream'},body:samples,signal:AbortSignal.timeout(35000)});
      if (!response.ok) throw Error('Speech recognition failed. Try again.');
      const {text} = await response.json();
      this.update(id, text, final);
    }).catch(() => this.error('This phrase could not be transcribed. Your earlier text is saved.'))
      .finally(() => this.busy--);
  }

  async stop() {
    this.stopping = true;
    if (this.source) { this.source.onended = null; this.source.disconnect(); }
    this.stream?.getTracks().forEach(track => track.stop());
    if (this.node) {
      await new Promise(resolve => {
        const timeout = setTimeout(resolve, 300);
        this.flushed = () => {clearTimeout(timeout); resolve();};
        this.node.port.postMessage('flush');
      });
      this.node.port.onmessage = null;
      this.node.disconnect();
    }
    this.seal();
    if (this.context.state !== 'closed') await this.context.close();
    await this.queue;
  }
}
