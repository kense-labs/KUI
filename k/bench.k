// Use a compiled executable to separate compiler time from the timed regions.
import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import os;
import std;

fn main() {
    dense_grid();
    subscriptions();
    typing();
    list_splices();
    fragmented_list();
    var h = kgpui::Heights { .. };
    assert(h.reset(1000000, 24));
    var view = kgpui::ListView { kgpui::Rect { 0, 0, 800, 600 }, 0, 3 };
    let begin = clock_ns();
    var visited = 0;
    var checksum = 0;
    var high = 0;
    for frame in 10000 {
        view.scroll_to(h, (frame * 2477) % 24000000);
        var count = 0;
        view.each_row(h) { i, r, mask =>
            count++;
            if mask.h > 0 { checksum += i; }
        };
        visited += count;
        high = max(high, count);
    }
    let elapsed = clock_ns() - begin;
    assert(high <= 32 && visited >= 250000 && checksum > 0);
    print("1M rows / 10000 views: ", elapsed / 10000, " ns/view, peak ", high, " rows, checksum ", checksum);

    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { scroll: true, .. });
    for i in 10000 {
        let item = tree.add(root, i + 2, kgpui::Style { basis: 24, .. });
        tree.interact(item, true, true);
    }
    let bounds = kgpui::Rect { 0, 0, 800, 600 };
    tree.layout(bounds);
    let start = clock_ns();
    for i in 100 { assert(tree.scroll_at(10, 10, 1)); }
    let duration = clock_ns() - start;
    assert(tree.nodes[root].offset == 100);
    print("10K elements / 100 scrolls: ", duration / 100000, " us/scroll");
}

fn subscriptions() {
    var store = kgpui::Store<i64> { .. };
    let first = store.create(0);
    let last = store.create(0);
    let sub = store.observe(first, 1);
    for i in 9999 { let other = store.observe(last, i + 2); }
    var views: i64[>..<] = [];
    let start = clock_ns();
    for i in 1000 {
        let ok = store.change(first) { value => value++; };
        store.flush(views);
        assert(ok && views.len == 1 && views[0] == 1);
    }
    let elapsed = clock_ns() - start;
    print("10K subscriptions / 1000 targeted refreshes: ", elapsed / 1000, " ns/refresh");
}

fn typing() {
    var editor = kgpui::Editor { .. };
    let start = clock_ns();
    for i in 3000 { assert(editor.insert_text("k")); }
    let elapsed = clock_ns() - start;
    assert(editor.utf16_offset(3000) == 3000);
    print("3000 sequential inserts: ", elapsed / 1000, " us");
}

fn list_splices() {
    var h = kgpui::Heights { .. };
    assert(h.reset(1000000, 24));
    var v = kgpui::ListView { kgpui::Rect { 0, 0, 480, 360 }, 18000003, 0 };
    var none: f32[>..<] = [];
    let begin = clock_ns();
    for i in 50 {
        let index = (i * 19573) % 700000;
        assert(v.splice_rows(h, index, 0, [15.0, 27.0]) && v.offset == 18000045);
        assert(v.splice_rows(h, index, 2, none) && v.offset == 18000003);
    }
    let elapsed = clock_ns() - begin;
    print("1M rows / 100 middle splices: ", elapsed / 100, " ns/splice");
}

fn fragmented_list() {
    var h = kgpui::Heights { .. };
    var v = kgpui::ListView { kgpui::Rect { 0, 0, 480, 360 }, 0, 0 };
    var none: f32[>..<] = [];
    var rows: f32[>..<] = [];
    for i in 1000000 { rows.push(20 + i % 9); }
    assert(v.splice_rows(h, 0, 0, rows));
    let initial = h.prefix(750000) + 3;
    v.scroll_to(h, initial);
    let begin = clock_ns();
    for i in 5000 {
        let index = (i * 19573) % 700000;
        assert(v.splice_rows(h, index, 0, [15.0, 27.0]) && v.offset == initial + 42);
        assert(v.splice_rows(h, index, 2, none) && v.offset == initial);
    }
    let elapsed = clock_ns() - begin;
    assert(h.row_count() == rows.len && h.runs.len <= rows.len + 3);
    print("1M mixed rows / 10000 middle splices: ", elapsed / 10000, " ns/splice");
}

fn dense_grid() {
    var tree = kgpui::Tree { .. };
    let root = tree.add(-1, 1, kgpui::Style { dense: true, flow: kgpui::Flow.Grid { 12, 8 }, .. });
    for i in 10000 {
        let child = tree.add(root, i + 2, kgpui::Style { col_span: 1 + i % 4, row_span: 1 + i % 3, .. });
        assert(child == i + 1);
    }
    let start = clock_ns();
    tree.layout(kgpui::Rect { 0, 0, 960, 720 });
    let elapsed = clock_ns() - start;
    assert(tree.order.len == 10001 && tree.nodes[0].intrinsic.height > 32000);
    print("10K dense grid items: ", elapsed / 1000, " us");
}
