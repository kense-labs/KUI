const assert=require("node:assert/strict");
module.exports=async function checkCounter(page) {
    await page.emulateMedia({reducedMotion:"no-preference"});
    await page.goto("http://kgpui.test/counter.html");
    const button=page.getByRole("button",{name:"Next balance"});
    const balance=value=>page.getByRole("img",{name:"Balance: $"+value,exact:true});
    const settled=()=>page.locator('canvas[data-active="0"]').waitFor({timeout:5000});
    await balance("999.99").waitFor({timeout:5000});
    await settled();
    const ink=()=>page.locator("canvas").evaluate(c=>{
        const data=c.getContext("2d").getImageData(20,44,290,38).data;
        let count=0;
        for(let i=0;i<data.length;i+=4) if(data[i]<128) count++;
        return count;
    });
    const before=await ink();
    assert(before>200);
    await button.click();
    assert.equal(await balance("1,000.00").getAttribute("data-active"),"1");
    await button.press("Enter");
    await balance("−5.25").waitFor();
    await settled();
    assert((await ink())<before);
    await page.emulateMedia({reducedMotion:"reduce"});
    await button.press("Space");
    assert.equal(await balance("2,123,456.75").getAttribute("data-active"),"0");
    assert((await ink())>before);
    console.log("AnimatedCounter rollover, reversal, accessible labels and reduced motion passed");
};
