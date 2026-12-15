// ConnectionWizard — Connect external services, animate multi-stage authorization
// and sync progress, inspect scopes with measured-height Fold, and confirm disconnection.
// Exact 1:1 pure-K port of KUI registry/src/components/connector_setup.rs
// and apps/story/src/family_story/operations.rs.

namespace kui_connector_setup;

import std;
import math;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.brand_mark;
import primitives.ops_surface;

enum ConnectionState {
    Offline,
    Authorizing,
    Syncing,
    Connected,
    Failed,
}

struct Service {
    id: const u8[:] = "",
    name: const u8[:] = "",
    description: const u8[:] = "",
    scopes: (const u8[:])[4] = ["", "", "", ""],
    scope_count: i64 = 0,
    state: ConnectionState = ConnectionState.Offline,
    sync_progress: f32 = 0.0,
    ticket: u64 = 0,
}

enum ConnectionActionKind {
    None,
    Connect,
    Disconnect,
}

struct ConnectionAction {
    kind: ConnectionActionKind = ConnectionActionKind.None,
    service_index: i64 = -1,
    ticket: u64 = 0,
}

struct ConnectionWizard {
    id_str: const u8[:] = "connector-setup",
    services: Service[..16] = [],
    open: i64 = -1,
    confirm: i64 = -1,
    serial: u64 = 0,
    last_action: ConnectionAction = ConnectionAction {},
}

fn new(id: const u8[:] = "connector-setup") -> ConnectionWizard {
    ConnectionWizard {
        id_str: id,
        services: [],
        open: -1,
        confirm: -1,
        serial: 0,
        last_action: ConnectionAction {},
    }
}

fn with_services(cw: ConnectionWizard, list: const Service[:]) -> ConnectionWizard {
    var out = cw;
    let n = min(16, list.len);
    out.services.resize(n, Service {});
    var i: i64 = 0;
    while i < n {
        out.services[i] = list[i];
        i += 1;
    }
    out
}

fn progress(cw: ConnectionWizard&, id: const u8[:], ticket: u64, state: ConnectionState, sync_prog: f32 = 0.0) -> bool {
    var i: i64 = 0;
    while i < cw.services.len {
        if cw.services[i].id == id {
            if cw.services[i].ticket != ticket || ticket == 0 {
                return false;
            }
            cw.services[i].state = state;
            cw.services[i].sync_progress = sync_prog;
            let done = match state {
                Connected => true,
                Offline => true,
                Failed => true,
                _ => false,
            };
            if done {
                cw.services[i].ticket = 0;
            }
            return true;
        }
        i += 1;
    }
    false
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn has_substr_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i <= hay.len - needle.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if lower_ascii(hay[i + j]) != lower_ascii(needle[j]) {
                ok = false;
                break;
            }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn lookup_service_brand(name: const u8[:]) -> kui::BrandMark, bool {
    if has_substr_ci(name, "slack") { return kui::BrandMark.Slack, true; }
    if has_substr_ci(name, "github") { return kui::BrandMark.GitHub, true; }
    if has_substr_ci(name, "notion") { return kui::BrandMark.Notion, true; }
    if has_substr_ci(name, "drive") { return kui::BrandMark.Drive, true; }
    if has_substr_ci(name, "linear") { return kui::BrandMark.Linear, true; }
    if has_substr_ci(name, "jira") { return kui::BrandMark.Jira, true; }
    if has_substr_ci(name, "figma") { return kui::BrandMark.Figma, true; }
    if has_substr_ci(name, "vercel") { return kui::BrandMark.Vercel, true; }
    if has_substr_ci(name, "stripe") { return kui::BrandMark.Stripe, true; }
    if has_substr_ci(name, "supabase") { return kui::BrandMark.Supabase, true; }
    if has_substr_ci(name, "gmail") { return kui::BrandMark.Gmail, true; }
    return kui::BrandMark.Slack, false;
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var words: i64 = 0;
    var in_word = false;
    var off: i64 = 0;
    while off < name.len && words < 2 {
        let cp, nxt = kui_ui::utf8_next(name, off);
        let is_sp = cp == 32 || cp == 9 || cp == 10 || cp == 13;
        if is_sp {
            in_word = false;
        } else if !in_word {
            in_word = true;
            words += 1;
            let span = nxt - off;
            if out.len + span <= 16 {
                out.append(name[off..nxt]);
            }
        }
        if nxt <= off { off += 1; } else { off = nxt; }
    }
    out
}

fn ops_avatar_el(ui: kui_ui::Ui&, name: const u8[:], idx: i64) -> kui_ui::El {
    let p = kui::paint_get();
    let hues: u32[5] = [0x8a65ac, 0x327982, 0xab6b49, 0x5f71a1, 0x997536];
    kui_ui::div(ui)
        .size(28.0)
        .flex_none()
        .rounded_full()
        .bg(kui_ui::rgb(hues[max(0, idx) % 5]).opacity(0.18))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, utf8_initials(name)).text_size(10.0).text_color(p.ink).whitespace_nowrap())
}

fn ops_bar_el(ui: kui_ui::Ui&, frac: f32, col: kgpui::Hsla, h_px: f32 = 5.0) -> kui_ui::El {
    let p = kui::paint_get();
    kui_ui::div(ui)
        .w_full()
        .h(h_px)
        .rounded_full()
        .overflow_hidden()
        .bg(p.stage)
        .child(
            kui_ui::div(ui)
                .h_full()
                .w_pct(kui_ui::clamp01(frac))
                .rounded_full()
                .bg(col)
        )
}

fn render(cw: ConnectionWizard&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(cw.id_str);
    let con_ns = kui_ui::eid_child(base, "connect");
    let disc_ns = kui_ui::eid_child(base, "disconnect");
    let can_ns = kui_ui::eid_child(base, "cancel");
    let sync_ns = kui_ui::eid_child(base, "sync-progress");
    let fold_ns = kui_ui::eid_child(base, "service-details");
    let fold_body_ns = kui_ui::eid_child(base, "service-details-body");

    cw.last_action = ConnectionAction {};
    let n_services = cw.services.len;

    // 1. Handle clicks
    var i: i64 = 0;
    while i < n_services {
        let con_id = kui_ui::eid_index(con_ns, i);
        let disc_id = kui_ui::eid_index(disc_ns, i);
        let can_id = kui_ui::eid_index(can_ns, i);

        if ui.was_clicked(con_id) {
            match cw.services[i].state {
                Connected => {
                    cw.open = if cw.open == i { -1 } else { i };
                    cw.confirm = -1;
                },
                Offline => {
                    cw.serial += 1;
                    cw.services[i].ticket = cw.serial;
                    cw.services[i].state = ConnectionState.Authorizing;
                    cw.services[i].sync_progress = 0.0;
                    cw.last_action = ConnectionAction {
                        kind: ConnectionActionKind.Connect,
                        service_index: i,
                        ticket: cw.serial,
                    };
                },
                Failed => {
                    cw.serial += 1;
                    cw.services[i].ticket = cw.serial;
                    cw.services[i].state = ConnectionState.Authorizing;
                    cw.services[i].sync_progress = 0.0;
                    cw.last_action = ConnectionAction {
                        kind: ConnectionActionKind.Connect,
                        service_index: i,
                        ticket: cw.serial,
                    };
                },
                _ => {},
            }
        }
        if ui.was_clicked(disc_id) {
            if cw.confirm == i {
                cw.services[i].state = ConnectionState.Offline;
                cw.services[i].sync_progress = 0.0;
                cw.services[i].ticket = 0;
                cw.open = -1;
                cw.confirm = -1;
                cw.last_action = ConnectionAction {
                    kind: ConnectionActionKind.Disconnect,
                    service_index: i,
                    ticket: 0,
                };
            } else {
                cw.confirm = i;
            }
        }
        if ui.was_clicked(can_id) {
            cw.confirm = -1;
        }
        i += 1;
    }

    var connected_n: i64 = 0;
    var ci: i64 = 0;
    while ci < n_services {
        let is_c = match cw.services[ci].state { Connected => true, _ => false };
        if is_c { connected_n += 1; }
        ci += 1;
    }

    let frac: f32 = (connected_n as f32) / max(1, n_services);
    var card = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(522.0)
        .p(16.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(kui::ops_title(ui, kui::tr(ui, "Connect your tools", "连接你的工具")))
        .child(kui::ops_note(ui, str(connected_n, " / ", n_services, " · ", kui::tr(ui, "connected", "已连接"))))
        .child(ops_bar_el(ui, frac, p.success, 5.0));

    var anim_active = false;
    var ri: i64 = 0;
    while ri < n_services {
        let s = cw.services[ri];
        let btn_lbl = match s.state {
            Offline => kui::tr(ui, "Connect", "连接"),
            Connected => kui::tr(ui, "Connected", "已连接"),
            Authorizing => kui::tr(ui, "Authorizing…", "授权中…"),
            Syncing => kui::tr(ui, "Syncing…", "同步中…"),
            Failed => kui::tr(ui, "Retry", "重试"),
        };
        let is_conn = match s.state { Connected => true, _ => false };
        let is_sync = match s.state { Syncing => true, _ => false };
        let con_id = kui_ui::eid_index(con_ns, ri);
        let bm, has_bm = lookup_service_brand(s.name);
        let icon_el = if has_bm {
            kui::brand_mark_el(ui, bm, 20.0, p.ink)
        } else {
            ops_avatar_el(ui, s.name, ri)
        };

        card = card
            .child(kui::ops_divider(ui))
            .child(
                kui_ui::div(ui)
                    .w_full()
                    .flex_row()
                    .items_center()
                    .gap(8.0)
                    .child(icon_el)
                    .child(
                        kui_ui::div(ui)
                            .flex_1()
                            .min_w(0.0)
                            .flex_col()
                            .gap(0.0)
                            .child(kui::ops_title(ui, s.name).truncate())
                            .child(kui::ops_note(ui, s.description).truncate())
                    )
                    .child(kui::ops_text_action(ui, con_id, btn_lbl, false))
            );

        if is_sync {
            let sp = kui::ops_transition(ui, kui_ui::eid_index(sync_ns, ri), s.sync_progress, 0.16);
            card = card.child(ops_bar_el(ui, sp, p.success, 2.0));
        }

        // Measured-height Fold (0.24s, estimate 67, wrap(12))
        let details_open = cw.open == ri && is_conn;
        let fid = kui_ui::eid_index(fold_ns, ri);
        let fbid = kui_ui::eid_index(fold_body_ns, ri);
        var fold_a: f32 = if details_open { 1.0 } else { 0.0 };
        var saved_h: f32 = 67.0;
        let fb = ui.bounds_of(fbid);
        {
            let fs .= ui.state_of(fid);
            if !fs.initialized {
                fs.initialized = true;
                fs.primary_slide.reset(fold_a);
                fs.float_val = 67.0;
            }
            if fb.size.height > 1.0 {
                fs.float_val = fb.size.height;
            }
            saved_h = max(1.0, fs.float_val);
            fs.primary_slide.duration(if details_open { 1.0 } else { 0.0 }, 0.24, rm);
            let fv, fa = fs.primary_slide.value(rm);
            fold_a = kui_ui::clamp01(fv);
            if fa { anim_active = true; }
        }

        if details_open || fold_a > 0.001 {
            let disc_id = kui_ui::eid_index(disc_ns, ri);
            let can_id = kui_ui::eid_index(can_ns, ri);
            let confirming = cw.confirm == ri;
            let disc_lbl = if confirming {
                kui::tr(ui, "Confirm disconnect", "确认断开")
            } else {
                kui::tr(ui, "Disconnect", "断开连接")
            };

            var scope_buf: u8[..128] = [];
            var si: i64 = 0;
            while si < s.scope_count && si < 4 {
                if si > 0 { scope_buf.append(" · "); }
                scope_buf.append(s.scopes[si]);
                si += 1;
            }

            var act_row = kui_ui::div(ui)
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0)
                .child(kui::ops_text_action(ui, disc_id, disc_lbl, false));
            if confirming {
                act_row = act_row.child(kui::ops_text_action(ui, can_id, kui::tr(ui, "Cancel", "取消"), false));
            }

            let inner = kui_ui::div(ui)
                .id_u64(fbid)
                .w_full()
                .flex_none()
                .flex_col()
                .gap(8.0)
                .child(kui::ops_note(ui, scope_buf))
                .child(act_row);

            var shell = kui_ui::div(ui)
                .w_full()
                .flex_none()
                .mt(-12.0 * (1.0 - fold_a))
                .opacity(fold_a)
                .child(inner);
            if fold_a < 0.999 {
                shell = shell.h(saved_h * fold_a).overflow_hidden();
            }
            card = card.child(shell);
        }
        ri += 1;
    }

    if anim_active { ui.request_animation_frame(); }
    card
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

struct ConnectorDemoJob {
    active: bool = false,
    service_idx: i64 = -1,
    ticket: u64 = 0,
    started_at: f64 = 0.0,
    will_fail: bool = false,
}

struct ConnectorDemoState {
    cw: ConnectionWizard = ConnectionWizard {},
    fail_next: bool = false,
    jobs: ConnectorDemoJob[6] = [ConnectorDemoJob {}; 6],
}

var demo_previews: ConnectorDemoState[16] = [ConnectorDemoState {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:connector-setup:0", "demo:connector-setup:1", "demo:connector-setup:2", "demo:connector-setup:3",
    "demo:connector-setup:4", "demo:connector-setup:5", "demo:connector-setup:6", "demo:connector-setup:7",
    "demo:connector-setup:8", "demo:connector-setup:9", "demo:connector-setup:10", "demo:connector-setup:11",
    "demo:connector-setup:12", "demo:connector-setup:13", "demo:connector-setup:14", "demo:connector-setup:15",
];

fn demo_services(ui: const kui_ui::Ui&) -> Service[6] {
    [
        Service {
            id: "Slack", name: "Slack",
            description: kui::tr(ui, "Search channels and threads", "搜索频道与会话"),
            scopes: ["read:content", "read:profile", "", ""], scope_count: 2,
            state: ConnectionState.Offline, sync_progress: 0.0, ticket: 0,
        },
        Service {
            id: "GitHub", name: "GitHub",
            description: kui::tr(ui, "Search repositories and pull requests", "搜索仓库和拉取请求"),
            scopes: ["read:content", "read:profile", "", ""], scope_count: 2,
            state: ConnectionState.Connected, sync_progress: 1.0, ticket: 0,
        },
        Service {
            id: "Notion", name: "Notion",
            description: kui::tr(ui, "Search pages and databases", "搜索页面和数据库"),
            scopes: ["read:content", "read:profile", "", ""], scope_count: 2,
            state: ConnectionState.Offline, sync_progress: 0.0, ticket: 0,
        },
        Service {
            id: "Google Drive", name: "Google Drive",
            description: kui::tr(ui, "Search shared documents", "搜索共享文档"),
            scopes: ["read:content", "read:profile", "", ""], scope_count: 2,
            state: ConnectionState.Connected, sync_progress: 1.0, ticket: 0,
        },
        Service {
            id: "Linear", name: "Linear",
            description: kui::tr(ui, "Create and update issues", "创建和更新问题"),
            scopes: ["read:content", "read:profile", "", ""], scope_count: 2,
            state: ConnectionState.Offline, sync_progress: 0.0, ticket: 0,
        },
        Service {
            id: "Jira", name: "Jira",
            description: kui::tr(ui, "Track tickets and releases", "跟踪任务和发布"),
            scopes: ["read:content", "read:profile", "", ""], scope_count: 2,
            state: ConnectionState.Offline, sync_progress: 0.0, ticket: 0,
        },
    ]
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let ds .= demo_previews[slot];
    let defs = demo_services(ui);
    if ui.begin_demo(DEMO_KEYS[slot]) {
        ds.cw = new("connector-setup");
        ds.cw.services.resize(6, Service {});
        var init_i: i64 = 0;
        while init_i < 6 {
            ds.cw.services[init_i] = defs[init_i];
            init_i += 1;
        }
        ds.fail_next = false;
        var ji: i64 = 0;
        while ji < 6 { ds.jobs[ji] = ConnectorDemoJob {}; ji += 1; }
    } else {
        var si: i64 = 0;
        while si < ds.cw.services.len && si < 6 {
            ds.cw.services[si].description = defs[si].description;
            si += 1;
        }
    }

    let now = kui_ui::now_secs();
    let fail_btn_id = kui_ui::eid_hash("demo:connector-setup:fail-next");
    if ui.was_clicked(fail_btn_id) {
        // One-shot failure trigger matching Rust operations.rs (`fail.set(true)`)
        ds.fail_next = true;
    }

    // Advance timed 220ms x 4 connection ticks and ALWAYS request animation frame while active!
    var any_job = false;
    var j: i64 = 0;
    while j < 6 {
        if ds.jobs[j].active {
            let elapsed = now - ds.jobs[j].started_at;
            let idx = ds.jobs[j].service_idx;
            let tkt = ds.jobs[j].ticket;
            if idx >= 0 && idx < ds.cw.services.len {
                let sid = ds.cw.services[idx].id;
                if ds.jobs[j].will_fail && elapsed >= 0.22 {
                    let _ = ds.cw.progress(sid, tkt, ConnectionState.Failed, 0.0);
                    ds.jobs[j].active = false;
                } else if elapsed >= 0.88 {
                    let _ = ds.cw.progress(sid, tkt, ConnectionState.Connected, 1.0);
                    ds.jobs[j].active = false;
                } else if elapsed >= 0.66 {
                    let _ = ds.cw.progress(sid, tkt, ConnectionState.Syncing, 0.75);
                    any_job = true;
                } else if elapsed >= 0.44 {
                    let _ = ds.cw.progress(sid, tkt, ConnectionState.Syncing, 0.50);
                    any_job = true;
                } else if elapsed >= 0.22 {
                    let _ = ds.cw.progress(sid, tkt, ConnectionState.Syncing, 0.25);
                    any_job = true;
                } else {
                    any_job = true;
                }
            } else {
                ds.jobs[j].active = false;
            }
        }
        j += 1;
    }

    let card = ds.cw.render(ui);

    // Subscribe to ConnectionAction::Connect emitted during render
    if ds.cw.last_action.kind == ConnectionActionKind.Connect {
        let idx = ds.cw.last_action.service_index;
        if idx >= 0 && idx < 6 {
            ds.jobs[idx] = ConnectorDemoJob {
                active: true,
                service_idx: idx,
                ticket: ds.cw.last_action.ticket,
                started_at: now,
                will_fail: ds.fail_next,
            };
            ds.fail_next = false;
            any_job = true;
        }
    }

    if any_job {
        ui.request_animation_frame();
    }

    let fail_lbl = kui::tr(ui, "Fail next connection", "模拟连接失败");
    kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(12.0)
        .child(card)
        .child(
            kui_ui::div(ui)
                .id_u64(fail_btn_id)
                .role(kgpui::Role.Button)
                .aria_label(fail_lbl)
                .tab_index(0)
                .h(32.0)
                .px_pad(10.0)
                .rounded(r)
                .bg(p.panel)
                .border_1()
                .border_color(p.line)
                .hover_bg(p.hover)
                .flex_row()
                .items_center()
                .cursor_pointer()
                .focus_ring(p.focus)
                .child(kui_ui::text_el(ui, fail_lbl).text_size(12.0).text_color(p.ink).whitespace_nowrap())
        )
}
