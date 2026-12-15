// Comprehensive parity tests for KUI `commit-trail` (CommitTrail):
//   1. Direct port of Rust `backtick_parser_distinguishes_files_and_branches` (+ edge cases)
//   2. Direct port of Rust `commit_trail_counts_landed_commits_folds_merges_and_switches_branches`
//   3. Caller commits preserved across frames, arbitrary 4+ branches & 3+ merges, release `tag` pill,
//      `CommitAuthor.color_hex` & non-Claude agent names, singular/plural (`1 commit` / `1 file`), `max_height`
//   4. Merged sub-commit detail drawer expansion + `sc.kind` pills (`Feature`/`Tests`)
//   5. Real clipboard write (`kui::clipboard_read`) + full-hash copy + 1.8s expiry & `CopiedHash` event
//   6. Ref chip hover tooltip (mapped `ct.refs` + unmapped fallbacks in EN/ZH) & monospace font verification
//   7. Row `0.42` dimming, exact geometry (`max_w(440)`, shadow, borderless `h(36)` header, no branch icon),
//      non-clickable pending row, S-curve wire, upward pending spark, & 12-step `has_more` fade
//   8. Floating branch switcher popover (`Role.Menu`, `min_w(184)`, overlay, zero list shift, click-outside & Escape)
//   9. Keyboard navigation (`Return`, `Space`, `Escape`, `Up`, `Down`) & ARIA roles
//  10. Motion/RAF, `reduced_motion`, `loading`, `empty`, Dark mode, EN/ZH (`ui.chinese` & `UiLanguage.Chinese`),
//      Desktop `1280x760` + Mobile `390x760` layout, legacy `render(ui, ct)` overload, & `demo(ui)` slot isolation.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.primitives.clipboard;
import kui.components.commit_trail;

fn trail_frame(
    ct: kui_commit_trail::CommitTrail&,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    w: f32 = 1280.0,
    h: f32 = 760.0,
) {
    if ui.events.len > 0 { kui_ui::dispatch_events(ui); }
    ui.begin_frame(w, h);
    let el = ct.render(ui);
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
    let el = kui_commit_trail::demo(ui);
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

fn move_mouse_away(ui: kui_ui::Ui&) {
    ui.push_event_key(
        kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 5.0, y: 5.0, .. },
        "",
    );
}

fn press_key(ui: kui_ui::Ui&, key_name: const u8[:]) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.KeyDown, .. }, key_name);
}

fn find_node_by_eid(ui: const kui_ui::Ui&, target: u64) -> i32 {
    var idx: i64 = 0;
    while idx < ui.nodes.len {
        if ui.nodes[idx].eid == target { return idx as i32; }
        idx += 1;
    }
    -1
}

fn drawlist_concat_has(dl: const kui_ui::DrawList&, needle: const u8[:]) -> bool {
    var joined: u8[..4096] = [];
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let s = dl.text_slice(dl.texts[idx]);
        if joined.len + s.len <= 4096 {
            joined.append(s);
        }
        idx += 1;
    }
    find(joined, needle) >= 0
}

fn drawlist_has_mono_text(dl: const kui_ui::DrawList&, exact: const u8[:]) -> bool {
    var idx: i64 = 0;
    while idx < dl.texts.len {
        let cmd = dl.texts[idx];
        if cmd.family == kui_ui::FontFamily.Mono && dl.text_slice(cmd) == exact {
            return true;
        }
        idx += 1;
    }
    false
}

fn count_svg_descendants(ui: const kui_ui::Ui&, root_idx: i32) -> i64 {
    if root_idx < 0 { return 0; }
    var stack: i32[..64] = [];
    stack.push(root_idx);
    var svgs: i64 = 0;
    while stack.len > 0 {
        let cur = stack[stack.len - 1];
        stack.resize(stack.len - 1);
        if ui.nodes[cur].payload == kui_ui::NodePayloadKind.Svg {
            svgs += 1;
        }
        var ch = ui.nodes[cur].first_child;
        while ch >= 0 && stack.len < 64 {
            stack.push(ch);
            ch = ui.nodes[ch].next_sibling;
        }
    }
    svgs
}

// 1. Direct port of Rust `backtick_parser_distinguishes_files_and_branches`
fn test_backtick_parser_distinguishes_files_and_branches() {
    let tokens = kui_commit_trail::parse_message_tokens("Merge `invoice-pdf` into `main` via `routes.ts`");
    assert(tokens.len == 6);
    let t0 = match tokens[0] { Text s => s.text == "Merge ", _ => false };
    let t1 = match tokens[1] { RefChip c => c.name == "invoice-pdf" && !c.is_file, _ => false };
    let t2 = match tokens[2] { Text s => s.text == " into ", _ => false };
    let t3 = match tokens[3] { RefChip c => c.name == "main" && !c.is_file, _ => false };
    let t4 = match tokens[4] { Text s => s.text == " via ", _ => false };
    let t5 = match tokens[5] { RefChip c => c.name == "routes.ts" && c.is_file, _ => false };
    assert(t0 && t1 && t2 && t3 && t4 && t5);

    // Edge cases: unclosed backtick, empty backticks, plain text, Chinese backtick message
    let unclosed = kui_commit_trail::parse_message_tokens("Fix `unclosed");
    assert(unclosed.len == 2);
    let u0 = match unclosed[0] { Text s => s.text == "Fix ", _ => false };
    let u1 = match unclosed[1] { Text s => s.text == "`unclosed", _ => false };
    assert(u0 && u1);

    let empty_bt = kui_commit_trail::parse_message_tokens("A `` B");
    assert(empty_bt.len == 2);
    let eb0 = match empty_bt[0] { Text s => s.text == "A ", _ => false };
    let eb1 = match empty_bt[1] { Text s => s.text == " B", _ => false };
    assert(eb0 && eb1);

    let zh = kui_commit_trail::parse_message_tokens("在 `queue.ts` 中重试失败的 Webhook");
    assert(zh.len == 3);
    let z1 = match zh[1] { RefChip c => c.name == "queue.ts" && c.is_file, _ => false };
    assert(z1);
}

// 2. Direct port of Rust `commit_trail_counts_landed_commits_folds_merges_and_switches_branches`
fn test_commit_trail_counts_landed_commits_folds_merges_and_switches_branches() {
    var trail = kui_commit_trail::new("test-commit-trail");

    // 9 landed commits on `main` (excluding the top `pending` commit)
    assert(trail.landed_commit_count() == 9);
    assert(trail.is_merge_expanded("9be20f11"));
    assert(!trail.is_merge_expanded("3b7d91f4"));

    // Fold `9be20f11` closed
    trail.activate_commit("9be20f11", true);
    assert(!trail.is_merge_expanded("9be20f11"));

    // Open commit detail on `e02c6d97`
    trail.activate_commit("e02c6d97", false);
    let oid, has_o = trail.open_commit_id();
    assert(has_o && oid == "e02c6d97");

    // Switch branch to `invoice-pdf`
    trail.select_branch("invoice-pdf");
    assert(trail.active_branch() == "invoice-pdf");
    assert(trail.landed_commit_count() == 3);
    let _, has_o_after = trail.open_commit_id();
    assert(!has_o_after);

    // Switch branch to `tax-rates`
    trail.select_branch("tax-rates");
    assert(trail.active_branch() == "tax-rates");
    assert(trail.landed_commit_count() == 2);

    // Verify all typed events emitted in exact order
    let evs = trail.drain_events();
    assert(evs.len == 4);
    let ev0 = match evs[0] { ToggleMerge tm => tm.commit_id == "9be20f11" && !tm.expanded, _ => false };
    let ev1 = match evs[1] { OpenCommitChanged oc => oc.has_commit && oc.commit_id == "e02c6d97", _ => false };
    let ev2 = match evs[2] { BranchChanged bc => bc.branch == "invoice-pdf", _ => false };
    let ev3 = match evs[3] { BranchChanged bc => bc.branch == "tax-rates", _ => false };
    assert(ev0 && ev1 && ev2 && ev3);
    assert(trail.events().len == 0);
}

// 3. Custom caller commits preserved across frames, arbitrary 4+ branches & 3+ merges, release tag, custom author color_hex, singular/plural, max_height
fn test_custom_commits_arbitrary_branches_merges_tags_and_scroll() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }

    let gemini_bot = kui_commit_trail::author_agent("Gemini Bot").with_color_hex(0x0190fe);
    let custom_bot = kui_commit_trail::author_agent("DeployBot").with_color_hex(0x12a150);
    assert(custom_bot.agent && custom_bot.has_color_hex && custom_bot.color_hex == 0x12a150);
    assert(kui_commit_trail::commit_agent_avatar_seed("Gemini Bot", true) == "gemini");
    assert(kui_commit_trail::commit_agent_avatar_seed("DeployBot", true) == "DeployBot");
    assert(kui_commit_trail::commit_agent_avatar_seed("DeepSeek Coder", false) == "deepseek");

    var m1_subs: kui_commit_trail::TrailCommit[..1] = [];
    m1_subs.push(
        kui_commit_trail::commit_new("s1111111", "Sub one in `alpha.k`", gemini_bot)
            .with_kind(kui_commit_trail::CommitKind.Docs)
            .with_time("5m")
            .with_stats(1, 10, 2),
    );
    var m2_subs: kui_commit_trail::TrailCommit[..1] = [];
    m2_subs.push(
        kui_commit_trail::commit_new("s2222222", "Sub two in `beta.k`", custom_bot)
            .with_kind(kui_commit_trail::CommitKind.Refactor)
            .with_time("8m")
            .with_stats(3, 42, 11),
    );
    var m3_subs: kui_commit_trail::TrailCommit[..1] = [];
    m3_subs.push(
        kui_commit_trail::commit_new("s3333333", "Sub three in `gamma.k`", kui_commit_trail::author_person("Ada Lovelace"))
            .with_kind(kui_commit_trail::CommitKind.Perf)
            .with_time("12m")
            .with_stats(2, 30, 4),
    );

    var custom_list: kui_commit_trail::TrailCommit[..4] = [];
    custom_list.push(
        kui_commit_trail::new("rel00001", "Cut release in `Cargo.toml`", custom_bot)
            .with_tag("v3.1")
            .with_kind(kui_commit_trail::CommitKind.Release)
            .with_time("2m")
            .with_full_date("Today, 16:00 UTC")
            .with_stats(1, 5, 1)
            .with_body("Tag production release v3.1."),
    );
    custom_list.push(
        kui_commit_trail::commit_new("mrg00001", "Merge `feat-a` into `dev`", kui_commit_trail::author_person("Linus"))
            .with_time("4m")
            .with_merged_commits(m1_subs),
    );
    custom_list.push(
        kui_commit_trail::commit_new("mrg00002", "Merge `feat-b` into `dev`", kui_commit_trail::author_person("Grace"))
            .with_time("7m")
            .with_merged_commits(m2_subs),
    );
    custom_list.push(
        kui_commit_trail::commit_new("mrg00003", "Merge `feat-c` into `dev`", kui_commit_trail::author_person("Ken"))
            .with_time("11m")
            .with_merged_commits(m3_subs),
    );

    let custom_branches: (const u8[:])[4] = ["dev", "staging", "prod", "release-3.1"];
    let custom_merges: (const u8[:])[2] = ["mrg00001", "mrg00003"];
    var custom_refs: kui_commit_trail::CommitRefEntry[..2] = [];
    custom_refs.push(kui_commit_trail::ref_entry("Cargo.toml", "Workspace root crate manifest"));
    custom_refs.push(kui_commit_trail::ref_entry("feat-c", "1 commit · merged by Ken"));

    var ct = kui_commit_trail::new("custom-trail")
        .with_commits(custom_list)
        .with_branches(custom_branches)
        .with_open_commit("rel00001")
        .with_expanded_merges(custom_merges)
        .with_refs(custom_refs)
        .with_has_more(false)
        .with_max_height(380.0);

    let base = kui_ui::eid_hash("custom-trail");
    assert(ct.branch_count() == 4);
    assert(ct.active_branch() == "dev");
    assert(ct.landed_commit_count() == 7); // 1 + (1+1)*3

    // Render multiple frames — caller's custom commits MUST NEVER be overwritten!
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    assert(ct.commit_count() == 4);
    assert(kui_ui::drawlist_has_text(dl, "Cut release in "));
    assert(kui_ui::drawlist_has_text(dl, "Cargo.toml"));
    assert(kui_ui::drawlist_has_text(dl, "v3.1")); // Release tag pill rendered!
    assert(kui_ui::drawlist_has_text(dl, "DeployBot")); // Real author name in open detail!
    assert(kui_ui::drawlist_has_text(dl, "1 file")); // Proper singular "1 file"!
    assert(!kui_ui::drawlist_has_text(dl, "1 files"));
    assert(kui_ui::drawlist_has_text(dl, "7 commits"));
    assert(kui_ui::drawlist_has_text(dl, "Sub one in "));
    assert(!kui_ui::drawlist_has_text(dl, "Sub two in ")); // mrg00002 starts collapsed
    assert(kui_ui::drawlist_has_text(dl, "Sub three in ")); // mrg00003 starts expanded!

    // Scroll viewport configured with max_height(380)
    let vp_idx = find_node_by_eid(ui, kui_commit_trail::scroll_vp_eid(base));
    assert(vp_idx >= 0);
    assert(ui.nodes[vp_idx].style.overflow_y == kui_ui::Overflow.Scroll);
    assert(abs(ui.nodes[vp_idx].style.max_height - 380.0) < 0.5);

    // Compact max_height(140) genuinely clips overflowing lower commits inside scroll viewport
    var clipped = kui_commit_trail::new("clipped-trail")
        .with_commits(custom_list)
        .with_expanded_merges(custom_merges)
        .with_max_height(140.0);
    trail_frame(clipped, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Cut release in "));
    assert(!kui_ui::drawlist_has_text(dl, "Sub three in "));
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    // Toggle 2nd merge (`mrg00002`) independently — all 3 merges can be open simultaneously!
    click_eid(ui, kui_commit_trail::cmt_row_eid(base, "mrg00002"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ct.is_merge_expanded("mrg00001"));
    assert(ct.is_merge_expanded("mrg00002"));
    assert(ct.is_merge_expanded("mrg00003"));
    assert(kui_ui::drawlist_has_text(dl, "Sub two in "));
    assert(kui_ui::drawlist_has_text(dl, "Refactor"));

    // Select 4th branch ("release-3.1") via floating menu — custom commits remain intact!
    click_eid(ui, kui_commit_trail::branch_btn_eid(base));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ct.is_branch_menu_open());
    click_eid(ui, kui_commit_trail::branch_opt_eid(base, 3));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!ct.is_branch_menu_open());
    assert(ct.active_branch() == "release-3.1");
    assert(ct.commit_count() == 4); // Custom commits NOT wiped!
    assert(kui_ui::drawlist_has_text(dl, "release-3.1"));

    // Verify singular "1 commit" when exactly 1 landed commit exists + single-branch hides switcher button
    let one_branch: (const u8[:])[1] = ["solo-main"];
    var single_c: kui_commit_trail::TrailCommit[..1] = [];
    single_c.push(
        kui_commit_trail::commit_new("solo1234", "Initial commit", kui_commit_trail::author_person("Mara Lind"))
            .with_time("1m"),
    );
    var solo = kui_commit_trail::new("solo-trail")
        .with_commits(single_c)
        .with_branches(one_branch)
        .with_branch("solo-main")
        .with_has_more(false)
        .with_open_commit("solo1234");
    let solo_base = kui_ui::eid_hash("solo-trail");
    trail_frame(solo, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "1 commit"));
    assert(!kui_ui::drawlist_has_text(dl, "1 commits"));
    assert(find_node_by_eid(ui, kui_commit_trail::branch_btn_eid(solo_base)) < 0); // Single branch -> plain text, no switcher!
    // Last commit with has_more=false has NO vertical continuation rail inside its detail drawer
    let solo_det_idx = find_node_by_eid(ui, kui_commit_trail::cmt_det_eid(solo_base, "solo1234"));
    assert(solo_det_idx >= 0);
    var solo_has_rail = false;
    var sch = ui.nodes[solo_det_idx].first_child;
    while sch >= 0 {
        if ui.nodes[sch].style.position == kui_ui::Position.Absolute && abs(ui.nodes[sch].style.inset_left - 16.25) < 0.1 {
            solo_has_rail = true;
        }
        sch = ui.nodes[sch].next_sibling;
    }
    assert(!solo_has_rail);

    // `with_branch("invoice-pdf")` preset initialization without custom commits
    var preset_br = kui_commit_trail::new("preset-br").with_branch("invoice-pdf");
    assert(preset_br.active_branch() == "invoice-pdf");
    assert(preset_br.landed_commit_count() == 3);
}

// 4. Merged sub-commit detail drawer expansion + `sc.kind` pills (`Feature` & `Tests`)
fn test_sub_commit_detail_drawer_and_kind_pills() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }

    var ct = kui_commit_trail::new("sub-det-trail");
    let base = kui_ui::eid_hash("sub-det-trail");
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    // Click merged sub-commit `53f1b8a0` ("Embed fonts in invoice exports") inside open `invoice-pdf` merge!
    click_eid(ui, kui_commit_trail::sub_row_eid(base, "53f1b8a0"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    let oid, has_o = ct.open_commit_id();
    assert(has_o && oid == "53f1b8a0");
    // Full sub-commit detail drawer MUST render (author, co-author, full date, mono hash, copy button, stats)!
    assert(find_node_by_eid(ui, kui_commit_trail::cmt_det_eid(base, "53f1b8a0")) >= 0);
    assert(find_node_by_eid(ui, kui_commit_trail::copy_hash_eid(base, "53f1b8a0")) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Tomás Reyes"));
    assert(kui_ui::drawlist_has_text(dl, "with"));
    assert(kui_ui::drawlist_has_text(dl, "Claude"));
    assert(kui_ui::drawlist_has_text(dl, "Today, 14:17 UTC"));
    assert(drawlist_has_mono_text(dl, "53f1b8a0"));
    assert(kui_ui::drawlist_has_text(dl, "2 files"));
    assert(kui_ui::drawlist_has_text(dl, "+94"));
    assert(kui_ui::drawlist_has_text(dl, "−8"));

    // Unfold `tax-rates` merge (`3b7d91f4`) and verify sub-commit `sc.kind` pills (`Feature` & `Tests`)!
    click_eid(ui, kui_commit_trail::cmt_row_eid(base, "3b7d91f4"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ct.is_merge_expanded("3b7d91f4"));
    assert(kui_ui::drawlist_has_text(dl, "Sync EU VAT rate table"));
    assert(kui_ui::drawlist_has_text(dl, "Add VAT regression tests"));
    assert(kui_ui::drawlist_has_text(dl, "Feature"));
    assert(kui_ui::drawlist_has_text(dl, "Tests"));

    // Click sub-commit `19c4b08e` -> renders detail drawer with singular "1 file", "+64", "−0"!
    click_eid(ui, kui_commit_trail::sub_row_eid(base, "19c4b08e"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_commit_trail::cmt_det_eid(base, "19c4b08e")) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Yuki Sato"));
    assert(kui_ui::drawlist_has_text(dl, "1 file"));
    assert(kui_ui::drawlist_has_text(dl, "+64"));
    assert(kui_ui::drawlist_has_text(dl, "−0"));
}

// 5. Real clipboard write + full-hash copy + 1.8s expiry & `CopiedHash` event
fn test_real_clipboard_copy_and_1_8s_expiry() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 100.0);
    defer kui_ui::set_test_clock(false);

    // Use a full 40-char git SHA to verify display shows 8-char mono short hash while clipboard gets FULL SHA!
    var commits: kui_commit_trail::TrailCommit[..1] = [];
    commits.push(
        kui_commit_trail::commit_new(
            "a41c7e2b99112233445566778899aabbccddeeff",
            "Bump version in `package.json`",
            kui_commit_trail::author_person("Mara Lind"),
        )
            .with_time("26m")
            .with_full_date("Today, 14:34 UTC")
            .with_stats(2, 14, 4),
    );
    var ct = kui_commit_trail::new("copy-trail")
        .with_commits(commits)
        .with_open_commit("a41c7e2b99112233445566778899aabbccddeeff");
    let full_sha: const u8[:] = "a41c7e2b99112233445566778899aabbccddeeff";
    let base = kui_ui::eid_hash("copy-trail");

    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(drawlist_has_mono_text(dl, "a41c7e2b"));
    assert(!kui_ui::drawlist_has_text(dl, "Copied"));
    assert(kui::clipboard_read(ui).len == 0);

    // Click Copy button -> writes FULL hash to clipboard, emits CopiedHash, shows "Copied" + pro_check_draw!
    click_eid(ui, kui_commit_trail::copy_hash_eid(base, full_sha));
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    assert(kui::clipboard_read(ui) == full_sha);
    assert(kui_ui::drawlist_has_text(dl, "Copied"));
    assert(ui.needs_redraw); // RAF active during copy feedback timer!
    let evs = ct.drain_events();
    assert(evs.len == 1);
    let copied_ok = match evs[0] { CopiedHash ch => ch.hash == full_sha, _ => false };
    assert(copied_ok);

    // At +1.0s (< 1.8s): STILL showing "Copied" and keeping RAF active
    kui_ui::advance_test_clock(1.0);
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Copied"));
    assert(ui.needs_redraw);

    // At +0.85s (total 1.85s >= 1.8s): expired cleanly back to Copy icon, 0 idle RAF!
    kui_ui::advance_test_clock(0.85);
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!kui_ui::drawlist_has_text(dl, "Copied"));
    let _, still_copied = ct.copied_hash_active(kui_ui::now_secs());
    assert(!still_copied);
    // One more settled frame confirms zero idle RAF
    kui_ui::advance_test_clock(0.5);
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);

    // Also verify Copy button inside a merged sub-commit detail drawer writes the sub-commit hash!
    var def_ct = kui_commit_trail::new("sub-copy-trail").with_open_commit("d7a90c4e");
    let sub_base = kui_ui::eid_hash("sub-copy-trail");
    trail_frame(def_ct, ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_commit_trail::copy_hash_eid(sub_base, "d7a90c4e"));
    trail_frame(def_ct, ui, dl, 1280.0, 760.0);
    assert(kui::clipboard_read(ui) == "d7a90c4e");
    assert(kui_ui::drawlist_has_text(dl, "Copied"));
}

// 6. Ref chip hover tooltip (mapped `ct.refs` + unmapped fallbacks in EN/ZH) & monospace font
fn test_ref_chip_hover_tooltip_and_mono_font() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }

    var ct = kui_commit_trail::new("tip-trail");
    let base = kui_ui::eid_hash("tip-trail");
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    // Ref chips render in monospace font!
    assert(drawlist_has_mono_text(dl, "queue.ts"));
    assert(drawlist_has_mono_text(dl, "package.json"));
    assert(drawlist_has_mono_text(dl, "invoice-pdf"));
    assert(drawlist_has_mono_text(dl, "routes.ts"));
    assert(find_node_by_eid(ui, kui_commit_trail::ref_tip_eid(base)) < 0);

    // Hover `package.json` chip (token index 1 in "Bump version in `package.json`")
    hover_eid(ui, kui_commit_trail::ref_chip_eid(base, "a41c7e2b", 1, "package.json"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_commit_trail::ref_tip_eid(base)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "Workspace root manifest · v3.1.0"));
    let rname, rdet, ris_file, has_ref = ct.hovered_ref_info();
    assert(has_ref && rname == "package.json" && rdet == "Workspace root manifest · v3.1.0" && ris_file);

    // Hover branch chip `invoice-pdf` (token index 1 in "Merge `invoice-pdf` into `main`")
    hover_eid(ui, kui_commit_trail::ref_chip_eid(base, "9be20f11", 1, "invoice-pdf"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "3 commits · merged by Tomás Reyes"));
    let bname, _, bis_file, has_bref = ct.hovered_ref_info();
    assert(has_bref && bname == "invoice-pdf" && !bis_file);

    // Hover nested sub-commit chip `routes.ts` inside expanded `invoice-pdf` merge!
    hover_eid(ui, kui_commit_trail::ref_chip_eid(base, "8c4e12d9", 1, "routes.ts"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "src/api/invoices/routes.ts"));

    // Move mouse away -> dark header tooltip disappears
    move_mouse_away(ui);
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_commit_trail::ref_tip_eid(base)) < 0);

    // Unmapped ref chips fall back to "Source file" / "Git branch" (and ZH "源码文件" / "Git 分支")
    var unmapped_c: kui_commit_trail::TrailCommit[..1] = [];
    unmapped_c.push(
        kui_commit_trail::commit_new("u1", "Update `unknown.rs` on `hotfix`", kui_commit_trail::author_person("Kai"))
            .with_time("1m"),
    );
    var uct = kui_commit_trail::new("unmapped-tip").with_commits(unmapped_c);
    let ubase = kui_ui::eid_hash("unmapped-tip");
    trail_frame(uct, ui, dl, 1280.0, 760.0);

    hover_eid(ui, kui_commit_trail::ref_chip_eid(ubase, "u1", 1, "unknown.rs"));
    trail_frame(uct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Source file"));

    hover_eid(ui, kui_commit_trail::ref_chip_eid(ubase, "u1", 3, "hotfix"));
    trail_frame(uct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "Git branch"));

    ui.chinese = true;
    defer { ui.chinese = false; }
    hover_eid(ui, kui_commit_trail::ref_chip_eid(ubase, "u1", 1, "unknown.rs"));
    trail_frame(uct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "源码文件"));
}

// 7. Exact geometry, card shadow, borderless header, no branch icon, row 0.42 dimming,
//    non-clickable pending row, S-curve wire, upward spark, & 12-step has_more fade
fn test_geometry_dimming_pending_wire_spark_and_fade() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 50.0);
    defer kui_ui::set_test_clock(false);

    var ct = kui_commit_trail::new("geom-trail");
    let base = kui_ui::eid_hash("geom-trail");
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    // Card max_w(440) + card shadow
    let card_idx = find_node_by_eid(ui, kui_commit_trail::card_eid(base));
    assert(card_idx >= 0);
    assert(ui.nodes[card_idx].style.has_shadow);
    let card_b = ui.bounds_of(kui_commit_trail::card_eid(base));
    assert(card_b.size.width > 350.0 && card_b.size.width <= 440.5);

    // Header h(36), NO border_b_1, NO branch icon on switcher button (only 1 SVG: ChevronDown!)
    let hdr_idx = find_node_by_eid(ui, kui_commit_trail::header_eid(base));
    assert(hdr_idx >= 0);
    assert(ui.nodes[hdr_idx].style.border_widths.bottom == 0.0);
    let hdr_b = ui.bounds_of(kui_commit_trail::header_eid(base));
    assert(abs(hdr_b.size.height - 36.0) < 0.5);

    let br_btn_idx = find_node_by_eid(ui, kui_commit_trail::branch_btn_eid(base));
    assert(br_btn_idx >= 0);
    assert(count_svg_descendants(ui, br_btn_idx) == 1); // Only chevron, NO branch icon!

    // Pending row: Role.ListItem, NO tab_index(0), NO cursor_pointer, clicking does nothing!
    let pend_idx = find_node_by_eid(ui, kui_commit_trail::cmt_row_eid(base, "f9c81a20"));
    assert(pend_idx >= 0);
    assert(ui.nodes[pend_idx].style.role == kgpui::Role.ListItem);
    assert(ui.nodes[pend_idx].style.tab_index < 0);
    assert(ui.nodes[pend_idx].style.cursor != kgpui::CursorStyle.PointingHand);
    assert(drawlist_concat_has(dl, "Committing"));
    assert(!kui_ui::drawlist_has_text(dl, "Committing")); // Per-glyph shimmer active!

    click_eid(ui, kui_commit_trail::cmt_row_eid(base, "f9c81a20"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    let _, pend_opened = ct.open_commit_id();
    assert(!pend_opened); // Pending row is NOT clickable!

    // Open `a41c7e2b` -> other non-pending top-level & sub-commit rows dim to opacity(0.42)!
    // Pending row `f9c81a20` and opened row `a41c7e2b` stay at opacity(1.0)!
    click_eid(ui, kui_commit_trail::cmt_row_eid(base, "a41c7e2b"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    let open_row_idx = find_node_by_eid(ui, kui_commit_trail::cmt_row_eid(base, "a41c7e2b"));
    let pend_row_idx = find_node_by_eid(ui, kui_commit_trail::cmt_row_eid(base, "f9c81a20"));
    let other_row_idx = find_node_by_eid(ui, kui_commit_trail::cmt_row_eid(base, "e02c6d97"));
    let sub_row_idx = find_node_by_eid(ui, kui_commit_trail::sub_row_eid(base, "d7a90c4e"));
    assert(open_row_idx >= 0 && pend_row_idx >= 0 && other_row_idx >= 0 && sub_row_idx >= 0);
    let open_body_idx = ui.nodes[open_row_idx].last_child;
    let pend_body_idx = ui.nodes[pend_row_idx].last_child;
    let other_body_idx = ui.nodes[other_row_idx].last_child;
    let sub_body_idx = ui.nodes[sub_row_idx].last_child;
    assert(open_body_idx >= 0 && abs(ui.nodes[open_body_idx].style.opacity - 1.0) < 0.01);
    assert(pend_body_idx >= 0 && abs(ui.nodes[pend_body_idx].style.opacity - 1.0) < 0.01);
    assert(other_body_idx >= 0 && abs(ui.nodes[other_body_idx].style.opacity - 0.42) < 0.01);
    assert(sub_body_idx >= 0 && abs(ui.nodes[sub_body_idx].style.opacity - 0.42) < 0.01);

    // Continuous vertical rail inside expanded detail drawer (`has_rail_below = true` on `a41c7e2b`)
    let open_det_idx = find_node_by_eid(ui, kui_commit_trail::cmt_det_eid(base, "a41c7e2b"));
    assert(open_det_idx >= 0);
    var det_has_rail = false;
    var dch = ui.nodes[open_det_idx].first_child;
    while dch >= 0 {
        if ui.nodes[dch].style.position == kui_ui::Position.Absolute
            && abs(ui.nodes[dch].style.inset_left - 16.25) < 0.1
        {
            det_has_rail = true;
        }
        dch = ui.nodes[dch].next_sibling;
    }
    assert(det_has_rail);

    // Clicking a ref chip inside an interactive row bubbles to activate that row,
    // while clicking a ref chip inside a pending row does NOT open it!
    click_eid(ui, kui_commit_trail::ref_chip_eid(base, "e02c6d97", 1, "proration.ts"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    let chip_oid, chip_has_o = ct.open_commit_id();
    assert(chip_has_o && chip_oid == "e02c6d97");

    click_eid(ui, kui_commit_trail::ref_chip_eid(base, "f9c81a20", 1, "queue.ts"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    let chip_oid2, chip_has_o2 = ct.open_commit_id();
    assert(chip_has_o2 && chip_oid2 == "e02c6d97"); // Pending row ref chip never opens pending row!

    // Tactile press shifts interactive row down by `top(0.5)` while pointer is held down
    let press_b = ui.bounds_of(kui_commit_trail::cmt_row_eid(base, "a41c7e2b"));
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: press_b.origin.x + 12.0, y: press_b.origin.y + 12.0, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: press_b.origin.x + 12.0, y: press_b.origin.y + 12.0, button: 1, clicks: 1, .. }, "");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    let pressed_idx = find_node_by_eid(ui, kui_commit_trail::cmt_row_eid(base, "a41c7e2b"));
    assert(pressed_idx >= 0 && abs(ui.nodes[pressed_idx].style.inset_top - 0.5) < 0.01);
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: press_b.origin.x + 12.0, y: press_b.origin.y + 12.0, button: 1, clicks: 1, .. }, "");
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    // Exact S-curve wire geometry (`sample_merge_wire`: 43 points, (17,-8) -> (29,6) -> (29,h-6) -> (17,h+8))
    let wire = kui_commit_trail::sample_merge_wire(17.0, 29.0, 86.0);
    assert(wire.len == 43);
    assert(abs(wire[0].x - 17.0) < 0.01 && abs(wire[0].y - (-8.0)) < 0.01);
    assert(abs(wire[14].x - 29.0) < 0.01 && abs(wire[14].y - 6.0) < 0.01);
    assert(abs(wire[28].x - 29.0) < 0.01 && abs(wire[28].y - 80.0) < 0.01);
    assert(abs(wire[42].x - 17.0) < 0.01 && abs(wire[42].y - 94.0) < 0.01);

    // Pending upward spark + arrival ring adds vector vertices during active cycle vs reduced motion
    var spark_ct = kui_commit_trail::new("spark-trail");
    kui_ui::set_test_clock(true, 100.0);
    trail_frame(spark_ct, ui, dl, 1280.0, 760.0);
    kui_ui::advance_test_clock(1.44); // loop_phase = 0.60 -> active upward spark + arrival bloom!
    trail_frame(spark_ct, ui, dl, 1280.0, 760.0);
    let active_verts = dl.vertices.len;

    ui.reduced_motion = true;
    trail_frame(spark_ct, ui, dl, 1280.0, 760.0);
    let reduced_verts = dl.vertices.len;
    assert(active_verts > reduced_verts);

    // 12-step quadratic `has_more` fade canvas adds vector vertices when `has_more=true` vs `false`
    var fade_on = kui_commit_trail::new("fade-on").with_has_more(true);
    var fade_off = kui_commit_trail::new("fade-off").with_has_more(false);
    trail_frame(fade_on, ui, dl, 1280.0, 760.0);
    let verts_with_fade = dl.vertices.len;
    trail_frame(fade_off, ui, dl, 1280.0, 760.0);
    let verts_no_fade = dl.vertices.len;
    assert(verts_with_fade > verts_no_fade);
    ui.reduced_motion = false;
}

// 8. Floating branch switcher popover (`Role.Menu`, `min_w(184)`, overlay, zero list shift, click-outside & Escape)
fn test_floating_branch_popover_and_dismiss() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }

    var ct = kui_commit_trail::new("menu-trail");
    let base = kui_ui::eid_hash("menu-trail");
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    // Record commit list Y origin BEFORE opening branch switcher
    let list_y_before = ui.bounds_of(kui_commit_trail::cmt_list_eid(base)).origin.y;
    assert(find_node_by_eid(ui, kui_commit_trail::branch_popup_eid(base)) < 0);

    // Open branch switcher -> floating popover appears WITHOUT pushing commit list down!
    click_eid(ui, kui_commit_trail::branch_btn_eid(base));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ct.is_branch_menu_open());

    let list_y_open = ui.bounds_of(kui_commit_trail::cmt_list_eid(base)).origin.y;
    assert(abs(list_y_open - list_y_before) < 0.5); // Floating overlay, NOT inline bar!

    let pop_idx = find_node_by_eid(ui, kui_commit_trail::branch_popup_eid(base));
    assert(pop_idx >= 0);
    assert(ui.nodes[pop_idx].style.role == kgpui::Role.Menu);
    assert(ui.nodes[pop_idx].style.has_shadow);
    let pop_b = ui.bounds_of(kui_commit_trail::branch_popup_eid(base));
    assert(pop_b.size.width >= 183.5);

    // Click outside popup -> dismisses cleanly without activating underlying commit rows!
    click_at(ui, 10.0, 10.0);
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!ct.is_branch_menu_open());
    assert(find_node_by_eid(ui, kui_commit_trail::branch_popup_eid(base)) < 0);
    let _, opened_after_outside = ct.open_commit_id();
    assert(!opened_after_outside);

    // Reopen and dismiss via Escape -> closes cleanly & restores focus to branch button!
    click_eid(ui, kui_commit_trail::branch_btn_eid(base));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ct.is_branch_menu_open());

    press_key(ui, "Escape");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!ct.is_branch_menu_open());
    assert(ui.is_focused(kui_commit_trail::branch_btn_eid(base)));
}

// 9. Keyboard navigation (`Return`, `Space`, `Escape`, `Up`, `Down`) & ARIA roles
fn test_keyboard_navigation_and_aria() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui::theme_global_mut().reduced_motion = true;
    kui::sync_theme_to_ui(ui);
    defer {
        kui::theme_global_mut().reduced_motion = false;
        kui::sync_theme_to_ui(ui);
    }

    var ct = kui_commit_trail::new("kbd-trail");
    let base = kui_ui::eid_hash("kbd-trail");
    trail_frame(ct, ui, dl, 1280.0, 760.0);

    // Verify ARIA roles
    let list_idx = find_node_by_eid(ui, kui_commit_trail::cmt_list_eid(base));
    let land_idx = find_node_by_eid(ui, kui_commit_trail::cmt_row_eid(base, "a41c7e2b"));
    let sub_idx = find_node_by_eid(ui, kui_commit_trail::sub_row_eid(base, "d7a90c4e"));
    assert(list_idx >= 0 && ui.nodes[list_idx].style.role == kgpui::Role.List);
    assert(land_idx >= 0 && ui.nodes[land_idx].style.role == kgpui::Role.Button && ui.nodes[land_idx].style.tab_index == 0);
    assert(sub_idx >= 0 && ui.nodes[sub_idx].style.role == kgpui::Role.Button && ui.nodes[sub_idx].style.tab_index == 0);

    // Down arrow skips pending row and focuses first interactive commit (`a41c7e2b`)
    press_key(ui, "Down");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_commit_trail::cmt_row_eid(base, "a41c7e2b")));

    // Return opens detail on `a41c7e2b`
    press_key(ui, "Return");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    let oid1, has1 = ct.open_commit_id();
    assert(has1 && oid1 == "a41c7e2b");

    // Escape closes detail on `a41c7e2b`
    press_key(ui, "Escape");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    let _, has_after_esc = ct.open_commit_id();
    assert(!has_after_esc);

    // Down moves to merge commit `9be20f11`; Space collapses it; Space re-expands it
    press_key(ui, "Down");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_commit_trail::cmt_row_eid(base, "9be20f11")));

    press_key(ui, "Space");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!ct.is_merge_expanded("9be20f11"));

    press_key(ui, "Space");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ct.is_merge_expanded("9be20f11"));

    // Down enters unfolded sub-commits (`d7a90c4e`), Up returns to `9be20f11`
    press_key(ui, "Down");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_commit_trail::sub_row_eid(base, "d7a90c4e")));

    press_key(ui, "Up");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_commit_trail::cmt_row_eid(base, "9be20f11")));

    // Keyboard branch menu navigation: focus branch btn -> Return opens -> Down -> Return selects `invoice-pdf`
    ui.set_focus(kui_commit_trail::branch_btn_eid(base), true);
    press_key(ui, "Return");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ct.is_branch_menu_open());

    press_key(ui, "Down");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ui.is_focused(kui_commit_trail::branch_opt_eid(base, 1)));

    press_key(ui, "Return");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!ct.is_branch_menu_open());
    assert(ct.active_branch() == "invoice-pdf");
    assert(ct.landed_commit_count() == 3);
}

// 10. Motion/RAF, reduced_motion, loading, empty, Dark mode, EN/ZH, Desktop 1280x760 & Mobile 390x760, legacy render & demo isolation
fn test_motion_loading_empty_i18n_responsive_and_demo() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 300.0);
    defer kui_ui::set_test_clock(false);

    // Pending commit triggers RAF when motion enabled, suppressed under reduced_motion
    var ct = kui_commit_trail::new("motion-trail");
    let base = kui_ui::eid_hash("motion-trail");
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    ui.reduced_motion = true;
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(!ui.needs_redraw);
    assert(kui_ui::drawlist_has_text(dl, "Committing")); // Static text under reduced motion!

    // Loading state: 4 skeleton rows, RAF when motion enabled, suppressed when reduced
    var ld = kui_commit_trail::new("load-trail").with_loading(true);
    let lbase = kui_ui::eid_hash("load-trail");
    trail_frame(ld, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_commit_trail::loading_eid(lbase)) >= 0);
    assert(!ui.needs_redraw);

    ui.reduced_motion = false;
    trail_frame(ld, ui, dl, 1280.0, 760.0);
    assert(ui.needs_redraw);

    // Empty state (EN)
    var em = kui_commit_trail::new("empty-trail").with_empty(true);
    let ebase = kui_ui::eid_hash("empty-trail");
    trail_frame(em, ui, dl, 1280.0, 760.0);
    assert(find_node_by_eid(ui, kui_commit_trail::empty_eid(ebase)) >= 0);
    assert(kui_ui::drawlist_has_text(dl, "No commits yet"));
    assert(kui_ui::drawlist_has_text(dl, "0 commits"));

    // Dark mode + Chinese via UiLanguage.Chinese
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    kui::sync_theme_to_ui(ui);
    kui::set_ui_language(kui::UiLanguage.Chinese);
    defer {
        kui::set_ui_language(kui::UiLanguage.English);
        kui::reset_theme();
    }

    trail_frame(em, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "暂无提交记录"));
    assert(kui_ui::drawlist_has_text(dl, "0 次提交"));

    ui.reduced_motion = true;
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "9 次提交"));
    assert(kui_ui::drawlist_has_text(dl, "正在提交"));
    assert(kui_ui::drawlist_has_text(dl, "发布"));
    assert(kui_ui::drawlist_has_text(dl, "修复"));
    assert(kui_ui::drawlist_has_text(dl, "在 "));
    assert(kui_ui::drawlist_has_text(dl, "将账单明细渲染为 PDF 表格"));

    // Direct `ui.chinese = true` with `UiLanguage.English` also renders Chinese detail strings ("协同", "个文件", "已复制")
    kui::set_ui_language(kui::UiLanguage.English);
    ui.chinese = true;
    defer { ui.chinese = false; }
    ct.activate_commit("e02c6d97", false);
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "协同"));
    assert(kui_ui::drawlist_has_text(dl, "2 个文件"));
    click_eid(ui, kui_commit_trail::copy_hash_eid(base, "e02c6d97"));
    trail_frame(ct, ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "已复制"));

    // Responsive Mobile 390x760 & Desktop 1280x760 layout bounds
    ui.chinese = false;
    var mob = kui_commit_trail::new("mobile-trail").with_open_commit("e02c6d97");
    let mbase = kui_ui::eid_hash("mobile-trail");
    trail_frame(mob, ui, dl, 390.0, 760.0);
    let mob_card = ui.bounds_of(kui_commit_trail::card_eid(mbase));
    assert(mob_card.size.width > 0.0 && mob_card.size.width <= 390.5);
    assert(mob_card.origin.x >= -0.5 && mob_card.origin.x + mob_card.size.width <= 390.5);
    let mob_cp = ui.bounds_of(kui_commit_trail::copy_hash_eid(mbase, "e02c6d97"));
    assert(mob_cp.size.width > 0.0 && mob_cp.origin.x + mob_cp.size.width <= 390.5);

    trail_frame(mob, ui, dl, 1280.0, 760.0);
    let desk_card = ui.bounds_of(kui_commit_trail::card_eid(mbase));
    assert(abs(desk_card.size.width - 440.0) < 1.0);

    // Legacy `render(ui, ct)` overload compatibility
    ui.begin_frame(1280.0, 760.0);
    let leg_el = kui_commit_trail::render(ui, mob);
    let leg_root = kui_ui::div(ui).size_full().child(leg_el);
    kui_ui::finish_frame(ui, dl, leg_root.idx);
    ui.clear_events();
    assert(kui_ui::drawlist_has_text(dl, "9 commits"));

    // Preview `demo(ui)` slot isolation: switching branch in slot 0 does NOT leak to slot 1!
    ui.preview_slot = 0;
    demo_frame(ui, dl, 1280.0, 760.0);
    let s0_base = kui_ui::eid_hash("commit-trail");
    click_eid(ui, kui_commit_trail::branch_btn_eid(s0_base));
    demo_frame(ui, dl, 1280.0, 760.0);
    click_eid(ui, kui_commit_trail::branch_opt_eid(s0_base, 1));
    demo_frame(ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "3 commits"));

    ui.preview_slot = 1;
    demo_frame(ui, dl, 1280.0, 760.0);
    assert(kui_ui::drawlist_has_text(dl, "9 commits"));
    assert(kui_ui::drawlist_has_text(dl, "main"));
}

fn main() {
    test_backtick_parser_distinguishes_files_and_branches();
    test_commit_trail_counts_landed_commits_folds_merges_and_switches_branches();
    test_custom_commits_arbitrary_branches_merges_tags_and_scroll();
    test_sub_commit_detail_drawer_and_kind_pills();
    test_real_clipboard_copy_and_1_8s_expiry();
    test_ref_chip_hover_tooltip_and_mono_font();
    test_geometry_dimming_pending_wire_spark_and_fade();
    test_floating_branch_popover_and_dismiss();
    test_keyboard_navigation_and_aria();
    test_motion_loading_empty_i18n_responsive_and_demo();
    print("commit_trail_test: PASS\n");
}
