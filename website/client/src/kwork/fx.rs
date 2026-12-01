//! Interactive WebGL shaders, spring reel, workflow theater, spotlights, 3D tilt, and dot field.

use crate::cover::{Frame, Result, css, element, flag, listen};
use js_sys::{Array, Float32Array, Reflect};
use std::{
    cell::{Cell, RefCell},
    f64::consts::TAU,
    rc::Rc,
};
use wasm_bindgen::{JsCast, JsValue, closure::Closure};
use web_sys::{
    CanvasRenderingContext2d, Document, Element, HtmlCanvasElement, HtmlElement,
    IntersectionObserver, IntersectionObserverEntry, KeyboardEvent, MediaQueryList,
    MutationObserver, MutationObserverInit, PointerEvent, ResizeObserver, WebGlContextAttributes,
    WebGlProgram, WebGlRenderingContext as GL, WebGlShader, WebGlUniformLocation, Window,
};

const QUAD_VERT: &str = r#"
attribute vec2 a_pos;
varying vec2 v_uv;
void main() {
    v_uv = a_pos * 0.5 + 0.5;
    gl_Position = vec4(a_pos, 0.0, 1.0);
}
"#;

const AURORA_FRAG: &str = r#"
precision mediump float;
varying vec2 v_uv;
uniform vec2 u_res;
uniform vec2 u_pointer;
uniform float u_time;
uniform float u_dark;

float hash(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
        f.y
    );
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.52;
    mat2 rot = mat2(0.84, -0.54, 0.54, 0.84);
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = rot * p * 1.92 + vec2(5.2, 3.7);
        a *= 0.5;
    }
    return v;
}

void main() {
    float aspect = u_res.x / max(u_res.y, 1.0);
    vec2 p = (v_uv - vec2(0.5, 0.56)) * vec2(aspect * 0.72, 1.0);
    vec2 ptr = (u_pointer - vec2(0.5, 0.56)) * vec2(aspect * 0.72, 1.0);
    float t = u_time * 0.24;

    // Sweeping architectural horizon arc + subtle pointer deflection
    float bend = 0.24 * p.x * p.x - 0.045 * (p.x - ptr.x);
    float arcDist = p.y + bend - 0.12;
    float crest = exp(-abs(arcDist) * 7.5);
    float scatter = exp(-max(arcDist, -0.25) * max(arcDist, -0.25) * 9.0);

    // Flowing FBM silk caustics
    vec2 q = vec2(
        fbm(p * 2.1 + vec2(t * 0.45, -t * 0.28)),
        fbm(p * 2.4 + vec2(-t * 0.32, t * 0.36) + 3.9)
    );
    float caustic = sin((p.x + q.x * 0.55) * 5.2 - t * 1.1) * 0.5 + 0.5;
    float ribbons = pow(caustic, 2.2) * fbm(p * 1.8 + q * 1.35 + vec2(0.0, -t * 0.4));
    float ptrGlow = exp(-dot(p - ptr, p - ptr) * 2.4) * 0.42;

    // Studio palette: obsidian + burnished amber + atmospheric cobalt
    vec3 darkAmber = vec3(0.96, 0.64, 0.20);
    vec3 darkCobalt = vec3(0.32, 0.56, 0.96);
    vec3 darkCrest = vec3(0.98, 0.96, 0.92);

    vec3 lightAmber = vec3(0.90, 0.52, 0.10);
    vec3 lightCobalt = vec3(0.20, 0.46, 0.88);
    vec3 lightCrest = vec3(0.98, 0.84, 0.62);

    vec3 cAmber = mix(lightAmber, darkAmber, u_dark);
    vec3 cCobalt = mix(lightCobalt, darkCobalt, u_dark);
    vec3 cCrest = mix(lightCrest, darkCrest, u_dark);

    float mixBand = clamp(0.5 + 0.5 * sin(p.x * 2.1 + q.y * 2.2 - t * 0.5), 0.0, 1.0);
    vec3 col = mix(cAmber, cCobalt, mixBand * 0.58);
    col = mix(col, cCrest, clamp(crest * 0.62 + ptrGlow * 0.35, 0.0, 0.82));

    float energy = crest * 0.52 + ribbons * scatter * 0.66 + ptrGlow * 0.38;
    float radialMask = smoothstep(1.32, 0.18, length(p * vec2(0.76, 1.12)));
    float alpha = clamp(energy * radialMask * mix(0.46, 0.72, u_dark), 0.0, 0.85);

    gl_FragColor = vec4(col * alpha, alpha);
}
"#;

const HEAT_FRAG: &str = r#"
precision mediump float;
varying vec2 v_uv;
uniform vec2 u_res;
uniform vec2 u_pointer;
uniform float u_time;
uniform float u_hover;

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
        f.y
    );
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.54;
    mat2 r = mat2(0.82, -0.57, 0.57, 0.82);
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = r * p * 1.88 + 8.17;
        a *= 0.5;
    }
    return v;
}

vec3 palette(float h) {
    vec3 c0 = vec3(0.068, 0.072, 0.088);
    vec3 c1 = vec3(0.13, 0.18, 0.32);
    vec3 c2 = vec3(0.38, 0.20, 0.12);
    vec3 c3 = vec3(0.82, 0.46, 0.15);
    vec3 c4 = vec3(0.30, 0.54, 0.90);
    vec3 col = mix(c0, c1, smoothstep(0.08, 0.36, h));
    col = mix(col, c2, smoothstep(0.32, 0.58, h));
    col = mix(col, c3, smoothstep(0.54, 0.80, h));
    return mix(col, c4, smoothstep(0.76, 0.98, h));
}

void main() {
    float aspect = u_res.x / max(u_res.y, 1.0);
    vec2 p = (v_uv - 0.5) * vec2(aspect, 1.0);
    float t = u_time * (0.40 + u_hover * 0.30);

    vec2 w = vec2(
        fbm(p * 0.95 + vec2(t * 0.44, -t * 0.30)),
        fbm(p * 1.15 + vec2(-t * 0.28, t * 0.40) + 4.7)
    );
    vec2 fp = p * 0.72 + w * 1.60 + vec2(0.10 * t, -0.52 * t);
    float caustic = abs(sin(fp.x * 3.8 + w.x * 1.8) + sin(fp.y * 4.3 - w.y * 1.5 + t * 0.4)) * 0.5;
    float field = pow(clamp(caustic, 0.0, 1.0), 1.55) * 0.60 + fbm(fp) * 0.34;

    vec2 ptr = (u_pointer - 0.5) * vec2(aspect, 1.0);
    float ptrHeat = exp(-dot(p - ptr, p - ptr) * 2.1) * (0.20 + u_hover * 0.50);

    vec2 q = abs(p) - vec2(aspect * 0.5 - 0.5, 0.0);
    float edgeDist = abs(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.48);
    float rim = exp(-edgeDist * 8.5) * (0.20 + u_hover * 0.26);
    float centerCalm = smoothstep(0.80, 0.14, length(p * vec2(0.50, 1.0)));

    float heat = clamp(field * (0.46 + u_hover * 0.32) + ptrHeat + rim - centerCalm * 0.20, 0.0, 1.0);
    vec3 col = palette(heat);

    float g = (hash(floor(gl_FragCoord.xy)) - 0.5) * 0.03;
    col = clamp(col + vec3(g), 0.0, 1.0);
    gl_FragColor = vec4(col, 1.0);
}
"#;

fn compile_shader(gl: &GL, ty: u32, src: &str) -> Option<WebGlShader> {
    let sh = gl.create_shader(ty)?;
    gl.shader_source(&sh, src);
    gl.compile_shader(&sh);
    if gl
        .get_shader_parameter(&sh, GL::COMPILE_STATUS)
        .as_bool()
        .unwrap_or(false)
    {
        Some(sh)
    } else {
        gl.delete_shader(Some(&sh));
        None
    }
}

fn build_quad_program(gl: &GL, frag_src: &str) -> Option<(WebGlProgram, u32)> {
    let vs = compile_shader(gl, GL::VERTEX_SHADER, QUAD_VERT)?;
    let fs = compile_shader(gl, GL::FRAGMENT_SHADER, frag_src)?;
    let program = gl.create_program()?;
    gl.attach_shader(&program, &vs);
    gl.attach_shader(&program, &fs);
    gl.link_program(&program);
    gl.delete_shader(Some(&vs));
    gl.delete_shader(Some(&fs));
    if !gl
        .get_program_parameter(&program, GL::LINK_STATUS)
        .as_bool()
        .unwrap_or(false)
    {
        gl.delete_program(Some(&program));
        return None;
    }
    let buf = gl.create_buffer()?;
    gl.bind_buffer(GL::ARRAY_BUFFER, Some(&buf));
    let quad: [f32; 12] = [
        -1.0, -1.0, 1.0, -1.0, -1.0, 1.0, -1.0, 1.0, 1.0, -1.0, 1.0, 1.0,
    ];
    let arr = Float32Array::from(quad.as_slice());
    gl.buffer_data_with_array_buffer_view(GL::ARRAY_BUFFER, &arr, GL::STATIC_DRAW);
    let attr_pos = gl.get_attrib_location(&program, "a_pos").max(0) as u32;
    Some((program, attr_pos))
}

fn is_dark_theme(document: &Document) -> bool {
    document
        .document_element()
        .and_then(|el| el.get_attribute("data-theme"))
        .as_deref()
        == Some("dark")
}

fn observe_theme_attr(document: &Document, mut on_change: impl FnMut() + 'static) {
    let Some(doc_el) = document.document_element() else {
        return;
    };
    let cb = Closure::<dyn FnMut(Array)>::new(move |_records: Array| {
        on_change();
    });
    let init = MutationObserverInit::new();
    init.set_attributes(true);
    let filter = Array::new();
    filter.push(&JsValue::from_str("data-theme"));
    init.set_attribute_filter(&filter);
    if let Ok(mo) = MutationObserver::new(cb.as_ref().unchecked_ref()) {
        let _ = mo.observe_with_options(&doc_el, &init);
        std::mem::forget(mo);
        cb.forget();
    }
}

struct AuroraState {
    window: Window,
    document: Document,
    reduced: MediaQueryList,
    canvas: HtmlCanvasElement,
    gl: GL,
    program: WebGlProgram,
    attr_pos: u32,
    u_res: Option<WebGlUniformLocation>,
    u_pointer: Option<WebGlUniformLocation>,
    u_time: Option<WebGlUniformLocation>,
    u_dark: Option<WebGlUniformLocation>,
    px: f64,
    py: f64,
    goal_px: f64,
    goal_py: f64,
    dark: f64,
    visible: bool,
    cw: u32,
    ch: u32,
    last_ms: f64,
    start_ms: Option<f64>,
    force_draw: bool,
}

impl AuroraState {
    fn sync_size(&mut self) {
        let rect = self.canvas.get_bounding_client_rect();
        let scale = (self.window.device_pixel_ratio() * 0.55).clamp(0.5, 1.1);
        let w = (rect.width().max(320.0) * scale).round().max(1.0) as u32;
        let h = (rect.height().max(180.0) * scale).round().max(1.0) as u32;
        self.cw = w;
        self.ch = h;
        if self.canvas.width() != w || self.canvas.height() != h {
            self.canvas.set_width(w);
            self.canvas.set_height(h);
        }
    }

    fn draw_frame(&mut self, t: f32) {
        if self.cw == 0 || self.ch == 0 {
            self.sync_size();
        }
        let w = self.cw;
        let h = self.ch;
        let goal_dark = if is_dark_theme(&self.document) {
            1.0
        } else {
            0.0
        };
        if self.force_draw {
            self.dark = goal_dark;
        } else {
            self.dark += (goal_dark - self.dark) * 0.18;
        }
        self.force_draw = false;

        self.gl.viewport(0, 0, w as i32, h as i32);
        self.gl.clear_color(0.0, 0.0, 0.0, 0.0);
        self.gl.clear(GL::COLOR_BUFFER_BIT);
        self.gl.use_program(Some(&self.program));
        self.gl.enable_vertex_attrib_array(self.attr_pos);
        self.gl
            .vertex_attrib_pointer_with_i32(self.attr_pos, 2, GL::FLOAT, false, 0, 0);
        self.gl.uniform2f(self.u_res.as_ref(), w as f32, h as f32);
        self.gl.uniform2f(
            self.u_pointer.as_ref(),
            self.px as f32,
            (1.0 - self.py) as f32,
        );
        self.gl.uniform1f(self.u_time.as_ref(), t);
        self.gl.uniform1f(self.u_dark.as_ref(), self.dark as f32);
        self.gl.draw_arrays(GL::TRIANGLES, 0, 6);
        flag(&self.canvas, "data-aurora-ready", true);
    }

    fn tick(&mut self, now: f64) -> bool {
        if self.document.hidden() || !self.visible || self.gl.is_context_lost() {
            return false;
        }
        if self.reduced.matches() {
            if self.force_draw {
                self.draw_frame(1.6);
            }
            return false;
        }
        if !self.force_draw && self.last_ms != 0.0 && now - self.last_ms < 28.0 {
            return true;
        }
        self.last_ms = now;
        let t0 = *self.start_ms.get_or_insert(now);
        let t = ((now - t0) / 1000.0) as f32;

        self.px += (self.goal_px - self.px) * 0.10;
        self.py += (self.goal_py - self.py) * 0.10;
        self.draw_frame(t);
        true
    }
}

pub(super) fn init_aurora_gl(
    window: &Window,
    document: &Document,
    root: &Element,
    reduced: &MediaQueryList,
) -> Result {
    let nodes = root.query_selector_all("[data-kwork-aurora]")?;
    for idx in 0..nodes.length() {
        let Some(canvas) = nodes
            .item(idx)
            .and_then(|n| n.dyn_into::<HtmlCanvasElement>().ok())
        else {
            continue;
        };
        let host = canvas
            .closest("section")
            .ok()
            .flatten()
            .or_else(|| canvas.parent_element());
        let Some(host) = host else {
            continue;
        };

        let attrs = WebGlContextAttributes::new();
        attrs.set_alpha(true);
        attrs.set_premultiplied_alpha(true);
        attrs.set_antialias(false);
        attrs.set_depth(false);
        attrs.set_preserve_drawing_buffer(true);
        let Ok(Some(ctx)) = canvas.get_context_with_context_options("webgl", &attrs) else {
            continue;
        };
        let Ok(gl) = ctx.dyn_into::<GL>() else {
            continue;
        };
        let Some((program, attr_pos)) = build_quad_program(&gl, AURORA_FRAG) else {
            continue;
        };

        let init_dark = if is_dark_theme(document) { 1.0 } else { 0.0 };
        let state = Rc::new(RefCell::new(AuroraState {
            window: window.clone(),
            document: document.clone(),
            reduced: reduced.clone(),
            canvas: canvas.clone(),
            u_res: gl.get_uniform_location(&program, "u_res"),
            u_pointer: gl.get_uniform_location(&program, "u_pointer"),
            u_time: gl.get_uniform_location(&program, "u_time"),
            u_dark: gl.get_uniform_location(&program, "u_dark"),
            gl,
            program,
            attr_pos,
            px: 0.5,
            py: 0.42,
            goal_px: 0.5,
            goal_py: 0.42,
            dark: init_dark,
            visible: true,
            cw: 0,
            ch: 0,
            last_ms: 0.0,
            start_ms: None,
            force_draw: true,
        }));

        state.borrow_mut().draw_frame(1.4);

        let frame = Frame::new(window, {
            let st = state.clone();
            move |now| st.borrow_mut().tick(now)
        });

        listen(window, "resize", {
            let st = state.clone();
            let fr = frame.clone();
            move |_| {
                let mut s = st.borrow_mut();
                s.cw = 0;
                s.ch = 0;
                s.force_draw = true;
                fr.request();
            }
        })?;

        let io_cb = Closure::<dyn FnMut(Array)>::new({
            let st = state.clone();
            let fr = frame.clone();
            move |entries: Array| {
                let mut vis = false;
                if let Ok(mut s) = st.try_borrow_mut() {
                    for item in entries.iter() {
                        if let Ok(e) = item.dyn_into::<IntersectionObserverEntry>() {
                            s.visible = e.is_intersecting();
                            if s.visible {
                                s.force_draw = true;
                            }
                        }
                    }
                    vis = s.visible;
                }
                if vis {
                    fr.request();
                }
            }
        });
        if let Ok(io) = IntersectionObserver::new(io_cb.as_ref().unchecked_ref()) {
            io.observe(&host);
            std::mem::forget(io);
        }
        io_cb.forget();

        listen(&host, "pointermove", {
            let st = state.clone();
            let host = host.clone();
            let fr = frame.clone();
            let media = reduced.clone();
            move |ev| {
                if media.matches() {
                    return;
                }
                let Some(pe) = ev.dyn_ref::<PointerEvent>() else {
                    return;
                };
                if pe.pointer_type() == "touch" {
                    return;
                }
                let r = host.get_bounding_client_rect();
                if r.width() > 1.0 && r.height() > 1.0 {
                    let mut s = st.borrow_mut();
                    s.goal_px = ((f64::from(pe.client_x()) - r.left()) / r.width()).clamp(0.0, 1.0);
                    s.goal_py = ((f64::from(pe.client_y()) - r.top()) / r.height()).clamp(0.0, 1.0);
                }
                fr.request();
            }
        })?;

        listen(&host, "pointerleave", {
            let st = state.clone();
            move |_| {
                let mut s = st.borrow_mut();
                s.goal_px = 0.5;
                s.goal_py = 0.42;
            }
        })?;

        listen(document, "visibilitychange", {
            let st = state.clone();
            let fr = frame.clone();
            move |_| {
                if !st.borrow().document.hidden() && st.borrow().visible {
                    fr.request();
                }
            }
        })?;

        listen(window, "kui:theme-change", {
            let st = state.clone();
            let fr = frame.clone();
            move |_| {
                st.borrow_mut().force_draw = true;
                fr.request();
            }
        })?;

        observe_theme_attr(document, {
            let st = state.clone();
            let fr = frame.clone();
            move || {
                if let Ok(mut s) = st.try_borrow_mut() {
                    s.force_draw = true;
                }
                fr.request();
            }
        });

        frame.request();
    }
    Ok(())
}

struct HeatBtnState {
    window: Window,
    document: Document,
    reduced: MediaQueryList,
    target: HtmlElement,
    canvas: HtmlCanvasElement,
    gl: GL,
    program: WebGlProgram,
    attr_pos: u32,
    u_res: Option<WebGlUniformLocation>,
    u_pointer: Option<WebGlUniformLocation>,
    u_time: Option<WebGlUniformLocation>,
    u_hover: Option<WebGlUniformLocation>,
    px: f64,
    py: f64,
    goal_px: f64,
    goal_py: f64,
    hover: f64,
    goal_hover: f64,
    visible: bool,
    cw: u32,
    ch: u32,
    last_ms: f64,
    start_ms: Option<f64>,
}

impl HeatBtnState {
    fn sync_size(&mut self) {
        let dpr = self.window.device_pixel_ratio().clamp(1.0, 1.35);
        let w = (f64::from(self.target.client_width().max(180)) * dpr)
            .round()
            .max(1.0) as u32;
        let h = (f64::from(self.target.client_height().max(52)) * dpr)
            .round()
            .max(1.0) as u32;
        self.cw = w;
        self.ch = h;
        if self.canvas.width() != w || self.canvas.height() != h {
            self.canvas.set_width(w);
            self.canvas.set_height(h);
        }
    }

    fn draw_frame(&mut self, t: f32) {
        if self.cw == 0 || self.ch == 0 {
            self.sync_size();
        }
        let w = self.cw;
        let h = self.ch;
        self.gl.viewport(0, 0, w as i32, h as i32);
        self.gl.use_program(Some(&self.program));
        self.gl.enable_vertex_attrib_array(self.attr_pos);
        self.gl
            .vertex_attrib_pointer_with_i32(self.attr_pos, 2, GL::FLOAT, false, 0, 0);
        self.gl.uniform2f(self.u_res.as_ref(), w as f32, h as f32);
        self.gl.uniform2f(
            self.u_pointer.as_ref(),
            self.px as f32,
            (1.0 - self.py) as f32,
        );
        self.gl.uniform1f(self.u_time.as_ref(), t);
        self.gl.uniform1f(self.u_hover.as_ref(), self.hover as f32);
        self.gl.draw_arrays(GL::TRIANGLES, 0, 6);
        flag(&self.target, "data-heat-ready", true);
    }

    fn tick(&mut self, now: f64) -> bool {
        if self.document.hidden()
            || !self.visible
            || self.reduced.matches()
            || self.gl.is_context_lost()
        {
            return false;
        }
        let min_dt = if self.hover > 0.02 || self.goal_hover > 0.02 {
            15.0
        } else {
            32.0
        };
        if self.last_ms != 0.0 && now - self.last_ms < min_dt {
            return true;
        }
        self.last_ms = now;
        let t0 = *self.start_ms.get_or_insert(now);
        let t = ((now - t0) / 1000.0) as f32;

        self.px += (self.goal_px - self.px) * 0.16;
        self.py += (self.goal_py - self.py) * 0.16;
        self.hover += (self.goal_hover - self.hover) * 0.12;
        self.draw_frame(t);
        true
    }
}

pub(super) fn init_heat_buttons(
    window: &Window,
    document: &Document,
    root: &Element,
    reduced: &MediaQueryList,
) -> Result {
    if reduced.matches() {
        return Ok(());
    }
    let nodes = root.query_selector_all("[data-kwork-heat]")?;
    for idx in 0..nodes.length() {
        let Some(target) = nodes
            .item(idx)
            .and_then(|n| n.dyn_into::<HtmlElement>().ok())
        else {
            continue;
        };
        let Ok(canvas) = element::<HtmlCanvasElement>(&target, ".kwork-heat-canvas") else {
            continue;
        };
        let attrs = WebGlContextAttributes::new();
        attrs.set_alpha(false);
        attrs.set_antialias(false);
        attrs.set_depth(false);
        attrs.set_preserve_drawing_buffer(true);
        let Ok(Some(ctx)) = canvas.get_context_with_context_options("webgl", &attrs) else {
            continue;
        };
        let Ok(gl) = ctx.dyn_into::<GL>() else {
            continue;
        };
        let Some((program, attr_pos)) = build_quad_program(&gl, HEAT_FRAG) else {
            continue;
        };

        let state = Rc::new(RefCell::new(HeatBtnState {
            window: window.clone(),
            document: document.clone(),
            reduced: reduced.clone(),
            target: target.clone(),
            canvas,
            u_res: gl.get_uniform_location(&program, "u_res"),
            u_pointer: gl.get_uniform_location(&program, "u_pointer"),
            u_time: gl.get_uniform_location(&program, "u_time"),
            u_hover: gl.get_uniform_location(&program, "u_hover"),
            gl,
            program,
            attr_pos,
            px: 0.5,
            py: 0.5,
            goal_px: 0.5,
            goal_py: 0.5,
            hover: 0.0,
            goal_hover: 0.0,
            visible: true,
            cw: 0,
            ch: 0,
            last_ms: 0.0,
            start_ms: None,
        }));

        state.borrow_mut().draw_frame(0.8);

        let frame = Frame::new(window, {
            let st = state.clone();
            move |now| st.borrow_mut().tick(now)
        });

        listen(window, "resize", {
            let st = state.clone();
            let fr = frame.clone();
            move |_| {
                let mut s = st.borrow_mut();
                s.cw = 0;
                s.ch = 0;
                fr.request();
            }
        })?;

        let io_cb = Closure::<dyn FnMut(Array)>::new({
            let st = state.clone();
            let fr = frame.clone();
            move |entries: Array| {
                let mut vis = false;
                if let Ok(mut s) = st.try_borrow_mut() {
                    for entry in entries.iter() {
                        if let Ok(e) = entry.dyn_into::<IntersectionObserverEntry>() {
                            s.visible = e.is_intersecting();
                        }
                    }
                    vis = s.visible;
                }
                if vis {
                    fr.request();
                }
            }
        });
        if let Ok(io) = IntersectionObserver::new(io_cb.as_ref().unchecked_ref()) {
            io.observe(&target);
            std::mem::forget(io);
        }
        io_cb.forget();

        listen(&target, "pointermove", {
            let st = state.clone();
            let tgt = target.clone();
            let fr = frame.clone();
            move |ev| {
                let Some(p) = ev.dyn_ref::<PointerEvent>() else {
                    return;
                };
                let r = tgt.get_bounding_client_rect();
                if r.width() > 1.0 && r.height() > 1.0 {
                    let mut s = st.borrow_mut();
                    s.goal_px = ((f64::from(p.client_x()) - r.left()) / r.width()).clamp(0.0, 1.0);
                    s.goal_py = ((f64::from(p.client_y()) - r.top()) / r.height()).clamp(0.0, 1.0);
                    s.goal_hover = 1.0;
                }
                fr.request();
            }
        })?;

        for ev_name in ["pointerleave", "pointercancel"] {
            listen(&target, ev_name, {
                let st = state.clone();
                move |_| {
                    let mut s = st.borrow_mut();
                    s.goal_hover = 0.0;
                    s.goal_px = 0.5;
                    s.goal_py = 0.5;
                }
            })?;
        }

        listen(document, "visibilitychange", {
            let st = state.clone();
            let fr = frame.clone();
            move |_| {
                if !st.borrow().document.hidden() && st.borrow().visible {
                    fr.request();
                }
            }
        })?;

        frame.request();
    }
    Ok(())
}

struct ReelMotion {
    page: Document,
    media: MediaQueryList,
    tickets: Vec<(HtmlElement, f64)>,
    hover: bool,
    visible: bool,
    destination: f64,
    position: f64,
    velocity: f64,
    previous: Option<f64>,
    next_change: Option<f64>,
}

impl ReelMotion {
    fn draw(&self) {
        let count = self.tickets.len().max(1) as f64;
        let half = count * 0.5;
        for (ticket, slot) in &self.tickets {
            let offset = (slot - self.position + half).rem_euclid(count) - half;
            let d = offset.abs();
            css(
                ticket,
                "transform",
                &format!(
                    "translate3d(0,{:.3}%,0) scale({:.4}) rotateX({:.2}deg)",
                    offset * 105.0,
                    1.0 - 0.11 * d,
                    -14.0 * offset
                ),
            );
            css(
                ticket,
                "opacity",
                &format!(
                    "{:.4}",
                    (-1.72 * d * d).exp() * ((1.65 - d) * 3.0).clamp(0.0, 1.0)
                ),
            );
        }
    }

    fn tick(&mut self, now: f64) -> bool {
        let reduced = self.media.matches();
        let active = !reduced && self.visible && !self.page.hidden();
        if active && !self.hover {
            let next = self.next_change.get_or_insert(now + 3100.0);
            if now >= *next {
                self.destination += 1.0;
                *next = now + 3100.0;
            }
        } else {
            self.next_change = None;
        }

        let dt = (now - self.previous.unwrap_or(now)).clamp(0.0, 50.0) / 1000.0;
        let count = self.tickets.len().max(1) as f64;
        let offset = self.position - self.destination;
        if offset != 0.0 || self.velocity != 0.0 {
            let slope = self.velocity + 13.8 * offset;
            let decay = (-13.8 * dt).exp();
            self.position = self.destination + (offset + slope * dt) * decay;
            self.velocity = (self.velocity - 13.8 * slope * dt) * decay;
            if reduced
                || ((self.position - self.destination).abs() < 0.001 && self.velocity.abs() < 0.014)
            {
                self.destination = self.destination.rem_euclid(count);
                self.position = self.destination;
                self.velocity = 0.0;
            }
            self.draw();
        }
        let keep = active || self.position != self.destination;
        self.previous = keep.then_some(now);
        keep
    }
}

pub(super) fn init_hero_reel(
    window: &Window,
    document: &Document,
    root: &Element,
    reduced: &MediaQueryList,
) -> Result {
    let Some(reel_el) = root.query_selector("[data-kwork-reel]")? else {
        return Ok(());
    };
    let slots = reel_el.query_selector_all("[data-kwork-slot]")?;
    let tickets: Vec<(HtmlElement, f64)> = (0..slots.length())
        .filter_map(|i| {
            let el: HtmlElement = slots.item(i)?.dyn_into().ok()?;
            let slot: f64 = el.get_attribute("data-kwork-slot")?.parse().ok()?;
            Some((el, slot))
        })
        .collect();
    if tickets.is_empty() {
        return Ok(());
    }

    let state = Rc::new(RefCell::new(ReelMotion {
        page: document.clone(),
        media: reduced.clone(),
        tickets,
        hover: false,
        visible: true,
        destination: 0.0,
        position: 0.0,
        velocity: 0.0,
        previous: None,
        next_change: None,
    }));
    state.borrow().draw();

    let frame = Frame::new(window, {
        let st = state.clone();
        move |now| st.borrow_mut().tick(now)
    });

    listen(&reel_el, "click", {
        let st = state.clone();
        let fr = frame.clone();
        move |_| {
            let mut m = st.borrow_mut();
            m.destination += 1.0;
            m.next_change = None;
            fr.request();
        }
    })?;

    for (ev_name, hover) in [("pointerenter", true), ("pointerleave", false)] {
        let st = state.clone();
        let fr = frame.clone();
        listen(&reel_el, ev_name, move |_| {
            let mut m = st.borrow_mut();
            m.hover = hover;
            m.next_change = None;
            fr.request();
        })?;
    }

    let io_cb = Closure::<dyn FnMut(Array)>::new({
        let st = state.clone();
        let fr = frame.clone();
        move |entries: Array| {
            for item in entries.iter() {
                if let Ok(e) = item.dyn_into::<IntersectionObserverEntry>() {
                    st.borrow_mut().visible = e.is_intersecting();
                    fr.request();
                }
            }
        }
    });
    if let Ok(io) = IntersectionObserver::new(io_cb.as_ref().unchecked_ref()) {
        io.observe(&reel_el);
        std::mem::forget(io);
    }
    io_cb.forget();

    for (target, ev) in [
        (document.as_ref(), "visibilitychange"),
        (reduced.as_ref(), "change"),
    ] {
        let fr = frame.clone();
        listen(target, ev, move |_| fr.request())?;
    }

    frame.request();
    Ok(())
}

pub(super) fn init_magnetic_floats(
    window: &Window,
    root: &Element,
    reduced: &MediaQueryList,
) -> Result {
    let Some(hero) = root.query_selector("[data-kwork-hero]")? else {
        return Ok(());
    };
    let nodes = hero.query_selector_all("[data-kwork-magnet]")?;
    let tiles: Vec<(HtmlElement, f64, f64)> = (0..nodes.length())
        .filter_map(|i| {
            let el: HtmlElement = nodes.item(i)?.dyn_into().ok()?;
            let dx = el
                .get_attribute("data-depth-x")
                .and_then(|s| s.parse::<f64>().ok())
                .unwrap_or(0.8);
            let dy = el
                .get_attribute("data-depth-y")
                .and_then(|s| s.parse::<f64>().ok())
                .unwrap_or(0.6);
            Some((el, dx, dy))
        })
        .collect();
    if tiles.is_empty() {
        return Ok(());
    }

    let pending: Rc<Cell<Option<(f64, f64)>>> = Rc::new(Cell::new(None));
    let tiles_rc = Rc::new(tiles);
    let frame = Frame::new(window, {
        let pending = pending.clone();
        let tiles = tiles_rc.clone();
        move |_| {
            if let Some((nx, ny)) = pending.take() {
                for (el, dx, dy) in tiles.iter() {
                    let mx = nx * dx * 18.0;
                    let my = ny * dy * 14.0;
                    css(el, "--mag-x", &format!("{mx:.1}px"));
                    css(el, "--mag-y", &format!("{my:.1}px"));
                }
            }
            false
        }
    });

    listen(&hero, "pointermove", {
        let hero = hero.clone();
        let pending = pending.clone();
        let fr = frame.clone();
        let media = reduced.clone();
        move |ev| {
            if media.matches() {
                return;
            }
            let Some(pe) = ev.dyn_ref::<PointerEvent>() else {
                return;
            };
            if pe.pointer_type() == "touch" {
                return;
            }
            let r = hero.get_bounding_client_rect();
            if r.width() > 1.0 && r.height() > 1.0 {
                let nx = ((f64::from(pe.client_x()) - r.left()) / r.width() - 0.5) * 2.0;
                let ny = ((f64::from(pe.client_y()) - r.top()) / r.height() - 0.5) * 2.0;
                pending.set(Some((nx.clamp(-1.0, 1.0), ny.clamp(-1.0, 1.0))));
                fr.request();
            }
        }
    })?;

    listen(&hero, "pointerleave", {
        let pending = pending.clone();
        let tiles = tiles_rc.clone();
        move |_| {
            pending.set(None);
            for (el, _, _) in tiles.iter() {
                css(el, "--mag-x", "0px");
                css(el, "--mag-y", "0px");
            }
        }
    })
}

const STAGE_IDS: [&str; 4] = ["plan", "swarm", "diff", "space"];
const STAGE_DURATION_MS: f64 = 5200.0;

struct FactoryPlayer {
    document: Document,
    reduced: MediaQueryList,
    theater: Element,
    buttons: Vec<(String, HtmlElement)>,
    fills: Vec<(String, HtmlElement)>,
    panels: Vec<(String, HtmlElement)>,
    test_counter: Option<HtmlElement>,
    active_idx: usize,
    elapsed_ms: f64,
    last_ms: f64,
    visible: bool,
    hovered: bool,
    focused: bool,
    counter_anim: Option<(f64, f64)>,
}

impl FactoryPlayer {
    fn set_stage(&mut self, idx: usize, focus_btn: bool, manual: bool, now: f64) {
        let idx = idx % STAGE_IDS.len();
        self.active_idx = idx;
        self.elapsed_ms = 0.0;
        let active_id = STAGE_IDS[idx];
        let _ = self.theater.set_attribute("data-active-stage", active_id);
        flag(&self.theater, "data-switched", true);

        for (id, btn) in &self.buttons {
            let on = id == active_id;
            let _ = btn.class_list().toggle_with_force("is-active", on);
            let _ = btn.set_attribute("aria-selected", if on { "true" } else { "false" });
            let _ = btn.set_attribute("tabindex", if on { "0" } else { "-1" });
            if on && focus_btn {
                let _ = btn.focus();
            }
        }

        let fill_val = if manual && (self.hovered || self.focused || self.reduced.matches()) {
            "1"
        } else {
            "0"
        };
        for (id, fill) in &self.fills {
            css(
                fill,
                "--stage-p",
                if id == active_id { fill_val } else { "0" },
            );
        }

        for (id, panel) in &self.panels {
            let on = id == active_id;
            panel.set_hidden(!on);
            let _ = panel.class_list().toggle_with_force("is-active", on);
        }

        if active_id == "diff" {
            if self.reduced.matches() {
                if let Some(counter) = &self.test_counter {
                    counter.set_text_content(Some("166"));
                }
                self.counter_anim = None;
            } else {
                self.counter_anim = Some((now, 520.0));
            }
        } else {
            self.counter_anim = None;
        }
    }

    fn tick(&mut self, now: f64) -> bool {
        let mut keep_for_counter = false;
        if let Some((start_ms, dur_ms)) = self.counter_anim {
            let t = ((now - start_ms) / dur_ms).clamp(0.0, 1.0);
            let eased = 1.0 - (1.0 - t).powi(3);
            let val = (118.0 + (166.0 - 118.0) * eased).round() as u32;
            if let Some(counter) = &self.test_counter {
                counter.set_text_content(Some(&val.to_string()));
            }
            if t >= 1.0 {
                self.counter_anim = None;
            } else {
                keep_for_counter = true;
            }
        }

        let auto_run = !self.reduced.matches()
            && self.visible
            && !self.hovered
            && !self.focused
            && !self.document.hidden();

        if !auto_run {
            self.last_ms = 0.0;
            return keep_for_counter;
        }

        let dt = if self.last_ms == 0.0 {
            16.0
        } else {
            (now - self.last_ms).clamp(0.0, 64.0)
        };
        self.last_ms = now;
        self.elapsed_ms += dt;

        if self.elapsed_ms >= STAGE_DURATION_MS {
            let next = (self.active_idx + 1) % STAGE_IDS.len();
            self.set_stage(next, false, false, now);
        } else {
            let p = (self.elapsed_ms / STAGE_DURATION_MS).clamp(0.0, 1.0);
            let active_id = STAGE_IDS[self.active_idx];
            for (id, fill) in &self.fills {
                if id == active_id {
                    css(fill, "--stage-p", &format!("{p:.3}"));
                }
            }
        }
        true
    }
}

pub(super) fn init_factory_player(
    window: &Window,
    document: &Document,
    root: &Element,
    reduced: &MediaQueryList,
) -> Result {
    let Some(theater) = root.query_selector("[data-kwork-factory]")? else {
        return Ok(());
    };

    let btn_nodes = theater.query_selector_all("[data-kwork-stage-btn]")?;
    let buttons: Vec<(String, HtmlElement)> = (0..btn_nodes.length())
        .filter_map(|i| {
            let el: HtmlElement = btn_nodes.item(i)?.dyn_into().ok()?;
            let id = el.get_attribute("data-kwork-stage-btn")?;
            Some((id, el))
        })
        .collect();

    let fill_nodes = theater.query_selector_all("[data-kwork-stage-fill]")?;
    let fills: Vec<(String, HtmlElement)> = (0..fill_nodes.length())
        .filter_map(|i| {
            let el: HtmlElement = fill_nodes.item(i)?.dyn_into().ok()?;
            let id = el.get_attribute("data-kwork-stage-fill")?;
            Some((id, el))
        })
        .collect();

    let panel_nodes = theater.query_selector_all("[data-kwork-stage-panel]")?;
    let panels: Vec<(String, HtmlElement)> = (0..panel_nodes.length())
        .filter_map(|i| {
            let el: HtmlElement = panel_nodes.item(i)?.dyn_into().ok()?;
            let id = el.get_attribute("data-kwork-stage-panel")?;
            Some((id, el))
        })
        .collect();

    let test_counter = theater
        .query_selector("[data-kwork-test-count]")?
        .and_then(|n| n.dyn_into::<HtmlElement>().ok());

    let state = Rc::new(RefCell::new(FactoryPlayer {
        document: document.clone(),
        reduced: reduced.clone(),
        theater: theater.clone(),
        buttons,
        fills,
        panels,
        test_counter,
        active_idx: 0,
        elapsed_ms: 0.0,
        last_ms: 0.0,
        visible: false,
        hovered: false,
        focused: false,
        counter_anim: None,
    }));

    let frame = Frame::new(window, {
        let st = state.clone();
        move |now| st.borrow_mut().tick(now)
    });

    let io_cb = Closure::<dyn FnMut(Array)>::new({
        let st = state.clone();
        let fr = frame.clone();
        move |entries: Array| {
            for item in entries.iter() {
                if let Ok(e) = item.dyn_into::<IntersectionObserverEntry>() {
                    st.borrow_mut().visible = e.is_intersecting();
                    fr.request();
                }
            }
        }
    });
    if let Ok(io) = IntersectionObserver::new(io_cb.as_ref().unchecked_ref()) {
        io.observe(&theater);
        std::mem::forget(io);
    }
    io_cb.forget();

    listen(&theater, "click", {
        let st = state.clone();
        let fr = frame.clone();
        let win = window.clone();
        move |ev| {
            let Some(target) = ev.target().and_then(|t| t.dyn_into::<Element>().ok()) else {
                return;
            };
            if let Ok(Some(btn)) = target.closest("[data-kwork-stage-btn]")
                && let Some(key) = btn.get_attribute("data-kwork-stage-btn")
                && let Some(idx) = STAGE_IDS.iter().position(|&s| s == key)
            {
                let now = win.performance().map(|p| p.now()).unwrap_or_default();
                st.borrow_mut().set_stage(idx, false, true, now);
                fr.request();
            }
        }
    })?;

    listen(&theater, "keydown", {
        let st = state.clone();
        let fr = frame.clone();
        let win = window.clone();
        move |ev| {
            let Some(k) = ev.dyn_ref::<KeyboardEvent>() else {
                return;
            };
            if k.default_prevented() || k.is_composing() {
                return;
            }
            let Some(target) = ev.target().and_then(|t| t.dyn_into::<Element>().ok()) else {
                return;
            };
            if !target.has_attribute("data-kwork-stage-btn") {
                return;
            }
            let cur = st.borrow().active_idx;
            let len = STAGE_IDS.len();
            let next = match k.key().as_str() {
                "ArrowDown" | "ArrowRight" => (cur + 1) % len,
                "ArrowUp" | "ArrowLeft" => (cur + len - 1) % len,
                "Home" => 0,
                "End" => len - 1,
                _ => return,
            };
            ev.prevent_default();
            let now = win.performance().map(|p| p.now()).unwrap_or_default();
            st.borrow_mut().set_stage(next, true, true, now);
            fr.request();
        }
    })?;

    for (ev_name, hovered) in [("pointerenter", true), ("pointerleave", false)] {
        let st = state.clone();
        let fr = frame.clone();
        listen(&theater, ev_name, move |_| {
            let mut s = st.borrow_mut();
            s.hovered = hovered;
            s.last_ms = 0.0;
            fr.request();
        })?;
    }

    listen(&theater, "focusin", {
        let st = state.clone();
        move |_| {
            let mut s = st.borrow_mut();
            s.focused = true;
            s.last_ms = 0.0;
        }
    })?;

    listen(&theater, "focusout", {
        let st = state.clone();
        let theater = theater.clone();
        let fr = frame.clone();
        move |_| {
            let still_within = theater.matches(":focus-within").unwrap_or(false);
            let mut s = st.borrow_mut();
            s.focused = still_within;
            s.last_ms = 0.0;
            fr.request();
        }
    })?;

    for (target, ev) in [
        (document.as_ref(), "visibilitychange"),
        (reduced.as_ref(), "change"),
    ] {
        let fr = frame.clone();
        listen(target, ev, move |_| fr.request())?;
    }

    Ok(())
}

pub(super) fn init_spotlights(window: &Window, root: &Element, reduced: &MediaQueryList) -> Result {
    let groups = root.query_selector_all("[data-kwork-spotlight-group]")?;
    for g_idx in 0..groups.length() {
        let Some(group) = groups
            .item(g_idx)
            .and_then(|n| n.dyn_into::<Element>().ok())
        else {
            continue;
        };
        let spot_nodes = group.query_selector_all("[data-kwork-spot]")?;
        let spots: Vec<HtmlElement> = (0..spot_nodes.length())
            .filter_map(|i| spot_nodes.item(i)?.dyn_into::<HtmlElement>().ok())
            .collect();
        if spots.is_empty() {
            continue;
        }

        let spots_rc = Rc::new(spots);
        let pending: Rc<Cell<Option<(f64, f64)>>> = Rc::new(Cell::new(None));
        let frame = Frame::new(window, {
            let spots = spots_rc.clone();
            let pending = pending.clone();
            move |_| {
                if let Some((cx, cy)) = pending.take() {
                    for card in spots.iter() {
                        let r = card.get_bounding_client_rect();
                        let x = cx - r.left();
                        let y = cy - r.top();
                        css(card, "--spot-x", &format!("{x:.1}px"));
                        css(card, "--spot-y", &format!("{y:.1}px"));
                    }
                }
                false
            }
        });

        listen(&group, "pointermove", {
            let pending = pending.clone();
            let fr = frame.clone();
            let media = reduced.clone();
            move |ev| {
                if media.matches() {
                    return;
                }
                let Some(pe) = ev.dyn_ref::<PointerEvent>() else {
                    return;
                };
                if pe.pointer_type() == "touch" {
                    return;
                }
                pending.set(Some((f64::from(pe.client_x()), f64::from(pe.client_y()))));
                fr.request();
            }
        })?;

        listen(&group, "pointerleave", {
            let spots = spots_rc.clone();
            let pending = pending.clone();
            move |_| {
                pending.set(None);
                for card in spots.iter() {
                    css(card, "--spot-x", "-999px");
                    css(card, "--spot-y", "-999px");
                }
            }
        })?;
    }
    Ok(())
}

struct BentoTilt {
    surface: HtmlElement,
    cur_x: f64,
    cur_y: f64,
    cur_hover: f64,
    goal_x: f64,
    goal_y: f64,
    goal_hover: f64,
}

impl BentoTilt {
    fn reset(&mut self) {
        self.cur_x = 0.0;
        self.cur_y = 0.0;
        self.cur_hover = 0.0;
        self.goal_x = 0.0;
        self.goal_y = 0.0;
        self.goal_hover = 0.0;
        for prop in ["--tilt-rx", "--tilt-ry", "--tilt-lift"] {
            let _ = self.surface.style().remove_property(prop);
        }
    }

    fn step(&mut self, dt: f64) -> bool {
        let alpha = 1.0 - (-16.0 * dt).exp();
        self.cur_x += (self.goal_x - self.cur_x) * alpha;
        self.cur_y += (self.goal_y - self.cur_y) * alpha;
        self.cur_hover += (self.goal_hover - self.cur_hover) * alpha;

        let settled = (self.goal_x - self.cur_x).abs() < 0.002
            && (self.goal_y - self.cur_y).abs() < 0.002
            && (self.goal_hover - self.cur_hover).abs() < 0.003;

        if settled && self.goal_hover == 0.0 {
            self.reset();
            return false;
        }

        let rx = -self.cur_y * 3.8 * self.cur_hover;
        let ry = self.cur_x * 3.8 * self.cur_hover;
        let lift = -6.5 * self.cur_hover;

        css(&self.surface, "--tilt-rx", &format!("{rx:.3}deg"));
        css(&self.surface, "--tilt-ry", &format!("{ry:.3}deg"));
        css(&self.surface, "--tilt-lift", &format!("{lift:.2}px"));
        !settled
    }
}

pub(super) fn init_card_tilts(window: &Window, root: &Element, reduced: &MediaQueryList) -> Result {
    let nodes = root.query_selector_all("[data-kwork-tilt]")?;
    for i in 0..nodes.length() {
        let Some(card) = nodes.item(i).and_then(|n| n.dyn_into::<Element>().ok()) else {
            continue;
        };
        let Ok(surface) = element::<HtmlElement>(&card, "[data-kwork-tilt-surface]") else {
            continue;
        };
        let state = Rc::new(RefCell::new((
            BentoTilt {
                surface,
                cur_x: 0.0,
                cur_y: 0.0,
                cur_hover: 0.0,
                goal_x: 0.0,
                goal_y: 0.0,
                goal_hover: 0.0,
            },
            0.0_f64,
        )));

        let frame = Frame::new(window, {
            let state = state.clone();
            let media = reduced.clone();
            move |now| {
                let mut guard = state.borrow_mut();
                if media.matches() {
                    guard.0.reset();
                    guard.1 = 0.0;
                    return false;
                }
                let dt = if guard.1 == 0.0 {
                    0.016
                } else {
                    ((now - guard.1) / 1000.0).clamp(0.001, 0.05)
                };
                guard.1 = now;
                let keep = guard.0.step(dt);
                if !keep {
                    guard.1 = 0.0;
                }
                keep
            }
        });

        listen(&card, "pointermove", {
            let card = card.clone();
            let state = state.clone();
            let fr = frame.clone();
            let media = reduced.clone();
            move |ev| {
                if media.matches() {
                    return;
                }
                let Some(pe) = ev.dyn_ref::<PointerEvent>() else {
                    return;
                };
                if pe.pointer_type() == "touch" {
                    return;
                }
                let r = card.get_bounding_client_rect();
                if r.width() <= 1.0 || r.height() <= 1.0 {
                    return;
                }
                let px = ((f64::from(pe.client_x()) - r.left()) / r.width()).clamp(0.0, 1.0);
                let py = ((f64::from(pe.client_y()) - r.top()) / r.height()).clamp(0.0, 1.0);
                let mut guard = state.borrow_mut();
                guard.0.goal_x = (px - 0.5) * 2.0;
                guard.0.goal_y = (py - 0.5) * 2.0;
                guard.0.goal_hover = 1.0;
                fr.request();
            }
        })?;

        for name in ["pointerleave", "pointercancel"] {
            listen(&card, name, {
                let state = state.clone();
                let fr = frame.clone();
                move |_| {
                    let mut guard = state.borrow_mut();
                    guard.0.goal_x = 0.0;
                    guard.0.goal_y = 0.0;
                    guard.0.goal_hover = 0.0;
                    fr.request();
                }
            })?;
        }
    }
    Ok(())
}

fn activate_term_tab(term: &Element, key: &str, focus_tab: bool) {
    flag(term, "data-switched", true);
    let mut active_cmd: Option<String> = None;
    if let Ok(tabs) = term.query_selector_all("[data-kwork-term-tab]") {
        for i in 0..tabs.length() {
            if let Some(tab) = tabs.item(i).and_then(|n| n.dyn_into::<HtmlElement>().ok()) {
                let on = tab.get_attribute("data-kwork-term-tab").as_deref() == Some(key);
                let _ = tab.class_list().toggle_with_force("is-active", on);
                let _ = tab.set_attribute("aria-selected", if on { "true" } else { "false" });
                let _ = tab.set_attribute("tabindex", if on { "0" } else { "-1" });
                if on {
                    active_cmd = tab.get_attribute("data-term-copy");
                    if focus_tab {
                        let _ = tab.focus();
                    }
                }
            }
        }
    }
    if let Ok(panes) = term.query_selector_all("[data-kwork-term-pane]") {
        for i in 0..panes.length() {
            if let Some(pane) = panes.item(i).and_then(|n| n.dyn_into::<HtmlElement>().ok()) {
                let on = pane.get_attribute("data-kwork-term-pane").as_deref() == Some(key);
                pane.set_hidden(!on);
                let _ = pane.class_list().toggle_with_force("is-active", on);
            }
        }
    }
    if let Some(cmd) = active_cmd
        && let Ok(Some(copy_btn)) = term.query_selector("[data-kwork-term-copy]")
    {
        let _ = copy_btn.set_attribute("data-copy", &cmd);
    }
}

pub(super) fn init_terminal_tabs(root: &Element) -> Result {
    let Some(term) = root.query_selector("[data-kwork-terminal]")? else {
        return Ok(());
    };

    listen(&term, "click", {
        let term = term.clone();
        move |ev| {
            let Some(target) = ev.target().and_then(|t| t.dyn_into::<Element>().ok()) else {
                return;
            };
            if let Ok(Some(tab)) = target.closest("[data-kwork-term-tab]")
                && let Some(key) = tab.get_attribute("data-kwork-term-tab")
            {
                activate_term_tab(&term, &key, false);
            }
        }
    })?;

    listen(&term, "keydown", {
        let term = term.clone();
        move |ev| {
            let Some(k) = ev.dyn_ref::<KeyboardEvent>() else {
                return;
            };
            if k.default_prevented() || k.is_composing() {
                return;
            }
            let Some(target) = ev.target().and_then(|t| t.dyn_into::<Element>().ok()) else {
                return;
            };
            if !target.has_attribute("data-kwork-term-tab") {
                return;
            }
            let order = ["cli", "headless", "source"];
            let cur = target
                .get_attribute("data-kwork-term-tab")
                .and_then(|v| order.iter().position(|&s| s == v))
                .unwrap_or(0);
            let next = match k.key().as_str() {
                "ArrowRight" => (cur + 1) % order.len(),
                "ArrowLeft" => (cur + order.len() - 1) % order.len(),
                "Home" => 0,
                "End" => order.len() - 1,
                _ => return,
            };
            ev.prevent_default();
            activate_term_tab(&term, order[next], true);
        }
    })
}

struct ClosingDots {
    window: Window,
    document: Document,
    canvas: HtmlCanvasElement,
    ctx: CanvasRenderingContext2d,
    ptr: Option<(f64, f64)>,
    smooth_ptr: (f64, f64),
    strength: f64,
    in_view: bool,
    force_paint: bool,
    last_ms: f64,
}

impl ClosingDots {
    fn sync_size(&mut self) -> (f64, f64, f64) {
        let rect = self.canvas.get_bounding_client_rect();
        let w = rect.width().max(300.0);
        let h = rect.height().max(220.0);
        let dpr = self.window.device_pixel_ratio().clamp(1.0, 2.0);
        let pw = (w * dpr).round() as u32;
        let ph = (h * dpr).round() as u32;
        if self.canvas.width() != pw || self.canvas.height() != ph {
            self.canvas.set_width(pw);
            self.canvas.set_height(ph);
        }
        (w, h, dpr)
    }

    fn paint(&mut self) {
        let (w, h, dpr) = self.sync_size();
        let _ = self.ctx.set_transform(dpr, 0.0, 0.0, dpr, 0.0, 0.0);
        self.ctx.clear_rect(0.0, 0.0, w, h);

        let dark = is_dark_theme(&self.document);
        let base_fill = if dark {
            "rgba(255,255,255,0.13)"
        } else {
            "rgba(18,19,22,0.105)"
        };
        let active_fill = if dark {
            "rgba(251,191,36,0.68)"
        } else {
            "rgba(217,119,6,0.52)"
        };

        let spacing = 20.0;
        let cols = (w / spacing).ceil() as i32;
        let rows = (h / spacing).ceil() as i32;
        let cx = w * 0.5;
        let cy = h * 0.42;

        let _ = Reflect::set(
            self.ctx.as_ref(),
            &JsValue::from_str("fillStyle"),
            &JsValue::from_str(base_fill),
        );
        self.ctx.begin_path();
        for r in 0..=rows {
            let y = f64::from(r) * spacing + 10.0;
            for c in 0..=cols {
                let x = f64::from(c) * spacing + 10.0;
                let dx_c = (x - cx) / 160.0;
                let dy_c = (y - cy) / 115.0;
                let ring = (dx_c.hypot(dy_c) - 1.0).abs();
                let rad = if ring < 0.14 { 1.45 } else { 1.0 };

                let mut px = x;
                let mut py = y;
                if self.strength > 0.01 {
                    let dx = x - self.smooth_ptr.0;
                    let dy = y - self.smooth_ptr.1;
                    let d2 = dx * dx + dy * dy;
                    if d2 < 28900.0 && d2 > 1.0 {
                        let d = d2.sqrt();
                        let push = (1.0 - d / 170.0).powi(2) * 5.0 * self.strength;
                        px += dx / d * push;
                        py += dy / d * push;
                    }
                }
                self.ctx.move_to(px + rad, py);
                let _ = self.ctx.arc(px, py, rad, 0.0, TAU);
            }
        }
        self.ctx.fill();

        if self.strength > 0.02 {
            let _ = Reflect::set(
                self.ctx.as_ref(),
                &JsValue::from_str("fillStyle"),
                &JsValue::from_str(active_fill),
            );
            self.ctx.begin_path();
            let c_min = ((self.smooth_ptr.0 - 175.0) / spacing).floor().max(0.0) as i32;
            let c_max = ((self.smooth_ptr.0 + 175.0) / spacing)
                .ceil()
                .min(f64::from(cols)) as i32;
            let r_min = ((self.smooth_ptr.1 - 175.0) / spacing).floor().max(0.0) as i32;
            let r_max = ((self.smooth_ptr.1 + 175.0) / spacing)
                .ceil()
                .min(f64::from(rows)) as i32;

            for r in r_min..=r_max {
                let y = f64::from(r) * spacing + 10.0;
                for c in c_min..=c_max {
                    let x = f64::from(c) * spacing + 10.0;
                    let dx = x - self.smooth_ptr.0;
                    let dy = y - self.smooth_ptr.1;
                    let d = dx.hypot(dy);
                    if d < 170.0 {
                        let w_f = (1.0 - d / 170.0).powi(2) * self.strength;
                        let push = w_f * 5.0;
                        let (px, py) = if d > 1.0 {
                            (x + dx / d * push, y + dy / d * push)
                        } else {
                            (x, y)
                        };
                        let rad = 1.15 + w_f * 1.45;
                        self.ctx.move_to(px + rad, py);
                        let _ = self.ctx.arc(px, py, rad, 0.0, TAU);
                    }
                }
            }
            self.ctx.fill();
        }
    }

    fn tick(&mut self, now: f64, reduced: bool) -> bool {
        if self.document.hidden() || !self.canvas.is_connected() {
            self.last_ms = 0.0;
            return false;
        }
        if reduced {
            self.strength = 0.0;
            if self.force_paint {
                self.force_paint = false;
                self.paint();
            }
            return false;
        }
        let dt = if self.last_ms == 0.0 {
            0.016
        } else {
            ((now - self.last_ms) / 1000.0).clamp(0.001, 0.05)
        };
        self.last_ms = now;

        let target_str = if self.in_view && self.ptr.is_some() {
            1.0
        } else {
            0.0
        };
        let blend = 1.0 - (-12.0 * dt).exp();
        self.strength += (target_str - self.strength) * blend;
        if let Some((tx, ty)) = self.ptr {
            self.smooth_ptr.0 += (tx - self.smooth_ptr.0) * blend;
            self.smooth_ptr.1 += (ty - self.smooth_ptr.1) * blend;
        }

        let need_paint = self.force_paint
            || (self.in_view && (self.strength - target_str).abs() > 0.005)
            || (self.in_view
                && self.ptr.is_some_and(|(tx, ty)| {
                    (tx - self.smooth_ptr.0).hypot(ty - self.smooth_ptr.1) > 0.4
                }));
        self.force_paint = false;
        if need_paint {
            self.paint();
        } else {
            self.last_ms = 0.0;
        }
        need_paint
    }
}

pub(super) fn init_dot_field(
    window: &Window,
    document: &Document,
    root: &Element,
    reduced: &MediaQueryList,
) -> Result {
    let Some(el) = root.query_selector("[data-kwork-dots]")? else {
        return Ok(());
    };
    let Ok(canvas) = el.dyn_into::<HtmlCanvasElement>() else {
        return Ok(());
    };
    let Some(card) = canvas.parent_element() else {
        return Ok(());
    };
    let Some(ctx) = canvas
        .get_context("2d")?
        .and_then(|c| c.dyn_into::<CanvasRenderingContext2d>().ok())
    else {
        return Ok(());
    };

    let state = Rc::new(RefCell::new(ClosingDots {
        window: window.clone(),
        document: document.clone(),
        canvas: canvas.clone(),
        ctx,
        ptr: None,
        smooth_ptr: (0.0, 0.0),
        strength: 0.0,
        in_view: false,
        force_paint: true,
        last_ms: 0.0,
    }));

    let frame = Frame::new(window, {
        let st = state.clone();
        let media = reduced.clone();
        move |now| st.borrow_mut().tick(now, media.matches())
    });

    state.borrow_mut().paint();

    let io_cb = Closure::<dyn FnMut(Array)>::new({
        let st = state.clone();
        let fr = frame.clone();
        move |entries: Array| {
            let mut s = st.borrow_mut();
            for item in entries.iter() {
                if let Ok(e) = item.dyn_into::<IntersectionObserverEntry>() {
                    s.in_view = e.is_intersecting();
                    if s.in_view {
                        s.force_paint = true;
                    }
                }
            }
            fr.request();
        }
    });
    if let Ok(io) = IntersectionObserver::new(io_cb.as_ref().unchecked_ref()) {
        io.observe(&card);
        std::mem::forget(io);
    }
    io_cb.forget();

    let ro_cb = Closure::<dyn FnMut()>::new({
        let st = state.clone();
        let fr = frame.clone();
        move || {
            st.borrow_mut().force_paint = true;
            fr.request();
        }
    });
    if let Ok(ro) = ResizeObserver::new(ro_cb.as_ref().unchecked_ref()) {
        ro.observe(&canvas);
        std::mem::forget(ro);
        ro_cb.forget();
    }

    listen(&card, "pointermove", {
        let st = state.clone();
        let fr = frame.clone();
        move |ev| {
            let Some(pe) = ev.dyn_ref::<PointerEvent>() else {
                return;
            };
            if pe.pointer_type() == "touch" {
                return;
            }
            let mut s = st.borrow_mut();
            let r = s.canvas.get_bounding_client_rect();
            let x = f64::from(pe.client_x()) - r.left();
            let y = f64::from(pe.client_y()) - r.top();
            if y >= -20.0 && y <= r.height() + 40.0 {
                if s.ptr.is_none() {
                    s.smooth_ptr = (x, y);
                }
                s.ptr = Some((x, y));
            } else {
                s.ptr = None;
            }
            fr.request();
        }
    })?;

    listen(&card, "pointerleave", {
        let st = state.clone();
        let fr = frame.clone();
        move |_| {
            st.borrow_mut().ptr = None;
            fr.request();
        }
    })?;

    listen(window, "kui:theme-change", {
        let st = state.clone();
        let fr = frame.clone();
        move |_| {
            st.borrow_mut().force_paint = true;
            fr.request();
        }
    })?;

    observe_theme_attr(document, {
        let st = state.clone();
        let fr = frame.clone();
        move || {
            if let Ok(mut s) = st.try_borrow_mut() {
                s.force_paint = true;
            }
            fr.request();
        }
    });

    Ok(())
}
