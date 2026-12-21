const assert = require("node:assert/strict");

module.exports=async function checkTextarea(page) {
    await page.setViewportSize({width:400,height:360});
    await page.goto("http://kgpui.test/textarea.html");
    const canvas=page.locator("canvas[data-state]");
    await canvas.waitFor({timeout:3000});
    const state=()=>canvas.evaluate(c=>c.dataset.state.split(" ").map(Number));
    const input=page.getByRole("textbox",{name:"Project note"});
    const grip=page.getByRole("slider",{name:"Resize height"});
    const selection=()=>input.evaluate(e=>[e.selectionStart,e.selectionEnd]);
    await input.focus();
    await input.press("End");
    await input.press("Enter");
    const ime=await page.context().newCDPSession(page);
    await ime.send("Input.imeSetComposition",{text:"zhong",selectionStart:5,selectionEnd:5});
    assert.equal(await input.getAttribute("class"),"composing");
    await ime.send("Input.insertText",{text:"中文"});
    await ime.detach();
    assert.equal(await input.inputValue(),"Ready for review.\n中文");
    assert.equal((await state())[8],20);
    assert.ok(await canvas.evaluate(c=>{
        const data=c.getContext("2d").getImageData(36,86,24,20).data;
        return data.filter((v,i)=>i%4===0 && v<150).length>10;
    }));
    await input.press("ArrowUp");
    assert.equal((await state())[8],0);
    await input.press("Shift+ArrowDown");
    const [a,b]=await selection();
    assert.ok(a<17 && b===20);
    await input.fill("A👩‍💻\n\nשלום");
    await page.mouse.click(36,116);
    assert.deepEqual(await selection(),[12,12]);
    await page.mouse.click(200,95);
    assert.deepEqual(await selection(),[7,7]);
    await input.press("Backspace");
    assert.equal(await input.inputValue(),"A👩‍💻\nשלום");
    await input.press("Backspace");
    assert.equal(await input.inputValue(),"A\nשלום");
    await input.fill("A".repeat(128));
    assert.ok((await state())[6]>=3);
    await input.fill("line\n".repeat(12));
    assert.equal((await state())[6],13);
    assert.equal((await state())[3],170);
    await page.mouse.move(58,83);
    await page.mouse.wheel(0,-150);
    await page.waitForFunction(()=>Number(document.querySelector("canvas").dataset.state.split(" ")[3])===20,null,{timeout:2000});
    await page.mouse.move(36,70);
    await page.mouse.down();
    await page.mouse.move(370,161);
    assert.deepEqual(await selection(),[5,29]);
    await page.mouse.move(390,300);
    await page.mouse.up();
    assert.deepEqual(await selection(),[5,60]);
    assert.equal((await state())[3],170);
    assert.equal((await state())[4],110);
    await page.mouse.move(370,161);
    await page.mouse.down();
    await page.mouse.move(370,221,{steps:3});
    await page.mouse.up();
    assert.equal(await grip.getAttribute("aria-valuenow"),"170");
    await grip.press("End");
    assert.equal((await state())[4],260);
    await grip.press("Home");
    assert.equal((await state())[4],110);
    await input.fill("");
    assert.equal((await state())[6],1);
    // An LTR continuation after a soft wrap keeps the base direction
    // of its Hebrew paragraph. A newline starts independent detection.
    const mixed=await input.evaluate(e=>{
        const ctx=document.querySelector("canvas").getContext("2d");
        const draw=ctx.fillText, labels=[];
        ctx.fillText=function(text,x,y){
            if (text!=="Project note") labels.push([text,this.direction,x,this.measureText(text).width]);
            return draw.call(this,text,x,y);
        };
        try {
            e.value="אבג "+"abc ".repeat(14)+"!\nabc אבג";
            e.setSelectionRange(0,0);
            e.dispatchEvent(new Event("input",{bubbles:true}));
        } finally {ctx.fillText=draw;}
        return labels;
    });
    assert.equal(mixed.length,3);
    assert.deepEqual(mixed.map(r=>r[1]),["rtl","rtl","ltr"]);
    assert.ok(mixed[1][0].startsWith("abc") && mixed[2][0].startsWith("abc"));
    assert.ok(Math.abs(mixed[1][2]+mixed[1][3]/2-364)<0.1);
    assert.ok(Math.abs(mixed[2][2]-mixed[2][3]/2-36)<0.1);
    assert.ok(Math.abs((await state())[7]-328)<0.05);
    await input.press("ArrowLeft");
    assert.equal((await state())[1],1);
    await input.press("Shift+ArrowLeft");
    assert.deepEqual(await selection(),[1,2]);
    await input.fill("שלום");
    await input.evaluate(e=>{e.dir="ltr";});
    await page.waitForFunction(()=>Number(document.querySelector("canvas").dataset.state.split(" ")[7])<1);
    await input.evaluate(e=>{e.dir="rtl";});
    await page.waitForFunction(()=>Number(document.querySelector("canvas").dataset.state.split(" ")[7])>250);
    await input.evaluate(e=>{e.dir="auto";});
    await input.fill("");
    console.log("Chromium automatic and explicit paragraph direction, wrap inheritance and arrows passed");
    for (const separator of ["\u2028",""]) {
        const prefix=separator?"MMMM":"M".repeat(44);
        const source="\u202e"+prefix+separator+"abcdef\u202cXY";
        const labels=await input.evaluate((e,value)=>{
            const ctx=document.querySelector("canvas").getContext("2d");
            const draw=ctx.fillText, result=[];
            ctx.fillText=function(text,x,y){
                if (text!=="Project note")
                    result.push({text,x,y,dir:this.direction,width:this.measureText(text).width});
                return draw.call(this,text,x,y);
            };
            try {
                e.value=value;
                e.setSelectionRange(0,0);
                e.dispatchEvent(new Event("input",{bubbles:true}));
            } finally {ctx.fillText=draw;}
            return result;
        },source);
        const run=labels.find(c=>c.dir==="rtl" && c.text.endsWith("abcdef"));
        assert.ok(run && run.text.startsWith("\u202e"),JSON.stringify(labels));
        const tail=labels.at(-1);
        assert.ok(tail.dir==="ltr" && tail.text.endsWith("XY"),JSON.stringify(labels));
        assert.ok(Math.abs(tail.x-run.x-run.width)<0.1,JSON.stringify(labels));
        await page.mouse.click(run.x+1,run.y);
        const end=source.indexOf("\u202c");
        assert.deepEqual(await selection(),[end,end]);
        await input.press("ArrowRight");
        assert.deepEqual(await selection(),[end-1,end-1]);
        await input.press("Shift+ArrowRight");
        assert.deepEqual(await selection(),[end-2,end-1]);
        assert.equal(await input.inputValue(),source);
    }
    const pixels=await input.evaluate(e=>{
        const ctx=document.querySelector("canvas").getContext("2d");
        const view=value=>{
            e.value=value;
            e.setSelectionRange(0,0);
            e.dispatchEvent(new Event("input",{bubbles:true}));
            return ctx.getImageData(36,86,116,20).data;
        };
        const source=view("\u202eMMMM\u2028abcdef\u202cXY");
        const expected=view("MMMM\u2028fedcbaXY");
        const wrong=view("MMMM\u2028abcdefXY");
        const delta=(a,b)=>a.reduce((n,p,i)=>n+Math.abs(p-b[i]),0);
        return [delta(source,expected),delta(source,wrong)];
    });
    assert.ok(pixels[1]>0 && pixels[0]<pixels[1]/4,JSON.stringify(pixels));
    console.log("Chromium cross-line bidi override, PDF, cached clicks and selection passed");
    // Inspect the actual Canvas commands. Repeated joining glyphs can
    // grow at a line end when they lose the connection to the next row.
    const painted=await input.evaluate(e=>{
        const ctx=document.querySelector("canvas").getContext("2d");
        const draw=ctx.fillText;
        const lines=[];
        ctx.fillText=function(text,...args) {
            if (text.includes("ب")) lines.push([text,this.measureText(text).width]);
            return draw.call(this,text,...args);
        };
        try {
            e.value="ب".repeat(120);
            e.setSelectionRange(0,0);
            e.dispatchEvent(new Event("input",{bubbles:true}));
        } finally { ctx.fillText=draw; }
        return lines;
    });
    assert.ok(painted.length>1 && painted.every(([,w])=>w<=328.05),JSON.stringify(painted));
    assert.equal(painted.map(([s])=>s).join(""),"ب".repeat(120));
    assert.equal((await state())[6],painted.length);
    await input.press("ArrowDown");
    assert.equal((await state())[8],20);
    assert.equal((await state())[1],painted[0][0].length);
    await input.fill("");
    // Test actual drawing, including shifts between UTF-16 and grapheme
    // positions. Compare line ends against the host's word candidates.
    const runs=await input.evaluate(e=>{
        const ctx=document.querySelector("canvas").getContext("2d");
        const draw=ctx.fillText;
        const results=[];
        const segmenter=new Intl.Segmenter("und",{granularity:"word"});
        for(const sample of ["ภาษาไทย","ພາສາລາວ","ភាសាខ្មែរ","မြန်မာဘာသာ"]){
            const value=sample.repeat(13);
            const boundaries=Array.from(segmenter.segment(value),s=>s.index+s.segment.length);
            const lines=[];
            ctx.fillText=function(text,...args){
                if(text!=="Project note") lines.push(text);
                return draw.call(this,text,...args);
            };
            const before=window.instances;
            try {
                e.value=value;
                e.setSelectionRange(0,0);
                e.dispatchEvent(new Event("input",{bubbles:true}));
            } finally {ctx.fillText=draw;}
            results.push({value,lines,boundaries,instances:window.instances-before});
        }
        return results;
    });
    for(const {value,lines,boundaries,instances} of runs){
        assert.equal(instances,1);
        assert.ok(lines.length>1);
        assert.equal(lines.join(""),value);
        let end=0;
        for(const line of lines){
            end+=line.length;
            assert.ok(boundaries.includes(end),JSON.stringify({value,lines,boundaries}));
        }
    }
    await input.fill("");
    const fallback=await input.evaluate(e=>{
        const saved=Intl.Segmenter;
        try {
            Intl.Segmenter=undefined;
            e.value="ภาษาไทย".repeat(12);
            e.setSelectionRange(e.value.length,e.value.length);
            e.dispatchEvent(new Event("input",{bubbles:true}));
            return document.querySelector("canvas").dataset.state.split(" ").map(Number);
        } finally { Intl.Segmenter=saved; }
    });
    assert.equal(fallback[1],84);
    assert.ok(fallback[6]>1);
    await input.fill("");
    console.log("Chromium Thai, Lao, Khmer, Myanmar dictionary line breaks and fallback passed");
    // The reply spans multiple WASI reads. Reflow must stay within the
    // original invocation, including on hosts without JSPI.
    const long=await input.evaluate(e=>{
        const start=window.instances;
        e.value="سلام".repeat(512);
        e.setSelectionRange(e.value.length,e.value.length);
        e.dispatchEvent(new Event("input",{bubbles:true}));
        const numbers=document.querySelector("canvas").dataset.state.split(" ").map(Number);
        return [window.instances-start,numbers[1],numbers[6]];
    });
    assert.equal(long[0],1);
    assert.equal(long[1],2048);
    assert.ok(long[2]>1);
    await input.press("ArrowUp");
    assert.ok((await state())[1]<2048);
    await input.fill("");
    console.log("Chromium Textarea IME, visual navigation, joined scripts, one-instance reflow, wheel and resizing passed");
};
