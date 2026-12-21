// Measure a single shaped DOM text node. Wrapping each glyph in a span
// would split kerning pairs, ligatures and joining scripts.
export function createLineMeter(font) {
    const mirror = document.createElement("span");
    mirror.setAttribute("aria-hidden","true");
    Object.assign(mirror.style, {
        position:"fixed", left:"0", top:"0", visibility:"hidden", pointerEvents:"none",
        font, whiteSpace:"pre", width:"max-content", direction:"ltr", unicodeBidi:"isolate"
    });
    document.body.append(mirror);
    const range = document.createRange();
    return function measure(value, boundaries, baseRtl=false) {
        mirror.style.direction=baseRtl?"rtl":"ltr";
        mirror.textContent = value;
        if (!value) return "";
        const node = mirror.firstChild;
        const base = mirror.getBoundingClientRect().left;
        const bytes = new Uint8Array((boundaries.length-1)*8);
        const packed = new DataView(bytes.buffer);
        for (let i=1; i<boundaries.length; i++) {
            range.setStart(node,boundaries[i-1]);
            range.setEnd(node,boundaries[i]);
            const {left,right} = range.getBoundingClientRect();
            // A collapsed range normally returns the preceding run's
            // trailing edge. At a split caret it can select the other run.
            range.collapse(false);
            const end = range.getBoundingClientRect().left;
            let rtl = Math.abs(end-left) < Math.abs(end-right);
            // Chromium can collapse both ends of an isolated LTR cell
            // onto its left edge in an RTL paragraph. Use its leading
            // position when the trailing position is ambiguous.
            const digit=/[0-9\u0660-\u0669\u06F0-\u06F9]/.test(value[boundaries[i-1]]);
            if (((baseRtl || digit) && rtl) || Math.min(Math.abs(end-left),Math.abs(end-right))>0.04) {
                range.setStart(node,boundaries[i-1]);
                range.collapse(true);
                const start = range.getBoundingClientRect().left;
                if (Math.min(Math.abs(start-left),Math.abs(start-right))<=0.04)
                    rtl = Math.abs(start-right) < Math.abs(start-left);
            }
            packed.setUint32((i-1)*8, Math.max(0,Math.round(((rtl?right:left)-base)*1000)), true);
            packed.setUint32((i-1)*8+4, Math.max(0,Math.round(((rtl?left:right)-base)*1000)), true);
        }
        return btoa(String.fromCharCode(...bytes));
    };
}
