// Comprehensive 1:1 parity tests for Batch 10A (12 Pickers, Upload & AI Chat/Collab components):
//   1. time_picker
//   2. date_range_picker
//   3. phone_input
//   4. rich_text_editor
//   5. file_dropzone
//   6. avatar_upload
//   7. chat_thread
//   8. starter_prompts
//   9. ai_translate
//  10. source_cards
//  11. generation_stats
//  12. comment_thread
//
// Tests layout (desktop + mobile 320px/390px + Dark ZH), reduced motion (`ui.reduced_motion`),
// and real keyboard/mouse/clipboard/state interactions for ALL 12 components.

import std;
import math;
import kgpui;
import kgpui.browser;
import kui;
import kui.components.time_picker;
import kui.components.date_range_picker;
import kui.components.phone_input;
import kui.components.rich_text_editor;
import kui.components.file_dropzone;
import kui.components.avatar_upload;
import kui.components.chat_thread;
import kui.components.starter_prompts;
import kui.components.ai_translate;
import kui.components.source_cards;
import kui.components.generation_stats;
import kui.components.comment_thread;

fn click_at(ui: kui_ui::Ui&, x: f32, y: f32) {
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: x, y: y, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseDown, x: x, y: y, button: 1, clicks: 1, .. }, "");
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseUp, x: x, y: y, button: 1, clicks: 1, .. }, "");
}

fn click_eid(ui: kui_ui::Ui&, eid: u64) {
    let b = ui.bounds_of(eid);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    click_at(ui, b.origin.x + b.size.width * 0.5, b.origin.y + b.size.height * 0.5);
}

fn hover_eid(ui: kui_ui::Ui&, eid: u64) {
    let b = ui.bounds_of(eid);
    assert(b.size.width > 0.0 && b.size.height > 0.0);
    ui.push_event_key(kui_ui::UiEvent {
        kind: kui_ui::UiEventKind.MouseMove,
        x: b.origin.x + b.size.width * 0.5,
        y: b.origin.y + b.size.height * 0.5,
        ..
    }, "");
}

fn press_mod(ui: kui_ui::Ui&, key: const u8[:], meta: bool, shift: bool) {
    ui.push_event_key(kui_ui::UiEvent {
        kind: kui_ui::UiEventKind.KeyDown,
        meta: meta,
        shift: shift,
        ..
    }, key);
}

fn find_node_by_eid(ui: const kui_ui::Ui&, eid: u64) -> i32 {
    var i: i64 = 0;
    while i < ui.nodes.len {
        if ui.nodes[i].eid == eid { return i as i32; }
        i += 1;
    }
    -1
}

fn substr_present(hay: const u8[:], needle: const u8[:]) -> bool {
    if needle.len == 0 { return true; }
    if needle.len > hay.len { return false; }
    var i: i64 = 0;
    while i + needle.len <= hay.len {
        var ok = true;
        var j: i64 = 0;
        while j < needle.len {
            if hay[i + j] != needle[j] {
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

fn assert_no_horizontal_overflow(ui: const kui_ui::Ui&, vw: f32, tag: i64 = -1) {
    var i: i64 = 0;
    while i < ui.nodes.len {
        let n = ui.nodes[i];
        if !n.style.overlay_layer && n.layout_bounds.size.width > 0.0 {
            let right = n.layout_bounds.origin.x + n.layout_bounds.size.width;
            if right > vw + 2.0 {
                print("OVERFLOW tag=", tag, " node=", i, " parent=", n.parent, " eid=", n.eid, " x=", n.layout_bounds.origin.x, " w=", n.layout_bounds.size.width, " right=", right, " vw=", vw, "\n");
            }
            assert(right <= vw + 2.0);
        }
        i += 1;
    }
}

// ===========================================================================
// 1. TimePicker
// ===========================================================================

fn test_time_picker_parity() {
    let _, bad_ok = kui_time_picker::wall_time_try_new(24, 0);
    assert(!bad_ok);
    let t0, good_ok = kui_time_picker::wall_time_try_new(9, 30);
    assert(good_ok && t0.hour() == 9 && t0.minute() == 30);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    var tp = kui_time_picker::new("tp-test", "Standup", t0)
        .with_step(15)
        .with_24h(true)
        .with_description("Daily team sync.");
    var last_changed = false;

    fn render_tp(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ch = tp.render(u);
        last_changed = ch;
        kui_ui::div(u).size_full().flex_col().items_center().pt(24.0).child(el)
    }

    let trig = kui_time_picker::trigger_id("tp-test");
    let menu = kui_time_picker::menu_id("tp-test");

    // Initial closed render
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(!tp.open && tp.value().minutes == 9 * 60 + 30);

    // Focus trigger + Space opens menu without committing; check exact menu/row/dot geometry
    ui.set_focus(trig, true);
    kui_ui::press_key(ui, "Space");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(tp.open && !last_changed);
    let mb = ui.bounds_of(menu);
    let rb = ui.bounds_of(kui_time_picker::slot_id("tp-test", 0));
    let db = ui.bounds_of(kui_time_picker::dot_id("tp-test"));
    assert(abs(mb.size.height - 250.0) < 1.5);
    assert(abs(rb.size.height - 36.0) < 1.5);
    assert(abs((mb.size.width - rb.size.width) - 12.0) < 2.0);
    assert(abs(db.size.width - 6.0) < 1.0);

    // End -> 23:45, Down -> wraps to 00:00, Return commits 00:00
    kui_ui::press_key(ui, "End");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(!tp.open && last_changed && tp.value().minutes == 0);

    // Space -> Home -> Up wraps to 23:45 -> Return commits 23:45
    kui_ui::press_key(ui, "Space");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(tp.open);
    kui_ui::press_key(ui, "Home");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    kui_ui::press_key(ui, "Up");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(!tp.open && tp.value().hour() == 23 && tp.value().minute() == 45);

    // Space -> Down -> Escape preserves 23:45 & returns focus to trigger
    kui_ui::press_key(ui, "Space");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(tp.open);
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(!tp.open && tp.value().hour() == 23 && tp.value().minute() == 45);
    assert(ui.is_focused(trig));

    // Outside click closes menu
    click_eid(ui, trig);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(tp.open);
    click_at(ui, 4.0, 4.0);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_tp);
    assert(!tp.open);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 2. DateRangePicker (delegating to primitives/form_dates.k)
// ===========================================================================

fn test_date_range_picker_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    let today = kui::CivilDate { year: 2026, month: 4, day: 15 };
    let init_span = kui::DateSpan {
        start: kui::CivilDate { year: 2026, month: 4, day: 10 },
        end: kui::CivilDate { year: 2026, month: 4, day: 15 },
    };
    var drp = kui_date_range_picker::new("drp-test", "Reporting period", today)
        .with_value(init_span)
        .with_bounds(true, kui::CivilDate { year: 2026, month: 1, day: 1 }, true, kui::CivilDate { year: 2026, month: 12, day: 31 })
        .with_description("Select a date range.");
    var last_ch = false;

    fn render_drp(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ch = drp.render(u);
        last_ch = ch;
        kui_ui::div(u).size_full().flex_col().items_center().pt(24.0).child(el)
    }

    let trig = kui_date_range_picker::trigger_id("drp-test");
    let cancel_id = kui_date_range_picker::cancel_id("drp-test");
    let apply_id = kui_date_range_picker::apply_id("drp-test");
    let preset0 = kui_date_range_picker::preset_id("drp-test", 0);

    // Desktop 960x600: trigger bounds stay stationary before & after open
    kui_ui::step_frame(ui, dl, 960.0, 600.0, render_drp);
    let tb0 = ui.bounds_of(trig);
    assert(!drp.is_open());

    click_eid(ui, trig);
    kui_ui::step_frame(ui, dl, 960.0, 600.0, render_drp);
    assert(drp.is_open());
    let tb1 = ui.bounds_of(trig);
    assert(abs(tb0.origin.x - tb1.origin.x) < 1.0 && abs(tb0.origin.y - tb1.origin.y) < 1.0);

    // Clicking preset updates draft only; Cancel preserves original span
    click_eid(ui, preset0);
    kui_ui::step_frame(ui, dl, 960.0, 600.0, render_drp);
    assert(drp.is_open() && !last_ch);
    click_eid(ui, cancel_id);
    kui_ui::step_frame(ui, dl, 960.0, 600.0, render_drp);
    assert(!drp.is_open());
    let v_after_cancel, ok_c = drp.value();
    assert(ok_c && v_after_cancel.start.day == 10 && v_after_cancel.end.day == 15);

    // Open again, pick preset ("Today" = Apr 15..15), Apply commits
    click_eid(ui, trig);
    kui_ui::step_frame(ui, dl, 960.0, 600.0, render_drp);
    click_eid(ui, preset0);
    kui_ui::step_frame(ui, dl, 960.0, 600.0, render_drp);
    click_eid(ui, apply_id);
    kui_ui::step_frame(ui, dl, 960.0, 600.0, render_drp);
    assert(!drp.is_open() && last_ch);
    let v_after_apply, ok_a = drp.value();
    assert(ok_a && v_after_apply.start.day == 15 && v_after_apply.end.day == 15);

    // Compact mobile 320px Dark ZH: zero overflow
    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.chinese = true;
    kui_ui::step_frame(ui, dl, 320.0, 568.0, render_drp);
    assert_no_horizontal_overflow(ui, 320.0);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 3. PhoneInput
// ===========================================================================

fn test_phone_input_parity() {
    // Unknown ISO defaults to 0 ("AR")
    assert(kui_phone_input::find_country_by_iso("ZZ") == 0);
    assert(kui_phone_input::country_at(0).iso == "AR");

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    var pi = kui_phone_input::new("ph-test", "Phone number", "US");
    var last_val = kui_phone_input::PhoneValue { country: "US", .. };

    fn render_pi(u: kui_ui::Ui&) -> kui_ui::El {
        let el, pv = pi.render(u);
        last_val = pv;
        kui_ui::div(u).size_full().flex_col().items_center().pt(24.0).child(el)
    }

    let trig = kui_phone_input::trigger_id("ph-test");

    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(!pi.open);

    // Type "+1" -> must NOT hijack / auto-open country picker
    ui.set_focus(pi.edit.id, true);
    kui_ui::type_text(ui, "+1");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(!pi.open);
    // Leading whitespace + '+' matching dial code does not double-prefix +1
    kui::set_text(pi.edit, "  +1 415 555 0139");
    let pv_plus = pi.phone_value();
    assert(pv_plus.national == "4155550139" && pv_plus.international == "+14155550139" && pv_plus.possible);

    // Typing 10 US digits does NOT reformat mid-entry; only formats on blur!
    kui::set_text(pi.edit, "");
    ui.set_focus(pi.edit.id, true);
    kui_ui::type_text(ui, "4155550139");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(kui::text_value(pi.edit) == "4155550139");

    // Blur formats to "(415) 555-0139"
    ui.set_focus(0, false);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(kui::text_value(pi.edit) == "(415) 555-0139");

    // Open country picker, search "+86", Return selects CN
    click_eid(ui, trig);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(pi.open);
    let lb = ui.bounds_of(kui_phone_input::list_id("ph-test"));
    assert(abs(lb.size.height - 280.0) < 2.0);

    // Empty query does NOT commit on Return (stays open)
    kui_ui::type_text(ui, "zzzzzz");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(pi.open);

    // Search "+86" -> Return chooses CN
    kui::set_text(pi.query, "+86");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(!pi.open && kui_phone_input::country_at(pi.country).iso == "CN");

    // Escape closes picker
    click_eid(ui, trig);
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(pi.open);
    kui_ui::press_key(ui, "Escape");
    kui_ui::step_frame(ui, dl, 720.0, 480.0, render_pi);
    assert(!pi.open);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 4. RichTextEditor
// ===========================================================================

fn test_rich_text_editor_parity() {
    // URL safety checks (including rejecting 0x7f DEL and javascript:)
    let _, bad_js = kui_rich_text_editor::safe_url("javascript:alert(1)");
    assert(!bad_js);
    var del_url: u8[..32] = [];
    del_url.append("https://a.com/");
    del_url.push(0x7f);
    let _, bad_del = kui_rich_text_editor::safe_url(del_url);
    assert(!bad_del);
    let clean_u, ok_u = kui_rich_text_editor::safe_url("https://example.com/a");
    assert(ok_u && clean_u == "https://example.com/a");

    // Compact HTML & inside-out nesting & HTML escaping
    let doc1 = kui_rich_text_editor::from_markdown("# Hi <world>\n\nVisit **[`ok`](https://a.test)**");
    assert(!substr_present(doc1.html, "\n"));
    assert(substr_present(doc1.html, "<h1>Hi &lt;world&gt;</h1>"));
    assert(substr_present(doc1.html, "<strong>") && substr_present(doc1.html, "<code>ok</code>"));

    // Unicode-safe block_splice: "👋 **你好**!" -> "👋 **你们好**!"
    var blocks = kui_rich_text_editor::parse_doc("👋 **你好**!");
    assert(blocks.len == 1);
    kui_rich_text_editor::block_splice(blocks[0], "👋 你们好!", false, kui_rich_text_editor::Inline {});
    let udoc = kui_rich_text_editor::document_from_blocks(blocks);
    assert(udoc.markdown == "👋 **你们好**!");

    // Interactive shortcuts, Undo/Redo, Slash menu filter & strip, Enter split, Backspace join
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    var ed = kui_rich_text_editor::new("rte-test", "Release note", "Hello world");

    fn render_rte(u: kui_ui::Ui&) -> kui_ui::El {
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(ed.render(u))
    }

    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(ed.document().word_count == 2);

    // Focus block 0, Cmd+A + Cmd+B makes it bold
    ui.set_focus(ed.line_ed.id, true);
    press_mod(ui, "a", true, false);
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    press_mod(ui, "b", true, false);
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(substr_present(ed.document().markdown, "**Hello world**"));

    // Cmd+Z undoes bold, Cmd+Shift+Z redoes bold
    press_mod(ui, "z", true, false);
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(ed.document().markdown == "Hello world");
    press_mod(ui, "z", true, true);
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(substr_present(ed.document().markdown, "**Hello world**"));

    // Enter splits into 2 blocks, Backspace at start of block 1 joins back
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(ed.blocks.len == 2);
    kui_ui::press_key(ui, "Backspace");
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(ed.blocks.len == 1);

    // Slash menu filtering: type "/quote" + Return converts block to Quote and strips "/quote"
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    kui_ui::type_text(ui, "/quote");
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(ed.slash_open);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 560.0, render_rte);
    assert(!ed.slash_open && ed.blocks[ed.active].kind == kui_rich_text_editor::Kind.Quote);
    assert(ed.blocks[ed.active].text.len == 0);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 5. FileDropzone
// ===========================================================================

fn test_file_dropzone_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    let exts: (const u8[:])[2] = ["pdf", "png"];
    var fd = kui_file_dropzone::new("fd-test", "Attachments", 1000, 4)
        .with_description("PDF or PNG up to 1 KB.")
        .with_extensions(exts);
    var last_ev = kui_file_dropzone::FileEvent {};

    // Batch enqueue: oversized + bad extension rejected, valid file accepted!
    let batch: kui::PickedFile[3] = [
        kui::PickedFile { name: "huge.pdf", mime: "application/pdf", bytes: 5000 },
        kui::PickedFile { name: "bad.exe", mime: "application/octet-stream", bytes: 200 },
        kui::PickedFile { name: "good.png", mime: "image/png", bytes: 400 },
    ];
    let added = fd.enqueue(batch);
    assert(added == 1);
    assert(fd.rows().len == 1 && fd.rows()[0].file.name == "good.png");
    assert(fd.error_code != 0);

    let t1 = fd.rows()[0].ticket;
    // Report progress & failure
    fd.report(t1, kui_file_dropzone::UploadState.Uploading, 0.5, "", true);
    assert(fd.rows()[0].state == kui_file_dropzone::UploadState.Uploading);
    fd.report(t1, kui_file_dropzone::UploadState.Failed, 0.5, "Timeout", true);
    assert(fd.rows()[0].state == kui_file_dropzone::UploadState.Failed);

    // Post-completion update on t1 must be ignored!
    fd.report(t1, kui_file_dropzone::UploadState.Uploaded, 1.0, "", true);
    assert(fd.rows()[0].state == kui_file_dropzone::UploadState.Failed);

    fn render_fd(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = fd.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 640.0, 480.0, render_fd);
    // Assert real dashed border on dropzone!
    let dz_node = find_node_by_eid(ui, kui_file_dropzone::dropzone_id("fd-test"));
    assert(dz_node >= 0 && ui.nodes[dz_node].style.border_dashed);

    // Click Retry -> increments ticket & stale ticket report is rejected
    click_eid(ui, kui_file_dropzone::retry_id("fd-test", t1));
    kui_ui::step_frame(ui, dl, 640.0, 480.0, render_fd);
    assert(last_ev.kind == kui_file_dropzone::FileEventKind.Upload);
    let t2 = fd.rows()[0].ticket;
    assert(t2 > t1);
    fd.report(t1, kui_file_dropzone::UploadState.Uploaded, 1.0, "", true);
    assert(fd.rows()[0].state != kui_file_dropzone::UploadState.Uploaded);
    fd.report(t2, kui_file_dropzone::UploadState.Uploaded, 1.0, "", true);
    assert(fd.rows()[0].state == kui_file_dropzone::UploadState.Uploaded);

    // Click Remove -> removes row
    kui_ui::step_frame(ui, dl, 640.0, 480.0, render_fd);
    click_eid(ui, kui_file_dropzone::remove_id("fd-test", t2));
    kui_ui::step_frame(ui, dl, 640.0, 480.0, render_fd);
    assert(last_ev.kind == kui_file_dropzone::FileEventKind.Removed && fd.rows().len == 0);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 6. AvatarUpload
// ===========================================================================

fn test_avatar_upload_parity() {
    // Dynamic UTF-8 initials
    assert(kui_avatar_upload::extract_initials("Jordan Reyes") == "JR");
    assert(kui_avatar_upload::extract_initials("Alice") == "A");
    assert(kui_avatar_upload::extract_initials("") == "＋");
    assert(kui_avatar_upload::extract_initials("张伟") == "张");

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    var av = kui_avatar_upload::new("av-test", "Jordan Reyes");
    var last_ev = kui_avatar_upload::AvatarEvent {};

    // Reject oversized (>5MB) and bad format
    av.select_photo(0, "big.png", 6 * 1024 * 1024, true);
    assert(!av.has_draft && av.error_code == 1);
    av.select_photo(0, "bad.txt", 1024, false);
    assert(!av.has_draft && av.error_code == 2);

    // Valid selection enters draft mode
    av.select_photo(1, "studio-2.png", 42000, true);
    assert(av.has_draft && av.error_code == 0);

    fn render_av(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = av.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(el)
    }

    // Reduced motion snaps diameter immediately to 184px
    kui_ui::step_frame(ui, dl, 640.0, 480.0, render_av);
    let pb = ui.bounds_of(kui_avatar_upload::photo_id("av-test"));
    assert(abs(pb.size.width - 184.0) < 2.0);

    // Zoom in & out clamps [1.0, 3.0]
    click_eid(ui, kui_avatar_upload::zoom_in_id("av-test"));
    kui_ui::step_frame(ui, dl, 640.0, 480.0, render_av);
    assert(av.draft.crop.zoom > 1.1);
    av.zoom_draft(10.0);
    assert(abs(av.draft.crop.zoom - 3.0) < 0.01);
    av.zoom_draft(-10.0);
    assert(abs(av.draft.crop.zoom - 1.0) < 0.01);

    // Save emits Upload with ticket; stale finish ignored; valid finish commits
    click_eid(ui, kui_avatar_upload::save_id("av-test"));
    kui_ui::step_frame(ui, dl, 640.0, 480.0, render_av);
    assert(av.uploading && last_ev.kind == kui_avatar_upload::AvatarEventKind.Upload);
    let tk = last_ev.ticket;
    av.finish(tk - 1, true, "", true);
    assert(av.uploading);
    av.report(tk, 0.7, true);
    av.finish(tk, true, "", true);
    assert(!av.uploading && !av.has_draft && av.has_current);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 7. ChatThread
// ===========================================================================

fn test_chat_thread_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    let msgs: kui_chat_thread::Message[2] = [
        kui_chat_thread::msg("Maya", "16:12", "Export stopped early.", false, "", 0),
        kui_chat_thread::msg("Daniel", "09:18", "Fixed.", false, "export.csv", 2),
    ];
    var ct = kui_chat_thread::new("chat-test", "CSV export", msgs);
    ct.set_typing("Maya is typing…");
    var last_ev = kui_chat_thread::ChatEvent {};

    fn render_ct(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = ct.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(kui_ui::drawlist_has_text(dl, "Maya is typing…"));

    // Cursor preserved across frames (no set_text wipe!): type "ab", Left, type "X" -> "aXb"
    ui.set_focus(ct.composer.id, true);
    kui_ui::type_text(ui, "ab");
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    kui_ui::press_key(ui, "Left");
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    kui_ui::type_text(ui, "X");
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(kui::text_value(ct.composer) == "aXb");

    // Click Send -> emits Send("aXb") and clears composer
    click_eid(ui, kui_chat_thread::send_id("chat-test"));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(last_ev.kind == kui_chat_thread::ChatEventKind.Send && last_ev.text == "aXb");
    assert(kui::text_value(ct.composer).len == 0);

    // Go offline blocks Send but allows Attach
    click_eid(ui, kui_chat_thread::presence_id("chat-test"));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(!ct.online);
    kui::set_text(ct.composer, "blocked");
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    click_eid(ui, kui_chat_thread::send_id("chat-test"));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(last_ev.kind == kui_chat_thread::ChatEventKind.None);

    click_eid(ui, kui_chat_thread::attach_id("chat-test"));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(last_ev.kind == kui_chat_thread::ChatEventKind.Attach);

    // Reaction & Download emit events
    click_eid(ui, kui_chat_thread::like_id("chat-test", 1));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(last_ev.kind == kui_chat_thread::ChatEventKind.React && last_ev.idx == 1);

    click_eid(ui, kui_chat_thread::file_id("chat-test", 1));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_ct);
    assert(last_ev.kind == kui_chat_thread::ChatEventKind.Download && last_ev.idx == 1);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 8. StarterPrompts
// ===========================================================================

fn test_starter_prompts_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    let prompts: kui_starter_prompts::Prompt[5] = [
        kui_starter_prompts::make_prompt("Write", "Gmail", "Reply to the launch thread", "Confirm date", "Reply to the launch thread."),
        kui_starter_prompts::make_prompt("Code", "GitHub", "Review the latest PR", "Find issues", "Review the latest PR."),
        kui_starter_prompts::make_prompt("Analyze", "Notion", "Find interview themes", "Summarize notes", "Find interview themes."),
        kui_starter_prompts::make_prompt("Plan", "Linear", "Plan the next sprint", "Fit capacity", "Plan the next sprint."),
        kui_starter_prompts::make_prompt("Write", "Google Meet", "Prepare meeting notes", "Draft agenda", "Prepare meeting notes."),
    ];
    var sp = kui_starter_prompts::new("sp-test", "What are we working on, Maya?", prompts)
        .with_model("Claude Opus 5.5");
    var sent_now = false;

    fn render_sp(u: kui_ui::Ui&) -> kui_ui::El {
        let el, sent = sp.render(u);
        sent_now = sent;
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(el)
    }

    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_sp);

    // Clicking "Write" group (index 1, after "All"=0) filters to Write prompts
    click_eid(ui, kui_starter_prompts::group_btn_id("sp-test", 1));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_sp);
    assert(kui_ui::drawlist_has_text(dl, "Reply to the launch thread"));

    // Shuffle increments offset monotonically
    let off0 = sp.offset;
    click_eid(ui, kui_starter_prompts::shuffle_id("sp-test"));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_sp);
    assert(sp.offset == off0 + 1);

    // Clicking prompt card populates & focuses draft
    click_eid(ui, kui_starter_prompts::card_id("sp-test", 0));
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_sp);
    assert(ui.is_focused(sp.draft.id) && kui::text_value(sp.draft).len > 0);

    // Type Unicode + Backspace + Return sends trimmed text
    kui::set_text(sp.draft, "你好世界");
    ui.set_focus(sp.draft.id, true);
    kui_ui::press_key(ui, "Backspace");
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_sp);
    assert(kui::text_value(sp.draft) == "你好世");
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_sp);
    assert(sent_now && sp.last_sent == "你好世");

    // Blank draft trimmed & ignored
    kui::set_text(sp.draft, "   ");
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 800.0, 560.0, render_sp);
    assert(!sent_now);

    // Mobile 320px stacks cleanly without overflow
    kui_ui::step_frame(ui, dl, 320.0, 568.0, render_sp);
    assert_no_horizontal_overflow(ui, 320.0);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 9. AiTranslate
// ===========================================================================

fn test_ai_translate_parity() {
    // sentence_starts: must NOT split "4.2", MUST split Japanese '。'
    let s1 = kui_ai_translate::sentence_starts("Version 4.2 is ready. Next sentence.");
    assert(s1.len == 2);
    let s2 = kui_ai_translate::sentence_starts("こんにちは。次です。");
    assert(s2.len == 2);

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    let langs: (const u8[:])[3] = ["English", "Deutsch", "Français"];
    var mt = kui_ai_translate::new("tr-test", "Chloé Nguyen", "Bonjour! Version 4.2 est prête.", langs)
        .with_byline("Mobile lead, Lyon")
        .with_portrait(0);
    mt.detected.append("French");
    assert(mt.source_choice("Français"));
    assert(!mt.source_choice("English"));

    var last_req = kui_ai_translate::TranslationRequest {};

    fn render_mt(u: kui_ui::Ui&) -> kui_ui::El {
        let el, req = mt.render(u);
        last_req = req;
        kui_ui::div(u).size_full().flex_col().items_center().pt(24.0).child(el)
    }

    let trig = kui_ai_translate::trigger_id("tr-test");
    let menu = kui_ai_translate::menu_id("tr-test");
    let ret_id = kui_ai_translate::retry_id("tr-test");

    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);
    assert(!mt.picker);

    // Click language trigger opens floating overlay menu (width 218)
    click_eid(ui, trig);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);
    assert(mt.picker);
    let mb = ui.bounds_of(menu);
    assert(abs(mb.size.width - 218.0) < 2.0);
    let mn = find_node_by_eid(ui, menu);
    assert(mn >= 0 && ui.nodes[mn].style.overlay_layer);

    // Keyboard Down -> Return selects Deutsch & emits TranslationRequest
    kui_ui::press_key(ui, "Down");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);
    assert(!mt.picker && last_req.ticket > 0 && last_req.language == "Deutsch");

    // Stale ticket update ignored; valid ticket commits and caches
    let tk1 = last_req.ticket;
    mt.update_translation(tk1 - 1, true, "WRONG", true);
    assert(mt.has_request);
    mt.update_translation(tk1, true, "Hallo! Version 4.2 ist bereit.", true);
    assert(!mt.has_request && mt.reading.text == "Hallo! Version 4.2 ist bereit.");
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);

    // Toggle back to original, then re-pick Deutsch -> instant cache hit (no new request!)
    click_eid(ui, kui_ai_translate::toggle_original_id("tr-test"));
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);
    assert(mt.reading.original);

    mt.start_request("Deutsch", true);
    assert(!mt.has_request && !mt.reading.original && mt.reading.text == "Hallo! Version 4.2 ist bereit.");

    // Failure rollback + Retry recovery
    mt.start_request("English", true);
    let tk2 = mt.ticket;
    assert(mt.has_request);
    mt.update_translation(tk2, false, "", true);
    assert(!mt.has_request && mt.has_failed && mt.reading.language == "Deutsch");

    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);
    click_eid(ui, ret_id);
    kui_ui::step_frame(ui, dl, 760.0, 520.0, render_mt);
    assert(!mt.has_failed && mt.has_request && last_req.language == "English");

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 10. SourceCards
// ===========================================================================

fn test_source_cards_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    let srcs: kui_source_cards::Citation[4] = [
        kui_source_cards::make_citation("www.stripe.com", "Check signatures", "Use raw body.", "https://stripe.com/docs"),
        kui_source_cards::make_citation("mozilla.org", "Request text()", "UTF-8 text.", "https://mdn.dev/text"),
        kui_source_cards::make_citation("github.com", "App Router", "Check secret.", "https://github.com/stripe"),
        kui_source_cards::make_citation("vercel.com", "Functions", "Incoming Request.", "https://vercel.com/docs"),
    ];
    var shelf = kui_source_cards::new("sc-test", "Webhook failure?", srcs);
    shelf.state = kui_source_cards::SearchState.Searching;
    var last_ev = kui_source_cards::SourceEvent {};

    fn render_sc(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = shelf.render(u);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(el)
    }

    // Initial selected == -1; Searching still shows cards AND query
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(shelf.selected == -1);
    assert(kui_ui::drawlist_has_text(dl, "Check signatures"));
    assert(kui_ui::drawlist_has_text(dl, "Searching"));

    // Hover-intent 320ms delay: NOT active at +0.10s, active at +0.35s
    hover_eid(ui, kui_source_cards::card_id("sc-test", 0));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(shelf.hover == -1);
    kui_ui::set_test_clock(true, 1.10);
    hover_eid(ui, kui_source_cards::card_id("sc-test", 0));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(shelf.hover == -1);
    kui_ui::set_test_clock(true, 1.35);
    hover_eid(ui, kui_source_cards::card_id("sc-test", 0));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(shelf.hover == 0);
    assert(kui_ui::drawlist_has_text(dl, "Use raw body."));

    // Click card 1 -> selects & clicking "Open source" emits Open(url)
    click_eid(ui, kui_source_cards::card_id("sc-test", 1));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(shelf.selected == 1);
    // Clear hover first so selected == 1 is active
    ui.push_event_key(kui_ui::UiEvent { kind: kui_ui::UiEventKind.MouseMove, x: 2.0, y: 2.0, .. }, "");
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    click_eid(ui, kui_source_cards::open_btn_id("sc-test"));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(last_ev.kind == kui_source_cards::SourceEventKind.Open && last_ev.url == "https://mdn.dev/text");

    // Click "More sources" expands all 4 cards
    click_eid(ui, kui_source_cards::more_btn_id("sc-test"));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(shelf.show_all && kui_ui::drawlist_has_text(dl, "Functions"));

    // Failed state -> Retry emits Retry & transitions to Searching
    shelf.state = kui_source_cards::SearchState.Failed;
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    click_eid(ui, kui_source_cards::retry_btn_id("sc-test"));
    kui_ui::step_frame(ui, dl, 720.0, 560.0, render_sc);
    assert(last_ev.kind == kui_source_cards::SourceEventKind.Retry && shelf.state == kui_source_cards::SearchState.Searching);

    // Mobile 320px (<380px -> 1 col, zero overflow)
    kui_ui::step_frame(ui, dl, 320.0, 640.0, render_sc);
    assert_no_horizontal_overflow(ui, 320.0);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 11. GenerationStats
// ===========================================================================

fn test_generation_stats_parity() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    var samples: f32[..48] = [];
    samples.push(78.0);
    samples.push(84.0);
    samples.push(91.0);
    let m = kui_generation_stats::Metrics {
        first_token_ms: 420,
        duration_ms: 3640,
        input_tokens: 1200,
        output_tokens: 284,
        input_rate: 3.0,
        output_rate: 15.0,
        running: false,
        samples: samples,
    };
    var gr = kui_generation_stats::new("gs-test", "Claude Sonnet 5.5", m);
    gr.set_usage(kui_generation_stats::UsageBreakdown {
        cached_tokens: 200,
        reasoning_tokens: 64,
        cached_input_rate: 0.3,
    });
    var retried = false;

    fn render_gs(u: kui_ui::Ui&) -> kui_ui::El {
        let el, rt = gr.render(u);
        retried = rt;
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(el)
    }

    // Open Details -> Reasoning row visible & Copy stats writes valid JSON!
    kui_ui::step_frame(ui, dl, 820.0, 560.0, render_gs);
    assert(!gr.details_open());
    click_eid(ui, kui_generation_stats::details_btn_id("gs-test"));
    kui_ui::step_frame(ui, dl, 820.0, 560.0, render_gs);
    assert(gr.details_open());
    assert(kui_ui::drawlist_has_text(dl, "Reasoning  64"));

    click_eid(ui, kui_generation_stats::copy_btn_id("gs-test"));
    kui_ui::step_frame(ui, dl, 820.0, 560.0, render_gs);
    let clip = kui::clipboard_read(ui);
    assert(substr_present(clip, "\"model\":\"Claude Sonnet 5.5\""));
    assert(substr_present(clip, "\"output_tokens\":284"));
    assert(substr_present(clip, "\"reasoning_tokens\":64"));
    assert(substr_present(clip, "\"cost_usd\":"));
    assert(kui_ui::drawlist_has_text(dl, "Copied"));

    // Failed state + Retry emits retry
    gr.set_state(kui_generation_stats::GenerationState.Failed, "Timed out.");
    kui_ui::step_frame(ui, dl, 820.0, 560.0, render_gs);
    assert(kui_ui::drawlist_has_text(dl, "Timed out."));
    click_eid(ui, kui_generation_stats::retry_btn_id("gs-test"));
    kui_ui::step_frame(ui, dl, 820.0, 560.0, render_gs);
    assert(retried);

    // Inline variant renders cleanly
    gr.variant = kui_generation_stats::ReadoutVariant.Inline;
    gr.set_state(kui_generation_stats::GenerationState.Done);
    kui_ui::step_frame(ui, dl, 820.0, 560.0, render_gs);
    assert(kui_ui::drawlist_has_text(dl, "Claude Sonnet 5.5"));

    // Narrow 320px Card switches Details to 30x30 icon-only button without overflow
    gr.variant = kui_generation_stats::ReadoutVariant.Card;
    gr.measured_width = 0.0;
    kui_ui::step_frame(ui, dl, 320.0, 568.0, render_gs);
    kui_ui::step_frame(ui, dl, 320.0, 568.0, render_gs);
    let db = ui.bounds_of(kui_generation_stats::details_btn_id("gs-test"));
    assert(abs(db.size.width - 30.0) < 2.0);
    assert_no_horizontal_overflow(ui, 320.0);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 12. CommentThread
// ===========================================================================

fn test_comment_thread_parity() {
    // UTF-8 safe avatar initials
    assert(kui_comment_thread::utf8_initials("张伟") == "张");
    assert(kui_comment_thread::utf8_initials("Jordan Reyes") == "JR");
    assert(kui_comment_thread::utf8_initials("Jasmine") == "J");

    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::reset_theme();
    kui::init(ui);
    kui_ui::set_test_clock(true, 1.0);
    ui.reduced_motion = true;

    let init_c: kui_comment_thread::Comment[3] = [
        kui_comment_thread::make_comment(1, 0, "Jasmine", "Headline fits?", "1h", 2, false),
        kui_comment_thread::make_comment(2, 1, "Emma", "Yes in draft.", "1h", 0, true),
        kui_comment_thread::make_comment(3, 0, "张伟", "很好。", "1h", 0, false),
    ];
    var ct = kui_comment_thread::new("ct-test", "Hero headline", init_c);
    var last_ev = kui_comment_thread::CommentEvent {};

    fn render_ct(u: kui_ui::Ui&) -> kui_ui::El {
        let el, ev = ct.render_inner(u, true);
        last_ev = ev;
        kui_ui::div(u).size_full().flex_col().items_center().pt(16.0).child(el)
    }

    // Initial render: reply fold settled at 1.0 -> overflow_hidden is NOT active!
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    let shell_n = find_node_by_eid(ui, kui_comment_thread::fold_shell_id("ct-test", 2));
    assert(shell_n >= 0 && ui.nodes[shell_n].style.overflow_y != kui_ui::Overflow.Hidden);

    // Like updates same-frame (2 -> 3)
    click_eid(ui, kui_comment_thread::like_btn_id("ct-test", 1));
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    assert(ct.comments[0].likes == 3 && kui_ui::drawlist_has_text(dl, "♡ 3"));

    // Hide replies collapses key=2, Show replies expands & releases overflow_hidden
    click_eid(ui, kui_comment_thread::replies_btn_id("ct-test", 1));
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    assert(find_node_by_eid(ui, kui_comment_thread::fold_shell_id("ct-test", 2)) == -1);
    click_eid(ui, kui_comment_thread::replies_btn_id("ct-test", 1));
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    let shell_n2 = find_node_by_eid(ui, kui_comment_thread::fold_shell_id("ct-test", 2));
    assert(shell_n2 >= 0 && ui.nodes[shell_n2].style.overflow_y != kui_ui::Overflow.Hidden);

    // Click Edit on key=2 focuses draft & populates text; Left + insert proves no cursor wipe!
    click_eid(ui, kui_comment_thread::edit_btn_id("ct-test", 2));
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    assert(ui.is_focused(ct.draft.id) && ct.editing_key == 2 && kui::text_value(ct.draft) == "Yes in draft.");
    kui_ui::press_key(ui, "Left");
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    kui_ui::type_text(ui, "!");
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    assert(kui::text_value(ct.draft) == "Yes in draft!.");
    kui_ui::press_key(ui, "Return");
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    assert(ct.comments[1].text == "Yes in draft!.");

    // Delete key=2 updates comments.len same-frame (3 -> 2)
    click_eid(ui, kui_comment_thread::delete_btn_id("ct-test", 2));
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    assert(ct.comments.len == 2);

    // Resolve toggles resolved & hides Send; Dark ZH 320px zero overflow
    click_eid(ui, kui_comment_thread::resolve_btn_id("ct-test"));
    kui_ui::step_frame(ui, dl, 640.0, 560.0, render_ct);
    assert(ct.resolved && find_node_by_eid(ui, kui_comment_thread::send_btn_id("ct-test")) == -1);

    kui::theme_global_mut().set_mode(kui::ThemeMode.Dark);
    ui.chinese = true;
    kui_ui::step_frame(ui, dl, 320.0, 568.0, render_ct);
    assert_no_horizontal_overflow(ui, 320.0);

    kui_ui::set_test_clock(false, 0.0);
}

// ===========================================================================
// 13. Full Matrix Sweep: ALL 12 demos across Light EN Desktop, Mobile 390/320,
//     Dark ZH Desktop/Mobile, and Reduced Motion
// ===========================================================================

fn render_demo_idx(idx: i64, ui: kui_ui::Ui&) -> kui_ui::El {
    match idx {
        0 => kui_time_picker::demo(ui),
        1 => kui_date_range_picker::demo(ui),
        2 => kui_phone_input::demo(ui),
        3 => kui_rich_text_editor::demo(ui),
        4 => kui_file_dropzone::demo(ui),
        5 => kui_avatar_upload::demo(ui),
        6 => kui_chat_thread::demo(ui),
        7 => kui_starter_prompts::demo(ui),
        8 => kui_ai_translate::demo(ui),
        9 => kui_source_cards::demo(ui),
        10 => kui_generation_stats::demo(ui),
        _ => kui_comment_thread::demo(ui),
    }
}

fn test_all_12_demos_desktop_mobile_dark_zh_and_reduced_motion() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui_ui::set_test_clock(true, 1.0);

    let widths: f32[5] = [960.0, 390.0, 320.0, 800.0, 320.0];
    let heights: f32[5] = [600.0, 844.0, 568.0, 600.0, 568.0];
    let darks: bool[5] = [false, false, false, true, true];
    let zhs: bool[5] = [false, false, false, true, true];
    let rms: bool[5] = [false, true, true, true, true];

    var cfg: i64 = 0;
    while cfg < 5 {
        var idx: i64 = 0;
        while idx < 12 {
            kui::reset_theme();
            kui::theme_global_mut().set_mode(if darks[cfg] { kui::ThemeMode.Dark } else { kui::ThemeMode.Light });
            kui::set_ui_language(if zhs[cfg] { kui::UiLanguage.Chinese } else { kui::UiLanguage.English });
            kui::init(ui);
            ui.chinese = zhs[cfg];
            ui.reduced_motion = rms[cfg];
            ui.preview_slot = (cfg * 12 + idx) % 24;

            ui.begin_frame(widths[cfg], heights[cfg], 1.0);
            let el = render_demo_idx(idx, ui);
            kui_ui::finish_frame(ui, dl, el.idx);
            ui.clear_events();
            assert(ui.nodes.len > 2);
            assert_no_horizontal_overflow(ui, widths[cfg], cfg * 100 + idx);
            idx += 1;
        }
        cfg += 1;
    }

    kui_ui::set_test_clock(false, 0.0);
}
