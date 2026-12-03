// Passive Spotify playlist Mix trace for Frida. Run against an already-open playlist.
// Hooks known 9.2.2 RVAs and visibility/layout changes on transition rows. Does not
// alter return values, preferences, playback, or UI state.
'use strict';

const moduleName = 'Spotify';
const image = Process.getModuleByName(moduleName);
const base = image.base;
const idaBase = ptr('0x100000000');
const targets = [
  ['MixButton.tap', '0x106fa7ef8'],
  ['MixButton.context', '0x106fa8b4c'],
  ['prompt.decision', '0x10695ea64'],
  ['prompt.history', '0x106962bc4'],
  ['prompt.load', '0x10695e6b0'],
  ['prompt.result', '0x10695ec0c'],
  ['prompt.metadata', '0x10695f120'],
  ['navigation.callback', '0x106fa8f1c'],
  ['route.decode', '0x10691dd5c'],
  ['editor.build', '0x106906994'],
  ['editor.controller', '0x10690d580'],
  ['editor.controller.init', '0x106909198'],
];

function emit(event, data) {
  send({ time: new Date().toISOString(), event, data });
}
function addr(ida) { return base.add(ptr(ida).sub(idaBase)); }
emit('attached', { pid: Process.id, base: base.toString(), version: 'Spotify 9.2.2 / IDA base 0x100000000' });
for (const [name, ida] of targets) {
  const at = addr(ida);
  try {
    Interceptor.attach(at, {
      onEnter(args) {
        const row = { ida, rva: at.sub(base).toString(), args: [] };
        // Swift functions here are observed as leaf events only: no memory reads,
        // backtraces, return-value edits, or Objective-C calls from the hook.
        for (let i = 0; i < 4; i++) row.args.push(args[i].toString());
        emit(name, row);
      },
      onLeave(retval) { emit(name + '.return', { retval: retval.toString() }); }
    });
  } catch (e) { emit('hook-error', { name, ida, error: String(e) }); }
}
