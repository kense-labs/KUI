const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {chromium} = require("playwright");
const dir=process.argv[2];
(async()=>{
    const browser=await chromium.launch();
    try {
        const page=await browser.newPage();
        await page.route("http://kgpui.test/*",r=>{
            const file=new URL(r.request().url()).pathname;
            if(file==="/browser.js") return r.fulfill({path:path.join(__dirname,"hosts/browser.js"),contentType:"text/javascript"});
            if(file==="/clip.wasm") return r.fulfill({path:path.join(dir,"clip.wasm"),contentType:"application/wasm"});
            return r.fulfill({body:"<!doctype html>",contentType:"text/html"});
        });
        await page.goto("http://kgpui.test/");
        const result=await page.evaluate(async()=>{
            const {run}=await import("/browser.js");
            const wasm=await WebAssembly.compileStreaming(fetch("/clip.wasm"));
            const trace=run(wasm,["--trace"]).trim();
            const metrics=[];
            for (const line of trace.split("\n")) {
                const [xml,rgba]=line.split(" ");
                const image=new Image();
                image.src="data:image/svg+xml;base64,"+xml;
                await image.decode();
                const ctx=new OffscreenCanvas(64,64).getContext("2d");
                ctx.drawImage(image,0,0);
                const reference=ctx.getImageData(0,0,64,64).data;
                const bytes=Uint8Array.from(atob(rgba),v=>v.charCodeAt(0));
                let total=0,large=0;
                for(let i=0;i<reference.length;i++){
                    const channel=(p)=> i%4===3?p[i]:p[i]*p[i|3]/255;
                    const delta=Math.abs(channel(bytes)-channel(reference));
                    total+=delta;
                    if(delta>64) large++;
                }
                metrics.push({mean:total/reference.length,large});
            }
            return {trace,metrics};
        });
        assert.ok(result.trace===fs.readFileSync(path.join(dir,"clip.txt"),"utf8").trim(),"native/WASM SVG clip drift");
        assert.equal(result.metrics.length,9);
        console.log("SVG clip scenes vs Chromium",result.metrics);
        for(const row of result.metrics) assert.ok(row.mean<1 && row.large<8,JSON.stringify(row));
    } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
