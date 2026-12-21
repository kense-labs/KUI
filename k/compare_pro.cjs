// Use the original registry SVG, independently of the path-data generator.
const {chromium} = require("playwright");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname,"../registry/src/primitives/pro_icons.rs"),"utf8");
const icons = [...source.split("fn color_key")[0].matchAll(/Self::(\w+) =>\s*\{\s*r##"(.*?)"##/gs)]
    .map(([,name,body])=>({name,body}));
const native = fs.readFileSync(process.argv[2],"utf8").trim().split("\n");
const reference=fs.readFileSync(process.argv[4]).toString("base64");
const out = path.dirname(process.argv[2]);
const wasm = fs.readFileSync(process.argv[3]);
assert.equal(native.length,icons.length);
assert.ok(icons.length>0);

(async () => {
    const browser = await chromium.launch({headless:true});
    try {
        const page = await browser.newPage();
        await page.route("http://kgpui.test/*", route => {
            const name = new URL(route.request().url()).pathname;
            if (name==="/browser.js") return route.fulfill({path:path.join(__dirname,"hosts/browser.js"),contentType:"text/javascript"});
            if (name==="/brand.wasm") return route.fulfill({path:path.join(out,"brand.wasm"),contentType:"application/wasm"});
            if (name==="/pro.wasm") return route.fulfill({body:wasm,contentType:"application/wasm"});
            return route.fulfill({body:"<!doctype html>",contentType:"text/html"});
        });
        await page.goto("http://kgpui.test/");
        const web = await page.evaluate(async () => {
            const {run}=await import("/browser.js");
            const module=await WebAssembly.compileStreaming(fetch("/brand.wasm"));
            return run(module,["--trace"]).trim().split("\n");
        });
        const desktop=fs.readFileSync(path.join(out,"brand.txt"),"utf8").trim().split("\n");
        const rust=fs.readFileSync(path.join(out,"brand.rgba"));
        assert.equal(desktop.length,56);
        assert.equal(web.length,desktop.length);
        let offset=0;
        const brands=web.map((encoded,index)=>{
            const bytes=Buffer.from(encoded,"base64");
            const host=Buffer.from(desktop[index],"base64");
            assert.equal(bytes.length,4*(index%28===0?72:48)**2);
            assert.equal(host.length,bytes.length);
            let error=0, large=0, drift=0, peak=0;
            for(let i=0;i<bytes.length;i++){
                drift=Math.max(drift,Math.abs(host[i]-bytes[i]));
                const value=i%4===3?bytes[i]:Math.round(bytes[i]*bytes[i|3]/255);
                const diff=Math.abs(value-rust[offset++]);
                peak=Math.max(peak,diff);
                error+=diff;
                if(diff>64) large++;
            }
            return {index,mean:error/bytes.length,large,drift,peak};
        });
        assert.equal(offset,rust.length);
        for(const row of brands) {
            assert.equal(row.drift,0,JSON.stringify(row));
            assert.ok(row.mean<0.7 && row.large===0,JSON.stringify(row));
            if(row.index%28===0) assert.equal(row.peak,0);
        }
        console.log("Brand RGBA", {images:brands.length, maxMean:Math.max(...brands.map(r=>r.mean)),
            maxDelta:Math.max(...brands.map(r=>r.peak)), hostDrift:0});
        const result = await page.evaluate(async ({icons,native,reference}) => {
            const rust=atob(reference);
            if(rust.length!==icons.length*48*48) throw Error("incomplete Rust trace");
            const {run}=await import("/browser.js");
            const module=await WebAssembly.compileStreaming(fetch("/pro.wasm"));
            const traces=run(module,["--trace"]).trim().split("\n");
            if (traces.length!==icons.length) throw Error("incomplete wasm trace");
            const canvas=document.createElement("canvas");
            canvas.width=canvas.height=48;
            const ctx=canvas.getContext("2d",{willReadFrequently:true});
            const high=document.createElement("canvas");
            high.width=high.height=192;
            const sampled=high.getContext("2d",{willReadFrequently:true});
            const rows=[];
            for (const [index,{name,body}] of icons.entries()) {
                const image=new Image();
                image.src="data:image/svg+xml;base64,"+btoa(
                    '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 24 24" fill="none" stroke-linecap="round" stroke-linejoin="round">'+body+'</svg>');
                await image.decode();
                ctx.clearRect(0,0,48,48);
                ctx.drawImage(image,0,0);
                const pixels=ctx.getImageData(0,0,48,48).data;
                // A second SVG render at 4x isolates shape errors from
                // Chromium's native-size curve flattening and pixel coverage.
                sampled.clearRect(0,0,192,192);
                sampled.drawImage(image,0,0,192,192);
                const hi=sampled.getImageData(0,0,192,192).data;
                const alpha=atob(traces[index]);
                const desktop=atob(native[index]);
                if (alpha.length!==48*48 || desktop.length!==alpha.length) throw Error(name);
                let geom=0, geomLarge=0, error=0, host=0, large=0, gpui=0, gpuiLarge=0, baseline=0;
                for(let i=0;i<alpha.length;i++) {
                    const a=alpha.charCodeAt(i);
                    host=Math.max(host,Math.abs(a-desktop.charCodeAt(i)));
                    const delta=Math.abs(a-pixels[4*i+3]);
                    const r=rust.charCodeAt(index*alpha.length+i);
                    const diff=Math.abs(r-a);
                    gpui+=diff;
                    if (diff>64) gpuiLarge++;
                    const base=Math.abs(r-pixels[4*i+3]);
                    baseline+=base;
                    const offset=(Math.floor(i/48)*192+i%48)*4;
                    let sum=0;
                    for(let v=0;v<4;v++) for(let u=0;u<4;u++) sum+=hi[(offset+v*192+u)*4+3];
                    const edge=Math.abs(a-sum/16);
                    geom+=edge;
                    if(edge>64) geomLarge++;
                    error+=delta;
                    if(delta>64) large++;
                }
                rows.push({name,geom:geom/alpha.length,geomLarge,mean:error/alpha.length,large,host,
                    gpui:gpui/alpha.length,gpuiLarge,baseline:baseline/alpha.length});
            }
            return rows;
        },{icons,native,reference});
        const max = field => Math.max(...result.map(r=>r[field]));
        console.log("Pro SVG alpha", {icons:result.length, maxMean:max("mean"), maxLarge:max("large"), maxHost:max("host"),resvg:max("gpui"),resvgLarge:max("gpuiLarge"),chromeBaseline:max("baseline"),geom:max("geom"),geomLarge:max("geomLarge")});
        for(const row of result) {
            // GPUI uses resvg. Also measure how far each renderer is from
            // Chromium, which uses its own edge coverage on native SVGs.
            assert.ok(row.gpui<3 && row.gpuiLarge<16 && row.host===0,JSON.stringify(row));
            assert.ok(row.mean<5 && row.geom<5 && row.geomLarge===0,JSON.stringify(row));
        }
    } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
