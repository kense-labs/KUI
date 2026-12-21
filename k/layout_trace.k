import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import std;

fn main() {
    let justifications = [kgpui::Justify.Start, kgpui::Justify.Center, kgpui::Justify.End, kgpui::Justify.Between, kgpui::Justify.Around, kgpui::Justify.Evenly];
    for mode_id in 360 {
        let scenario = if mode_id >= 344 { mode_id - 64 } else { mode_id };
        let percent_rtl = (scenario >= 256 && scenario < 264) || scenario >= 268;
        let nested_rtl = (scenario >= 156 && scenario < 160) || (scenario >= 168 && scenario < 176) || (scenario >= 184 && scenario < 192) || (scenario >= 196 && scenario < 200) || (scenario >= 204 && scenario < 208) || scenario >= 212;
        let variant = if scenario >= 112 { 4 } else { scenario % 56 };
        let split = variant >= 34;
        let modes = [0, 3, 5, 8, 11, 13, 23, 25, 29, 32, 33, 0, 3, 8, 11, 0, 0, 0, 4, 0, 4, 4];
        let mode = if split { modes[variant - 34] } else { variant };
        for step in 256 {
            var tree = kgpui::Tree { .. };
            let width = if scenario >= 208 { 35 + step * 29 % 261 } else { 60 + step * 71 % 401 };
            let gap = step % 6;
            let grid = mode == 4 || mode == 13 || (mode >= 17 && mode <= 19) || mode >= 23;
            let row = variant != 53 && step % 2 == 0;
            var flow = if row { kgpui::Flow.Row } else { kgpui::Flow.Column };
            if grid { flow = kgpui::Flow.Grid { 3, 25 }; }
            let outer = tree.add(-1, 1, kgpui::Style { inset_x: 3, inset_y: 3, .. });
            var parent = outer;
            if mode == 5 {
                for level in 12 {
                    parent = tree.add(parent, level + 2, kgpui::Style { inset_x: 1, inset_y: 1, .. });
                }
                flow = kgpui::Flow.Row;
            }
            let root = tree.add(parent, 20, kgpui::Style {
                rtl:     (scenario >= 56 && scenario < 112) || (scenario >= 116 && scenario < 120) || (scenario >= 124 && scenario < 128) || (scenario >= 136 && scenario < 144) || scenario >= 148, column_flow: mode == 23 || mode == 24 || mode == 31, dense: mode == 18 || mode == 24 || mode == 30, flow: flow, align: if grid { kgpui::Align.Stretch } else { kgpui::Align.Center }, justify: justifications[(step / 2) % 6],
                gap:     gap, basis: if mode == 5 || (scenario >= 120 && scenario < 144) { 0 } else { width }, wrap: mode == 3 || mode == 5 || (mode >= 7 && mode <= 9) || mode == 11 || mode == 16,
                reverse: mode == 6 || mode == 8 || mode == 10 || mode == 11, wrap_reverse: mode == 8 || mode == 9 || mode == 11,
                align_content: if mode == 9 { kgpui::Justify.Stretch } else if mode >= 7 { justifications[(step / 4) % 6] } else { kgpui::Justify.Start }, .. });
            if variant >= 45 && variant < 49 { tree.nodes[root].style.align = kgpui::Align.Baseline; }
            if variant >= 54 { tree.nodes[root].style.align = kgpui::Align.Baseline; }
            if variant == 55 { assert(tree.grid_auto_rows(root, [kgpui::auto_track()])); }
            if split {
                tree.nodes[root].style.gap_x = if step % 4 < 2 { kgpui::percent(0.03125) } else { kgpui::px(0) };
                tree.nodes[root].style.gap_y = if step % 8 < 4 { kgpui::px(7) } else { kgpui::percent(0.0625) };
            }
            if grid && scenario < 144 {
                tree.nodes[root].style.justify = kgpui::Justify.Stretch;
                tree.nodes[root].style.align_content = kgpui::Justify.Start;
            }
            if grid && scenario < 152 { assert(tree.grid_columns(root, [kgpui::fixed_track(19), kgpui::fr(1, 20), kgpui::fr(2, 12)])); }
            if scenario >= 296 && scenario < 328 {
                let n = scenario % 8;
                tree.nodes[root].style = kgpui::Style { rtl: ((scenario >= 304 && scenario < 312) || scenario >= 320), flow: kgpui::Flow.Grid { 3, 19 }, justify: kgpui::Justify.Stretch, gap: gap, .. };
                let auto = kgpui::auto_track();
                var first = auto;
                var mid = if n < 4 { auto } else { kgpui::fixed_track(17) };
                if scenario >= 312 {
                    first = if n % 2 == 0 { kgpui::min_content_track() } else { kgpui::max_content_track() };
                    if n == 2 { mid = kgpui::max_content_track(); }
                    if n == 3 { mid = kgpui::min_content_track(); }
                }
                assert(tree.grid_columns(root, [first, mid, if n % 2 == 1 { kgpui::fr(0.5, 7) } else { kgpui::fr(1, 11) }]));
                assert(tree.grid_rows(root, [auto]));
            } else if scenario >= 280 {
                let n = scenario % 8;
                tree.nodes[root].style = kgpui::Style { rtl: (scenario >= 288 && scenario < 296) || scenario >= 336, flow: kgpui::Flow.Grid { 3, 19 }, justify: kgpui::Justify.Stretch, gap: gap, .. };
                let auto = kgpui::auto_track();
                var first = auto;
                var mid = if n == 1 || n == 3 || n >= 4 { auto } else { kgpui::fixed_track(17) };
                let last = if n == 2 || n == 6 { kgpui::fr(0.5, 7) } else { kgpui::fr(1, 11) };
                if scenario >= 328 {
                    if n == 0 || n == 3 || n == 4 || n == 7 { first = kgpui::min_content_track(); }
                    if n == 1 || n == 2 || n == 6 { first = kgpui::max_content_track(); }
                    if n == 3 || n == 5 || n == 6 { mid = kgpui::min_content_track(); }
                    if n == 7 { mid = kgpui::max_content_track(); }
                }
                if mode_id >= 344 {
                    tree.nodes[root].style.align_content = kgpui::Justify.Stretch;
                    let part = kgpui::percent_track((step % 15) * 0.1);
                    if n % 2 == 0 { first = part; } else { mid = part; }
                    if n >= 4 { tree.nodes[root].style.basis = width; }
                    assert(tree.grid_rows(root, [if n % 4 < 2 { part } else { auto }, if n % 4 < 2 { auto } else { part }]));
                } else { assert(tree.grid_rows(root, [auto, auto])); }
                assert(tree.grid_columns(root, [first, mid, last]));
            } else if (scenario >= 216 && scenario < 232) || scenario >= 272 {
                let intrinsic = scenario < 232 && scenario % 8 == 6;
                let rtl = (scenario >= 224 && scenario < 232) || scenario >= 276;
                tree.nodes[root].style = kgpui::Style { rtl: rtl, flow: kgpui::Flow.Grid { 3, 31 }, gap: gap, basis: if intrinsic { 0 } else { width }, .. };
                assert(tree.grid_columns(root, [kgpui::fr(1), kgpui::fr(2), kgpui::fr(1)]));
                if intrinsic { assert(tree.grid_rows(root, [kgpui::auto_track(), kgpui::auto_track()])); }
                else { assert(tree.grid_rows(root, [kgpui::fr(1), kgpui::fr(2)])); }
            } else if scenario >= 264 {
                tree.nodes[root].style = kgpui::Style { rtl: percent_rtl, flow: kgpui::Flow.Grid { 3, 40 }, gap: 2, inset_y: 3, basis: if scenario % 4 == 1 { width } else { 0 }, .. };
                assert(tree.grid_columns(root, [kgpui::fr(1), kgpui::fixed_track(10), kgpui::fixed_track(10)]));
                assert(tree.grid_rows(root, [if scenario % 4 == 1 { kgpui::fr(1) } else { kgpui::auto_track() }]));
            } else if scenario >= 248 {
                tree.nodes[root].style = kgpui::Style { rtl: percent_rtl, flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, gap: 2, inset_y: 3, basis: if scenario % 8 < 4 { width } else { 0 }, .. };
            } else if scenario >= 232 {
                let n = scenario % 8;
                tree.nodes[root].style = kgpui::Style { rtl: scenario >= 240, flow: if n < 4 { kgpui::Flow.Row } else { kgpui::Flow.Column },
                    align: if n == 3 { kgpui::Align.Baseline } else { kgpui::Align.Center },
                    gap:   gap, inset_x: 3, inset_y: 4, basis: width, wrap: true, reverse: n % 2 == 1,
                    wrap_reverse: n % 4 >= 2, align_content: if step % 7 == 6 { kgpui::Justify.Stretch } else { justifications[step % 7] }, .. };
            } else if scenario >= 200 {
                tree.nodes[root].style = kgpui::Style { rtl: nested_rtl, flow: kgpui::Flow.Grid { 3, 40 }, align: kgpui::Align.Baseline, gap: 2, .. };
                assert(tree.grid_columns(root, [kgpui::fr(1), kgpui::fixed_track(10), kgpui::fixed_track(10)]));
                assert(tree.grid_rows(root, [kgpui::auto_track()]));
            } else if scenario >= 152 {
                tree.nodes[root].style = kgpui::Style { rtl: nested_rtl, flow: kgpui::Flow.Row, align: kgpui::Align.Baseline, gap: 2, .. };
            } else if scenario >= 144 {
                let n = scenario % 4;
                tree.nodes[root].style.align_content = justifications[(step / 12) % 6];
                assert(tree.grid_columns(root, [kgpui::fixed_track(28), kgpui::fixed_track(34), kgpui::fixed_track(42)]));
                if n > 0 { assert(tree.grid_rows(root, [kgpui::fixed_track(21), kgpui::fixed_track(37), kgpui::fixed_track(29)])); }
                if n == 2 { assert(tree.grid_auto_columns(root, [kgpui::fixed_track(13), kgpui::fixed_track(17)])); }
            } else if scenario >= 128 {
                let n = scenario % 8;
                let auto = kgpui::auto_track();
                let fr = kgpui::fr(1, 8);
                tree.nodes[root].style.justify = kgpui::Justify.Stretch;
                if n >= 6 {
                    assert(tree.grid_rows(root, [auto, fr, auto]));
                } else {
                    let first = if n == 5 { kgpui::fixed_track(19) } else { auto };
                    let middle = if n == 2 || n == 3 || n == 5 { auto } else if n == 4 { kgpui::fr(0.5, 8) } else { fr };
                    let last = if n == 2 || n == 5 { fr } else { auto };
                    assert(tree.grid_columns(root, [first, middle, last]));
                }
            } else if scenario >= 120 {
                let n = scenario % 4;
                assert(tree.grid_rows(root, [kgpui::fr(1, 6), kgpui::fr(2, 12), if n == 3 { kgpui::fixed_track(19) } else { kgpui::fr(1, 4) }]));
            } else if scenario >= 112 {
                let weights = [0.125 as f32, 0.25, 0.5, 0.75];
                let factors = [0.25 as f32, 0.5, 0.5, 0.75];
                let n = scenario % 4;
                assert(tree.grid_columns(root, [kgpui::fixed_track(19), kgpui::fr(weights[n], 20), kgpui::fr(factors[n], 12)]));
            }
            if mode >= 23 { assert(tree.grid_rows(root, [kgpui::fixed_track(25); 5])); }
            if mode >= 29 {
                assert(tree.grid_auto_columns(root, [kgpui::fixed_track(11), kgpui::fixed_track(16), kgpui::fixed_track(21)]));
                assert(tree.grid_auto_rows(root, [kgpui::fixed_track(12), kgpui::fixed_track(18)]));
                if mode == 33 { assert(tree.grid_auto_columns(root, [kgpui::fr(1, 8), kgpui::fixed_track(17)])); }
            }
            for i in 6 {
                var s = kgpui::Style {
                    basis:  10 + (step * 11 + i * 23) % 75, cross: 12 + i * 3,
                    grow:   if mode == 2 { 0.125 } else { (i + step) % 3 },
                    shrink: if mode == 2 { 0.0625 } else { (i + 1) % 3 },
                    .. };
                if mode == 1 || mode == 3 {
                    s.minimum = 10 + (step + i * 17) % 30;
                    s.maximum = s.minimum + 13 + i * 4;
                }
                if grid { s = kgpui::Style { col_span: if i == 2 { 2 } else { 1 }, row_span: if i == 0 { 2 } else { 1 }, .. }; }
                if mode >= 6 && !grid {
                    if i % 3 == 0 { s.align_self = kgpui::Align.Start; }
                    if i % 3 == 1 { s.align_self = kgpui::Align.End; }
                    if i == 5 { s.cross = 0; s.align_self = kgpui::Align.Stretch; }
                }
                if mode >= 10 {
                    s.margin = kgpui::Margin { kgpui::px(i - 2), kgpui::px(step % 4), kgpui::px(i % 3), kgpui::px(4) };
                }
                if mode == 12 {
                    if i % 2 == 0 { s.margin.left = kgpui::Length.Auto; }
                    if i % 3 == 0 { s.margin.top = kgpui::Length.Auto; }
                    if i == 3 { s.margin.bottom = kgpui::Length.Auto; }
                    if i == 4 { s.margin.right = kgpui::Length.Auto; }
                }
                if mode == 15 {
                    s.margin.right = kgpui::percent(0.03);
                    s.margin.top = kgpui::percent(0.02);
                    s.offsets = kgpui::Insets { right: kgpui::percent(0.1), top: kgpui::px(i - 2), .. };
                }
                if (mode == 14 || mode == 16) && i % 2 == 1 {
                    s.position = kgpui::absolute(kgpui::percent(0.25), kgpui::px(13));
                    if i == 1 { s.offsets = kgpui::Insets { right: kgpui::px(7), bottom: kgpui::percent(0.1), .. }; }
                    if i == 3 {
                        s.position = kgpui::absolute();
                        s.offsets = kgpui::Insets { kgpui::px(3), kgpui::percent(0.25), kgpui::px(4), kgpui::px(7) };
                    }
                }
                if mode == 17 || mode == 18 || mode >= 23 {
                    if i == 1 || i == 4 { s.col_start = 1 + (step + i) % 3; }
                    if i == 1 || i == 5 { s.row_start = 1 + (step + i) % 4; }
                    if i == 3 && step % 2 == 0 { s.col_start = -2; }
                }
                if mode == 19 {
                    s.cross = 7 + i;
                    s.basis = 10;
                    s.justify_self = kgpui::Align.Center;
                    s.align_self = kgpui::Align.End;
                    if i % 2 == 0 { s.margin.left = kgpui::Length.Auto; }
                }
                if mode == 20 {
                    s.grow = 0.125;
                    s.shrink = 0.0625;
                }
                if mode == 21 || mode == 22 {
                    s.position = kgpui::absolute(kgpui::px(16), kgpui::percent(0.4));
                    s.offsets = kgpui::Insets { kgpui::px(1), kgpui::px(3), kgpui::px(4), kgpui::px(5) };
                    if mode == 21 {
                        s.margin.left = kgpui::Length.Auto;
                        if i % 2 == 1 { s.margin.right = kgpui::Length.Auto; }
                        s.margin.top = kgpui::Length.Auto;
                        s.margin.bottom = kgpui::Length.Auto;
                    } else {
                        s.justify_self = kgpui::Align.Center;
                        if i % 2 == 1 { s.align_self = kgpui::Align.Center; }
                    }
                }
                if mode >= 25 && mode <= 28 && (mode != 28 || i % 2 == 1) {
                    let lines = [0, 1, 2, 3, 4, -1, -2, -4, 7, -7];
                    s.col_start = lines[(step + i) % 10];
                    s.abs_col_end = lines[(step / 10 + i) % 10];
                    s.row_start = lines[(step * 3 + i) % 10];
                    s.abs_row_end = lines[(step / 10 + i + 3) % 10];
                    s.row_span = 1;
                    s.col_span = 1;
                    s.position = kgpui::absolute(kgpui::percent(0.5), kgpui::percent(0.25));
                    if mode == 25 {
                        s.offsets.right = kgpui::px(2);
                        s.offsets.bottom = kgpui::percent(0.1);
                    } else if mode == 26 {
                        s.position = kgpui::absolute();
                        s.offsets = kgpui::Insets { kgpui::px(2), kgpui::percent(0.1), kgpui::px(1), kgpui::px(3) };
                    } else if mode == 27 {
                        s.justify_self = kgpui::Align.Center;
                        s.align_self = kgpui::Align.End;
                    } else {
                        s.col_start = 1 + step % 3;
                        s.abs_col_end = 0;
                        s.col_span = 2;
                        s.abs_row_end = -1;
                        s.row_start = 0;
                        s.row_span = 3;
                    }
                }
                if mode >= 29 {
                    s = kgpui::Style { .. };
                    if i == 0 { s.col_start = -5 - step % 4; s.row_start = -7 - step % 3; }
                    if i == 1 { s.col_start = 4 + step % 3; s.row_start = 6 + step % 4; }
                    if i == 2 { s.col_span = 4 + step % 5; s.row_span = 2; }
                    if i == 3 { s.row_start = 1; s.col_span = 2; }
                    if i == 4 { s.col_start = -2; s.row_span = 3; }
                    if mode == 32 && i == 5 {
                        s.col_start = -5;
                        s.row_start = -7;
                        s.abs_col_end = 3;
                        s.abs_row_end = -1;
                        s.position = kgpui::absolute(kgpui::percent(0.5), kgpui::percent(0.75));
                        s.offsets.left = kgpui::percent(0.1);
                    }
                }
                if variant >= 45 && variant < 49 {
                    s.align_self = if i == 1 { kgpui::Align.Center } else { kgpui::Align.Inherit };
                    if i == 4 { s.margin.top = kgpui::Length.Auto; }
                }
                if variant >= 49 && variant < 54 {
                    let ratios = [0.5 as f32, 1, 1.5, 2, 1.25, 0.75];
                    s = kgpui::Style { aspect_ratio: ratios[i], .. };
                    if variant == 49 { s.cross = 10 + i * 3; }
                    if variant == 50 { s.basis = 10 + i * 3; }
                    if variant == 51 {
                        s.position = if i % 2 == 0 { kgpui::absolute(kgpui::percent(0.25)) }
                            else { kgpui::absolute(kgpui::Length.Auto, kgpui::percent(0.25)) };
                        s.offsets.right = kgpui::px(4);
                        s.offsets.bottom = kgpui::px(7);
                    }
                    if variant == 52 { s.cross_fraction = 0.75; s.align_self = kgpui::Align.Start; }
                    if variant == 53 { s.cross_fraction = 0.25; s.cross_max = 70; s.minimum = 10; s.maximum = 80; }
                }
                if variant >= 54 {
                    s = kgpui::Style { basis: 8 + (step + i * 3) % 13, .. };
                    s.margin.top = kgpui::px(i % 3);
                    s.margin.bottom = kgpui::px((i + step) % 6);
                    if i == 1 { s.margin.top = kgpui::Length.Auto; }
                    if i == 4 { s.align_self = kgpui::Align.Center; }
                }
                if scenario >= 296 && scenario < 328 {
                    s = nested_track_item(scenario, i, step);
                } else if scenario >= 280 {
                    s = intrinsic_item(scenario, i, step);
                } else if scenario >= 272 {
                    let n = scenario % 4;
                    s = percentage_item(5, i, step);
                    if n != 1 { s.minimum = 20; s.maximum = 80; }
                    if n == 1 || n == 2 { s.cross_min = 11; s.cross_max = 63; }
                    if n == 3 { s.cross_fraction = s.fraction; s.fraction = 0; }
                } else if scenario >= 248 {
                    let n = scenario % 4;
                    if i == 0 {
                        s = kgpui::Style { cross_fraction: 0.5, rtl: percent_rtl, flow: kgpui::Flow.Row, align: kgpui::Align.Center,
                            gap: 3, inset_y: 2, basis: width * 0.5, wrap: true, wrap_reverse: n == 1, align_content: kgpui::Justify.Center, .. };
                        if scenario >= 264 {
                            s.basis = 0;
                            s.cross_fraction = 0;
                            s.fraction = 0.5;
                            if n == 3 { s.minimum = 40; s.maximum = 75; }
                        } else if n == 3 { s.cross_min = 40; s.cross_max = 75; }
                    } else {
                        s = kgpui::Style { basis: if i < 3 { 10 } else { 16 + (i * 11 + step) % 30 }, cross: 8 + (step * 13 + i * 7) % 32, .. };
                        if scenario >= 264 && i < 3 { s.basis = s.cross; s.cross = 10; }
                        if n == 2 && i >= 3 && i != 4 { s.cross = 0; s.cross_fraction = 0.375; }
                    }
                } else if scenario >= 232 {
                    s = kgpui::Style { cross_fraction: (1 + (step + i) % 4) * 0.125, basis: 24 + (step * 7 + i * 11) % 54, .. };
                    if i % 2 == 1 { s.cross_min = 12; s.cross_max = 62; }
                    if i == 4 { s.cross_fraction = 0; s.cross = 22; }
                } else if scenario >= 216 {
                    s = percentage_item(scenario % 8, i, step);
                } else if scenario >= 152 {
                    let n = scenario % 4;
                    if i == 0 {
                        s = kgpui::Style { rtl: nested_rtl, flow: kgpui::Flow.Row, align: if n == 2 { kgpui::Align.Center } else { kgpui::Align.Baseline }, basis: width * 0.5, gap: 3, inset_x: 2, inset_y: 2, wrap: true, wrap_reverse: n == 1, .. };
                        if scenario >= 200 {
                            s.basis = if n < 2 { 0 } else { 60 + step % 80 };
                            s.align_content = kgpui::Justify.Center;
                        } else if scenario >= 192 {
                            s.flow = kgpui::Flow.Grid { 2, 39 };
                            s.wrap = false;
                            s.wrap_reverse = false;
                            s.cross = if n == 0 { 0 } else { 60 + step % 80 };
                            s.align_content = justifications[step % 6];
                        } else if scenario >= 176 {
                            s.flow = kgpui::Flow.Column;
                            s.align = kgpui::Align.Center;
                            s.cross = if scenario % 8 < 2 { 0 } else { 30 + step * 37 % 120 };
                            s.reverse = scenario % 2 == 1;
                            s.wrap = scenario % 8 >= 4;
                            s.wrap_reverse = scenario % 8 >= 6;
                            s.justify = justifications[step % 6];
                            s.align_content = kgpui::Justify.Stretch;
                        } else if scenario >= 160 {
                            s.cross = 30 + step * 37 % 120;
                            if n == 1 { s.inset_y = 4 + step % 6; }
                            s.wrap = scenario % 8 < 6;
                            s.wrap_reverse = s.wrap && scenario % 8 >= 3;
                            s.align_content = if step % 7 == 6 { kgpui::Justify.Stretch } else { justifications[step % 7] };
                        }
                    } else {
                        s = kgpui::Style { basis: if i < 3 { 10 } else { 16 + (i * 11 + step) % 30 }, cross: 8 + (step * 13 + i * 7) % 32, .. };
                        if scenario >= 200 {
                            if scenario >= 208 {
                                if i >= 3 { s.basis = 5 + (i * 19 + step) % 55; }
                                s.cross = 4 + (step * 17 + i * 11) % 40;
                            }
                            if i < 3 { s.basis = s.cross; s.cross = 10; }
                        } else if scenario >= 192 && i >= 3 {
                            s.basis = s.cross;
                            s.cross = 0;
                            if n == 2 && i == 3 { s.row_start = 2; }
                            if n == 3 && i == 3 { s.align_self = kgpui::Align.Center; }
                            if n == 1 && i == 3 { s.margin.top = kgpui::Length.Auto; }
                        } else if scenario >= 176 && i >= 3 {
                            let w = s.basis;
                            s.basis = s.cross;
                            s.cross = w;
                            s.margin.top = kgpui::px(i - 2);
                            s.margin.bottom = kgpui::px(step % 4);
                            if i == 4 && step % 5 == 0 { s.margin.top = kgpui::Length.Auto; }
                        } else if n == 3 && i >= 3 {
                            s.margin.top = kgpui::px(i - 2);
                            s.margin.bottom = kgpui::px(step % 4);
                            if i == 3 { s.align_self = kgpui::Align.Center; }
                        }
                    }
                } else if scenario >= 144 {
                    let n = scenario % 4;
                    if n == 2 && i == 1 { s.col_start = 5; s.row_start = 4; }
                    if n == 3 && i == 5 {
                        s = kgpui::Style { abs_col_end: 4, abs_row_end: 3, col_start: 2, row_start: 1, position: kgpui::absolute(), .. };
                        s.offsets = kgpui::Insets { kgpui::px(0), kgpui::px(0), kgpui::px(0), kgpui::px(0) };
                    }
                } else if scenario >= 128 {
                    let n = scenario % 8;
                    let axis = i % 3 + 1;
                    let across = i / 3 + 1;
                    let span = if i >= 3 || n == 0 || n == 6 { 1 } else if i == 0 && n == 5 { 3 } else if i < 2 { 2 } else { 1 };
                    let extent = if i >= 3 { 0 } else if i == 2 { 8 + step % 41 } else { 30 + (step * 7 + i * 17) % 106 };
                    let before = if i < 3 { step % 5 } else { 0 };
                    if n >= 6 {
                        s = kgpui::Style { row_start: axis, col_start: across, row_span: span, basis: extent, .. };
                        s.margin.top = kgpui::px(before);
                    } else {
                        s = kgpui::Style { col_start: axis, row_start: across, col_span: span, cross: extent, .. };
                        s.margin.left = kgpui::px(before);
                    }
                } else if scenario >= 120 {
                    let n = scenario % 4;
                    s = kgpui::Style { basis: 5 + (step * 7 + i * 13) % 31, .. };
                    if n > 0 && i == 0 { s.row_span = if n == 1 { 2 } else { 3 }; s.basis = 30 + step % 100; }
                    if n >= 2 && i == 1 { s.row_span = 2; s.basis = 35 + step % 40; }
                    if i == 4 { s.basis = 0; }
                }
                var owner = root;
                if scenario >= 296 && scenario < 328 {
                    if scenario % 8 < 4 {
                        if i >= 2 { owner = if i < 4 { root + 1 } else { root + 2 }; }
                    } else if i >= 3 { owner = if i == 3 { root + 1 } else { root + 4 }; }
                } else if ((scenario >= 152 && scenario < 216) || (scenario >= 248 && scenario < 272) || scenario >= 280) && i >= 3 { owner = root + 1; }
                let child = tree.add(owner, i + 21, s);
                if scenario >= 296 && scenario < 328 && scenario % 8 >= 6 && i == 0 {
                    assert(tree.grid_columns(child, [kgpui::auto_track(), kgpui::fixed_track(9)]));
                    assert(tree.grid_rows(child, [kgpui::auto_track()]));
                }
            }
            tree.layout(kgpui::Rect { 0, 0, width + 6, width + 6 });
            for i in 7 {
                let r = tree.nodes[root + i].bounds;
                print(mode_id, " ", step, " ", i, " ", r.x, " ", r.y, " ", r.w, " ", r.h);
            }
        }
    }
}

fn percentage_item(n: i64, i: i64, step: i64) -> kgpui::Style {
    let part = (1 + (step + i) % 5) * 0.25;
    var s = kgpui::Style { fraction: part, .. };
    if n == 1 || n == 2 || n == 3 || n == 7 {
        s.cross_fraction = (1 + (step + i) % 3) * 0.25;
        s.justify_self = kgpui::Align.Center;
        s.align_self = if n == 2 { kgpui::Align.End } else { kgpui::Align.Center };
    }
    if n == 2 || n == 7 {
        s.minimum = 13; s.maximum = 54;
        s.cross_min = 9; s.cross_max = 45;
    }
    if n == 3 || n == 7 {
        s.margin.top = if i % 2 == 0 { kgpui::Length.Auto } else { kgpui::percent(0.0625) };
        s.margin.bottom = kgpui::px(2);
        s.margin.left = kgpui::px(3);
    }
    if n == 4 && i == 0 { s.row_span = 2; }
    if n == 5 { s.aspect_ratio = 1.5; }
    if n == 6 {
        if i % 3 == 0 { s.fraction = 0; s.basis = 27 + step % 60; }
        else { s.minimum = 9; }
    }
    s
}

fn intrinsic_item(scenario: i64, i: i64, step: i64) -> kgpui::Style {
    let n = scenario % 8;
    if i == 0 {
        var s = kgpui::Style { rtl: (scenario >= 288 && scenario < 296) || scenario >= 336, col_start: 1, row_start: 1, col_span: if scenario >= 328 || n >= 4 { 2 } else { 1 },
            flow: kgpui::Flow.Row, align: kgpui::Align.Start, gap: 3, inset_x: 2, inset_y: 2, wrap: true, wrap_reverse: n == 3 || n == 7, .. };
        if n == 3 || n == 7 { s.margin.left = kgpui::px(5); s.margin.right = kgpui::px(3); }
        return s;
    }
    if i == 1 {
        return kgpui::Style { col_start: 2, row_start: 2, basis: 14, cross: if n == 4 { 0 } else { 12 + step % 35 }, .. };
    }
    if i == 2 { return kgpui::Style { col_start: 3, row_start: 1, .. }; }
    kgpui::Style { basis: 15 + (i * 17 + step) % 41, cross: 10 + (i * 7 + step) % 20, .. }
}

fn nested_track_item(scenario: i64, i: i64, step: i64) -> kgpui::Style {
    let n = scenario % 8;
    let rtl = ((scenario >= 304 && scenario < 312) || scenario >= 320);
    if n >= 4 && i == 0 {
        return kgpui::Style { rtl: rtl, flow: if n >= 6 { kgpui::Flow.Grid { 2, 10 } } else { kgpui::Flow.Column },
            justify: kgpui::Justify.Stretch, gap: 3, inset_x: 2, inset_y: 3, .. };
    }
    if (n < 4 && i < 2) || (n >= 4 && i == 3) {
        var s = kgpui::Style { rtl: rtl, flow: kgpui::Flow.Row, align: kgpui::Align.Start, gap: 2, inset_x: 1, inset_y: 1, wrap: true, .. };
        if n == 2 { s.margin.left = kgpui::px(3); s.margin.right = kgpui::px(1); }
        if n == 3 && i == 0 { s.cross_max = 57; }
        return s;
    }
    if n >= 4 && i < 3 { return kgpui::Style { basis: 16, .. }; }
    kgpui::Style { basis: 12 + (step * 7 + i * 19) % 49, cross: 11 + (step + i * 5) % 23, .. }
}
