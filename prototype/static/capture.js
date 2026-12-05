// Feed 100 ms of mono 16 kHz PCM at a time, independent of the device rate.
class VoiceCapture extends AudioWorkletProcessor {
  constructor() {
    super();
    this.packet = new Int16Array(1600);
    this.index = 0;
    this.phase = this.sum = this.count = 0;
    this.running = true;
    this.port.onmessage = () => {
      this.running = false;
      if (this.index) this.port.postMessage(this.packet.slice(0, this.index));
      this.port.postMessage('flushed');
    };
  }
  process(inputs) {
    if (!this.running) return false;
    for (const sample of inputs[0][0] || []) {
      this.sum += sample;
      this.count++;
      this.phase += 16000;
      if (this.phase < sampleRate) continue;
      this.phase -= sampleRate;
      this.packet[this.index++] = Math.round(Math.max(-1, Math.min(1, this.sum / this.count)) * 32767);
      this.sum = this.count = 0;
      if (this.index === this.packet.length) {
        this.port.postMessage(this.packet, [this.packet.buffer]);
        this.packet = new Int16Array(1600);
        this.index = 0;
      }
    }
    return true;
  }
}
registerProcessor('voice-capture', VoiceCapture);
