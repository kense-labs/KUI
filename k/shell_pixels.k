import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.desktop;
import kui from "./kui";
import shell_demo;
import inbox_data;
import task_native;
import task_data;
import font;
import shaping from "./hosts/shaping";
import gfx;
import ui;
import os;
import std;

fn main() {
    let argv = args();
    let wide = argv.len == 3 && argv[1] == "--wide";
    assert(wide || argv.len == 9);
    let width = if wide { 1440 } else { 1100 };
    assert(gfx::open_headless(width, 640));
    defer gfx::close();
    let ctx = font::create();
    assert(ctx.id != 0);
    defer ui::destroy(ctx);
    var labels = shaping::Labels { font: shaping::make_font(font::data(), 14), .. };
    defer labels.dispose_labels();
    var line = shaping::Line { font: shaping::make_font(font::data(), 14), .. };
    defer line.dispose();
    var draft = kgpui::Editor { .. };
    assert(draft.load_text(""));
    var layout = kgpui::TextLayout { .. };
    var images = desktop::Images { .. };
    defer { images.evict(true); }
    var shell = kui::AppShell { active: 2, .. };
    var inbox = kui::AgentInbox { .. };
    shell_demo::init_inbox_sample(inbox);
    var board = kui::AgentTasks { .. };
    var work = kui::WorkArea { .. };
    var scene = kgpui::Scene { .. };
    var targets: kui::ShellTarget[>..<] = [];
    let viewport = kgpui::Rect { 0, 0, width, 640 };
    if wide {
        shell.active = 1;
        task_data::sample(board);
        assert(inbox.open_inbox_file(1));
        assert(inbox.select_inbox(1, true));
        assert(inbox.inbox_action(inbox_data::items, kui::inbox_option + 1));
    }
    let frames = if wide { 1 } else { 8 };
    for i in frames {
        assert(gfx::frame());
        ui::input_from_gfx(ctx);
        if i == 1 {
            shell.layout = kui::AppShellLayout.Flat;
            work.choose_tool(3);
        }
        if i == 2 {
            shell.layout = kui::AppShellLayout.Inset;
            task_data::sample(board);
        }
        if i == 3 || i == 4 { assert(board.open_artifact(i - 3)); }
        if i == 5 {
            shell.active = 1;
            assert(inbox.inbox_action(inbox_data::items, kui::inbox_controls + 23));
        }
        if i == 6 { assert(inbox.inbox_action(inbox_data::items, kui::inbox_file + 1)); }
        if i == 7 { assert(inbox.select_inbox(1, true)); assert(inbox.inbox_action(inbox_data::items, kui::inbox_option + 1)); }
        scene.reset();
        let frame = shell.shell_frame(viewport, true, i, true);
        task_native::measure_preview(board, labels.font);
        if i == 3 { assert(board.measured_file == 0 && board.preview_edges.len > 0); }
        shell_demo::draw(board, inbox, work, shell, frame, shell_demo::Screen { page: shell.active, .. }, scene, targets);
        for target in targets {
            if target.id != kui::inbox_reply { continue; }
            var field = kui::Field { bounds: target.rect, .. };
            assert(line.measure(ctx, layout, draft, 20));
            assert(field.paint_field(draft, layout, scene, viewport, kui::theme(false), true));
            let r = field.content_box();
            kui::shell_label(scene, r, r, kui::theme(false).secondary, "Add a reply", 13);
        }
        assert(labels.prepare_labels(ctx, scene, 10000));
        desktop::present(ctx, scene, viewport, images);
        assert(gfx::screenshot(argv[if wide { 2 } else { i + 1 }]));
    }
}
