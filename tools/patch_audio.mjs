// Makes the engine's sound scripts talk less: node tools/patch_audio.mjs <folder with the export>
//
// Without threads every message from the sound system interrupts the game. Out of the box each
// playing sound reports its position 344 times a second, which nothing here reads, and the output
// asks for more sound just as often. On a slow computer that costs a good part of the frame rate.
import { readFileSync, writeFileSync } from 'node:fs';

const folder = process.argv[2];
const patch = (name, pairs) => {
  let text = readFileSync(`${folder}/${name}`, 'utf8');
  for (const [from, to] of pairs) {
    if (text.split(from).length !== 2) throw new Error(`${name} has changed; adapt tools/patch_audio.mjs`);
    text = text.replace(from, () => to);
  }
  writeFileSync(`${folder}/${name}`, text);
};

patch('index.audio.position.worklet.js', [
  ["this.port.postMessage({ type: 'position'", "if (this.position % 16384 === 0) this.port.postMessage({ type: 'position'"],
]);
// Ask for 1024 samples at a time, or right away when the supply runs out.
patch('index.audio.worklet.js', [
  ['this.output_buffer = new Float32Array();', 'this.output_buffer = new Float32Array();\n\t\tthis.used = 0;'],
  ["this.port.postMessage({ 'cmd': 'read', 'data': chunk });", `this.used += chunk;
					if (this.used >= 8 * chunk || this.output.data_left() < 2 * chunk) {
						this.port.postMessage({ 'cmd': 'read', 'data': this.used });
						this.used = 0;
					}`],
]);
