namespace task_native;
import kui;
import kgpui;
import shaping;
import std;

fn measure_preview(board: kui::AgentTasks&, font: u64) {
    let index = board.preview_file();
    if index < 0 || index == board.measured_file || font == 0 { return; }
    var editor = kgpui::Editor { .. };
    assert(editor.load_text(board.task_text(board.artifacts[index].body)));
    var rows: kgpui::TextLine[>..<] = [];
    board.preview_edges.clear();
    let small = shaping::resize_font(font, 13);
    defer shaping::release(small);
    if small != 0 && editor.plan_rows(board.preview_edges, 0, rows) && shaping::row_edges(small, editor, rows, board.preview_edges) {
        board.measured_file = index;
    } else { board.measured_file = -1; }
}
