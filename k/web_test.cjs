const {chromium} = require("playwright");
const assert = require("node:assert/strict");
const path = require("node:path");
const fs = require("node:fs");

(async () => {
    const browser = await chromium.launch({headless:true});
    try {
        for (const mode of ["stream", "command"]) {
            const page = await browser.newPage({hasTouch:true,viewport:{width:360,height:360}});
            if (mode === "command") await page.addInitScript(() => {
                WebAssembly.Suspending = undefined;
            });
            await page.addInitScript(() => {
                window.instances = 0;
                WebAssembly.Instance = new Proxy(WebAssembly.Instance, {
                    construct(target, args) {
                        window.instances++;
                        return Reflect.construct(target, args);
                    }
                });
            });
            const errors = [];
            page.on("pageerror", e => errors.push(e.message));
            await page.route("http://kgpui.test/*", route => {
                const name = path.basename(route.request().url());
                const file = path.join(process.argv[2], name);
                const types = {".html":"text/html",".js":"text/javascript",".wasm":"application/wasm",".ttf":"font/ttf",".png":"image/png"};
                return route.fulfill({body:fs.readFileSync(file), contentType:types[path.extname(file)]});
            });
            await page.goto("http://kgpui.test/index.html");
            assert.deepEqual(errors, []);
            const canvas = page.locator("canvas");
            await page.waitForSelector("canvas[data-state]", {timeout:3000});
            assert.equal(await canvas.getAttribute("data-runtime"), mode);
            assert.equal(await page.getByRole("button").count(), 4);
            assert.equal(await page.getByRole("button", {name:"Unavailable"}).isDisabled(), true);
            assert.equal(await page.getByRole("button", {name:"Loading..."}).getAttribute("aria-busy"), "true");
            const theme = page.getByRole("switch", {name:"Dark mode"});
            assert.equal(await theme.getAttribute("aria-checked"), "false");
            const spinner = () => canvas.evaluate(c => Array.from(c.getContext("2d").getImageData(171,293,18,18).data));
            const first = await spinner();
            await page.waitForFunction(before => {
                const c = document.querySelector("canvas");
                const image = c.getContext("2d").getImageData(171,293,18,18);
                return image.data.some((v,i) => v !== before[i]);
            }, first, {timeout:2500});
            const switchState = async () => (await canvas.getAttribute("data-state")).split(",").map(Number);
            await page.mouse.move(81,123);
            await page.mouse.down();
            const held = await switchState();
            assert.equal(held[14],1);
            assert.equal(held[18],1);
            assert.ok(held[8]>0);
            await page.waitForFunction(t=>Number(document.querySelector("canvas").dataset.state.split(",")[8])!==t,held[8]);
            await page.waitForTimeout(80);
            await page.mouse.move(15,60);
            const released = await switchState();
            assert.equal(released[18],0);
            assert.ok(released[15]>0 && released[15]<=1000000);
            await page.mouse.up();
            await page.emulateMedia({reducedMotion:"reduce"});
            const frames = () => page.evaluate(() => new Promise(resolve =>
                requestAnimationFrame(() => requestAnimationFrame(() => resolve(true)))));
            await frames();
            const still = await spinner();
            assert.equal((await switchState())[8],-1);
            assert.ok(still.some(v => v < 190));
            await frames();
            assert.deepEqual(await spinner(), still);
            const state = async () => (await canvas.getAttribute("data-state")).split(",").map(Number);
            const pixel = (x,y) => canvas.evaluate((c,[x,y]) => c.getContext("2d").getImageData(x,y,1,1).data[0], [x,y]);
            assert.equal(await pixel(80,60), 0);
            await page.mouse.click(80,60);
            assert.equal((await state())[0], 1);
            if (mode === "stream") {
                await canvas.evaluate(c=>{
                    window.framesSent=0;
                    new MutationObserver(records=>{window.framesSent+=records.length;})
                        .observe(c,{attributes:true,attributeFilter:["data-state"]});
                    for (let i=0;i<100;i++) c.dispatchEvent(new PointerEvent("pointermove",
                        {isPrimary:true,clientX:80+i,clientY:60}));
                });
            }
            await page.keyboard.press("F2");
            await page.waitForFunction(()=>document.querySelector("canvas").dataset.inspection?.startsWith("inspect 1 100 "));
            if (mode === "stream") assert.equal(await page.evaluate(()=>window.framesSent),1);
            assert.equal((await state())[0],1);
            await page.keyboard.press("Tab");
            assert.equal((await state())[2], 2);
            await page.keyboard.press("Space");
            assert.deepEqual((await state()).slice(0,3), [1,1,2]);
            assert.equal(await theme.getAttribute("aria-checked"), "true");
            assert.equal(await pixel(20,60), 0);
            assert.ok(await pixel(80,60) > 192);
            await page.mouse.down();
            await page.mouse.move(80,125);
            await page.mouse.up();
            assert.deepEqual((await state()).slice(0,2), [1,1]);
            await page.mouse.click(80,230);
            assert.equal((await state())[2], 0);
            await page.keyboard.press("Shift+Tab");
            assert.equal((await state())[2], 5);
            await page.keyboard.press("Enter");
            assert.deepEqual((await state()).slice(0,2), [1,1]);
            await page.setViewportSize({width:320,height:180});
            await page.keyboard.press("Shift+Tab");
            assert.ok((await state())[5] > 0);
            await page.keyboard.press("Enter");
            assert.equal((await state())[0], 0);
            assert.deepEqual(errors, []);
            await page.setViewportSize({width:360,height:360});
            await page.mouse.click(80,60);
            const burst = mode === "stream" ? 250 : 12;
            await canvas.evaluate((element, count) => {
                for (let i = 0; i < count; i++) {
                    element.dispatchEvent(new KeyboardEvent("keydown", {key:"Enter", bubbles:true}));
                }
            }, burst);
            await page.waitForFunction(expected =>
                document.querySelector("canvas").dataset.state.split(",")[0] === String(expected),
                burst + 1, {timeout:5000});
            await page.getByRole("button", {name:"Reset"}).evaluate(b => b.click());
            assert.equal((await state())[0], 0);
            await page.setViewportSize({width:320,height:180});
            await frames();
            await page.touchscreen.tap(80,60);
            await page.waitForFunction(() => document.querySelector("canvas").dataset.state.startsWith("1,"));
            const cdp = await page.context().newCDPSession(page);
            const touch = (type,y) => cdp.send("Input.dispatchTouchEvent",{
                type, touchPoints:y ? [{x:80,y}] : []
            });
            await touch("touchStart",75);
            await touch("touchMove",45);
            await touch("touchEnd");
            await frames();
            const scrolled = await state();
            assert.equal(scrolled[0],1);
            assert.equal(scrolled[3],0);
            assert.equal(scrolled[5],30);
            const multi = (type, ...points) => cdp.send("Input.dispatchTouchEvent", {
                type, touchPoints: points.map(([x,y],i)=>({x,y,id:42+i}))
            });
            const gesture = () => canvas.evaluate(c=>c.dataset.gesture.split(",").map(Number));
            await multi("touchStart",[80,40],[120,40]);
            await frames();
            assert.equal((await gesture())[0],2);
            assert.equal((await state())[3],0);
            await multi("touchMove",[80,40],[160,40]);
            await frames();
            assert.deepEqual((await gesture()).slice(0,4),[2,20,0,2]);
            await multi("touchMove",[80,40],[80,120]);
            await frames();
            assert.ok(Math.abs((await gesture())[4]-Math.PI/2)<0.001);
            await multi("touchEnd");
            await frames();
            assert.equal((await gesture())[0],0);
            assert.equal((await state())[0],1);
            await multi("touchStart",[80,60],[120,60]);
            await multi("touchCancel");
            await frames();
            assert.equal((await gesture())[0],0);
            assert.equal((await state())[3],0);
            await page.touchscreen.tap(80,60);
            await frames();
            assert.equal((await state())[0],2);
            await cdp.detach();
            await page.setViewportSize({width:360,height:360});
            const instances = await page.evaluate(() => window.instances);
            if (mode === "stream") assert.equal(instances, 1);
            else assert.ok(instances >= burst);
            assert.deepEqual(errors, []);
            if (mode === "stream") {
                const delta = await page.evaluate(async () => {
                    const {createPainter} = await import("./browser.js");
                    const surface = document.createElement("canvas");
                    surface.style.cssText = "width:160px;height:160px;position:fixed;left:0;top:0";
                    document.body.append(surface);
                    const painter = createPainter(surface, "500 14px KUI, system-ui");
                    const obsolete = painter.loadAsset(9,1,"./sample.png");
                    if (!await painter.loadAsset(9,0,"./sample.png") || await obsolete)
                        throw new Error("Asset registration race");
                    const commands = await fetch("./scene.txt").then(r => r.text());
                    painter.present(commands.trim().split("\n"));
                    const ctx = surface.getContext("2d");
                    ctx.font = "500 14px KUI, system-ui";
                    const measured = ctx.measureText("Hi").width;
                    const line = commands.trim().split("\n").find(s=>s.includes(" text ")).split(" ");
                    if (line[11] !== "text" || Math.abs(measured - Number(line[6])) > 0.5)
                        throw new Error("Text metrics differ");
                    const web = ctx.getImageData(0,0,160,160).data;
                    const native = new Image();
                    native.src = "./native.png";
                    await native.decode();
                    ctx.drawImage(native,0,0);
                    const reference = ctx.getImageData(0,0,160,160).data;
                    for (const pixels of [web,reference]) {
                        for (const x0 of [108,132]) {
                            let ink=0;
                            for (let y=0; y<20; y++) for (let x=x0; x<x0+20; x++) {
                                const i=4*(y*160+x);
                                if (x0===108 ? pixels[i+2]-pixels[i]>40 : pixels[i]<100) ink++;
                            }
                            if (ink<20) throw new Error("Missing brand at "+x0);
                        }
                        const sample = 4*(40*160+148);
                        if (pixels[sample+1] - pixels[sample] < 30)
                            throw new Error("Missing PNG asset");
                        const shadow = pixels[4*(40*160+11)];
                        if (shadow < 120 || shadow > 145)
                            throw new Error("Unexpected shadow alpha");
                        for (const [start,end] of [[20,38],[60,100]]) {
                            let ink = 0;
                            for (let y=0; y<20; y++) for (let x=start; x<end; x++)
                                if (pixels[(y*160+x)*4] < 160) ink++;
                            if (ink < 8) throw new Error("Missing glyph or curve at " + start);
                        }
                    }
                    let sum = 0, different = 0;
                    for (let i = 0; i < web.length; i+=4) {
                        let peak = 0;
                        for (let j=0; j<3; j++) {
                            const diff = Math.abs(web[i+j]-reference[i+j]);
                            sum += diff;
                            peak = Math.max(peak,diff);
                        }
                        if (peak > 16) different++;
                    }
                    if (!painter.unloadAsset(9) || painter.unloadAsset(9)) throw new Error("Asset unload");
                    painter.dispose();
                    surface.remove();
                    return {mean:sum/(160*160*3), different};
                });
                console.log("Native/Canvas RGB comparison", delta);
                assert.ok(delta.mean < 2 && delta.different < 256);
            }
            if (mode === "command") {
                await page.goto("http://kgpui.test/field.html");
                await page.waitForSelector("canvas[data-state]", {timeout:3000});
                const input = page.getByRole("textbox",{name:"Text"});
                const selection = () => canvas.evaluate(c=>c.dataset.state.split(" ").map(Number));
                if (process.argv[3]) await require("./compare_text.cjs")(page,process.argv[3]);
                await input.focus();
                await page.keyboard.insertText("A👩‍💻é");
                assert.deepEqual(await selection(),[3,3,0,3]);
                await page.keyboard.press("Backspace");
                assert.equal(await input.inputValue(),"A👩‍💻");
                await input.selectText();
                const ime = await page.context().newCDPSession(page);
                await ime.send("Input.imeSetComposition",{text:"zhong",selectionStart:5,selectionEnd:5});
                assert.equal(await input.getAttribute("class"),"composing");
                await ime.send("Input.insertText",{text:"中文"});
                assert.equal(await input.inputValue(),"中文");
                assert.deepEqual(await selection(),[2,2,0,2]);
                const drop = async (data,x) => {
                    for (const type of ["dragEnter","dragOver","drop"]) {
                        await ime.send("Input.dispatchDragEvent",{type,x,y:50,
                            data:{items:[{mimeType:"text/plain",data}],dragOperationsMask:1}});
                    }
                };
                await drop("KUI",36);
                assert.equal(await input.inputValue(),"KUI中文");
                assert.deepEqual(await selection(),[3,3,0,5]);
                await page.evaluate(()=>document.execCommand("undo"));
                assert.equal(await input.inputValue(),"中文");
                await drop("a\nb",60);
                assert.equal(await input.inputValue(),"中文");
                await input.fill("A👩‍💻B");
                await drop("X",55);
                assert.ok(["AX👩‍💻B","A👩‍💻XB"].includes(await input.inputValue()));
                await input.fill("שלום");
                assert.ok((await selection())[2]<-200);
                await drop("X",322);
                assert.equal(await input.inputValue(),"Xשלום");
                await input.fill("שלום");
                await drop("X",36);
                assert.equal(await input.inputValue(),"שלוםX");
                await ime.detach();
                await input.fill("M".repeat(2048));
                assert.ok((await selection())[2] > 0);
                await input.press("Home");
                await frames();
                assert.equal((await selection())[2],0);
                await input.fill("KUI");
                await frames();
                assert.ok(await canvas.evaluate(c=>{
                    const data=c.getContext("2d").getImageData(36,46,20,20).data;
                    return data.some((v,i)=>i%4===0 && v<100);
                }));
                assert.deepEqual(errors,[]);
                console.log("Chromium Input, IME, text drop and undo passed");

                await require("./compare_reveal.cjs")(page);
                await require("./compare_counter.cjs")(page);
                await require("./compare_shell.cjs")(page);
                if(process.platform==="darwin"){
                    const captures=["inset","flat","tasks","document","sheet","inbox-task","inbox-sheet","inbox-pick"].map(name=>path.resolve(process.argv[2],"shell-"+name+".png"));
                    require("node:child_process").execFileSync("k",["--debug","shell_pixels.k","--",...captures],{cwd:__dirname});
                    require("node:child_process").execFileSync("k",["--debug","shell_pixels.k","--","--wide",path.resolve(process.argv[2],"shell-inbox-wide.png")],{cwd:__dirname});
                    await require("./compare_shell_pixels.cjs")(page);
                }
                assert.deepEqual(errors,[]);
            }
            await require("./compare_textarea.cjs")(page);
            assert.deepEqual(errors,[]);
            await page.close();
            console.log("Chromium WASM story passed", mode);
        }
    } finally {
        await browser.close();
    }
})().catch(e => { console.error(e); process.exitCode = 1; });
