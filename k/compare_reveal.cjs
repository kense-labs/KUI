const assert=require("node:assert/strict");
module.exports=async function checkReveal(page) {
    await page.goto("http://kgpui.test/reveal.html");
    const retry=page.getByRole("button",{name:"Retry"});
    const image=name=>page.getByRole("img",{name:name+" · Studio"});
    const pixel=()=>page.locator("canvas").evaluate(c=>
        Array.from(c.getContext("2d").getImageData(140,60,20,20).data));
    await retry.waitFor({timeout:6000});
    assert.equal(await page.getByRole("alert").textContent(),"Preview interrupted");
    assert.equal(await image("Generation failed").count(),1);
    const failed=await pixel();
    await retry.focus();
    await retry.press("Enter");
    await image("Generating image").waitFor({timeout:5000});
    assert.equal(await retry.count(),0);
    await image("Image ready").waitFor({timeout:5000});
    assert.equal(await page.getByRole("alert").count(),0);
    const done=await pixel();
    assert.ok(done.filter((v,i)=>Math.abs(failed[i]-v)>20).length>300);
    console.log("Chromium ImageReveal failed job, keyboard retry, image completion and pixels passed");
};
