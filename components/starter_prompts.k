// StarterPrompts (PromptShelf) — Curated conversation starters with dynamic category filter, shuffle & live composer.
// Direct pure-K port of upstream KUI `registry/src/components/starter_prompts.rs`
// and `apps/story/src/family_story/operations.rs` ("starter-prompts").

namespace kui_starter_prompts;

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
import primitives.glyph;
import primitives.editor;
import primitives.brand_mark;
import primitives.ops_surface;

struct Prompt {
    group: u8[..48] = [],
    app: u8[..48] = [],
    title: u8[..128] = [],
    detail: u8[..160] = [],
    text: u8[..256] = [],
}

struct PromptSent {
    text: u8[..256] = [],
}

struct PromptShelf {
    id_str: const u8[:],
    greeting: u8[..128] = [],
    model: u8[..64] = [],
    prompts: Prompt[..32] = [],
    filter: u8[..48] = [], // empty = All
    offset: i64 = 0,
    draft: kui::Editor = kui::Editor { id: 0, .. },
    last_sent: u8[..256] = [],
}

fn copy_48(dst: u8[..48]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(48, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_64(dst: u8[..64]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(64, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_128(dst: u8[..128]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(128, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_160(dst: u8[..160]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(160, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn copy_256(dst: u8[..256]&, s: const u8[:]) {
    dst.resize(0);
    let n = min(256, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn make_prompt(group: const u8[:], app: const u8[:], title: const u8[:], detail: const u8[:], text: const u8[:]) -> Prompt {
    var pr = Prompt {};
    copy_48(pr.group, group);
    copy_48(pr.app, app);
    copy_128(pr.title, title);
    copy_160(pr.detail, detail);
    copy_256(pr.text, text);
    pr
}

fn trim_ws(s: const u8[:]) -> const u8[:] {
    var lo: i64 = 0;
    var hi = s.len;
    while lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\n' || s[lo] == '\r') { lo += 1; }
    while hi > lo && (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\n' || s[hi - 1] == '\r') { hi -= 1; }
    s[lo..hi]
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn contains_ci(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    let lim = hay.len - needle.len + 1;
    var i: i64 = 0;
    while i < lim {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if lower_ascii(hay[i + j]) != lower_ascii(needle[j]) { ok = false; break; }
            j += 1;
        }
        if ok { return true; }
        i += 1;
    }
    false
}

fn match_brand_mark(name: const u8[:]) -> kui::BrandMark, bool {
    if contains_ci(name, "claude") { return kui::BrandMark.Claude, true; }
    if contains_ci(name, "gpt") || contains_ci(name, "openai") { return kui::BrandMark.OpenAi, true; }
    if contains_ci(name, "gemini") { return kui::BrandMark.Gemini, true; }
    if contains_ci(name, "mistral") { return kui::BrandMark.Mistral, true; }
    if contains_ci(name, "deepseek") { return kui::BrandMark.DeepSeek, true; }
    if contains_ci(name, "qwen") { return kui::BrandMark.Qwen, true; }
    if contains_ci(name, "grok") || contains_ci(name, "xai") { return kui::BrandMark.XAi, true; }
    if contains_ci(name, "gmail") { return kui::BrandMark.Gmail, true; }
    if contains_ci(name, "github") { return kui::BrandMark.GitHub, true; }
    if contains_ci(name, "notion") { return kui::BrandMark.Notion, true; }
    if contains_ci(name, "linear") { return kui::BrandMark.Linear, true; }
    if contains_ci(name, "meet") { return kui::BrandMark.Meet, true; }
    if contains_ci(name, "slack") { return kui::BrandMark.Slack, true; }
    if contains_ci(name, "figma") { return kui::BrandMark.Figma, true; }
    if contains_ci(name, "vercel") { return kui::BrandMark.Vercel, true; }
    if contains_ci(name, "stripe") { return kui::BrandMark.Stripe, true; }
    if contains_ci(name, "zoom") { return kui::BrandMark.Zoom, true; }
    if contains_ci(name, "drive") { return kui::BrandMark.Drive, true; }
    if contains_ci(name, "jira") { return kui::BrandMark.Jira, true; }
    if contains_ci(name, "kense") { return kui::BrandMark.Kense, true; }
    return kui::BrandMark.Kense, false;
}

fn group_btn_id(id: const u8[:], idx: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "group"), idx) }
fn shuffle_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "shuffle") }
fn card_id(id: const u8[:], slot: i64) -> u64 { kui_ui::eid_index(kui_ui::eid_child(kui_ui::eid_hash(id), "prompt"), slot) }
fn submit_id(id: const u8[:]) -> u64 { kui_ui::eid_child(kui_ui::eid_hash(id), "submit") }

fn new(id: const u8[:], greeting: const u8[:], prompts: const Prompt[:]) -> PromptShelf {
    var st = PromptShelf {
        id_str: id,
        draft: kui::editor_new(str(id, "-draft"), kui::InputMode.Single, "Write your own prompt"),
        ..
    };
    copy_128(st.greeting, greeting);
    let np = min(prompts.len, 32);
    st.prompts.resize(np, Prompt {});
    var i: i64 = 0;
    while i < np {
        st.prompts[i] = prompts[i];
        i += 1;
    }
    st
}

fn with_model(st: PromptShelf, model: const u8[:]) -> PromptShelf {
    var out = st;
    copy_64(out.model, model);
    out
}

// Delayed label crossfade matching Rust `ops_surface::swap_label_after` (delay = slot * 0.035s).
fn swap_label_after(
    ui: kui_ui::Ui&,
    id: u64,
    text: const u8[:],
    delay: f32,
    size: f32,
    ink: kgpui::Hsla,
    bold: bool,
    height: f32,
) -> kui_ui::El {
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let prev_id = kui_ui::eid_child(id, "prev");
    let hash = kui_ui::eid_hash(text) as! i64;
    if ui.state_of(id).int_val != hash {
        if ui.state_of(id).int_val != 0 && !rm {
            let old = ui.read_text_state(id, "");
            ui.write_text_state(prev_id, old);
            ui.state_of(id).bool_val = true;
            ui.state_of(id).clock.restart(false);
        } else {
            ui.state_of(id).bool_val = false;
        }
        ui.write_text_state(id, text);
        ui.state_of(id).int_val = hash;
    }
    let total = 0.16 + delay;
    let elapsed, active = ui.state_of(id).clock.time(total, rm);
    if active { ui.request_animation_frame(); }
    let age = max(0.0, elapsed - delay);
    let enter = if rm || !ui.state_of(id).bool_val { 1.0 } else { kui_ui::clamp01(age / 0.16) };
    let leave = if rm || !ui.state_of(id).bool_val { 0.0 } else { kui_ui::clamp01(1.0 - age / 0.10) };
    if leave <= 0.0 && age >= 0.10 {
        ui.state_of(id).bool_val = false;
    }
    var incoming = kui_ui::text_el(ui, text)
        .text_size(size)
        .line_height(height)
        .text_color(ink)
        .relative()
        .top(2.0 * (1.0 - enter))
        .opacity(enter);
    if bold { incoming = incoming.font_semibold(); }
    var box = kui_ui::div(ui).relative().w_full().min_w_0().child(incoming);
    if leave > 0.001 {
        let old = ui.read_text_state(prev_id, "");
        var outgoing = kui_ui::text_el(ui, old)
            .text_size(size)
            .line_height(height)
            .text_color(ink)
            .absolute()
            .left(0.0)
            .top(-2.0 * (1.0 - leave))
            .opacity(leave);
        if bold { outgoing = outgoing.font_semibold(); }
        box = box.child(outgoing);
    }
    box
}

fn render(st: PromptShelf&, ui: kui_ui::Ui&) -> kui_ui::El, bool {
    let p = kui::paint_get();
    let r_md = kui::theme_global().tokens.radius.md;
    let r_surf = kui::surface_radius();
    let base = kui_ui::eid_hash(st.id_str);

    if st.draft.id == 0 {
        st.draft = kui::editor_new(str(st.id_str, "-draft"), kui::InputMode.Single, "Write your own prompt");
    }
    let placeholder = kui::tr(ui, "Write your own prompt", "输入你的问题");
    st.draft.placeholder = placeholder;

    // Dynamically collect unique groups from st.prompts (slot 0 = All)
    var group_prompt_idx: i64[..16] = [];
    group_prompt_idx.push(-1); // All
    var pi: i64 = 0;
    while pi < st.prompts.len {
        let g = st.prompts[pi].group;
        var found = false;
        var gi: i64 = 1;
        while gi < group_prompt_idx.len {
            if st.prompts[group_prompt_idx[gi]].group == g { found = true; break; }
            gi += 1;
        }
        if !found && group_prompt_idx.len < 16 {
            group_prompt_idx.push(pi);
        }
        pi += 1;
    }

    // Handle group button clicks & Shuffle
    var gi: i64 = 0;
    while gi < group_prompt_idx.len {
        if ui.was_clicked(group_btn_id(st.id_str, gi)) {
            if group_prompt_idx[gi] < 0 {
                if st.filter.len > 0 {
                    st.filter.resize(0);
                    st.offset = 0;
                }
            } else {
                let target_g = st.prompts[group_prompt_idx[gi]].group;
                if st.filter != target_g {
                    copy_48(st.filter, target_g);
                    st.offset = 0;
                }
            }
        }
        gi += 1;
    }
    let shuf_eid = shuffle_id(st.id_str);
    if ui.was_clicked(shuf_eid) {
        st.offset += 1;
    }

    // Collect filtered prompt indices, rotated by offset (up to 4 shown)
    var matched: i64[>..] = [];
    var mi: i64 = 0;
    while mi < st.prompts.len {
        if st.filter.len == 0 || st.prompts[mi].group == st.filter {
            matched.push(mi);
        }
        mi += 1;
    }
    let shown_n: i64 = min(4, matched.len);
    var ordered: i64[4] = [0, 0, 0, 0];
    if matched.len > 0 {
        var oi: i64 = 0;
        while oi < shown_n {
            ordered[oi] = matched[(oi + st.offset) % matched.len];
            oi += 1;
        }
    }

    // Handle card clicks (populates draft AND focuses draft editor!)
    var ci_click: i64 = 0;
    while ci_click < shown_n {
        if ui.was_clicked(card_id(st.id_str, ci_click)) {
            let pr_idx = ordered[ci_click];
            st.draft.set_text(st.prompts[pr_idx].text);
            ui.set_focus(st.draft.id, ui.click_from_keyboard);
            st.draft.was_focused = true;
            break;
        }
        ci_click += 1;
    }

    // Handle real Editor input (Unicode/Chinese, Backspace, Return/Enter, arrows, paste)
    let ed_ev = st.draft.handle_input(ui);
    let send_eid = submit_id(st.id_str);
    var sent = false;
    if ui.was_clicked(send_eid) || ed_ev == kui::EditEvent.Submitted {
        let trimmed = trim_ws(st.draft.text_value());
        if trimmed.len > 0 {
            copy_256(st.last_sent, trimmed);
            st.draft.set_text("");
            sent = true;
        }
    }

    // Group filter buttons + Shuffle (clear unselected, primary selected, NO Shuffle icon/border)
    var controls_row = kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0);
    var g_idx: i64 = 0;
    while g_idx < group_prompt_idx.len {
        let is_all = group_prompt_idx[g_idx] < 0;
        let lbl: const u8[:] = if is_all { kui::tr(ui, "All", "全部") } else { st.prompts[group_prompt_idx[g_idx]].group };
        let sel = if is_all { st.filter.len == 0 } else { st.filter == lbl };
        controls_row = controls_row.child(kui::ops_text_action(ui, group_btn_id(st.id_str, g_idx), lbl, sel));
        g_idx += 1;
    }
    controls_row = controls_row.child(kui::ops_text_action(ui, shuf_eid, kui::tr(ui, "Shuffle", "换一组"), false));

    // Responsive width & 2-col breakpoint matching Rust starter_prompts.rs:97-98
    let available = clamp(ui.viewport_w - 100.0, 280.0, 680.0);
    let cols: i64 = if available > 560.0 { 2 } else { 1 };
    let num_rows: i64 = if shown_n == 0 { 0 } else { (shown_n + cols - 1) / cols };

    var grid = kui_ui::div(ui).w_full().flex_col().gap(8.0);
    var ri: i64 = 0;
    while ri < num_rows {
        var row_el = kui_ui::div(ui).w_full().flex_row().items_stretch().gap(8.0);
        var ci: i64 = 0;
        while ci < cols {
            let slot = ri * cols + ci;
            if slot < shown_n {
                let pr = st.prompts[ordered[slot]];
                let cid = card_id(st.id_str, slot);
                let delay: f32 = slot * 0.035;
                let bm, has_bm = match_brand_mark(pr.app);

                let app_swap_id = kui_ui::eid_index(kui_ui::eid_child(base, "prompt-app"), slot);
                let title_swap_id = kui_ui::eid_index(kui_ui::eid_child(base, "prompt-title"), slot);
                let copy_swap_id = kui_ui::eid_index(kui_ui::eid_child(base, "prompt-copy"), slot);

                var header = kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0);
                if has_bm {
                    header = header.child(kui::brand_mark_el(ui, bm, 16.0, p.ink));
                }
                header = header
                    .child(
                        kui_ui::div(ui)
                            .flex_none()
                            .px_pad(6.0)
                            .py_pad(2.0)
                            .rounded(r_surf)
                            .bg(p.stage)
                            .child(kui_ui::text_el(ui, pr.group).text_size(11.0).text_color(p.ink).whitespace_nowrap())
                    )
                    .child(
                        kui_ui::div(ui).flex_1().min_w_0()
                            .child(swap_label_after(ui, app_swap_id, pr.app, delay, 14.0, p.ink, false, 20.0))
                    );

                let card = kui_ui::div(ui)
                    .id_u64(cid)
                    .role(kgpui::Role.Button)
                    .aria_label(pr.title)
                    .tab_index(0)
                    .flex_1()
                    .min_w_0()
                    .p(12.0)
                    .rounded(r_surf)
                    .border_1()
                    .border_color(p.line)
                    .hover_bg(p.hover)
                    .flex_col()
                    .items_start()
                    .gap(6.0)
                    .cursor_pointer()
                    .focus_ring(p.focus)
                    .child(header)
                    .child(swap_label_after(ui, title_swap_id, pr.title, delay, 14.0, p.ink, true, 20.0))
                    .child(swap_label_after(ui, copy_swap_id, pr.detail, delay, 12.0, p.secondary, false, 17.0));
                row_el = row_el.child(card);
            }
            ci += 1;
        }
        grid = grid.child(row_el);
        ri += 1;
    }

    let draft_line = kui::input_line(
        ui,
        st.draft,
        placeholder,
        14.0,
        34.0,
        p.ink,
        p.faint,
        p.hover,
    );
    let input_box = kui_ui::div(ui)
        .flex_1()
        .min_w_0()
        .h(36.0)
        .px_pad(8.0)
        .rounded(r_surf)
        .border_1()
        .border_color(p.line)
        .bg(p.panel)
        .flex_row()
        .items_center()
        .child(draft_line);

    let composer = kui_ui::div(ui)
        .w_full()
        .flex_row()
        .items_center()
        .gap(8.0)
        .child(input_box)
        .child(kui::ops_text_action(ui, send_eid, kui::tr(ui, "Send", "发送"), true));

    var panel = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(available)
        .p(16.0)
        .flex_col()
        .gap(12.0)
        .rounded(r_md)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .child(kui::ops_title(ui, st.greeting).text_size(21.0).line_height(28.0))
        .child(kui::ops_note(ui, kui::tr(ui, "Choose a starter or write your own.", "选一个起点，或自己输入问题。")))
        .child(controls_row)
        .child(grid)
        .child(composer);

    if st.model.len > 0 {
        let mbm, has_mbm = match_brand_mark(st.model);
        var model_row = kui_ui::div(ui).flex_row().items_center().gap(6.0);
        if has_mbm {
            model_row = model_row.child(kui::brand_mark_el(ui, mbm, 14.0, p.ink));
        }
        model_row = model_row.child(kui::ops_note(ui, st.model));
        panel = panel.child(model_row);
    }

    return panel, sent;
}

struct DemoPromptSlot {
    shelf: PromptShelf = PromptShelf { id_str: "starter-prompts", .. },
    info: u8[..256] = [],
}

var preview_states: DemoPromptSlot[24] = [DemoPromptSlot {}; 24];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = clamp(ui.preview_slot, 0, 23);
    let ds .= preview_states[slot];

    var dk: u8[..48] = [];
    format(dk, "demo:starter_prompts:s", slot);
    if kui_ui::begin_demo(ui, dk, true) {
        let g_write = kui::tr(ui, "Write", "写作");
        let g_code = kui::tr(ui, "Code", "代码");
        let g_analyze = kui::tr(ui, "Analyze", "分析");
        let g_plan = kui::tr(ui, "Plan", "计划");
        let seed_prompts: Prompt[5] = [
            make_prompt(
                g_write,
                "Gmail",
                kui::tr(ui, "Reply to the launch thread", "回复发布邮件"),
                kui::tr(ui, "Confirm the new launch date", "确认新的发布日期"),
                kui::tr(ui, "Reply to the launch thread. Confirm the new launch date.", "回复发布邮件。确认新的发布日期。"),
            ),
            make_prompt(
                g_code,
                "GitHub",
                kui::tr(ui, "Review the latest PR", "评审最近的 PR"),
                kui::tr(ui, "Find risky changes and missing tests", "查找风险改动和遗漏测试"),
                kui::tr(ui, "Review the latest PR. Find risky changes and missing tests.", "评审最近的 PR。查找风险改动和遗漏测试。"),
            ),
            make_prompt(
                g_analyze,
                "Notion",
                kui::tr(ui, "Find interview themes", "梳理访谈主题"),
                kui::tr(ui, "Summarize the research notes", "总结研究笔记"),
                kui::tr(ui, "Find interview themes. Summarize the research notes.", "梳理访谈主题。总结研究笔记。"),
            ),
            make_prompt(
                g_plan,
                "Linear",
                kui::tr(ui, "Plan the next sprint", "规划下个迭代"),
                kui::tr(ui, "Fit the backlog into capacity", "按团队容量分配待办"),
                kui::tr(ui, "Plan the next sprint. Fit the backlog into capacity.", "规划下个迭代。按团队容量分配待办。"),
            ),
            make_prompt(
                g_write,
                "Google Meet",
                kui::tr(ui, "Prepare meeting notes", "准备会议记录"),
                kui::tr(ui, "Draft an agenda with decisions", "拟定包含决策事项的议程"),
                kui::tr(ui, "Prepare meeting notes. Draft an agenda with decisions.", "准备会议记录。拟定包含决策事项的议程。"),
            ),
        ];
        ds.shelf = new(
            "starter-prompts",
            kui::tr(ui, "What are we working on, Maya?", "Maya，今天想做些什么？"),
            seed_prompts,
        ).with_model("Claude Opus 5.5");
        ds.info.resize(0);
    }

    let panel, sent = ds.shelf.render(ui);
    if sent {
        ds.info.resize(0);
        ds.info.append(kui::tr(ui, "Sent", "已发送"));
        ds.info.append(" · ");
        let room = min(256 - ds.info.len, ds.shelf.last_sent.len);
        if room > 0 { ds.info.append(ds.shelf.last_sent[0..room]); }
    }

    var wrap = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .items_center()
        .gap(8.0)
        .child(panel);
    if ds.info.len > 0 {
        wrap = wrap.child(kui::ops_note(ui, ds.info));
    }
    wrap
}
