//! Browser interactions for the KWork official product & download pages:
//! OS auto-detection, live GitHub Release asset hydration, WebGL shaders,
//! spring capability reel, 4-stage workflow theater, GPUI workbench, and Kantor Office.

mod fx;

use crate::cover::{Frame, Result, css, flag, listen};
use js_sys::{Array, Date, Function, Reflect};
use serde::{Deserialize, Serialize};
use std::{cell::RefCell, rc::Rc};
use wasm_bindgen::{JsCast, closure::Closure};
use wasm_bindgen_futures::{JsFuture, spawn_local};
use web_sys::{
    Document, Element, HtmlElement, HtmlIFrameElement, IntersectionObserver,
    IntersectionObserverEntry, KeyboardEvent, MediaQueryList, MessageEvent, ResizeObserver,
    Response, Window,
};

const RELEASES_API: &str = "https://api.github.com/repos/kense-labs/kwork/releases?per_page=6";
const CACHE_KEY: &str = "kwork:gh-releases:v1";
const CACHE_TTL_MS: f64 = 180_000.0;

#[derive(Deserialize, Serialize)]
struct CachedPayload {
    at_ms: f64,
    raw: String,
}

#[derive(Deserialize)]
struct GhRelease {
    tag_name: String,
    html_url: String,
    #[serde(default)]
    draft: bool,
    #[serde(default)]
    assets: Vec<GhAsset>,
}

#[derive(Deserialize)]
struct GhAsset {
    name: String,
    browser_download_url: String,
    #[serde(default)]
    size: u64,
    #[serde(default)]
    digest: Option<String>,
}

fn detect_os(window: &Window) -> &'static str {
    let ua = window
        .navigator()
        .user_agent()
        .unwrap_or_default()
        .to_ascii_lowercase();
    if ua.contains("win") {
        "windows"
    } else if ua.contains("linux") && !ua.contains("android") {
        "linux"
    } else {
        "macos"
    }
}

fn sync_primary_os_buttons(root: &Element, os: &str) {
    let _ = root.set_attribute("data-detected-os", os);
    if let Ok(cards) = root.query_selector_all("[data-kwork-os-card]") {
        for i in 0..cards.length() {
            if let Some(card) = cards.item(i).and_then(|n| n.dyn_into::<Element>().ok()) {
                let rec = card.get_attribute("data-kwork-os-card").as_deref() == Some(os);
                let _ = card.set_attribute("data-recommended", if rec { "true" } else { "false" });
            }
        }
    }

    let Ok(btns) = root.query_selector_all("[data-kwork-os-primary]") else {
        return;
    };
    for i in 0..btns.length() {
        let Some(btn) = btns.item(i).and_then(|n| n.dyn_into::<Element>().ok()) else {
            continue;
        };
        if let Some(href) = btn.get_attribute(&format!("data-href-{os}")) {
            let _ = btn.set_attribute("href", &href);
        }
        if let Some(lbl) = btn.get_attribute(&format!("data-label-{os}"))
            && let Ok(Some(el)) = btn.query_selector("[data-kwork-os-label]")
        {
            el.set_text_content(Some(&lbl));
        }
        if let Some(meta) = btn.get_attribute(&format!("data-meta-{os}"))
            && let Ok(Some(el)) = btn.query_selector("[data-kwork-os-meta]")
        {
            el.set_text_content(Some(&meta));
        }
        if let Ok(icons) = btn.query_selector_all("[data-os-icon]") {
            for j in 0..icons.length() {
                if let Some(ico) = icons.item(j).and_then(|n| n.dyn_into::<HtmlElement>().ok()) {
                    let active = ico.get_attribute("data-os-icon").as_deref() == Some(os);
                    ico.set_hidden(!active);
                }
            }
        }
    }
}

fn clean_version_number(tag: &str) -> &str {
    let trimmed = tag.strip_prefix('v').unwrap_or(tag);
    trimmed.split('-').next().unwrap_or(trimmed)
}

fn apply_releases_json(root: &Element, os: &str, raw: &str) {
    let Ok(releases) = serde_json::from_str::<Vec<GhRelease>>(raw) else {
        return;
    };
    let non_draft: Vec<&GhRelease> = releases.iter().filter(|r| !r.draft).collect();
    let Some(latest) = non_draft.first().copied() else {
        return;
    };

    let ver = clean_version_number(&latest.tag_name);
    if let Ok(nodes) = root.query_selector_all("[data-kwork-release-version]") {
        for i in 0..nodes.length() {
            if let Some(el) = nodes.item(i) {
                el.set_text_content(Some(&format!("v{ver}")));
            }
        }
    }
    if let Ok(nodes) = root.query_selector_all("[data-kwork-release-tag]") {
        for i in 0..nodes.length() {
            if let Some(el) = nodes.item(i) {
                el.set_text_content(Some(&latest.tag_name));
            }
        }
    }
    set_dl_href(root, "release", &latest.html_url);

    let mut mac_arm64: Option<(&str, u64, Option<&str>)> = None;
    let mut mac_x64: Option<&str> = None;
    let mut win_x64: Option<&str> = None;
    let mut linux_pkg: Option<&str> = None;
    let mut sha256_url: Option<&str> = None;

    for (idx, rel) in non_draft.iter().enumerate() {
        for asset in &rel.assets {
            let lower = asset.name.to_ascii_lowercase();
            let url = asset.browser_download_url.as_str();
            let sha_hex = asset
                .digest
                .as_deref()
                .and_then(|d| d.strip_prefix("sha256:"));
            if idx == 0 && (lower == "sha256sums.txt" || lower.ends_with(".sha256")) {
                sha256_url.get_or_insert(url);
            }
            if lower.ends_with(".dmg") {
                if lower.contains("x64") || lower.contains("x86_64") || lower.contains("intel") {
                    mac_x64.get_or_insert(url);
                } else if lower.contains("universal") {
                    mac_arm64.get_or_insert((url, asset.size, sha_hex));
                    mac_x64.get_or_insert(url);
                } else {
                    mac_arm64.get_or_insert((url, asset.size, sha_hex));
                }
            } else if lower.ends_with(".exe") || lower.ends_with(".msi") {
                win_x64.get_or_insert(url);
            } else if lower.ends_with(".appimage") || lower.ends_with(".deb") {
                linux_pkg.get_or_insert(url);
            }
        }
    }

    set_dl_href(root, "sha256", sha256_url.unwrap_or(&latest.html_url));
    if let Some((url, bytes, sha_hex)) = mac_arm64 {
        set_dl_href(root, "macos-arm64", url);
        update_primary_attr(root, "data-href-macos", url);
        if bytes > 0 {
            let mb = bytes / (1024 * 1024);
            update_primary_attr(
                root,
                "data-meta-macos",
                &format!("Apple Silicon · {mb} MB .dmg"),
            );
            if let Ok(nodes) = root.query_selector_all("[data-kwork-dl-size='macos-arm64']") {
                for i in 0..nodes.length() {
                    if let Some(el) = nodes.item(i) {
                        el.set_text_content(Some(&format!("{mb} MB · .dmg")));
                    }
                }
            }
        }
        if let Some(hex) = sha_hex
            && let Ok(nodes) = root.query_selector_all("[data-kwork-sha256]")
        {
            for i in 0..nodes.length() {
                if let Some(el) = nodes.item(i) {
                    el.set_text_content(Some(hex));
                }
            }
        }
    }
    if let Some(url) = mac_x64 {
        set_dl_href(root, "macos-x64", url);
    }
    if let Some(url) = win_x64 {
        set_dl_href(root, "windows-x64", url);
        update_primary_attr(root, "data-href-windows", url);
    }
    if let Some(url) = linux_pkg {
        set_dl_href(root, "linux", url);
        update_primary_attr(root, "data-href-linux", url);
    }

    sync_primary_os_buttons(root, os);
}

fn set_dl_href(root: &Element, kind: &str, url: &str) {
    if let Ok(nodes) = root.query_selector_all(&format!("[data-kwork-dl='{kind}']")) {
        for i in 0..nodes.length() {
            if let Some(el) = nodes.item(i).and_then(|n| n.dyn_into::<Element>().ok()) {
                let _ = el.set_attribute("href", url);
            }
        }
    }
}

fn update_primary_attr(root: &Element, attr_name: &str, val: &str) {
    if let Ok(btns) = root.query_selector_all("[data-kwork-os-primary]") {
        for i in 0..btns.length() {
            if let Some(btn) = btns.item(i).and_then(|n| n.dyn_into::<Element>().ok()) {
                let _ = btn.set_attribute(attr_name, val);
            }
        }
    }
}

fn hydrate_releases(window: &Window, root: &Element, os: &'static str) {
    let now = Date::now();
    if let Ok(Some(storage)) = window.session_storage()
        && let Ok(Some(cached_str)) = storage.get_item(CACHE_KEY)
        && let Ok(cached) = serde_json::from_str::<CachedPayload>(&cached_str)
        && (now - cached.at_ms) < CACHE_TTL_MS
    {
        apply_releases_json(root, os, &cached.raw);
        return;
    }

    let win = window.clone();
    let root = root.clone();
    let req = win.fetch_with_str(RELEASES_API);
    spawn_local(async move {
        let Ok(resp_val) = JsFuture::from(req).await else {
            return;
        };
        let Ok(resp) = resp_val.dyn_into::<Response>() else {
            return;
        };
        if !resp.ok() {
            return;
        }
        let Ok(text_promise) = resp.text() else {
            return;
        };
        let Ok(text_val) = JsFuture::from(text_promise).await else {
            return;
        };
        let Some(raw) = text_val.as_string() else {
            return;
        };
        if let Ok(Some(storage)) = win.session_storage()
            && let Ok(serialized) = serde_json::to_string(&CachedPayload {
                at_ms: Date::now(),
                raw: raw.clone(),
            })
        {
            let _ = storage.set_item(CACHE_KEY, &serialized);
        }
        if root.is_connected() {
            apply_releases_json(&root, os, &raw);
        }
    });
}

fn ensure_gpui_booted(frame: &HtmlIFrameElement) {
    if frame.has_attribute("src") {
        return;
    }
    if let Some(deferred) = frame.get_attribute("data-src")
        && !deferred.is_empty()
    {
        let _ = frame.set_attribute("src", &deferred);
    }
}

fn focusable_stops(scope: &Element) -> Vec<HtmlElement> {
    let Ok(list) = scope.query_selector_all(
        "a[href],button:not(:disabled),input:not(:disabled),select:not(:disabled),summary,iframe,[tabindex='0']",
    ) else {
        return Vec::new();
    };
    (0..list.length())
        .filter_map(|i| list.item(i)?.dyn_into::<HtmlElement>().ok())
        .filter(|el| {
            el.tab_index() >= 0
                && el.closest("[inert],[hidden]").ok().flatten().is_none()
                && el.get_bounding_client_rect().height() > 0.0
        })
        .collect()
}

fn init_gpui_workbench(window: &Window, document: &Document, root: &Element) -> Result {
    let Ok(Some(el)) = root.query_selector("[data-kwork-gpui-frame]") else {
        return Ok(());
    };
    if el.namespace_uri().as_deref() != Some("http://www.w3.org/1999/xhtml") {
        return Ok(());
    }
    let frame: HtmlIFrameElement = el.unchecked_into();

    listen(&frame, "load", {
        let frame = frame.clone();
        move |_| {
            let Some(story) = frame.get_attribute("data-story") else {
                return;
            };
            let lang = frame
                .get_attribute("data-lang")
                .unwrap_or_else(|| "zh".into());
            if let Some(cw) = frame.content_window()
                && let Ok(rt) = Reflect::get(&cw, &"kuiPreview".into())
                && !rt.is_undefined()
                && !rt.is_null()
                && let Ok(show) = Reflect::get(&rt, &"show".into())
                && let Ok(func) = show.dyn_into::<Function>()
            {
                let _ = func.call2(&rt, &story.into(), &lang.into());
            }
        }
    })?;

    let vh = window
        .inner_height()
        .ok()
        .and_then(|v| v.as_f64())
        .unwrap_or(900.0);
    let r = frame.get_bounding_client_rect();
    let hash_live = window.location().hash().unwrap_or_default() == "#live";
    if hash_live || (r.top() < vh * 1.5 && r.bottom() > -400.0) {
        ensure_gpui_booted(&frame);
    } else {
        let warm_cb = Closure::<dyn FnMut()>::new({
            let frame = frame.clone();
            move || ensure_gpui_booted(&frame)
        });
        let _ = window.set_timeout_with_callback_and_timeout_and_arguments_0(
            warm_cb.as_ref().unchecked_ref(),
            80,
        );
        warm_cb.forget();
        listen(window, "scroll", {
            let frame = frame.clone();
            move |_| ensure_gpui_booted(&frame)
        })?;
    }

    listen(window, "message", {
        let win = window.clone();
        let doc = document.clone();
        move |ev| {
            let Some(msg) = ev.dyn_ref::<MessageEvent>() else {
                return;
            };
            let Ok(origin) = win.location().origin() else {
                return;
            };
            if msg.origin() != origin {
                return;
            }
            let data = msg.data();
            let Some(kind) = Reflect::get(&data, &"type".into())
                .ok()
                .and_then(|v| v.as_string())
            else {
                return;
            };
            if kind != "kui:story-leave" {
                return;
            }
            let Some(back) = Reflect::get(&data, &"back".into())
                .ok()
                .and_then(|v| v.as_bool())
            else {
                return;
            };
            let Some(source) = msg.source() else { return };
            let Some(scope) = doc.document_element() else {
                return;
            };
            let stops = focusable_stops(&scope);
            let Some(idx) = stops.iter().position(|stop| {
                stop.dyn_ref::<HtmlIFrameElement>()
                    .filter(|f| f.has_attribute("data-kwork-gpui-frame"))
                    .and_then(|f| f.content_window())
                    .is_some_and(|cw| js_sys::Object::is(cw.as_ref(), source.as_ref()))
            }) else {
                return;
            };
            let next = if back {
                let Some(prev) = idx.checked_sub(1) else {
                    return;
                };
                prev
            } else {
                idx + 1
            };
            if let Some(stop) = stops.get(next) {
                let _ = stop.focus();
            }
        }
    })?;

    Ok(())
}

fn sync_office_indicator(root: &Element) {
    let Ok(Some(bar_node)) = root.query_selector("[data-kwork-office-tabs]") else {
        return;
    };
    let Ok(bar) = bar_node.dyn_into::<HtmlElement>() else {
        return;
    };
    let Ok(Some(active_node)) = bar.query_selector(".kwork-office-tab.is-active") else {
        return;
    };
    let Ok(active) = active_node.dyn_into::<HtmlElement>() else {
        return;
    };
    let br = bar.get_bounding_client_rect();
    let ar = active.get_bounding_client_rect();
    if br.width() > 0.0 && ar.width() > 0.0 {
        let x = (ar.left() - br.left() - 1.0).max(0.0);
        css(&bar, "--office-x", &format!("{x:.1}px"));
        css(&bar, "--office-w", &format!("{:.1}px", ar.width()));
        flag(&bar, "data-indicator-ready", true);
    }
}

fn activate_office_tab(root: &Element, key: &str, focus_tab: bool) {
    if let Ok(tabs) = root.query_selector_all("[data-kwork-office-tab]") {
        for i in 0..tabs.length() {
            if let Some(tab) = tabs.item(i).and_then(|n| n.dyn_into::<HtmlElement>().ok()) {
                let active = tab.get_attribute("data-kwork-office-tab").as_deref() == Some(key);
                let _ = tab.class_list().toggle_with_force("is-active", active);
                let _ = tab.set_attribute("aria-selected", if active { "true" } else { "false" });
                let _ = tab.set_attribute("tabindex", if active { "0" } else { "-1" });
                if active && focus_tab {
                    let _ = tab.focus();
                }
            }
        }
    }
    if let Ok(panels) = root.query_selector_all("[data-kwork-office-panel]") {
        for i in 0..panels.length() {
            if let Some(panel) = panels
                .item(i)
                .and_then(|n| n.dyn_into::<HtmlElement>().ok())
            {
                let active = panel.get_attribute("data-kwork-office-panel").as_deref() == Some(key);
                panel.set_hidden(!active);
                let _ = panel.class_list().toggle_with_force("is-active", active);
            }
        }
    }
    sync_office_indicator(root);
}

fn init_office_tabs(root: &Element) -> Result {
    sync_office_indicator(root);
    if let Ok(Some(bar)) = root.query_selector("[data-kwork-office-tabs]") {
        let root_ro = root.clone();
        let ro_cb = Closure::<dyn FnMut()>::new(move || {
            sync_office_indicator(&root_ro);
        });
        if let Ok(ro) = ResizeObserver::new(ro_cb.as_ref().unchecked_ref()) {
            ro.observe(&bar);
            std::mem::forget(ro);
            ro_cb.forget();
        }
    }

    listen(root, "click", {
        let root = root.clone();
        move |ev| {
            let Some(target) = ev.target().and_then(|t| t.dyn_into::<Element>().ok()) else {
                return;
            };
            if let Ok(Some(tab)) = target.closest("[data-kwork-office-tab]")
                && let Some(key) = tab.get_attribute("data-kwork-office-tab")
            {
                if let Ok(Some(bar)) = root.query_selector("[data-kwork-office-tabs]") {
                    flag(&bar, "data-indicator-animate", true);
                }
                activate_office_tab(&root, &key, false);
            }
        }
    })?;

    listen(root, "keydown", {
        let root = root.clone();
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
            if !target.has_attribute("data-kwork-office-tab") {
                return;
            }
            let order = ["sheets", "docs", "slides"];
            let cur = target
                .get_attribute("data-kwork-office-tab")
                .and_then(|v| order.iter().position(|&k| k == v))
                .unwrap_or(0);
            let next = match k.key().as_str() {
                "ArrowRight" => (cur + 1) % order.len(),
                "ArrowLeft" => (cur + order.len() - 1) % order.len(),
                "Home" => 0,
                "End" => order.len() - 1,
                _ => return,
            };
            ev.prevent_default();
            if let Ok(Some(bar)) = root.query_selector("[data-kwork-office-tabs]") {
                flag(&bar, "data-indicator-animate", true);
            }
            activate_office_tab(&root, order[next], true);
        }
    })
}

fn bind_scroll_reveal(window: &Window, root: &Element, reduced: &MediaQueryList) -> Result {
    let reveals = root.query_selector_all(".kense-reveal")?;
    if reveals.length() == 0 {
        return Ok(());
    }
    if reduced.matches() {
        for i in 0..reveals.length() {
            if let Some(el) = reveals.item(i).and_then(|n| n.dyn_into::<Element>().ok()) {
                let _ = el.class_list().add_1("is-visible");
            }
        }
        return Ok(());
    }

    let vh = window
        .inner_height()
        .ok()
        .and_then(|v| v.as_f64())
        .unwrap_or(840.0);
    flag(root, "data-reveal-ready", true);

    let cb = Closure::<dyn FnMut(Array, IntersectionObserver)>::new(
        move |entries: Array, observer: IntersectionObserver| {
            for item in entries.iter() {
                if let Ok(entry) = item.dyn_into::<IntersectionObserverEntry>()
                    && entry.is_intersecting()
                {
                    let target = entry.target();
                    let _ = target.class_list().add_1("is-visible");
                    observer.unobserve(&target);
                }
            }
        },
    );
    let observer = IntersectionObserver::new(cb.as_ref().unchecked_ref())?;
    for i in 0..reveals.length() {
        if let Some(el) = reveals
            .item(i)
            .and_then(|n| n.dyn_into::<HtmlElement>().ok())
        {
            if el.get_bounding_client_rect().top() < vh * 0.95 {
                let _ = el.class_list().add_1("is-visible");
            } else {
                observer.observe(&el);
            }
        }
    }
    cb.forget();
    Ok(())
}

fn bind_copy_springs(window: &Window, root: &Element, reduced: &MediaQueryList) -> Result {
    struct Impulse {
        el: HtmlElement,
        y: f64,
        v: f64,
    }
    let active: Rc<RefCell<(Vec<Impulse>, f64)>> = Rc::new(RefCell::new((Vec::new(), 0.0)));
    let frame = Frame::new(window, {
        let active = active.clone();
        let media = reduced.clone();
        move |now| {
            let mut guard = active.borrow_mut();
            if media.matches() {
                for item in guard.0.drain(..) {
                    let _ = item.el.style().remove_property("transform");
                }
                guard.1 = 0.0;
                return false;
            }
            let dt = if guard.1 == 0.0 {
                0.016
            } else {
                ((now - guard.1) / 1000.0).clamp(0.001, 0.04)
            };
            guard.1 = now;
            let k = 420.0_f64;
            let c = 2.0 * k.sqrt();
            guard.0.retain_mut(|imp| {
                let acc = -k * imp.y - c * imp.v;
                imp.v += acc * dt;
                imp.y += imp.v * dt;
                if imp.y.abs() < 0.08 && imp.v.abs() < 1.2 {
                    let _ = imp.el.style().remove_property("transform");
                    false
                } else {
                    css(
                        &imp.el,
                        "transform",
                        &format!("translate3d(0,{:.2}px,0)", imp.y),
                    );
                    true
                }
            });
            if guard.0.is_empty() {
                guard.1 = 0.0;
                false
            } else {
                true
            }
        }
    });

    listen(root, "click", {
        let active = active.clone();
        let frame = frame.clone();
        let media = reduced.clone();
        move |ev| {
            if media.matches() {
                return;
            }
            let Some(target) = ev.target().and_then(|t| t.dyn_into::<Element>().ok()) else {
                return;
            };
            let Ok(Some(btn)) = target.closest("[data-spring-copy]") else {
                return;
            };
            let Ok(el) = btn.dyn_into::<HtmlElement>() else {
                return;
            };
            let mut guard = active.borrow_mut();
            if let Some(existing) = guard.0.iter_mut().find(|i| i.el == el) {
                existing.v += 185.0;
            } else {
                guard.0.push(Impulse {
                    el,
                    y: 0.0,
                    v: 215.0,
                });
            }
            frame.request();
        }
    })
}

pub fn init() -> Result {
    let window = web_sys::window().ok_or("window")?;
    let document: Document = window.document().ok_or("document")?;
    let Some(root) = document.query_selector(".kwork-page")? else {
        return Ok(());
    };
    if root.has_attribute("data-initialized") {
        return Ok(());
    }
    root.set_attribute("data-initialized", "")?;

    let reduced = window
        .match_media("(prefers-reduced-motion: reduce)")?
        .ok_or("matchMedia")?;

    let os = detect_os(&window);
    sync_primary_os_buttons(&root, os);
    hydrate_releases(&window, &root, os);

    bind_scroll_reveal(&window, &root, &reduced)?;
    bind_copy_springs(&window, &root, &reduced)?;
    fx::init_aurora_gl(&window, &document, &root, &reduced)?;
    fx::init_heat_buttons(&window, &document, &root, &reduced)?;
    fx::init_hero_reel(&window, &document, &root, &reduced)?;
    fx::init_factory_player(&window, &document, &root, &reduced)?;
    fx::init_spotlights(&window, &root, &reduced)?;
    fx::init_card_tilts(&window, &root, &reduced)?;
    fx::init_terminal_tabs(&root)?;
    fx::init_dot_field(&window, &document, &root, &reduced)?;
    init_gpui_workbench(&window, &document, &root)?;
    init_office_tabs(&root)?;

    Ok(())
}
