const assert=require("node:assert/strict");
module.exports=async page=>{
    await page.setViewportSize({width:1100,height:640});
    await page.emulateMedia({reducedMotion:"reduce"});
    await page.goto("http://kgpui.test/shell.html");
    const notes=page.getByRole("button",{name:"Notes",exact:true});
    await notes.waitFor({timeout:5000});
    for(const name of ["inset","flat","tasks","document","sheet","inbox-task","inbox-sheet","inbox-pick","inbox-wide"]){
        if(name==="inbox-wide"){
            await page.setViewportSize({width:1440,height:640});
            await page.getByRole("button",{name:"Which empty state for the dashboard?",exact:true}).waitFor();
            await page.getByRole("button",{name:"C2 29ms",exact:true}).waitFor();
        }
        if(name==="inbox-pick"){
            await page.getByRole("button",{name:"Which empty state for the dashboard?",exact:true}).click();
            await page.getByRole("button",{name:"Sample chart",exact:true}).click();
        }
        if(name==="inbox-task"){
            await page.getByRole("button",{name:"Inbox",exact:true}).click();
            await page.getByRole("button",{name:"ingest-design.md",exact:true}).waitFor();
        }
        if(name==="inbox-sheet"){
            await page.getByRole("button",{name:"load-test-results.csv",exact:true}).click();
            await page.getByRole("button",{name:"Back to task",exact:true}).waitFor();
        }
        if(name==="document"){
            await page.getByRole("button",{name:"ingest-design.md",exact:true}).click();
            await page.getByRole("button",{name:"Close artifact",exact:true}).waitFor();
        }
        if(name==="sheet"){
            await page.getByRole("button",{name:"Task",exact:true}).click();
            await page.getByRole("button",{name:"load-test-results.csv",exact:true}).click();
            await page.getByRole("button",{name:"Close artifact",exact:true}).waitFor();
        }
        if(name==="tasks"){
            await page.evaluate(()=>{location.hash="tasks";});
            await page.getByRole("button",{name:"Ingest pipeline",exact:true}).waitFor({timeout:5000});
        }
        if(name==="flat"){
            await page.evaluate(()=>{location.hash="flat";});
            await page.waitForFunction(()=>document.querySelector('[aria-label="Notes"]')?.getBoundingClientRect().top===264);
            await notes.click();
            await page.getByRole("button",{name:"Tab Notes",exact:true}).waitFor({timeout:5000});
        }
        // Input fields are DOM siblings of the canvas. Include the composed frame.
        const frame=name==="inbox-pick" || name==="inbox-wide"
            ? "data:image/png;base64,"+(await page.screenshot()).toString("base64"):null;
        const result=await page.locator("canvas").evaluate(async (canvas,{name,frame})=>{
            const image=new Image();
            image.src="./shell-"+name+".png";
            await image.decode();
            const {width,height}=canvas;
            if(image.width!==width || image.height!==height) throw new Error("Frame dimensions differ");
            const reference=new OffscreenCanvas(width,height).getContext("2d");
            reference.drawImage(image,0,0);
            const a=reference.getImageData(0,0,width,height).data;
            if(frame){
                const composed=new Image();
                composed.src=frame;
                await composed.decode();
                reference.drawImage(composed,0,0);
            }
            const b=(frame?reference:canvas.getContext("2d")).getImageData(0,0,width,height).data;
            const bands=name==="inbox-wide"?[0,272,592,1080,1440]:[0,272,740,1100], stats=[];
            for(let region=0;region<bands.length-1;region++){
                let total=0, high=0,inkA=0,inkB=0;
                for(let y=0;y<height;y++)for(let x=bands[region];x<bands[region+1];x++){
                    const i=(y*width+x)*4;
                    let worst=0;
                    for(let j=0;j<3;j++){
                        const error=Math.abs(a[i+j]-b[i+j]);
                        total+=error;
                        worst=Math.max(error,worst);
                    }
                    if(worst>64) high++;
                    if(a[i]<175) inkA++;
                    if(b[i]<175) inkB++;
                }
                const pixels=(bands[region+1]-bands[region])*height;
                stats.push({mean:total/(3*pixels),high:high/pixels,inkA,inkB});
            }
            return stats;
        },{name,frame});
        for(const [index,band] of result.entries()){
            const diagnostic=JSON.stringify({name,index,...band});
            assert(band.inkA>1500 && band.inkB>1500,diagnostic);
            assert(Math.abs(band.inkB-band.inkA)<band.inkA*0.12,diagnostic);
            assert(band.mean<3 && band.high<0.02,diagnostic);
        }
        console.log("AppShell native/Canvas",name,"regional RGB mean errors",result.map(b=>b.mean.toFixed(3)));
    }
};
