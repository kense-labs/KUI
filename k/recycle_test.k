import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
struct Row { key: i64, clicks: i64 }
fn main() {
    var pool = kgpui::RowPool<Row> { .. };
    var built = 0;
    let initial = pool.reconcile([1, 2, 3]) { key => built++; Row { key, 0 } };
    assert(initial);
    let old = pool.order[0];
    let retained = pool.order[1];
    block {
        let row = pool.row_value(retained);
        guard row else { assert(false); return; }
        row.clicks++;
    }
    let duplicate = pool.reconcile([2, 2, 3]) { key => built++; Row { key, 0 } };
    assert(!duplicate && built == 3 && pool.keys[0] == 1);
    let moved = pool.reconcile([3, 4, 2]) { key => built++; Row { key, 0 } };
    assert(moved && built == 4 && !pool.row_value(old));
    let saved = pool.row_value(pool.order[2]);
    assert(saved && saved.clicks == 1 && saved.key == 2);
    var keys = [0; 32];
    for frame in 10000 {
        for i in keys.len { keys[i] = frame + i + 10; }
        let ok = pool.reconcile(keys) { key => built++; Row { key, 0 } };
        assert(ok && pool.entries.len == 32);
        for i in keys.len {
            let row = pool.row_value(pool.order[i]);
            assert(row && row.key == keys[i] && row.clicks == 0);
        }
    }
    assert(built == 4 + 32 + 9999);
    splice();
    print("Keyed row reuse passed");
}

fn splice() {
    var heights = kgpui::Heights { .. };
    assert(heights.reset(100, 10));
    var v = kgpui::ListView { kgpui::Rect { 0, 0, 100, 60 }, 305, 1 };
    assert(v.splice_rows(heights, 5, 2, [1.5, 2.5, 6.0]));
    assert(v.offset == 295 && heights.row_at(v.offset) == 31 && heights.prefix(101) == 990);
    assert(!v.splice_rows(heights, 0, 101, [0.0]) && v.offset == 295 && heights.row_count() == 101);
    assert(v.splice_rows(heights, 31, 1, [20.0]));
    assert(v.offset == 290 && heights.row_at(v.offset) == 31);
    var none: f32[>..<] = [];
    assert(v.splice_rows(heights, 0, 101, none));
    assert(v.offset == 0 && heights.row_count() == 0);
    assert(v.splice_rows(heights, 0, 0, [70.0, 10.0]));
    assert(v.offset == 0 && heights.prefix(2) == 80);
}
