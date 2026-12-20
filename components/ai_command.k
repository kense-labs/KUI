// AiCommand (CommandDesk) — Choose and run workspace commands or switch to Ask AI mode.
// Exact 1:1 pure-K port of upstream KUI `registry/src/components/ai_command.rs`
// and `apps/story/src/family_story/operations.rs` ("ai-command").

namespace kui_ai_command;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.glyph;
import primitives.brand_mark;
import primitives.ops_surface;

struct Command {
    id: const u8[:] = "",
    label: const u8[:] = "",
    section: const u8[:] = "",
    hint: const u8[:] = "",
}

enum CommandEventKind {
    None,
    Open,
    Ask,
    Cancel,
}

struct CommandEvent {
    kind: CommandEventKind = CommandEventKind.None,
    command_index: i64 = -1,
    ticket: u64 = 0,
    query: u8[..256] = [],
}

struct CommandDesk {
    id_str: const u8[:] = "ai-command",
    commands: Command[..32] = [],
    model: const u8[:] = "",
    ai: bool = false,
    editor: kui::Editor = kui::Editor { id: 0 },
    editor_init: bool = false,
    was_query_focused: bool = false,
    cursor: i64 = 0,
    ticket: u64 = 0,
    answer: u8[..512] = [],
    waiting: bool = false,
    failed: bool = false,
    last_event: CommandEvent = CommandEvent {},
}

fn new(id: const u8[:] = "ai-command") -> CommandDesk {
    let ed = kui::editor_new(str(id, "-query"), kui::InputMode.Combobox, "Search or ask a question…");
    CommandDesk {
        id_str: id,
        commands: [],
        model: "",
        ai: false,
        editor: ed,
        editor_init: true,
        was_query_focused: false,
        cursor: 0,
        ticket: 0,
        answer: [],
        waiting: false,
        failed: false,
        last_event: CommandEvent {},
    }
}

fn with_commands(st: CommandDesk, list: const Command[:]) -> CommandDesk {
    var out = st;
    let n = min(32, list.len);
    out.commands.resize(n, Command {});
    var i: i64 = 0;
    while i < n {
        out.commands[i] = list[i];
        i += 1;
    }
    out
}

fn with_model(st: CommandDesk, model: const u8[:]) -> CommandDesk {
    var out = st;
    out.model = model;
    out
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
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

fn lookup_brand(name: const u8[:]) -> kui::BrandMark, bool {
    if contains_ci(name, "claude") || contains_ci(name, "anthropic") { return kui::BrandMark.Claude, true; }
    if contains_ci(name, "gpt") || contains_ci(name, "openai") { return kui::BrandMark.OpenAi, true; }
    if contains_ci(name, "gemini") || contains_ci(name, "google") { return kui::BrandMark.Gemini, true; }
    if contains_ci(name, "mistral") { return kui::BrandMark.Mistral, true; }
    if contains_ci(name, "deepseek") { return kui::BrandMark.DeepSeek, true; }
    if contains_ci(name, "qwen") { return kui::BrandMark.Qwen, true; }
    if contains_ci(name, "kense") { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn utf8_safe_len(s: const u8[:], target: i64) -> i64 {
    if target <= 0 { return 0; }
    if target >= s.len { return s.len; }
    var n = target;
    while n > 0 && (s[n] & 0xc0) == 0x80 {
        n -= 1;
    }
    n
}

fn receive(st: CommandDesk&, ticket: u64, text: const u8[:], ok: bool, done: bool) -> bool {
    if ticket != st.ticket || !st.waiting {
        return false;
    }
    if ok {
        st.answer.resize(0);
        let n = utf8_safe_len(text, min(text.len, 512));
        if n > 0 { st.answer.append(text[0..n]); }
    } else {
        st.failed = true;
    }
    st.waiting = !done && !st.failed;
    true
}

fn set_mode(st: CommandDesk&, ai: bool) {
    if st.ai != ai {
        if st.waiting {
            st.last_event = CommandEvent { kind: CommandEventKind.Cancel, .. };
        }
        st.ai = ai;
        st.ticket += 1;
        st.waiting = false;
    }
}

fn compute_filtered(st: const CommandDesk&, out: i64[32]&) -> i64 {
    let q = st.editor.text_value();
    var n: i64 = 0;
    var i: i64 = 0;
    while i < st.commands.len && n < 32 {
        let c = st.commands[i];
        if q.len == 0 || contains_ci(c.label, q) || contains_ci(c.section, q) {
            out[n] = i;
            n += 1;
        }
        i += 1;
    }
    n
}

fn submit(st: CommandDesk&, filtered: const i64[32]&, filt_n: i64) {
    if st.ai {
        let q = trim(st.editor.text_value());
        if q.len > 0 && !st.waiting {
            st.ticket += 1;
            st.waiting = true;
            st.failed = false;
            st.answer.resize(0);
            var qbuf: u8[..256] = [];
            let qn = utf8_safe_len(q, min(q.len, 256));
            if qn > 0 { qbuf.append(q[0..qn]); }
            st.last_event = CommandEvent {
                kind: CommandEventKind.Ask,
                command_index: -1,
                ticket: st.ticket,
                query: qbuf,
            };
        }
    } else if filt_n > 0 {
        let pos = max(0, min(filt_n - 1, st.cursor));
        let ci = filtered[pos];
        st.last_event = CommandEvent {
            kind: CommandEventKind.Open,
            command_index: ci,
            ticket: 0,
            query: [],
        };
    }
}

fn render(st: CommandDesk&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let radius = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id_str);
    let search_btn_id = kui_ui::eid_child(base, "search");
    let ai_btn_id = kui_ui::eid_child(base, "ai");
    let ask_btn_id = kui_ui::eid_child(base, "ask");
    let cmd_ns = kui_ui::eid_child(base, "cmd");
    let list_id = kui_ui::eid_child(base, "commands");
    st.last_event = CommandEvent {};

    let placeholder = kui::tr(ui, "Search or ask a question…", "搜索或提问…");
    if !st.editor_init || st.editor.id == 0 {
        st.editor = kui::editor_new(str(st.id_str, "-query"), kui::InputMode.Combobox, placeholder);
        st.editor_init = true;
    }
    st.editor.placeholder = placeholder;

    // 1. Pre-check Tab from query editor (compensating for engine Tab focus advance before render)
    var tab_toggled = false;
    var ei: i64 = 0;
    while ei < ui.events.len {
        let item = ui.events[ei];
        if item.kind == kui_ui::UiEventKind.KeyDown && !item.shift && ui.event_key_name(item) == "Tab" {
            if ui.is_focused(st.editor.id) || st.was_query_focused {
                tab_toggled = true;
            }
        }
        ei += 1;
    }

    if tab_toggled {
        set_mode(st, !st.ai);
        ui.set_focus(st.editor.id, true);
    }

    // 2. Process real Editor input (Unicode, cursor, Backspace/Delete/Home/End/Ctrl+A/C/X/V, Up/Down/Return/Escape)
    let ed_ev = st.editor.handle_input(ui);

    // 3. Recompute filtered list after edit
    var filtered: i64[32] = [0; 32];
    let filt_n = compute_filtered(st, filtered);

    if tab_toggled && st.ai && trim(st.editor.text_value()).len > 0 {
        submit(st, filtered, filt_n);
    }

    match ed_ev {
        Changed => { st.cursor = 0; },
        NavigateDown => {
            if filt_n > 0 {
                st.cursor = min(filt_n - 1, st.cursor + 1);
            } else {
                st.cursor = 0;
            }
        },
        NavigateUp => {
            st.cursor = max(0, st.cursor - 1);
        },
        Submitted => {
            submit(st, filtered, filt_n);
        },
        Cancelled => {
            if st.ai {
                set_mode(st, false);
            } else {
                st.ticket += 1;
                st.waiting = false;
                st.last_event = CommandEvent { kind: CommandEventKind.Cancel, .. };
            }
        },
        _ => {},
    }

    // Global Escape fallback if focus is on another button inside CommandDesk
    if ed_ev != kui::EditEvent.Cancelled && ui.key_pressed_named("Escape") {
        if st.ai {
            set_mode(st, false);
        } else {
            st.ticket += 1;
            st.waiting = false;
            st.last_event = CommandEvent { kind: CommandEventKind.Cancel, .. };
        }
    }

    if ui.was_clicked(search_btn_id) {
        set_mode(st, false);
    }
    if ui.was_clicked(ai_btn_id) {
        set_mode(st, true);
    }
    if ui.was_clicked(ask_btn_id) {
        submit(st, filtered, filt_n);
    }

    var pos_c: i64 = 0;
    while pos_c < filt_n {
        let ci = filtered[pos_c];
        let cid = kui_ui::eid_index(cmd_ns, ci);
        if ui.was_clicked(cid) {
            st.cursor = pos_c;
            st.last_event = CommandEvent {
                kind: CommandEventKind.Open,
                command_index: ci,
                ticket: 0,
                query: [],
            };
        }
        pos_c += 1;
    }

    if filt_n > 0 {
        st.cursor = max(0, min(filt_n - 1, st.cursor));
    } else {
        st.cursor = 0;
    }

    st.was_query_focused = ui.is_focused(st.editor.id);

    // 4. Top bar (17px Search icon, ops_surface::input h(36) px(8) bg(p.panel), borderless Search & Ask AI buttons)
    let input_wrap = kui_ui::div(ui)
        .flex_1()
        .min_w(120.0)
        .h(36.0)
        .px_pad(8.0)
        .rounded(radius)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(kui::input_line(ui, st.editor, placeholder, 13.0, 20.0, p.ink, p.faint, p.bright.opacity(0.18)));

    let top_bar = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .gap(8.0)
        .child(kui::glyph_icon(ui, kui::Glyph.Search, 17.0, p.secondary))
        .child(input_wrap)
        .child(kui::ops_text_action(ui, search_btn_id, kui::tr(ui, "Search", "搜索"), !st.ai))
        .child(kui::ops_text_action(ui, ai_btn_id, kui::tr(ui, "Ask AI", "向 AI 提问"), st.ai));

    // 5. Mode crossfade (0.16s) inside fixed h(296) relative overflow_hidden container
    let amount = kui::ops_transition(ui, kui_ui::eid_child(base, "command-mode"), if st.ai { 1.0 } else { 0.0 }, 0.16);
    var panes = kui_ui::div(ui).relative().w_full().h(296.0).overflow_hidden();

    if st.ai || amount > 0.01 {
        let status_lbl = if st.failed {
            kui::tr(ui, "Request failed", "请求失败")
        } else if st.waiting {
            kui::tr(ui, "Generating…", "生成中…")
        } else {
            kui::tr(ui, "Ask about your workspace", "询问工作区相关问题")
        };
        let ask_lbl = if st.failed { kui::tr(ui, "Retry", "重试") } else { kui::tr(ui, "Ask", "提问") };

        // Track chunk fade-in when answer grows (0.14s)
        let chunk_id = kui_ui::eid_child(base, "answer-chunk");
        var chunk_alpha: f32 = 1.0;
        {
            let cs .= ui.state_of(chunk_id);
            if cs.int_val != st.answer.len {
                cs.int_val = st.answer.len;
                cs.clock.restart(rm);
            }
            let ct, cact = cs.clock.time(0.14, rm);
            chunk_alpha = kui_ui::clamp01(ct / 0.14);
            if cact { ui.request_animation_frame(); }
        }

        var ai_pane = kui_ui::div(ui)
            .absolute()
            .inset_0()
            .top(2.0 * (1.0 - amount))
            .opacity(amount)
            .flex_col()
            .items_start()
            .gap(8.0)
            .child(kui::ops_note(ui, status_lbl));

        if st.answer.len > 0 {
            ai_pane = ai_pane.child(
                kui_ui::text_el(ui, st.answer)
                    .w_full()
                    .text_size(14.0)
                    .line_height(20.0)
                    .text_color(p.ink.opacity(max(0.55, chunk_alpha)))
            );
        }

        ai_pane = ai_pane.child(kui::ops_text_action(ui, ask_btn_id, ask_lbl, true));
        panes = panes.child(ai_pane);
    }

    if !st.ai || amount < 0.99 {
        var rows = kui_ui::div(ui)
            .id_u64(list_id)
            .w_full()
            .max_h(296.0)
            .overflow_y_scroll()
            .flex_col()
            .gap(0.0);

        if filt_n == 0 {
            rows = rows.child(kui::ops_note(ui, kui::tr(ui, "No commands found", "未找到命令")));
        } else {
            var last_sec: const u8[:] = "";
            var pos: i64 = 0;
            while pos < filt_n {
                let ci = filtered[pos];
                let c = st.commands[ci];
                if c.section != last_sec {
                    last_sec = c.section;
                    rows = rows.child(kui::ops_note(ui, c.section).mt(5.0));
                }
                let cid = kui_ui::eid_index(cmd_ns, ci);
                let is_cur = st.cursor == pos;
                rows = rows.child(
                    kui_ui::div(ui)
                        .id_u64(cid)
                        .role(kgpui::Role.Button)
                        .aria_label(c.label)
                        .tab_index(0)
                        .w_full()
                        .px_pad(8.0)
                        .py_pad(6.0)
                        .rounded(radius)
                        .bg(if is_cur { p.stage } else { kgpui::transparent_black() })
                        .hover_bg(p.hover)
                        .flex_row()
                        .items_center()
                        .justify_between()
                        .gap(8.0)
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(kui_ui::text_el(ui, c.label).flex_1().min_w(0.0).text_size(14.0).line_height(20.0).text_color(p.ink).truncate())
                        .child(kui::ops_note(ui, c.hint).flex_none().whitespace_nowrap())
                );
                pos += 1;
            }
        }
        panes = panes.child(
            kui_ui::div(ui)
                .absolute()
                .inset_0()
                .opacity(1.0 - amount)
                .child(rows)
        );
    }

    // 6. Footer (NO border_t_1; only shows model when non-empty)
    var m_foot = kui_ui::div(ui).flex_row().items_center().gap(6.0);
    if st.model.len > 0 {
        let mbm, has_mbm = lookup_brand(st.model);
        if has_mbm {
            m_foot = m_foot.child(kui::brand_mark_el(ui, mbm, 14.0, p.ink));
        }
        m_foot = m_foot.child(kui::ops_note(ui, st.model).whitespace_nowrap());
    }

    let footer = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .flex_wrap()
        .items_center()
        .justify_between()
        .gap(8.0)
        .child(m_foot)
        .child(
            kui::ops_note(ui, kui::tr(ui, "↑↓ Navigate · ↵ Open · Tab Ask AI", "↑↓ 选择 · ↵ 打开 · Tab 切换 AI"))
                .whitespace_nowrap()
        );

    kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(522.0)
        .p(16.0)
        .rounded(radius)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(top_bar)
        .child(kui::ops_divider(ui))
        .child(panes)
        .child(footer)
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

struct CommandDemoState {
    desk: CommandDesk = CommandDesk {},
    fail_next: bool = false,
    selected_cmd: i64 = -1,
    stream_active: bool = false,
    stream_ticket: u64 = 0,
    stream_start: f64 = 0.0,
    stream_fail: bool = false,
    stream_full: u8[..512] = [],
}

var demo_previews: CommandDemoState[16] = [CommandDemoState {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:ai-command:0", "demo:ai-command:1", "demo:ai-command:2", "demo:ai-command:3",
    "demo:ai-command:4", "demo:ai-command:5", "demo:ai-command:6", "demo:ai-command:7",
    "demo:ai-command:8", "demo:ai-command:9", "demo:ai-command:10", "demo:ai-command:11",
    "demo:ai-command:12", "demo:ai-command:13", "demo:ai-command:14", "demo:ai-command:15",
];

fn demo_commands(ui: const kui_ui::Ui&) -> Command[7] {
    let s_pages = kui::tr(ui, "Pages", "页面");
    let s_actions = kui::tr(ui, "Actions", "操作");
    let s_apps = kui::tr(ui, "Connected apps", "已连接应用");
    [
        Command { id: "dashboard", label: kui::tr(ui, "Dashboard", "仪表盘"),              section: s_pages,   hint: "G D" },
        Command { id: "invoices",  label: kui::tr(ui, "Invoices", "发票"),                 section: s_pages,   hint: "G I" },
        Command { id: "customers", label: kui::tr(ui, "Customers", "客户"),                section: s_pages,   hint: "G C" },
        Command { id: "create",    label: kui::tr(ui, "Create invoice", "创建发票"),       section: s_actions, hint: "C" },
        Command { id: "invite",    label: kui::tr(ui, "Invite teammate", "邀请成员"),      section: s_actions, hint: "⌘ ⇧ I" },
        Command { id: "linear",    label: kui::tr(ui, "Search Linear issues", "搜索 Linear 问题"), section: s_apps, hint: "Linear" },
        Command { id: "notion",    label: kui::tr(ui, "Open the wiki", "打开团队文档"),     section: s_apps,    hint: "Notion" },
    ]
}

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let ds .= demo_previews[slot];
    let defs = demo_commands(ui);
    if ui.begin_demo(DEMO_KEYS[slot]) {
        ds.desk = new("ai-command").with_model("Claude Sonnet 5.5");
        ds.desk.commands.resize(7, Command {});
        var ci: i64 = 0;
        while ci < 7 {
            ds.desk.commands[ci] = defs[ci];
            ci += 1;
        }
        ds.fail_next = false;
        ds.selected_cmd = -1;
        ds.stream_active = false;
        ds.stream_full.resize(0);
    } else {
        var i: i64 = 0;
        while i < ds.desk.commands.len && i < 7 {
            ds.desk.commands[i].label = defs[i].label;
            ds.desk.commands[i].section = defs[i].section;
            i += 1;
        }
    }

    let now = kui_ui::now_secs();
    let fail_opt_id = kui_ui::eid_hash("demo:ai-command:fail-next");
    if ui.was_clicked(fail_opt_id) {
        ds.fail_next = true;
    }

    // Step active UTF-8-safe answer stream
    if ds.stream_active {
        let elapsed = max(0.0, (now - ds.stream_start) as f32);
        if ds.stream_fail {
            if rm || elapsed >= 0.30 {
                let _ = ds.desk.receive(ds.stream_ticket, "", false, true);
                ds.stream_active = false;
            } else {
                ui.request_animation_frame();
            }
        } else {
            let total_dur: f32 = 0.45;
            if rm || elapsed >= total_dur {
                let _ = ds.desk.receive(ds.stream_ticket, ds.stream_full, true, true);
                ds.stream_active = false;
            } else {
                let frac = kui_ui::clamp01(elapsed / total_dur);
                let raw_n = max(1, round(ds.stream_full.len * frac) as i64);
                var safe_n = utf8_safe_len(ds.stream_full, raw_n);
                if safe_n == 0 && ds.stream_full.len > 0 {
                    let _, nxt = kui_ui::utf8_next(ds.stream_full, 0);
                    safe_n = nxt;
                }
                let _ = ds.desk.receive(ds.stream_ticket, ds.stream_full[0..safe_n], true, false);
                ui.request_animation_frame();
            }
        }
    }

    let card = ds.desk.render(ui);

    // Handle emitted CommandEvent
    match ds.desk.last_event.kind {
        Open => {
            ds.selected_cmd = ds.desk.last_event.command_index;
        },
        Cancel => {
            ds.selected_cmd = -1;
            ds.stream_active = false;
        },
        Ask => {
            ds.stream_active = true;
            ds.stream_ticket = ds.desk.last_event.ticket;
            ds.stream_start = now;
            ds.stream_fail = ds.fail_next;
            ds.fail_next = false;
            ds.stream_full.resize(0);
            ds.stream_full.append(kui::tr(ui, "Sample workspace summary for", "工作区样例摘要"));
            ds.stream_full.append(" “");
            ds.stream_full.append(ds.desk.last_event.query);
            ds.stream_full.append("”.");
            ui.request_animation_frame();
        },
        _ => {},
    }

    let fail_lbl = kui::tr(ui, "Fail next request", "模拟请求失败");
    var wrap = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(10.0)
        .child(card)
        .child(
            kui_ui::div(ui)
                .id_u64(fail_opt_id)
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
        );

    if ds.selected_cmd >= 0 && ds.selected_cmd < ds.desk.commands.len {
        var sel_buf: u8[..96] = [];
        sel_buf.append(kui::tr(ui, "Selected action", "已选操作"));
        sel_buf.append(" · ");
        sel_buf.append(ds.desk.commands[ds.selected_cmd].id);
        wrap = wrap.child(kui::ops_note(ui, sel_buf));
    }
    wrap
}
