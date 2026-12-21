// Use a suspended stdin read to retain the K runtime across browser events.
// Hosts without JS Promise Integration use one WASI command per event.
const encoder = new TextEncoder();
let segmenter;
export function ellipsize(ctx,text,width) {
    if(ctx.measureText(text).width<=width) return text;
    const mark="…";
    if(ctx.measureText(mark).width>width) return "";
    segmenter??=new Intl.Segmenter(undefined,{granularity:"grapheme"});
    const starts=Array.from(segmenter.segment(text),part=>part.index);
    let lo=0,hi=starts.length;
    while(lo+1<hi){
        const mid=Math.floor((lo+hi)/2);
        if(ctx.measureText(text.slice(0,starts[mid])+mark).width<=width) lo=mid;
        else hi=mid;
    }
    return text.slice(0,starts[lo])+mark;
}

// Return one byte per UTF-16 boundary, including the end sentinel.
// Only the K line breaker decides which candidates can become soft breaks.
let dictionary;
export function dictionaryBreaks(text) {
    if (!Intl.Segmenter) return "";
    dictionary??=new Intl.Segmenter("und",{granularity:"word"});
    const hints=new Uint8Array(text.length+1);
    for (const word of dictionary.segment(text)) {
        if (word.isWordLike) hints[word.index+word.segment.length]=1;
    }
    let bytes="";
    for (let i=0;i<hints.length;i+=16384)
        bytes+=String.fromCharCode(...hints.subarray(i,i+16384));
    return btoa(bytes);
}

// Synchronous exchanges keep a single K invocation alive while the host
// answers measurement requests. No JS Promise Integration is required.
export function runMeasured(module, values, exchange) {
    return execute(module,values,null,null,exchange);
}
export function run(module, values, receive, paint) {
    return execute(module,values,receive,paint,null);
}
function execute(module, values, receive, paint, exchange) {
    const args = ["kgpui", ...values].map(v => encoder.encode(v + "\0"));
    let output = "";
    const decoder = new TextDecoder();
    const memory = () => instance.exports.memory.buffer;
    const put = (address, value) => new DataView(memory()).setUint32(address, value, true);
    const get = address => new DataView(memory()).getUint32(address, true);
    const wasi = {
        args_sizes_get(count, bytes) {
            put(count, args.length);
            put(bytes, args.reduce((n, a) => n + a.length, 0));
            return 0;
        },
        args_get(argv, offset) {
            for (const arg of args) {
                put(argv, offset);
                new Uint8Array(memory(), offset, arg.length).set(arg);
                offset += arg.length;
                argv += 4;
            }
            return 0;
        },
        fd_write(fd, vectors, count, written) {
            if (fd !== 1 && fd !== 2) return 8;
            let size = 0;
            for (let i = 0; i < count; i++, vectors += 8) {
                const data = new Uint8Array(memory(), get(vectors), get(vectors + 4));
                const text = decoder.decode(data, {stream:true});
                if (fd === 2) console.error(text);
                else output += text;
                size += data.length;
            }
            put(written, size);
            return 0;
        },
        fd_read: () => 8,
        fd_close: () => 8,
        fd_fdstat_get: () => 8,
        fd_seek: () => 70,
        poll_oneoff: () => 52,
        proc_exit(code) { throw new Error("WASI exit " + code); }
    };
    let remaining = new Uint8Array();
    function transfer(vectors, count, bytes) {
        let size = 0;
        for (let i = 0; i < count && remaining.length; i++, vectors += 8) {
            const part = remaining.subarray(0, get(vectors + 4));
            new Uint8Array(memory(), get(vectors), part.length).set(part);
            remaining = remaining.subarray(part.length);
            size += part.length;
        }
        put(bytes, size);
        return 0;
    }
    if (exchange) {
        wasi.fd_read = (fd, vectors, count, bytes) => {
            if (fd !== 0) return 8;
            if (!remaining.length) {
                remaining = encoder.encode(exchange(output)+"\n");
                output = "";
            }
            return transfer(vectors,count,bytes);
        };
    } else if (receive) {
        wasi.fd_read = new WebAssembly.Suspending(async (fd, vectors, count, bytes) => {
            if (fd !== 0) return 8;
            if (output) {
                paint(output);
                output = "";
            }
            if (!remaining.length) remaining = await receive();
            return transfer(vectors,count,bytes);
        });
    }
    const instance = new WebAssembly.Instance(module, {wasi_snapshot_preview1:wasi});
    if (receive) return WebAssembly.promising(instance.exports._start)();
    instance.exports._start();
    return output + decoder.decode();
}


const decoder = new TextDecoder();
export function decodeText(field = "") {
    return decoder.decode(Uint8Array.from(atob(field), c => c.charCodeAt(0)));
}

function draw(ctx, fields, seconds, font) {
    const [left, top, cw, ch, x, y, w, h, r, g, b] = fields.slice(0, 11).map(Number);
    const kind = fields[11];
    const radius = Number(fields[12]);
    ctx.save();
    ctx.globalAlpha *= fields.opacity ?? 1;
    ctx.beginPath();
    ctx.rect(left, top, cw, ch);
    ctx.clip();
    ctx.fillStyle = ctx.strokeStyle = "rgb(" + [r, g, b].join(",") + ")";
    ctx.beginPath();
    switch (kind) {
        case "image":
            ctx.drawImage(fields[12],x,y,w,h);
            break;
        case "path": {
            const period = Number(fields[13]);
            ctx.translate(x + w / 2, y + h / 2);
            if (period > 0) ctx.rotate((seconds % period) * 2 * Math.PI / period);
            ctx.moveTo(Number(fields[14]), Number(fields[15]));
            for (let i = 16; i < fields.length; i += 2) {
                ctx.lineTo(Number(fields[i]), Number(fields[i+1]));
            }
            if (radius > 0) {
                ctx.lineWidth = radius;
                ctx.stroke();
            } else ctx.fill();
            break;
        }
        case "gradient": {
            const vertical = Number(fields[15]);
            const gradient = ctx.createLinearGradient(x,y,vertical ? x : x+w,vertical ? y+h : y);
            gradient.addColorStop(0, ctx.fillStyle);
            gradient.addColorStop(1, "rgb(" + fields.slice(12,15).join(",") + ")");
            ctx.fillStyle = gradient;
            ctx.fillRect(x,y,w,h);
            break;
        }
        case "text":
            ctx.direction = fields[16]==="1" ? "rtl" : "ltr";
            ctx.font = +fields[13] > 0 ? font.replace(/[0-9.]+px/, fields[13]+"px") : font;
            if (fields[17]) {
                ctx.font = fields[17] + " " + ctx.font.replace(/^(?:normal|bold|[0-9]+)\s+/, "");
            }
            ctx.textAlign = fields[14]==="1" ? "left" : fields[14]==="2" ? "right" : "center";
            ctx.textBaseline = "middle";
            ctx.fillText(fields[15]==="1"?ellipsize(ctx,fields[12],w):fields[12], fields[14]==="1" ? x : fields[14]==="2" ? x + w : x + w / 2, y + h / 2);
            break;
        case "fill":
            ctx.roundRect(x, y, w, h, radius);
            ctx.fill();
            break;
        case "stroke":
            ctx.roundRect(x, y, w, h, radius);
            ctx.lineWidth = Number(fields[13]);
            ctx.stroke();
            break;
        case "ellipse":
            ctx.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2);
            ctx.fill();
            break;
        case "line":
            ctx.lineWidth = radius;
            ctx.moveTo(x, y);
            ctx.lineTo(x + w, y + h);
            ctx.stroke();
            break;
        default: throw new Error("Unknown paint operation " + kind);
    }
    ctx.restore();
}

// Canvas draws each label at the middle of the line box. Measure the
// alphabetic baseline relative to that same anchor in CSS pixels.
export function textBaseline(ctx, font, height) {
    ctx.save();
    try {
        ctx.font = font;
        ctx.textBaseline = "alphabetic";
        const top = ctx.measureText("H").actualBoundingBoxAscent;
        ctx.textBaseline = "middle";
        return height / 2 + top - ctx.measureText("H").actualBoundingBoxAscent;
    } finally {
        ctx.restore();
    }
}

export function createPainter(canvas, font = "14px system-ui") {
    const ctx = canvas.getContext("2d");
    const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
    let display = [];
    let animated = false;
    let request = 0;
    const textures = new Map();
    const assets = new Map();
    const pending = new Map();
    let disposed = false;
    async function loadAsset(key, version, url) {
        if (disposed) return false;
        key = String(key);
        version = String(version);
        if (assets.get(key)?.version === version) {
            pending.delete(key);
            return true;
        }
        const image = new Image();
        pending.set(key, image);
        image.src = url;
        try {
            await image.decode();
            if (pending.get(key) !== image) return false;
            assets.set(key, {version, image});
            return true;
        } catch {
            return false;
        } finally {
            if (pending.get(key) === image) pending.delete(key);
        }
    }
    function unloadAsset(key) {
        pending.delete(String(key));
        return assets.delete(String(key));
    }
    function texture(fields) {
        const key = fields.slice(12,16).join("/");
        if (!textures.has(key)) {
            const source = document.createElement("canvas");
            source.width = Number(fields[14]);
            source.height = Number(fields[15]);
            const rgba = Uint8ClampedArray.from(atob(fields[16]), c => c.charCodeAt(0));
            const image = new ImageData(rgba,source.width,source.height);
            source.getContext("2d").putImageData(image,0,0);
            textures.set(key,source);
        }
        return key;
    }
    function render(now) {
        const seconds = reducedMotion.matches ? 0 : now / 1000;
        for (const fields of display) draw(ctx, fields, seconds, font);
        if (animated && !reducedMotion.matches && !request) {
            request = requestAnimationFrame(time => { request = 0; render(time); });
        }
    }
    reducedMotion.onchange = () => render(performance.now());
    function present(commands) {
        const width = canvas.clientWidth, height = canvas.clientHeight;
        const ratio = window.devicePixelRatio;
        if (canvas.width !== Math.round(width * ratio) || canvas.height !== Math.round(height * ratio)) {
            canvas.width = Math.round(width * ratio);
            canvas.height = Math.round(height * ratio);
        }
        ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
        display = [];
        animated = false;
        const used = new Set();
        for (const command of commands) {
            if (!command || command.startsWith("button ")) continue;
            const fields = command.split(" ");
            if (fields[0] === "opacity") {
                fields.opacity = Number(fields[1]);
                fields.splice(0, 2);
            }
            if (fields[11] === "path" && Number(fields[13]) > 0) animated = true;
            if (fields[11] === "text") fields[12] = decodeText(fields[12]);
            if (fields[11] === "asset") {
                const asset = assets.get(fields[12]);
                if (asset?.version !== fields[13]) continue;
                fields[11] = "image";
                fields[12] = asset.image;
                display.push(fields);
                continue;
            }
            if (fields[11] === "image") {
                const key = texture(fields);
                used.add(key);
                fields[12] = textures.get(key);
                fields.length = 13;
            }
            display.push(fields);
        }
        for (const key of textures.keys()) {
            if (!used.has(key)) textures.delete(key);
        }
        render(performance.now());
    }
    function dispose() {
        disposed = true;
        assets.clear();
        pending.clear();
        textures.clear();
        display = [];
        cancelAnimationFrame(request);
        reducedMotion.onchange = null;
    }
    return {present, dispose, loadAsset, unloadAsset};
}

// Convert a primary touch to an ordinary press or a scroll. Cancel capture
// once before the first scroll, even if the viewport cannot move further.
// A pointer remains captured until up or cancellation. Raw touch events
// are interpreted by the same K recognizer as SDL, including non-primary IDs.
export function bindPointer(canvas, group, emit) {
    const fingers = new Set();
    let pointer = null;
    const coords = e => {
        const box = canvas.getBoundingClientRect();
        return [Math.floor(e.clientX - box.left), Math.floor(e.clientY - box.top)];
    };
    canvas.onpointerdown = e => {
        const touch = e.pointerType === "touch";
        if (e.button !== 0 || pointer !== null || (!touch && (fingers.size || !e.isPrimary))) return;
        group.focus();
        canvas.setPointerCapture(e.pointerId);
        if (touch) {
            fingers.add(e.pointerId);
            emit(10,...coords(e),e.pointerId);
        } else {
            pointer = e.pointerId;
            emit(1,...coords(e),0);
        }
    };
    canvas.onpointermove = canvas.onpointerleave = e => {
        if (fingers.has(e.pointerId)) {
            if (e.type === "pointermove") emit(11,...coords(e),e.pointerId);
        } else if (!fingers.size && e.pointerType !== "touch" && e.isPrimary &&
                   (pointer === null || pointer === e.pointerId)) emit(0,...coords(e),0);
    };
    canvas.onpointerup = e => {
        if (fingers.delete(e.pointerId)) emit(12,...coords(e),e.pointerId);
        else if (pointer === e.pointerId && e.button === 0) {
            pointer = null;
            emit(2,...coords(e),0);
        }
    };
    canvas.onpointercancel = canvas.onlostpointercapture = e => {
        if (fingers.delete(e.pointerId)) emit(13,-1,-1,e.pointerId);
        else if (pointer === e.pointerId) {
            pointer = null;
            emit(6,-1,-1,0);
        }
    };
    group.onblur = () => {
        fingers.clear();
        pointer = null;
        emit(6,-1,-1,0);
    };
    canvas.onwheel = e => {
        const scale = e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? canvas.clientHeight : 1;
        emit(0,...coords(e),Math.round(e.deltaY * scale));
        e.preventDefault();
    };
}
