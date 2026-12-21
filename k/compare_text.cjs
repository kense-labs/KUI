// Test actual WASM hit testing and highlight boxes against browser ranges.
const assert = require("node:assert/strict");
const fs = require("node:fs");

module.exports = async function compareText(page, file) {
    const cases = fs.readFileSync(file,"utf8").trim().split("\n").map(line=>{
        const rtl=line.startsWith("rtl|");
        const [text,cells] = (rtl?line.slice(4):line).split("|");
        return {text, rtl, cells: cells.trim().split(" ").map(Number)};
    });
    assert.ok(cases.filter(c=>c.rtl).length>=355 && cases.filter(c=>!c.rtl).length>=357);
    const rows = await page.evaluate(async cases=>{
        const {run} = await import("./browser.js");
        const {createLineMeter} = await import("./geometry.js");
        const measure = createLineMeter("500 14px KUI, system-ui");
        const module = await WebAssembly.compileStreaming(fetch("./field.wasm"));
        const result = [];
        for (const {text,rtl} of cases) {
            const boundaries = run(module,[text]).trim().split("\n").map(Number);
            const encoded = measure(text,boundaries,rtl);
            const data = new DataView(Uint8Array.from(atob(encoded), c=>c.charCodeAt(0)).buffer);
            const cells = [];
            for (let i=0; i<boundaries.length-1; i++) {
                const a = data.getUint32(i*8,true)/1000;
                const b = data.getUint32(i*8+4,true)/1000;
                if (a===b) throw Error("Empty cluster "+text+" "+i);
                for (const [t,expected] of [[0.2,boundaries[i]],[0.8,boundaries[i+1]]]) {
                    const x = Math.round((36+a+(b-a)*t)*1000);
                    const at = Number(run(module,[text,0,0,1,0,x,50000,encoded,rtl?"rtl":"ltr"]));
                    if (at!==expected) throw Error("Drop "+text+" "+i+" got "+at+" expected "+expected);
                }
                cells.push({x:Math.min(a,b),index:a>b?-1-i:i});
            }
            if (!rtl && text==="abc אבג 12 B") {
                const trace = run(module,[text,2,5,1,0,-1,-1,encoded]);
                const fills = trace.split("\n").map(l=>l.split(" ")).filter(f=>f[11]==="fill" && +f[7]===20);
                if (fills.length!==2 || +fills[0][4]+ +fills[0][6]>=+fills[1][4]) throw Error("Noncontiguous selection "+trace);
            }
            result.push(cells.sort((a,b)=>a.x-b.x).map(c=>c.index));
        }
        return result;
    },cases);
    for(const [i,row] of rows.entries()) assert.deepEqual(row,cases[i].cells,cases[i].text);
    console.log("Core Text / Chromium visual order and WASM drop positions passed", rows.length);
};
