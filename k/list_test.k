import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;

recursive fn check_tree(h: kgpui::Heights&, id: i64) -> i64 {
    if id == 0 { return 0; }
    let n = h.runs[id];
    let a = h.runs[n.left];
    let b = h.runs[n.right];
    assert(n.depth == 1 + max(a.depth, b.depth) && abs(a.depth - b.depth) <= 1);
    assert(n.length > 0 && n.count == a.count + n.length + b.count);
    assert(n.sum == a.sum + n.length * (n.height as f64) + b.sum);
    1 + check_tree(h, n.left) + check_tree(h, n.right)
}
fn draw(seed: i64&, limit: i64) -> i64 {
    seed = (seed * 48271) % 2147483647;
    seed % limit
}
fn main() {
    var seed = 1321;
    var h = kgpui::Heights { .. };
    var v = kgpui::ListView { kgpui::Rect { 0, 0, 100, 24 }, 0, 0 };
    var rows:  f32[>..<] = [];
    var added: f32[>..<] = [];
    var next:  f32[>..<] = [];
    for step in 4000 {
        let start = draw(seed, rows.len + 1);
        let remove = min(rows.len - start, draw(seed, 12));
        let size = if rows.len > 300 { 0 } else { draw(seed, 12) };
        added.clear();
        for i in size { added.push((1 + draw(seed, 8)) * 0.5); }
        var offset: f64 = 0;
        var anchor = 0;
        while anchor < rows.len && offset + rows[anchor] <= v.offset {
            offset += rows[anchor];
            anchor++;
        }
        var target = v.offset;
        if anchor >= start && anchor < rows.len {
            if anchor < start + remove {
                target = 0;
                for x in rows[..start] { target += x; }
            } else {
                for x in rows[start..start + remove] { target -= x; }
                for x in added { target += x; }
            }
        }
        next.clear();
        next.append(rows[..start]);
        next.append(added);
        next.append(rows[start + remove..]);
        rows.clear();
        rows.append(next);
        assert(v.splice_rows(h, start, remove, added));
        var total: f64 = 0;
        for x in rows { total += x; }
        assert(v.offset == clamp(target, 0.0, max(0.0, total - 24)));
        if rows.len > 0 {
            let i = draw(seed, rows.len);
            rows[i] = (1 + draw(seed, 8)) * 0.5;
            assert(h.measure(i, rows[i]));
        }
        assert(h.row_count() == rows.len);
        var runs = 0;
        var y: f64 = 0;
        for i in rows.len {
            if i == 0 || rows[i] != rows[i - 1] { runs++; }
            assert(h.row_height(i) == rows[i] && h.prefix(i) == y);
            assert(h.row_at(y) == i && h.row_at(y + rows[i] * 0.75) == i);
            y += rows[i];
        }
        assert(check_tree(h, h.head) == runs && h.runs.len == 1 + runs + h.spare.len);
        assert(h.prefix(rows.len) == y && h.row_at(y) == rows.len);
        v.scroll_to(h, draw(seed, 1000) * 0.5);
    }
    assert(h.reset(1000000, 20));
    for i in 10000 {
        assert(h.measure(i, 15) && h.measure(i, 20));
        assert(h.runs.len <= 4 && h.runs[h.head].length == 1000000);
    }
    print("List differential, AVL invariants and slot reuse passed");
}
