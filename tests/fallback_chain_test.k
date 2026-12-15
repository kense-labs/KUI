// Comprehensive parity tests for KUI `fallback-chain` (FallbackChain):
//   1. Direct port of Rust `fallback_chain_routes_around_failed_models_and_handles_total_outage` + typed `FallbackChainEvent` payloads
//   2. Formatters (`format_ms`, `format_cost` incl. `"<$0.0001"`) & `localize_reason` (`"Overloaded · 529"`, `"Rate limited · 429"`, `"Timeout · 504"`, `"Upstream reset · 502"`, passthrough)
//   3. Custom 2/5/6-model chains (no 4-model cap!) + `controlled` mode freeze & exit on toggle/retry
//   4. Responsive layouts: Desktop (`1280x760`, `show_provider`, `dots_bg`, 44px bezier links, 68px rows, 132px endpoints, overlaid priority badge, proportional metrics, shadows), Mid (`580x760`, `!show_provider`, zero overflow), Narrow mobile (`390x760`, `compact_stack`, stacked endpoints, hidden links/dots, zero overflow)
//   5. Live wave animation (`request_animation_frame`, sweep `pro_shimmer_text`, bezier pulse, failover cascade, `pro_check_draw`, `pro_rolling_value`, `resp_op` spring `0.76 -> 1.0`, hover spotlight dimming `0.34`, `Skipped 0.52`, `Waiting 0.78`) & reduced motion (`ui.reduced_motion` + `kui::disabled_motion()`)
//   6. Endpoint inspector (`Request`/`Response` + `pro_view_transition`), auto-expiring `pro_timed_toast`, keyboard support (`Up`, `Down`, `Return`, `Space`, `r`, `Escape`), & ARIA roles (`Group`, `Status`, `Switch` + `aria_toggled`, `Button`, `tab_index`, `focus_ring`)
//   7. Loading skeletons (`240x20` + `720x290`), empty state (`GitBranch` + `"Load sample chain"` CTA), Dark theme, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`), & `demo()` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.fallback_chain;

fn chain_frame(
    fc: kui_fallback_chain::FallbackChain&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = fc.render(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn demo_frame(
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = kui_fallback_chain::demo(ui);
    let root = kui_ui::div(ui).size_full().child(el);
    kui_ui::finish_frame(ui, dl, root.idx);
    ui.clear_events();
}

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn hover_eid(ui: kui_ui::Ui&, target: u64) {
    let b = ui.bounds_of(target);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    ui.push_event_key(
        kui_ui::UiEvent {
            kind: kui_ui::UiEventKind.MouseMove,
            x: b.origin.x + b.size.width * 0.5,
            y: b.origin.y + b.size.height * 0.5,
            ..
        },
        "",
    );
}

fn move_away(ui: kui_ui::Ui&) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 1.0, y: 1.0, .. }, "");
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. },
        key_name,
    );
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn dl_has_text(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == needle { return true; }
        idx += 1;
    }
    false
}

fn dl_has_text_containing(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s.len >= needle.len {
            var pos: i64 = 0;
            let lim = s.len - needle.len;
            while pos <= lim {
                var ok = true;
                var off: i64 = 0;
                while off < needle.len {
                    if s[pos + off] != needle[off] { ok = false; break; }
                    off += 1;
                }
                if ok { return true; }
                pos += 1;
            }
        }
        idx += 1;
    }
    false
}

fn dl_text_family(dl: const kui_ui::DrawList&, exact: const u8[:]) -> kui_ui::FontFamily, bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = kui_ui::text_slice(dl, dl.texts[idx]);
        if s == exact { return dl.texts[idx].family, true; }
        idx += 1;
    }
    return kui_ui::FontFamily.Sans, false;
}

fn find_dots_bg_canvas(ui: const kui_ui::Ui&) -> i32, i64 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.payload == kui_ui::NodePayloadKind.CustomTris && nd.layout_bounds.size.width > 200.0 {
            return idx as i32, nd.tri_count as i64;
        }
        idx += 1;
    }
    return -1, 0;
}

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, viewport_w: f32) {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        let nd .= ui.nodes[idx];
        if nd.layout_bounds.size.width > 0.0 && nd.layout_bounds.size.height > 0.0 {
            let right_edge = nd.layout_bounds.origin.x + nd.layout_bounds.size.width;
            assert(nd.layout_bounds.origin.x >= -6.0);
            assert(right_edge <= viewport_w + 6.0);
        }
        idx += 1;
    }
}

fn hsla_close(a: kgpui::Hsla, b: kgpui::Hsla) -> bool {
    let ra = kui_ui::to_rgba(a);
    let rb = kui_ui::to_rgba(b);
    abs(ra.r - rb.r) < 0.02 && abs(ra.g - rb.g) < 0.02 && abs(ra.b - rb.b) < 0.02 && abs(ra.a - rb.a) < 0.02
}

// 1. Direct port of Rust `fallback_chain_routes_around_failed_models_and_handles_total_outage`
fn test_rust_unit_fallback_chain_routes_around_failed_models_and_handles_total_outage() {
    kui::reset_theme();
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    var fc = kui_fallback_chain::new("test-fallback-chain");
    assert(fc.id() == "test-fallback-chain");
    assert(fc.attempts().len == 4);
    assert(!fc.is_controlled());

    // Default: #1 Claude fails, #2 GPT-5.4 answers!
    let _ = fc.recompute_statuses_at(99.0);
    let w0, ok0 = fc.answered_model_id();
    assert(ok0 && w0 == "gpt-5");
    assert(!fc.all_failed());
    assert(fc.attempts()[0].status == kui_fallback_chain::AttemptStatus.Failed);
    assert(fc.attempts()[1].status == kui_fallback_chain::AttemptStatus.Answered);
    assert(fc.attempts()[2].status == kui_fallback_chain::AttemptStatus.Skipped);
    assert(fc.attempts()[3].status == kui_fallback_chain::AttemptStatus.Skipped);

    // Unknown model id returns (false, false) safely
    let _, found_bad = fc.toggle_model_failure("nonexistent-model");
    assert(!found_bad);

    // Simulate GPT-5.4 failing too -> Gemini 2.5 Pro (#3) rescues the request!
    let wf1, found1 = fc.toggle_model_failure("gpt-5");
    assert(found1 && wf1);
    let w1, ok1 = fc.answered_model_id();
    assert(ok1 && w1 == "gemini-pro");
    assert(!fc.all_failed());

    // Simulate #3 and #4 failing -> total outage (`all_failed() == true`)
    let wf2, found2 = fc.toggle_model_failure("gemini-pro");
    let wf3, found3 = fc.toggle_model_failure("deepseek-v3");
    assert(found2 && wf2 && found3 && wf3);
    assert(fc.all_failed());
    let _, ok_none = fc.answered_model_id();
    assert(!ok_none);

    // Restore #1 Claude -> answers immediately on attempt #1!
    let wf4, found4 = fc.toggle_model_failure("claude-sonnet");
    assert(found4 && !wf4);
    assert(!fc.all_failed());
    let w4, ok4 = fc.answered_model_id();
    assert(ok4 && w4 == "claude-sonnet");

    // Retry emits Retried
    fc.retry();

    // Verify typed event payloads & drain_events()
    let evs = fc.drain_events();
    assert(evs.len == 5);
    let m0 = match evs[0] { ModelHealthToggled t => t.model_id == "gpt-5" && t.will_fail, _ => false };
    let m1 = match evs[1] { ModelHealthToggled t => t.model_id == "gemini-pro" && t.will_fail, _ => false };
    let m2 = match evs[2] { ModelHealthToggled t => t.model_id == "deepseek-v3" && t.will_fail, _ => false };
    let m3 = match evs[3] { ModelHealthToggled t => t.model_id == "claude-sonnet" && !t.will_fail, _ => false };
    let m4 = match evs[4] { Retried => true, _ => false };
    assert(m0 && m1 && m2 && m3 && m4);
    assert(fc.events().len == 0);
}

// 2. Formatters (`format_ms`, `format_cost` with `<$0.0001`) & `localize_reason` (`Overloaded · 529`)
fn test_formatters_and_localize_reason() {
    assert(kui_fallback_chain::format_ms(0) == "0ms");
    assert(kui_fallback_chain::format_ms(380) == "380ms");
    assert(kui_fallback_chain::format_ms(940) == "940ms");
    assert(kui_fallback_chain::format_ms(1000) == "1.0s");
    assert(kui_fallback_chain::format_ms(1620) == "1.6s");
    assert(kui_fallback_chain::format_ms(2560) == "2.6s");

    assert(kui_fallback_chain::format_cost(0.0) == "$0");
    assert(kui_fallback_chain::format_cost(-0.5) == "$0");
    assert(kui_fallback_chain::format_cost(0.00001) == "<$0.0001");
    assert(kui_fallback_chain::format_cost(0.00005) == "<$0.0001");
    assert(kui_fallback_chain::format_cost(0.000099) == "<$0.0001");
    assert(kui_fallback_chain::format_cost(0.0001) == "$0.0001");
    assert(kui_fallback_chain::format_cost(0.0024) == "$0.0024");
    assert(kui_fallback_chain::format_cost(0.0007) == "$0.0007");
    assert(kui_fallback_chain::format_cost(1.23456) == "$1.2346");

    var ui = kui_ui::Ui { .. };
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = false;
    assert(kui_fallback_chain::localize_reason(ui, "Overloaded · 529") == "Overloaded · 529");
    assert(kui_fallback_chain::localize_reason(ui, "Rate limited · 429") == "Rate limited · 429");
    assert(kui_fallback_chain::localize_reason(ui, "Timeout · 504") == "Timeout · 504");
    assert(kui_fallback_chain::localize_reason(ui, "Upstream reset · 502") == "Upstream reset · 502");
    assert(kui_fallback_chain::localize_reason(ui, "Circuit open · 503") == "Circuit open · 503");

    // Global UiLanguage.Chinese (even when ui.chinese == false!)
    kui::set_ui_language(kui::UiLanguage.Chinese);
    assert(kui_fallback_chain::localize_str(ui, "Summarize support ticket") == "汇总客服工单故障详情");
    assert(kui_fallback_chain::localize_reason(ui, "Overloaded · 529") == "负载过高 · 529");
    assert(kui_fallback_chain::localize_reason(ui, "Rate limited · 429") == "触发限流 · 429");
    assert(kui_fallback_chain::localize_reason(ui, "Timeout · 504") == "网关超时 · 504");
    assert(kui_fallback_chain::localize_reason(ui, "Upstream reset · 502") == "上游连接重置 · 502");
    assert(kui_fallback_chain::localize_reason(ui, "Circuit open · 503") == "Circuit open · 503");

    // ui.chinese = true with English global
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    assert(kui_fallback_chain::localize_reason(ui, "Overloaded · 529") == "负载过高 · 529");
    ui.chinese = false;
}

// 3. Custom 2-model, 5-model, and 6-model chains + `controlled` mode
fn test_custom_2_5_6_model_chains_and_controlled_mode() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 20.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    // 2-model controlled chain
    var att2: kui_fallback_chain::FallbackAttempt[..4] = [];
    att2.push(
        kui_fallback_chain::attempt_new("m-a", "Mistral Large", "mistral", "Mistral Cloud")
            .with_status(kui_fallback_chain::AttemptStatus.Trying)
            .with_metrics(480, 0.0012),
    );
    att2.push(
        kui_fallback_chain::attempt_new("m-b", "Qwen3-Max", "qwen", "Alibaba Cloud")
            .with_status(kui_fallback_chain::AttemptStatus.Waiting)
            .with_metrics(520, 0.0004),
    );

    var fc2 = kui_fallback_chain::new("custom-2")
        .with_title("Classify billing dispute")
        .with_route("router/billing")
        .with_request(kui_fallback_chain::endpoint_new("Zendesk · #991", "zendesk", "Classify chargeback reason."))
        .with_response(kui_fallback_chain::endpoint_new("Linear · FIN-42", "linear", "Duplicate charge on invoice #881."))
        .with_attempts(att2);

    assert(fc2.is_controlled());
    assert(fc2.attempts().len == 2);

    chain_frame(fc2, ui, dl, 1280.0, 760.0);
    // Controlled mode MUST keep explicit statuses frozen even under reduced_motion and clock advances!
    kui_ui::set_test_clock(true, 120.0);
    chain_frame(fc2, ui, dl, 1280.0, 760.0);
    assert(fc2.attempts()[0].status == kui_fallback_chain::AttemptStatus.Trying);
    assert(fc2.attempts()[1].status == kui_fallback_chain::AttemptStatus.Waiting);
    assert(dl_has_text(dl, "Classify billing dispute"));
    assert(dl_has_text(dl, "router/billing"));
    assert(dl_has_text(dl, "Mistral Large"));
    assert(dl_has_text(dl, "Qwen3-Max"));
    assert(dl_has_text(dl, "Up next"));
    assert(dl_has_text(dl, "Attempt 1 of 2"));

    let base2 = kui_fallback_chain::root_eid("custom-2");
    let left2 = ui.bounds_of(kui_fallback_chain::left_links_eid(base2));
    assert(abs(left2.size.width - 44.0) < 0.5);
    assert(abs(left2.size.height - (2.0 * 68.0 + 10.0)) < 0.5);

    // Clicking a model row exits controlled mode and runs failover wave!
    click_eid(ui, kui_fallback_chain::mrow_eid(base2, "m-a"));
    chain_frame(fc2, ui, dl, 1280.0, 760.0);
    assert(!fc2.is_controlled());
    assert(fc2.attempts()[0].status == kui_fallback_chain::AttemptStatus.Failed);
    assert(fc2.attempts()[1].status == kui_fallback_chain::AttemptStatus.Answered);

    // 5-model chain with "Overloaded · 529" and micro-cost `<$0.0001`
    var att5: kui_fallback_chain::FallbackAttempt[..6] = [];
    att5.push(kui_fallback_chain::attempt_new("p1", "Claude Opus", "claude", "Bedrock").with_simulated_failure(true, "Overloaded · 529").with_metrics(1200, 0.0));
    att5.push(kui_fallback_chain::attempt_new("p2", "GPT-5.4", "gpt", "Azure").with_simulated_failure(true, "Rate limited · 429").with_metrics(900, 0.0));
    att5.push(kui_fallback_chain::attempt_new("p3", "Gemini Pro", "gemini", "Vertex").with_simulated_failure(true, "Timeout · 504").with_metrics(800, 0.0));
    att5.push(kui_fallback_chain::attempt_new("p4", "Llama 4 Scout", "llama", "Together").with_simulated_failure(false, "Upstream reset · 502").with_metrics(410, 0.00005));
    att5.push(kui_fallback_chain::attempt_new("p5", "Grok 4 Mini", "grok", "xAI").with_simulated_failure(false, "Timeout · 504").with_metrics(390, 0.0002));

    var fc5 = kui_fallback_chain::new("custom-5").with_attempts(att5);
    fc5.retry_with_motion(true);
    chain_frame(fc5, ui, dl, 1280.0, 760.0);

    let win5, has_win5 = fc5.answered_model_id();
    assert(has_win5 && win5 == "p4");
    assert(fc5.attempts()[4].status == kui_fallback_chain::AttemptStatus.Skipped);
    assert(dl_has_text(dl, "Overloaded · 529"));
    assert(dl_has_text(dl, "<$0.0001"));
    assert(dl_has_text(dl, "Llama 4 Scout"));
    assert(dl_has_text(dl, "Grok 4 Mini"));
    let base5 = kui_fallback_chain::root_eid("custom-5");
    let left5 = ui.bounds_of(kui_fallback_chain::left_links_eid(base5));
    assert(abs(left5.size.height - (5.0 * 68.0 + 4.0 * 10.0)) < 0.5);
    assert_no_horizontal_overflow(ui, 1280.0);

    // 6-model chain: confirm 6th row renders and toggles dynamically (no 4-model cap!)
    var att6: kui_fallback_chain::FallbackAttempt[..8] = [];
    var k: i64 = 0;
    while k < 6 {
        var mid: u8[..16] = [];
        format(mid, "m-", k + 1);
        var mname: u8[..24] = [];
        format(mname, "Model Tier ", k + 1);
        att6.push(
            kui_fallback_chain::attempt_new(mid, mname, "claude", "Cluster")
                .with_simulated_failure(k < 5, "Rate limited · 429")
                .with_metrics(500, 0.0005),
        );
        k += 1;
    }
    var fc6 = kui_fallback_chain::new("custom-6").with_attempts(att6);
    fc6.retry_with_motion(true);
    chain_frame(fc6, ui, dl, 1280.0, 760.0);
    let win6, has_win6 = fc6.answered_model_id();
    assert(has_win6 && win6 == "m-6");
    assert(dl_has_text(dl, "Model Tier 6"));
    let base6 = kui_fallback_chain::root_eid("custom-6");
    let right6 = ui.bounds_of(kui_fallback_chain::right_links_eid(base6));
    assert(abs(right6.size.height - (6.0 * 68.0 + 5.0 * 10.0)) < 0.5);

    // Clicking the 6th row causes total outage across all 6 models!
    click_eid(ui, kui_fallback_chain::mrow_eid(base6, "m-6"));
    chain_frame(fc6, ui, dl, 1280.0, 760.0);
    assert(fc6.all_failed());
    assert(dl_has_text(dl, "All 6 attempts failed"));
    assert(dl_has_text(dl, "Retry"));

    // Clicking Response during total outage shows exact outage guidance message
    click_eid(ui, kui_fallback_chain::resp_eid(base6));
    chain_frame(fc6, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Awaiting completion"));
    assert(dl_has_text_containing(dl, "Every configured provider failed"));

    // 1-model chain edge case: stack_h == 68.0, clean render & zero overflow
    var att1: kui_fallback_chain::FallbackAttempt[..2] = [];
    att1.push(
        kui_fallback_chain::attempt_new("solo", "Claude Haiku 4.5", "claude", "Bedrock")
            .with_status(kui_fallback_chain::AttemptStatus.Answered)
            .with_metrics(310, 0.0002),
    );
    var fc1 = kui_fallback_chain::new("custom-1").with_attempts(att1);
    ui.begin_frame(1280.0, 760.0);
    let el1 = kui_fallback_chain::render(fc1, ui);
    let root1 = kui_ui::div(ui).size_full().child(el1);
    kui_ui::finish_frame(ui, dl, root1.idx);
    let base1 = kui_fallback_chain::root_eid("custom-1");
    let left1 = ui.bounds_of(kui_fallback_chain::left_links_eid(base1));
    assert(abs(left1.size.height - 68.0) < 0.5);
    assert_no_horizontal_overflow(ui, 1280.0);
}

// 4. Desktop (`1280x760`), Mid (`580x760`), & Narrow Mobile (`390x760`) Responsive Layouts + Exact Geometry
fn test_responsive_layouts_and_exact_geometry() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var fc = kui_fallback_chain::new("resp-chain");
    let base = kui_fallback_chain::root_eid("resp-chain");

    // A) Desktop (`1280x760`): show_provider = true, compact_stack = false
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert_no_horizontal_overflow(ui, 1280.0);

    // Provider captions shown >= 640px
    assert(dl_has_text(dl, "AWS Bedrock"));
    assert(dl_has_text(dl, "Azure OpenAI"));
    assert(dl_has_text(dl, "Google Vertex"));
    assert(dl_has_text(dl, "Fireworks"));

    // Exact Rust geometry: ROW_H = 68, ROW_GAP = 10, ep_w = 132, link canvas bw = 44
    let req_b = ui.bounds_of(kui_fallback_chain::req_eid(base));
    let resp_b = ui.bounds_of(kui_fallback_chain::resp_eid(base));
    let left_b = ui.bounds_of(kui_fallback_chain::left_links_eid(base));
    let right_b = ui.bounds_of(kui_fallback_chain::right_links_eid(base));
    let r0_b = ui.bounds_of(kui_fallback_chain::mrow_eid(base, "claude-sonnet"));
    let r1_b = ui.bounds_of(kui_fallback_chain::mrow_eid(base, "gpt-5"));

    assert(abs(req_b.size.width - 132.0) < 0.5 && abs(req_b.size.height - 50.0) < 0.5);
    assert(abs(resp_b.size.width - 132.0) < 0.5 && abs(resp_b.size.height - 50.0) < 0.5);
    assert(abs(left_b.size.width - 44.0) < 0.5 && abs(left_b.size.height - 302.0) < 0.5);
    assert(abs(right_b.size.width - 44.0) < 0.5 && abs(right_b.size.height - 302.0) < 0.5);
    assert(abs(r0_b.size.height - 68.0) < 0.5);
    assert(abs(r1_b.size.height - 68.0) < 0.5);
    assert(abs((r1_b.origin.y - (r0_b.origin.y + r0_b.size.height)) - 10.0) < 0.5);

    // Dotted grid background (`dots_bg`) present inside flow_stage
    let dots_idx, dots_verts = find_dots_bg_canvas(ui);
    assert(dots_idx >= 0 && dots_verts > 600);

    // Card shadow emitted
    assert(dl.shadows.len >= 6);

    // Metrics are proportional (non-mono), while route slug `kense/auto` IS mono!
    let route_fam, has_route = dl_text_family(dl, "kense/auto");
    assert(has_route && route_fam == kui_ui::FontFamily.Mono);
    let cost_fam, has_cost = dl_text_family(dl, "$0.0024");
    assert(has_cost && cost_fam == kui_ui::FontFamily.Sans);
    let ms_fam, has_ms = dl_text_family(dl, "2560ms");
    assert(has_ms && ms_fam == kui_ui::FontFamily.Sans);

    // Top bar has flex_wrap()
    let sum_node_idx = find_node_by_eid(ui, kui_fallback_chain::summary_eid(base));
    assert(sum_node_idx >= 0 && ui.nodes[sum_node_idx].style.flex_wrap);

    // Brand tile is 28x28 with overlaid priority badge (`right(-5), bottom(-4)`), NOT a separate sibling prio_pill!
    let r0_node_idx = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "claude-sonnet"));
    assert(r0_node_idx >= 0);
    // r0 -> tactile inner wrapper -> row_inner -> child 0 = brand_tile (28x28)
    let wrap_idx = ui.nodes[r0_node_idx].first_child;
    let inner_idx = ui.nodes[wrap_idx].first_child;
    let tile_idx = ui.nodes[inner_idx].first_child;
    assert(tile_idx >= 0);
    assert(abs(ui.nodes[tile_idx].layout_bounds.size.width - 28.0) < 0.5);
    assert(abs(ui.nodes[tile_idx].layout_bounds.size.height - 28.0) < 0.5);
    // Badge is child 1 of brand_tile with absolute right(-5), bottom(-4)
    let art_idx = ui.nodes[tile_idx].first_child;
    let badge_idx = ui.nodes[art_idx].next_sibling;
    assert(badge_idx >= 0);
    assert(ui.nodes[badge_idx].style.position == kui_ui::Position.Absolute);
    assert(abs(ui.nodes[badge_idx].style.inset_right - (-5.0)) < 0.1);
    assert(abs(ui.nodes[badge_idx].style.inset_bottom - (-4.0)) < 0.1);

    // 20-dot segmented status bar: exact 5.0 x 3.5 dots with 3.0 gap on desktop
    let mid_col_idx = ui.nodes[tile_idx].next_sibling;
    let hdr_idx = ui.nodes[mid_col_idx].first_child;
    let st_idx = ui.nodes[hdr_idx].next_sibling;
    let seg_idx = ui.nodes[st_idx].next_sibling;
    assert(seg_idx >= 0);
    var dot_count: i64 = 0;
    var cur_dot = ui.nodes[seg_idx].first_child;
    var prev_dot_r: f32 = -1.0;
    while cur_dot >= 0 {
        let db = ui.nodes[cur_dot].layout_bounds;
        assert(abs(db.size.width - 5.0) < 0.25);
        assert(abs(db.size.height - 3.5) < 0.25);
        if prev_dot_r >= 0.0 {
            assert(abs((db.origin.x - prev_dot_r) - 3.0) < 0.25);
        }
        prev_dot_r = db.origin.x + db.size.width;
        dot_count += 1;
        cur_dot = ui.nodes[cur_dot].next_sibling;
    }
    assert(dot_count == 20);

    // Response node inner icon square uses `resp_sq_bdr` (`ok_col.opacity(0.26)`), distinct from outer `resp_bdr` (`0.50`)
    let resp_node_idx = find_node_by_eid(ui, kui_fallback_chain::resp_eid(base));
    assert(resp_node_idx >= 0);
    let resp_wrap_idx = ui.nodes[resp_node_idx].first_child;
    let resp_inner_idx = ui.nodes[resp_wrap_idx].first_child;
    let resp_sq_idx = ui.nodes[resp_inner_idx].first_child;
    let pal = kui::pro_palette();
    assert(hsla_close(ui.nodes[resp_node_idx].style.border_color, pal.green.opacity(0.50)));
    assert(hsla_close(ui.nodes[resp_sq_idx].style.border_color, pal.green.opacity(0.26)));

    // B) Mid (`580x760`): !show_provider (`< 640px`), !compact_stack (`>= 540px`), zero overflow!
    chain_frame(fc, ui, dl, 580.0, 760.0);
    chain_frame(fc, ui, dl, 580.0, 760.0);
    assert(!dl_has_text(dl, "AWS Bedrock"));
    assert(!dl_has_text(dl, "Azure OpenAI"));
    assert(find_node_by_eid(ui, kui_fallback_chain::left_links_eid(base)) >= 0);
    assert(find_node_by_eid(ui, kui_fallback_chain::right_links_eid(base)) >= 0);
    assert_no_horizontal_overflow(ui, 580.0);

    // C) Narrow mobile (`390x760`): compact_stack (`< 540px`) stacks Request+Response above models and hides bezier links + dots_bg!
    chain_frame(fc, ui, dl, 390.0, 760.0);
    chain_frame(fc, ui, dl, 390.0, 760.0);
    assert(!dl_has_text(dl, "AWS Bedrock"));
    assert(find_node_by_eid(ui, kui_fallback_chain::left_links_eid(base)) < 0);
    assert(find_node_by_eid(ui, kui_fallback_chain::right_links_eid(base)) < 0);
    let dots_mob_idx, _ = find_dots_bg_canvas(ui);
    assert(dots_mob_idx < 0);
    let req_mob = ui.bounds_of(kui_fallback_chain::req_eid(base));
    let resp_mob = ui.bounds_of(kui_fallback_chain::resp_eid(base));
    let r0_mob = ui.bounds_of(kui_fallback_chain::mrow_eid(base, "claude-sonnet"));
    assert(req_mob.origin.y + req_mob.size.height <= r0_mob.origin.y + 1.0);
    assert(resp_mob.origin.y + resp_mob.size.height <= r0_mob.origin.y + 1.0);
    assert_no_horizontal_overflow(ui, 390.0);
}

// 5. Live Wave Animation, Sweep Shimmer, Bezier Pulse, Springs, Hover Dimming & Reduced Motion
fn test_animations_shimmer_springs_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 10.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = false;

    var fc = kui_fallback_chain::new("anim-chain");
    let base = kui_fallback_chain::root_eid("anim-chain");

    // Frame 1 at t = 10.0 (run_age = 0.0): Attempt #1 is Trying!
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(fc.attempts()[0].status == kui_fallback_chain::AttemptStatus.Trying);
    assert(fc.attempts()[1].status == kui_fallback_chain::AttemptStatus.Waiting);
    assert(ui.needs_redraw);
    assert(dl_has_text(dl, "Attempt 1 of 4"));
    assert(dl_has_text(dl, "Up next"));

    // Verify sweep `pro_shimmer_text` splits "Trying…" into per-glyph runs (NOT one whole-text draw!)
    assert(!dl_has_text(dl, "Trying…"));
    assert(dl_has_text(dl, "T") && dl_has_text(dl, "r") && dl_has_text(dl, "y"));

    // Waiting response node starts at opacity 0.76
    let resp_idx_wait = find_node_by_eid(ui, kui_fallback_chain::resp_eid(base));
    assert(resp_idx_wait >= 0 && abs(ui.nodes[resp_idx_wait].style.opacity - 0.76) < 0.02);

    // Waiting row (#2) opacity is 0.78
    let r2_idx_wait = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "gemini-pro"));
    assert(r2_idx_wait >= 0 && abs(ui.nodes[r2_idx_wait].style.opacity - 0.78) < 0.02);

    // Advance to t = 11.10 (run_age = 1.10): #1 Failed, #2 Trying + cascade connector!
    kui_ui::set_test_clock(true, 11.10);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(fc.attempts()[0].status == kui_fallback_chain::AttemptStatus.Failed);
    assert(fc.attempts()[1].status == kui_fallback_chain::AttemptStatus.Trying);
    assert(ui.needs_redraw);
    // Advance 60ms into `pro_swap_label` 180ms glide -> "Attempt 2 of 4" fades in!
    kui_ui::set_test_clock(true, 11.16);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Attempt 2 of 4"));
    let left_idx_live = find_node_by_eid(ui, kui_fallback_chain::left_links_eid(base));
    assert(left_idx_live >= 0);
    let live_left_verts = ui.nodes[left_idx_live].tri_count;
    assert(live_left_verts > 400);

    // Advance to t = 12.20 (run_age = 2.20): #2 Answers, Settled event emitted!
    kui_ui::set_test_clock(true, 12.20);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    let win_id, has_win = fc.answered_model_id();
    assert(has_win && win_id == "gpt-5");
    assert(fc.attempts()[2].status == kui_fallback_chain::AttemptStatus.Skipped);
    let evs = fc.drain_events();
    assert(evs.len == 1);
    let is_settled_gpt = match evs[0] { Settled s => s.has_winner && s.model_id == "gpt-5", _ => false };
    assert(is_settled_gpt);

    // Let springs and 180ms swap labels settle at t = 13.0 -> Skipped row opacity == 0.52, resp_op == 1.0
    kui_ui::set_test_clock(true, 13.0);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Answered · 200 OK"));
    assert(dl_has_text(dl, "200 OK"));
    let r2_skip_idx = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "gemini-pro"));
    assert(r2_skip_idx >= 0 && abs(ui.nodes[r2_skip_idx].style.opacity - 0.52) < 0.02);
    let resp_idx_ok = find_node_by_eid(ui, kui_fallback_chain::resp_eid(base));
    assert(resp_idx_ok >= 0 && abs(ui.nodes[resp_idx_ok].style.opacity - 1.0) < 0.02);

    // Hover row #2 (`gpt-5`) -> shows "Fail 429" chip & dims other rows toward 0.34
    hover_eid(ui, kui_fallback_chain::mrow_eid(base, "gpt-5"));
    kui_ui::set_test_clock(true, 13.05);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Fail 429"));
    kui_ui::set_test_clock(true, 13.60);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    let r0_dim_idx = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "claude-sonnet"));
    let r1_hot_idx = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "gpt-5"));
    assert(r0_dim_idx >= 0 && abs(ui.nodes[r0_dim_idx].style.opacity - 0.34) < 0.02);
    assert(r1_hot_idx >= 0 && abs(ui.nodes[r1_hot_idx].style.opacity - 1.0) < 0.02);

    // Hover failed row #1 (`claude-sonnet`) -> shows "Restore" chip
    hover_eid(ui, kui_fallback_chain::mrow_eid(base, "claude-sonnet"));
    kui_ui::set_test_clock(true, 13.70);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Restore"));
    move_away(ui);

    // Reduced motion via `ui.reduced_motion = true`: settles immediately, no pulse vertices, no idle RAF!
    var fc_rm = kui_fallback_chain::new("rm-chain");
    ui.reduced_motion = true;
    kui_ui::set_test_clock(true, 50.0);
    chain_frame(fc_rm, ui, dl, 1280.0, 760.0);
    chain_frame(fc_rm, ui, dl, 1280.0, 760.0);
    let rm_win, rm_has_win = fc_rm.answered_model_id();
    assert(rm_has_win && rm_win == "gpt-5");
    assert(!ui.needs_redraw);
    let rm_base = kui_fallback_chain::root_eid("rm-chain");
    let left_idx_rm = find_node_by_eid(ui, kui_fallback_chain::left_links_eid(rm_base));
    assert(left_idx_rm >= 0 && ui.nodes[left_idx_rm].tri_count < live_left_verts);

    // Also test reduced motion via global `kui::set_reduced_motion(true)` with `ui.reduced_motion = false`
    ui.reduced_motion = false;
    kui::theme_global_mut().reduced_motion = true;
    defer { kui::theme_global_mut().reduced_motion = false; }
    var fc_grm = kui_fallback_chain::new("grm-chain");
    chain_frame(fc_grm, ui, dl, 1280.0, 760.0);
    chain_frame(fc_grm, ui, dl, 1280.0, 760.0);
    let grm_win, grm_has_win = fc_grm.answered_model_id();
    assert(grm_has_win && grm_win == "gpt-5");
    assert(!ui.needs_redraw);
}

// 6. Endpoint Inspector, Auto-Expiring Toast, Keyboard (`Up`, `Down`, `Return`, `Space`, `r`, `Escape`), & ARIA
fn test_inspector_toast_keyboard_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = true;

    var fc = kui_fallback_chain::new("kb-chain");
    let base = kui_fallback_chain::root_eid("kb-chain");

    chain_frame(fc, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles, aria_toggled (`checked`), aria_label, tab_index(0), focus_ring
    let root_idx = find_node_by_eid(ui, base);
    assert(root_idx >= 0);
    assert(ui.nodes[root_idx].style.has_explicit_role && ui.nodes[root_idx].style.role == kgpui::Role.Group);
    assert(ui.nodes[root_idx].aria_len > 0);
    assert(ui.nodes[root_idx].style.tab_index == 0);
    assert(ui.nodes[root_idx].style.has_focus_ring);

    let sum_idx = find_node_by_eid(ui, kui_fallback_chain::summary_eid(base));
    assert(sum_idx >= 0);
    assert(ui.nodes[sum_idx].style.has_explicit_role && ui.nodes[sum_idx].style.role == kgpui::Role.Status);

    let r0_idx = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "claude-sonnet"));
    let r1_idx = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "gpt-5"));
    assert(r0_idx >= 0 && r1_idx >= 0);
    assert(ui.nodes[r0_idx].style.role == kgpui::Role.Switch);
    assert(ui.nodes[r0_idx].style.has_checked && !ui.nodes[r0_idx].style.checked);
    assert(ui.nodes[r0_idx].aria_len > 0 && ui.nodes[r0_idx].style.tab_index == 0 && ui.nodes[r0_idx].style.has_focus_ring);
    assert(ui.nodes[r1_idx].style.role == kgpui::Role.Switch);
    assert(ui.nodes[r1_idx].style.has_checked && ui.nodes[r1_idx].style.checked);

    let req_idx = find_node_by_eid(ui, kui_fallback_chain::req_eid(base));
    let resp_idx = find_node_by_eid(ui, kui_fallback_chain::resp_eid(base));
    let rep_idx = find_node_by_eid(ui, kui_fallback_chain::replay_eid(base));
    assert(req_idx >= 0 && ui.nodes[req_idx].style.role == kgpui::Role.Button && ui.nodes[req_idx].style.tab_index == 0);
    assert(resp_idx >= 0 && ui.nodes[resp_idx].style.role == kgpui::Role.Button && ui.nodes[resp_idx].style.tab_index == 0);
    assert(rep_idx >= 0 && ui.nodes[rep_idx].style.role == kgpui::Role.Button && ui.nodes[rep_idx].style.tab_index == 0);

    // Endpoint inspector: click Request -> shows Incoming prompt; click Response -> shows Answered by GPT-5.4; Escape -> closes
    assert(find_node_by_eid(ui, kui_fallback_chain::detail_card_eid(base)) < 0);
    click_eid(ui, kui_fallback_chain::req_eid(base));
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_fallback_chain::detail_card_eid(base)) >= 0);
    assert(dl_has_text(dl, "Incoming prompt"));

    click_eid(ui, kui_fallback_chain::resp_eid(base));
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_fallback_chain::detail_card_eid(base)) >= 0);
    assert(dl_has_text(dl, "Answered by GPT-5.4"));

    press_key(ui, "Escape");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_fallback_chain::detail_card_eid(base)) < 0);

    // Keyboard: Down -> focuses row #0 (`claude-sonnet`), Down -> focuses row #1 (`gpt-5`), Up -> back to row #0
    press_key(ui, "Down");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_fallback_chain::mrow_eid(base, "claude-sonnet")));

    press_key(ui, "Down");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_fallback_chain::mrow_eid(base, "gpt-5")));

    press_key(ui, "Up");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_fallback_chain::mrow_eid(base, "claude-sonnet")));

    // Return toggles focused row #0 (`claude-sonnet`) -> now healthy & answers!
    let _ = fc.drain_events();
    press_key(ui, "Return");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    let w_ret, ok_ret = fc.answered_model_id();
    assert(ok_ret && w_ret == "claude-sonnet");
    let r0_after = find_node_by_eid(ui, kui_fallback_chain::mrow_eid(base, "claude-sonnet"));
    assert(r0_after >= 0 && ui.nodes[r0_after].style.checked);

    // Space toggles focused row #0 back to failing -> GPT-5.4 answers again!
    press_key(ui, "Space");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    let w_spc, ok_spc = fc.answered_model_id();
    assert(ok_spc && w_spc == "gpt-5");

    // "r" replays the wave & emits Retried
    let _ = fc.drain_events();
    press_key(ui, "r");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    let r_evs = fc.drain_events();
    assert(r_evs.len >= 1);
    let got_retried = match r_evs[0] { Retried => true, _ => false };
    assert(got_retried);

    // Auto-expiring `pro_timed_toast`: visible at t=100.0 and t=101.0, gone after 2.60s (t=103.0)
    kui_ui::set_test_clock(true, 100.0);
    fc.show_toast("Failover rerouted");
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Failover rerouted"));
    assert(find_node_by_eid(ui, kui_fallback_chain::toast_eid(base)) >= 0);

    kui_ui::set_test_clock(true, 101.2);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "Failover rerouted"));

    kui_ui::set_test_clock(true, 103.0);
    chain_frame(fc, ui, dl, 1280.0, 760.0);
    assert(!dl_has_text(dl, "Failover rerouted"));
    assert(find_node_by_eid(ui, kui_fallback_chain::toast_eid(base)) < 0);
}

// 7. Loading Skeletons, Empty State + CTA, Dark Theme, EN/ZH, & `demo()` Slot Isolation
fn test_loading_empty_dark_bilingual_and_demo_isolation() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::set_ui_language(kui::UiLanguage.English);
    kui_ui::set_test_clock(true, 30.0);
    defer kui_ui::set_test_clock(false);
    ui.reduced_motion = false;

    // A) Loading skeleton state (`240x20` + `720x290` w_full)
    var fc_load = kui_fallback_chain::new("load-chain").with_loading(true);
    let base_load = kui_fallback_chain::root_eid("load-chain");
    chain_frame(fc_load, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);
    let bar_a = ui.bounds_of(kui_fallback_chain::loading_bar_a_eid(base_load));
    let bar_b = ui.bounds_of(kui_fallback_chain::loading_bar_b_eid(base_load));
    assert(abs(bar_a.size.width - 240.0) < 0.5 && abs(bar_a.size.height - 20.0) < 0.5);
    assert(bar_b.size.width >= 700.0 && abs(bar_b.size.height - 290.0) < 0.5);

    ui.reduced_motion = true;
    chain_frame(fc_load, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // B) Empty state (`GitBranch` + `"No fallback models configured"` + `"Load sample chain"` CTA)
    var fc_emp = kui_fallback_chain::new("emp-chain").with_empty(true);
    let base_emp = kui_fallback_chain::root_eid("emp-chain");
    chain_frame(fc_emp, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "No fallback models configured"));
    assert(dl_has_text(dl, "Load sample chain"));
    assert(find_node_by_eid(ui, kui_fallback_chain::restore_fbk_eid(base_emp)) >= 0);

    // Clicking "Load sample chain" restores default 4 models and routes to gpt-5!
    click_eid(ui, kui_fallback_chain::restore_fbk_eid(base_emp));
    chain_frame(fc_emp, ui, dl, 1280.0, 760.0);
    assert(!fc_emp.empty);
    assert(fc_emp.attempts().len == 4);
    let emp_win, emp_ok = fc_emp.answered_model_id();
    assert(emp_ok && emp_win == "gpt-5");
    assert(dl_has_text(dl, "Claude Sonnet 4.5"));

    // Also verify empty via `with_attempts([])` recovers on CTA click
    var empty_slice: kui_fallback_chain::FallbackAttempt[..1] = [];
    var fc_zero = kui_fallback_chain::new("zero-chain").with_attempts(empty_slice);
    let base_zero = kui_fallback_chain::root_eid("zero-chain");
    chain_frame(fc_zero, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "No fallback models configured"));
    click_eid(ui, kui_fallback_chain::restore_fbk_eid(base_zero));
    chain_frame(fc_zero, ui, dl, 1280.0, 760.0);
    assert(fc_zero.attempts().len == 4);

    // C) Dark theme colors (`area_bg = 0x19191b`, `card_bg = 0x232327`)
    kui::theme_global_mut().mode = kui::ThemeMode.Dark;
    var fc_dark = kui_fallback_chain::new("dark-chain");
    let base_dark = kui_fallback_chain::root_eid("dark-chain");
    chain_frame(fc_dark, ui, dl, 1280.0, 760.0);
    let stage_dark_idx = find_node_by_eid(ui, kui_fallback_chain::flow_stage_eid(base_dark));
    let req_dark_idx = find_node_by_eid(ui, kui_fallback_chain::req_eid(base_dark));
    assert(stage_dark_idx >= 0 && hsla_close(ui.nodes[stage_dark_idx].style.bg, kui_ui::rgb(0x19191b)));
    assert(req_dark_idx >= 0 && hsla_close(ui.nodes[req_dark_idx].style.bg, kui_ui::rgb(0x232327)));
    assert_no_horizontal_overflow(ui, 1280.0);
    kui::theme_global_mut().mode = kui::ThemeMode.Light;

    // D) Bilingual Chinese via `kui::set_ui_language(UiLanguage.Chinese)` (with `ui.chinese = false`)
    ui.chinese = false;
    kui::set_ui_language(kui::UiLanguage.Chinese);
    var fc_zh = kui_fallback_chain::new("zh-chain");
    chain_frame(fc_zh, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "汇总客服工单故障详情"));
    assert(dl_has_text(dl, "入站请求"));
    assert(dl_has_text(dl, "返回结果"));
    assert(dl_has_text(dl, "触发限流 · 429"));
    assert(dl_has_text(dl, "成功响应 · 200 OK"));
    assert(dl_has_text(dl, "重播转移"));

    var fc_zh_emp = kui_fallback_chain::new("zh-emp").with_empty(true);
    chain_frame(fc_zh_emp, ui, dl, 1280.0, 760.0);
    assert(dl_has_text(dl, "尚未配置备用模型链"));
    assert(dl_has_text(dl, "加载示例故障转移链"));
    kui::set_ui_language(kui::UiLanguage.English);

    // E) Session-isolated `demo(ui)` across preview slots 0 and 1
    var ui_a = kui_ui::Ui { .. };
    var ui_b = kui_ui::Ui { .. };
    var dl_a = kui_ui::DrawList { .. };
    var dl_b = kui_ui::DrawList { .. };
    kui::init(ui_a);
    kui::init(ui_b);
    ui_a.reduced_motion = true;
    ui_b.reduced_motion = true;
    ui_a.preview_slot = 0;
    ui_b.preview_slot = 1;

    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    demo_frame(ui_b, dl_b, 1280.0, 760.0);

    // Toggle GPT-5.4 in slot 0 -> slot 0 falls back to Gemini 2.5 Pro, while slot 1 stays on GPT-5.4!
    let base_s0 = kui_fallback_chain::root_eid("fallback-chain");
    click_eid(ui_a, kui_fallback_chain::mrow_eid(base_s0, "gpt-5"));
    demo_frame(ui_a, dl_a, 1280.0, 760.0);
    demo_frame(ui_b, dl_b, 1280.0, 760.0);

    // Slot 0 answered by Gemini 2.5 Pro ($0.0016), Slot 1 still answered by GPT-5.4 ($0.0024)
    assert(dl_has_text(dl_a, "$0.0016"));
    assert(dl_has_text(dl_b, "$0.0024"));
    assert(!dl_has_text(dl_b, "$0.0016"));
}

fn main() {
    test_rust_unit_fallback_chain_routes_around_failed_models_and_handles_total_outage();
    test_formatters_and_localize_reason();
    test_custom_2_5_6_model_chains_and_controlled_mode();
    test_responsive_layouts_and_exact_geometry();
    test_animations_shimmer_springs_and_reduced_motion();
    test_inspector_toast_keyboard_and_aria();
    test_loading_empty_dark_bilingual_and_demo_isolation();
}
