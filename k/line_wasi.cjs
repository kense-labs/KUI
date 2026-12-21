// Replay the scalar corpus over WASI stdin. Chromium exercises the editor
// and grid separately through layout_browser.cjs and web_test.cjs.
const {WASI} = require("node:wasi");
const {readFileSync} = require("node:fs");
const wasi = new WASI({version: "preview1", args: [process.argv[2]]});
const program = new WebAssembly.Module(readFileSync(process.argv[2]));
const instance = new WebAssembly.Instance(program, {wasi_snapshot_preview1: wasi.wasiImport});
process.exitCode = wasi.start(instance);
