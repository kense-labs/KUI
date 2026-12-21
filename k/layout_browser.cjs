// Keep the browser's stdout trace on the same protocol as the K executable.
const {chromium} = require("playwright");
const path = require("node:path");

(async () => {
    const browser = await chromium.launch({headless:true});
    try {
        const page = await browser.newPage();
        await page.route("http://kgpui.test/*", route => {
            switch (new URL(route.request().url()).pathname) {
                case "/browser.js":
                    return route.fulfill({path:path.join(__dirname,"hosts/browser.js"),contentType:"text/javascript"});
                case "/layout.wasm":
                    return route.fulfill({path:process.argv[2],contentType:"application/wasm"});
                default:
                    return route.fulfill({body:"<!doctype html>",contentType:"text/html"});
            }
        });
        await page.goto("http://kgpui.test/");
        const trace = await page.evaluate(async checkBaselines => {
            const {run, textBaseline} = await import("/browser.js");
            const module = await WebAssembly.compileStreaming(fetch("/layout.wasm"));
            if (checkBaselines) {
                const canvas = document.createElement("canvas");
                canvas.width = 100;
                canvas.height = 60;
                const ctx = canvas.getContext("2d");
                const fonts = ["14px sans-serif", "28px sans-serif"];
                const offsets = fonts.map((font,i) =>
                    String(Math.round(textBaseline(ctx,font,20*(i+1))*1000)));
                const tops = run(module,offsets).trim().split(" ").map(Number);
                if (tops.length !== 2 || !tops.every(Number.isFinite))
                    throw new Error("Invalid baseline geometry");
                ctx.textBaseline = "middle";
                const bottom = fonts.map((font,i) => {
                    ctx.font = font;
                    ctx.fillText("H",50*i,tops[i]+10*(i+1));
                    const pixels = ctx.getImageData(50*i,0,40,60).data;
                    for (let j=pixels.length-1; j>=0; j-=4)
                        if (pixels[j]>120) return Math.floor(j/160);
                    throw new Error("Missing baseline ink");
                });
                if (Math.abs(bottom[0]-bottom[1])>1)
                    throw new Error("Canvas baseline mismatch " + bottom);
            }
            return run(module,[]);
        },path.basename(process.argv[2])==="position_test.wasm");
        process.stdout.write(trace);
    } finally { await browser.close(); }
})().catch(error => {console.error(error); process.exitCode = 1;});
