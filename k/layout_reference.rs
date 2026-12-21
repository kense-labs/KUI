// Test-only Taffy oracle. No Rust dependency in the K runtime.
use taffy::prelude::*;

fn size<T>(main: T, cross: T, row: bool) -> Size<T> {
    if row {
        Size {
            width: main,
            height: cross,
        }
    } else {
        Size {
            width: cross,
            height: main,
        }
    }
}
fn container(inset: f32) -> Style {
    Style {
        flex_direction: FlexDirection::Column,
        flex_shrink: 0.,
        padding: Rect {
            left: length(inset),
            right: length(inset),
            top: length(inset),
            bottom: length(inset),
        },
        position: Position::Relative,
        ..Default::default()
    }
}
fn main() -> Result<(), taffy::TaffyError> {
    use JustifyContent as J;
    let align = [
        J::START,
        J::CENTER,
        J::END,
        J::SPACE_BETWEEN,
        J::SPACE_AROUND,
        J::SPACE_EVENLY,
    ];
    for mode_id in 0..360 {
        let scenario = if mode_id >= 344 {
            mode_id - 64
        } else {
            mode_id
        };
        let nested_rtl =
            matches!(scenario, 156..=159 | 168..=175 | 184..=191 | 196..=199 | 204..=207 | 212..);
        let variant = if scenario >= 112 { 4 } else { scenario % 56 };
        let split = variant >= 34;
        let modes = [
            0, 3, 5, 8, 11, 13, 23, 25, 29, 32, 33, 0, 3, 8, 11, 0, 0, 0, 4, 0, 4, 4,
        ];
        let mode = if split { modes[variant - 34] } else { variant };
        for step in 0..256 {
            let mut tree: TaffyTree<()> = TaffyTree::new();
            tree.disable_rounding();
            let width = (if scenario >= 208 {
                35 + step * 29 % 261
            } else {
                60 + step * 71 % 401
            }) as f32;
            let gap = (step % 6) as f32;
            let grid = mode == 4 || mode == 13 || (mode >= 17 && mode <= 19) || mode >= 23;
            let row = variant != 53 && step % 2 == 0 || mode == 5;
            let mut children = vec![];
            for i in 0..6 {
                let mut s = Style {
                    flex_basis: length((10 + (step * 11 + i * 23) % 75) as f32),
                    size: size(auto(), length((12 + i * 3) as f32), row),
                    flex_grow: if mode == 2 {
                        0.125
                    } else {
                        ((i + step) % 3) as f32
                    },
                    flex_shrink: if mode == 2 {
                        0.0625
                    } else {
                        ((i + 1) % 3) as f32
                    },
                    position: Position::Relative,
                    ..Default::default()
                };
                if mode == 1 || mode == 3 {
                    let min = 10 + (step + i * 17) % 30;
                    s.min_size = size(length(min as f32), auto(), row);
                    s.max_size = size(length((min + 13 + i * 4) as f32), auto(), row);
                }
                if grid {
                    s = Style {
                        grid_column: span(if i == 2 { 2 } else { 1 }),
                        grid_row: span(if i == 0 { 2 } else { 1 }),
                        position: Position::Relative,
                        ..Default::default()
                    };
                }
                if mode >= 6 && !grid {
                    if i % 3 == 0 {
                        s.align_self = Some(AlignSelf::FLEX_START);
                    }
                    if i % 3 == 1 {
                        s.align_self = Some(AlignSelf::FLEX_END);
                    }
                    if i == 5 {
                        s.size = Size::auto();
                        s.align_self = Some(AlignSelf::STRETCH);
                    }
                }
                if mode >= 10 {
                    s.margin = Rect {
                        left: length(i as f32 - 2.),
                        right: length((step % 4) as f32),
                        top: length((i % 3) as f32),
                        bottom: length(4.),
                    };
                }
                if mode == 12 {
                    if i % 2 == 0 {
                        s.margin.left = auto();
                    }
                    if i % 3 == 0 {
                        s.margin.top = auto();
                    }
                    if i == 3 {
                        s.margin.bottom = auto();
                    }
                    if i == 4 {
                        s.margin.right = auto();
                    }
                }
                if mode == 15 {
                    s.margin.right = percent(0.03);
                    s.margin.top = percent(0.02);
                    s.inset.right = percent(0.1);
                    s.inset.top = length(i as f32 - 2.);
                }
                if (mode == 14 || mode == 16) && i % 2 == 1 {
                    s.position = Position::Absolute;
                    s.size = Size {
                        width: percent(0.25),
                        height: length(13.),
                    };
                    if i == 1 {
                        s.inset.right = length(7.);
                        s.inset.bottom = percent(0.1);
                    }
                    if i == 3 {
                        s.size = Size::auto();
                        s.inset = Rect {
                            left: length(3.),
                            right: percent(0.25),
                            top: length(4.),
                            bottom: length(7.),
                        };
                    }
                }
                if mode == 17 || mode == 18 || mode >= 23 {
                    if i == 1 || i == 4 {
                        s.grid_column = line((1 + (step + i) % 3) as i16);
                    }
                    if i == 1 || i == 5 {
                        s.grid_row = line((1 + (step + i) % 4) as i16);
                    }
                    if i == 3 && step % 2 == 0 {
                        s.grid_column = line(-2);
                    }
                }
                if mode == 19 {
                    s.size = Size {
                        width: length(7. + i as f32),
                        height: length(10.),
                    };
                    s.justify_self = Some(AlignSelf::CENTER);
                    s.align_self = Some(AlignSelf::END);
                    if i % 2 == 0 {
                        s.margin.left = auto();
                    }
                }
                if mode == 20 {
                    s.flex_grow = 0.125;
                    s.flex_shrink = 0.0625;
                }
                if mode == 21 || mode == 22 {
                    s.position = Position::Absolute;
                    s.size = Size {
                        width: length(16.),
                        height: percent(0.4),
                    };
                    s.inset = Rect {
                        left: length(1.),
                        right: length(3.),
                        top: length(4.),
                        bottom: length(5.),
                    };
                    if mode == 21 {
                        s.margin.left = auto();
                        if i % 2 == 1 {
                            s.margin.right = auto();
                        }
                        s.margin.top = auto();
                        s.margin.bottom = auto();
                    } else {
                        s.justify_self = Some(AlignSelf::CENTER);
                        if i % 2 == 1 {
                            s.align_self = Some(AlignSelf::CENTER);
                        }
                    }
                }
                if mode >= 25 && mode <= 28 && (mode != 28 || i % 2 == 1) {
                    let lines = [0, 1, 2, 3, 4, -1, -2, -4, 7, -7];
                    let at = |index: usize| -> GridPlacement {
                        let n = lines[index % 10];
                        if n == 0 { auto() } else { line(n) }
                    };
                    s.position = Position::Absolute;
                    s.grid_column = Line {
                        start: at(step + i),
                        end: at(step / 10 + i),
                    };
                    s.grid_row = Line {
                        start: at(step * 3 + i),
                        end: at(step / 10 + i + 3),
                    };
                    s.size = Size {
                        width: percent(0.5),
                        height: percent(0.25),
                    };
                    if mode == 25 {
                        s.inset.right = length(2.);
                        s.inset.bottom = percent(0.1);
                    } else if mode == 26 {
                        s.size = Size::auto();
                        s.inset = Rect {
                            left: length(2.),
                            right: percent(0.1),
                            top: length(1.),
                            bottom: length(3.),
                        };
                    } else if mode == 27 {
                        s.justify_self = Some(JustifySelf::CENTER);
                        s.align_self = Some(AlignSelf::END);
                    } else {
                        s.grid_column = Line {
                            start: line((1 + step % 3) as i16),
                            end: span(2),
                        };
                        s.grid_row = Line {
                            start: span(3),
                            end: line(-1),
                        };
                    }
                }
                if mode >= 29 {
                    s = Style {
                        position: Position::Relative,
                        ..Default::default()
                    };
                    if i == 0 {
                        s.grid_column = line(-5 - (step % 4) as i16);
                        s.grid_row = line(-7 - (step % 3) as i16);
                    }
                    if i == 1 {
                        s.grid_column = line(4 + (step % 3) as i16);
                        s.grid_row = line(6 + (step % 4) as i16);
                    }
                    if i == 2 {
                        s.grid_column = span(4 + (step % 5) as u16);
                        s.grid_row = span(2);
                    }
                    if i == 3 {
                        s.grid_row = line(1);
                        s.grid_column = span(2);
                    }
                    if i == 4 {
                        s.grid_column = line(-2);
                        s.grid_row = span(3);
                    }
                    if mode == 32 && i == 5 {
                        s.position = Position::Absolute;
                        s.grid_column = Line {
                            start: line(-5),
                            end: line(3),
                        };
                        s.grid_row = Line {
                            start: line(-7),
                            end: line(-1),
                        };
                        s.size = Size {
                            width: percent(0.5),
                            height: percent(0.75),
                        };
                        s.inset.left = percent(0.1);
                    }
                }
                if variant >= 45 && variant < 49 {
                    s.align_self = if i == 1 {
                        Some(AlignSelf::CENTER)
                    } else {
                        None
                    };
                    if i == 4 {
                        s.margin.top = auto();
                    }
                }
                if variant >= 49 && variant < 54 {
                    let ratios = [0.5, 1., 1.5, 2., 1.25, 0.75];
                    s = Style {
                        aspect_ratio: Some(ratios[i]),
                        flex_shrink: 0.,
                        position: Position::Relative,
                        ..Default::default()
                    };
                    let px = length((10 + i * 3) as f32);
                    if variant == 49 {
                        s.size = size(auto(), px, row);
                    }
                    if variant == 50 {
                        s.size = size(px, auto(), row);
                    }
                    if variant == 51 {
                        s.position = Position::Absolute;
                        s.size = size(percent(0.25), auto(), i % 2 == 0);
                        s.inset.right = length(4.);
                        s.inset.bottom = length(7.);
                    }
                    if variant == 52 {
                        s.size.width = percent(0.75);
                        s.align_self = Some(AlignSelf::START);
                    }
                    if variant == 53 {
                        s.size.width = percent(0.25);
                        s.max_size.width = length(70.);
                        s.min_size.height = length(10.);
                        s.max_size.height = length(80.);
                    }
                }
                if variant >= 54 {
                    s = Style {
                        position: Position::Relative,
                        ..Default::default()
                    };
                    s.size.height = length((8 + (step + i * 3) % 13) as f32);
                    s.margin.top = length((i % 3) as f32);
                    s.margin.bottom = length(((i + step) % 6) as f32);
                    if i == 1 {
                        s.margin.top = auto();
                    }
                    if i == 4 {
                        s.align_self = Some(AlignSelf::CENTER);
                    }
                }
                if (296..328).contains(&scenario) {
                    s = nested_track_item(scenario, i, step);
                } else if scenario >= 280 {
                    s = intrinsic_item(scenario, i, step);
                } else if scenario >= 272 {
                    let n = scenario % 4;
                    s = percentage_item(5, i, step);
                    if n != 1 {
                        s.min_size.height = length(20.);
                        s.max_size.height = length(80.);
                    }
                    if n == 1 || n == 2 {
                        s.min_size.width = length(11.);
                        s.max_size.width = length(63.);
                    }
                    if n == 3 {
                        s.size.width = s.size.height;
                        s.size.height = auto();
                    }
                } else if scenario >= 248 {
                    let n = scenario % 4;
                    s = Style {
                        flex_shrink: 0.,
                        ..Default::default()
                    };
                    if i == 0 {
                        if (256..264).contains(&scenario) || scenario >= 268 {
                            s.direction = taffy::style::Direction::Rtl;
                        }
                        s.flex_wrap = if n == 1 {
                            FlexWrap::WrapReverse
                        } else {
                            FlexWrap::Wrap
                        };
                        s.size = Size {
                            width: length(width * 0.5),
                            height: percent(0.5),
                        };
                        s.align_items = AlignItems::CENTER;
                        s.align_content = J::CENTER;
                        s.gap = Size {
                            width: length(3.),
                            height: length(3.),
                        };
                        s.padding.top = length(2.);
                        s.padding.bottom = length(2.);
                        if scenario >= 264 {
                            s.size.width = auto();
                        }
                        if n == 3 {
                            s.min_size.height = length(40.);
                            s.max_size.height = length(75.);
                        }
                    } else {
                        s.size.width = length(if i < 3 {
                            10.
                        } else {
                            (16 + (i * 11 + step) % 30) as f32
                        });
                        s.size.height = if n == 2 && i >= 3 && i != 4 {
                            percent(0.375)
                        } else {
                            length((8 + (step * 13 + i * 7) % 32) as f32)
                        };
                    }
                } else if scenario >= 232 {
                    let horizontal = scenario % 8 < 4;
                    let cross = if i == 4 {
                        length(22.)
                    } else {
                        percent((1 + (step + i) % 4) as f32 * 0.125)
                    };
                    s = Style {
                        size: size(
                            length((24 + (step * 7 + i * 11) % 54) as f32),
                            cross,
                            horizontal,
                        ),
                        flex_shrink: 0.,
                        ..Default::default()
                    };
                    if i % 2 == 1 {
                        s.min_size = size(auto(), length(12.), horizontal);
                        s.max_size = size(auto(), length(62.), horizontal);
                    }
                } else if scenario >= 216 {
                    s = percentage_item(scenario % 8, i, step);
                } else if scenario >= 152 {
                    let n = scenario % 4;
                    s = Style {
                        flex_shrink: 0.,
                        ..Default::default()
                    };
                    if i == 0 {
                        if nested_rtl {
                            s.direction = taffy::style::Direction::Rtl;
                        }
                        s.size.width = length(width * 0.5);
                        s.gap = Size {
                            width: length(3.),
                            height: length(3.),
                        };
                        s.padding = Rect {
                            left: length(2.),
                            right: length(2.),
                            top: length(2.),
                            bottom: length(2.),
                        };
                        s.align_items = if n == 2 {
                            AlignItems::CENTER
                        } else {
                            AlignItems::BASELINE
                        };
                        s.flex_wrap = if n == 1 {
                            FlexWrap::WrapReverse
                        } else {
                            FlexWrap::Wrap
                        };
                        if scenario >= 200 {
                            s.size.width = auto();
                            if n >= 2 {
                                s.size.height = length((60 + step % 80) as f32);
                            }
                            s.align_content = J::CENTER;
                        } else if scenario >= 192 {
                            s.display = Display::Grid;
                            s.grid_template_columns = vec![minmax(length(0.), fr(1.)); 2];
                            s.grid_auto_rows = vec![length(39.)];
                            if n != 0 {
                                s.size.height = length((60 + step % 80) as f32);
                            }
                            s.align_content = align[step % 6];
                        } else if scenario >= 176 {
                            s.flex_direction = if scenario % 2 == 1 {
                                FlexDirection::ColumnReverse
                            } else {
                                FlexDirection::Column
                            };
                            s.align_items = AlignItems::CENTER;
                            if scenario % 8 >= 2 {
                                s.size.height = length((30 + step * 37 % 120) as f32);
                            }
                            s.flex_wrap = match scenario % 8 {
                                0..=3 => FlexWrap::NoWrap,
                                4..=5 => FlexWrap::Wrap,
                                _ => FlexWrap::WrapReverse,
                            };
                            s.justify_content = [
                                J::FLEX_START,
                                J::CENTER,
                                J::FLEX_END,
                                J::SPACE_BETWEEN,
                                J::SPACE_AROUND,
                                J::SPACE_EVENLY,
                            ][step % 6];
                            s.align_content = J::STRETCH;
                        } else if scenario >= 160 {
                            s.size.height = length((30 + step * 37 % 120) as f32);
                            if n == 1 {
                                s.padding.top = length((4 + step % 6) as f32);
                                s.padding.bottom = s.padding.top;
                            }
                            s.flex_wrap = match scenario % 8 {
                                0..=2 => FlexWrap::Wrap,
                                3..=5 => FlexWrap::WrapReverse,
                                _ => FlexWrap::NoWrap,
                            };
                            s.align_content = [
                                J::FLEX_START,
                                J::CENTER,
                                J::FLEX_END,
                                J::SPACE_BETWEEN,
                                J::SPACE_AROUND,
                                J::SPACE_EVENLY,
                                J::STRETCH,
                            ][step % 7];
                        }
                    } else {
                        s.size.width = length(if i < 3 {
                            10.
                        } else {
                            (16 + (i * 11 + step) % 30) as f32
                        });
                        s.size.height = length((8 + (step * 13 + i * 7) % 32) as f32);
                        if scenario >= 208 {
                            if i >= 3 {
                                s.size.width = length((5 + (i * 19 + step) % 55) as f32);
                            }
                            s.size.height = length((4 + (step * 17 + i * 11) % 40) as f32);
                        } else if (192..200).contains(&scenario) && i >= 3 {
                            s.size.width = auto();
                            if n == 2 && i == 3 {
                                s.grid_row = line(2);
                            }
                            if n == 3 && i == 3 {
                                s.align_self = Some(AlignSelf::CENTER);
                            }
                            if n == 1 && i == 3 {
                                s.margin.top = auto();
                            }
                        } else if (176..192).contains(&scenario) && i >= 3 {
                            s.margin.top = length((i - 2) as f32);
                            s.margin.bottom = length((step % 4) as f32);
                            if i == 4 && step % 5 == 0 {
                                s.margin.top = auto();
                            }
                        } else if scenario < 176 && n == 3 && i >= 3 {
                            s.margin.top = length((i - 2) as f32);
                            s.margin.bottom = length((step % 4) as f32);
                            if i == 3 {
                                s.align_self = Some(AlignSelf::CENTER);
                            }
                        }
                    }
                } else if scenario >= 144 {
                    let n = scenario % 4;
                    if n == 2 && i == 1 {
                        s.grid_column = line(5);
                        s.grid_row = line(4);
                    }
                    if n == 3 && i == 5 {
                        s = Style::default();
                        s.position = Position::Absolute;
                        s.grid_column = Line {
                            start: line(2),
                            end: line(4),
                        };
                        s.grid_row = Line {
                            start: line(1),
                            end: line(3),
                        };
                        s.inset = Rect {
                            left: zero(),
                            right: zero(),
                            top: zero(),
                            bottom: zero(),
                        };
                    }
                } else if scenario >= 128 {
                    let n = scenario % 8;
                    let start = (i % 3 + 1) as i16;
                    let across = (i / 3 + 1) as i16;
                    let count = if i >= 3 || n == 0 || n == 6 {
                        1
                    } else if i == 0 && n == 5 {
                        3
                    } else if i < 2 {
                        2
                    } else {
                        1
                    };
                    let extent = if i >= 3 {
                        auto()
                    } else if i == 2 {
                        length((8 + step % 41) as f32)
                    } else {
                        length((30 + (step * 7 + i * 17) % 106) as f32)
                    };
                    let before = length(if i < 3 { (step % 5) as f32 } else { 0. });
                    let placement = Line {
                        start: line(start),
                        end: span(count),
                    };
                    s = Style::default();
                    if n >= 6 {
                        s.grid_row = placement;
                        s.grid_column = line(across);
                        s.margin.top = before;
                        s.size.height = extent;
                    } else {
                        s.grid_column = placement;
                        s.grid_row = line(across);
                        s.margin.left = before;
                        s.size.width = extent;
                    }
                } else if scenario >= 120 {
                    let n = scenario % 4;
                    s = Style::default();
                    s.size.height = length((5 + (step * 7 + i * 13) % 31) as f32);
                    if n > 0 && i == 0 {
                        s.grid_row = span(if n == 1 { 2 } else { 3 });
                        s.size.height = length((30 + step % 100) as f32);
                    }
                    if n >= 2 && i == 1 {
                        s.grid_row = span(2);
                        s.size.height = length((35 + step % 40) as f32);
                    }
                    if i == 4 {
                        s.size.height = auto();
                    }
                }
                children.push(tree.new_leaf(s)?);
            }
            let mut style = Style {
                min_size: Size {
                    width: zero(),
                    height: zero(),
                },
                flex_direction: if row {
                    FlexDirection::Row
                } else {
                    FlexDirection::Column
                },
                flex_shrink: 0.,
                flex_basis: if mode == 5 || (120..144).contains(&scenario) {
                    auto()
                } else {
                    length(width)
                },
                flex_wrap: if mode == 3 || mode == 5 {
                    FlexWrap::Wrap
                } else {
                    FlexWrap::NoWrap
                },
                gap: Size {
                    width: length(gap),
                    height: length(gap),
                },
                align_content: AlignContent::START,
                align_items: AlignItems::CENTER,
                justify_content: align[(step / 2) % 6],
                position: Position::Relative,
                ..Default::default()
            };
            if grid {
                style.display = Display::Grid;
                if mode == 18 {
                    style.grid_auto_flow = GridAutoFlow::RowDense;
                }
                style.align_items = Default::default();
                style.justify_content = Default::default();
                style.grid_template_columns = vec![
                    length(19.),
                    minmax(length(20.), fr(1.)),
                    minmax(length(12.), fr(2.)),
                ];
                if scenario >= 144 {
                    let n = scenario % 4;
                    style.justify_content = align[(step / 2) % 6];
                    style.align_content = align[(step / 12) % 6];
                    style.grid_template_columns = vec![length(28.), length(34.), length(42.)];
                    if n > 0 {
                        style.grid_template_rows = vec![length(21.), length(37.), length(29.)];
                    }
                    if n == 2 {
                        style.grid_auto_columns = vec![length(13.), length(17.)];
                    }
                } else if scenario >= 128 {
                    let n = scenario % 8;
                    style.justify_content = JustifyContent::STRETCH;
                    if n >= 6 {
                        style.grid_template_rows = vec![auto(), minmax(length(8.), fr(1.)), auto()];
                    } else {
                        style.grid_template_columns = vec![
                            if n == 5 { length(19.) } else { auto() },
                            if matches!(n, 2 | 3 | 5) {
                                auto()
                            } else {
                                minmax(length(8.), fr(if n == 4 { 0.5 } else { 1. }))
                            },
                            if n == 2 || n == 5 {
                                minmax(length(8.), fr(1.))
                            } else {
                                auto()
                            },
                        ];
                    }
                } else if scenario >= 120 {
                    style.grid_template_rows = vec![
                        minmax(length(6.), fr(1.)),
                        minmax(length(12.), fr(2.)),
                        if scenario % 4 == 3 {
                            length(19.)
                        } else {
                            minmax(length(4.), fr(1.))
                        },
                    ];
                } else if scenario >= 112 {
                    let n = scenario % 4;
                    let first = [0.125, 0.25, 0.5, 0.75][n];
                    let second = [0.25, 0.5, 0.5, 0.75][n];
                    style.grid_template_columns = vec![
                        length(19.),
                        minmax(length(20.), fr(first)),
                        minmax(length(12.), fr(second)),
                    ];
                }
                if mode >= 23 {
                    style.grid_template_rows = vec![length(25.); 5];
                    style.grid_auto_flow = if mode >= 25 {
                        GridAutoFlow::Row
                    } else if mode == 23 {
                        GridAutoFlow::Column
                    } else {
                        GridAutoFlow::ColumnDense
                    };
                }
                style.grid_auto_rows = vec![length(25.)];
                if mode >= 29 {
                    style.grid_auto_columns = vec![length(11.), length(16.), length(21.)];
                    style.grid_auto_rows = vec![length(12.), length(18.)];
                    if mode == 30 {
                        style.grid_auto_flow = GridAutoFlow::RowDense;
                    }
                    if mode == 31 {
                        style.grid_auto_flow = GridAutoFlow::Column;
                    }
                    if mode == 33 {
                        style.grid_auto_columns = vec![minmax(length(8.), fr(1.)), length(17.)];
                    }
                }
            }
            if mode >= 6 && !grid {
                let relative = [
                    J::FLEX_START,
                    J::CENTER,
                    J::FLEX_END,
                    J::SPACE_BETWEEN,
                    J::SPACE_AROUND,
                    J::SPACE_EVENLY,
                ];
                style.justify_content = relative[(step / 2) % 6];
                if mode == 6 || mode == 8 || mode == 10 || mode == 11 {
                    style.flex_direction = if row {
                        FlexDirection::RowReverse
                    } else {
                        FlexDirection::ColumnReverse
                    };
                }
                if (7..=9).contains(&mode) || mode == 11 || mode == 16 {
                    style.flex_wrap = if mode == 7 || mode == 16 {
                        FlexWrap::Wrap
                    } else {
                        FlexWrap::WrapReverse
                    };
                    style.align_content = if mode == 9 {
                        J::STRETCH
                    } else {
                        relative[(step / 4) % 6]
                    };
                }
            }
            if variant >= 45 && variant < 49 {
                style.align_items = AlignItems::BASELINE;
            }
            if variant >= 54 {
                style.align_items = AlignItems::BASELINE;
            }
            if variant == 55 {
                style.grid_auto_rows = vec![auto()];
            }
            if split {
                style.gap.width = if step % 4 < 2 {
                    percent(0.03125)
                } else {
                    length(0.)
                };
                style.gap.height = if step % 8 < 4 {
                    length(7.)
                } else {
                    percent(0.0625)
                };
            }
            if (56..112).contains(&scenario)
                || (116..120).contains(&scenario)
                || (124..128).contains(&scenario)
                || (136..144).contains(&scenario)
                || scenario >= 148
            {
                style.direction = taffy::style::Direction::Rtl;
            }
            let root = if (296..328).contains(&scenario) {
                let n = scenario % 8;
                let mut grid = Style {
                    display: Display::Grid,
                    flex_shrink: 0.,
                    gap: Size {
                        width: length(gap),
                        height: length(gap),
                    },
                    grid_template_columns: vec![
                        auto(),
                        if n < 4 { auto() } else { length(17.) },
                        if n % 2 == 1 {
                            minmax(length(7.), fr(0.5))
                        } else {
                            minmax(length(11.), fr(1.))
                        },
                    ],
                    grid_template_rows: vec![auto()],
                    ..Default::default()
                };
                if scenario >= 312 {
                    grid.grid_template_columns[0] = if n % 2 == 0 {
                        min_content()
                    } else {
                        max_content()
                    };
                    if n == 2 {
                        grid.grid_template_columns[1] = max_content();
                    }
                    if n == 3 {
                        grid.grid_template_columns[1] = min_content();
                    }
                }
                if (304..312).contains(&scenario) || scenario >= 320 {
                    grid.direction = taffy::style::Direction::Rtl;
                }
                if n < 4 {
                    tree.set_children(children[0], &children[2..4])?;
                    tree.set_children(children[1], &children[4..])?;
                    tree.new_with_children(grid, &children[..2])?
                } else {
                    tree.set_children(children[0], &children[3..4])?;
                    tree.set_children(children[3], &children[4..])?;
                    tree.new_with_children(grid, &children[..3])?
                }
            } else if scenario >= 280 {
                let n = scenario % 8;
                let mut grid = Style {
                    display: Display::Grid,
                    flex_shrink: 0.,
                    gap: Size {
                        width: length(gap),
                        height: length(gap),
                    },
                    grid_template_columns: vec![
                        auto(),
                        if n == 1 || n == 3 || n >= 4 {
                            auto()
                        } else {
                            length(17.)
                        },
                        if n == 2 || n == 6 {
                            minmax(length(7.), fr(0.5))
                        } else {
                            minmax(length(11.), fr(1.))
                        },
                    ],
                    grid_template_rows: vec![auto(), auto()],
                    ..Default::default()
                };
                if mode_id >= 344 {
                    grid.align_content = AlignContent::STRETCH;
                    let ratio = (step % 15) as f32 * 0.1;
                    grid.grid_template_columns[n % 2] = percent(ratio);
                    grid.grid_template_rows[(n % 4) / 2] = percent(ratio);
                    if n >= 4 {
                        grid.size.height = length(width);
                    }
                }
                if scenario >= 328 {
                    grid.grid_template_columns[0] = match n {
                        0 | 3 | 4 | 7 => min_content(),
                        1 | 2 | 6 => max_content(),
                        _ => auto(),
                    };
                    if matches!(n, 3 | 5 | 6) {
                        grid.grid_template_columns[1] = min_content();
                    }
                    if n == 7 {
                        grid.grid_template_columns[1] = max_content();
                    }
                }
                if (288..296).contains(&scenario) || scenario >= 336 {
                    grid.direction = taffy::style::Direction::Rtl;
                }
                tree.set_children(children[0], &children[3..])?;
                tree.new_with_children(grid, &children[..3])?
            } else if (248..272).contains(&scenario) {
                let mut flex = Style {
                    flex_shrink: 0.,
                    align_items: AlignItems::BASELINE,
                    gap: Size {
                        width: length(2.),
                        height: length(2.),
                    },
                    ..Default::default()
                };
                flex.padding.top = length(3.);
                flex.padding.bottom = length(3.);
                if scenario % 8 < 4 {
                    flex.size.height = length(width);
                }
                if (256..264).contains(&scenario) || scenario >= 268 {
                    flex.direction = taffy::style::Direction::Rtl;
                }
                if scenario >= 264 {
                    flex.display = Display::Grid;
                    flex.align_items = AlignItems::STRETCH;
                    flex.size.height = if scenario % 4 == 1 {
                        length(width)
                    } else {
                        auto()
                    };
                    flex.grid_template_columns =
                        vec![minmax(length(0.), fr(1.)), length(10.), length(10.)];
                    flex.grid_template_rows = if scenario % 4 == 1 {
                        vec![minmax(length(0.), fr(1.))]
                    } else {
                        vec![auto()]
                    };
                }
                tree.set_children(children[0], &children[3..])?;
                tree.new_with_children(flex, &children[..3])?
            } else if (232..248).contains(&scenario) {
                let n = scenario % 8;
                let mut flex = Style {
                    flex_shrink: 0.,
                    flex_direction: match (n < 4, n % 2) {
                        (true, 0) => FlexDirection::Row,
                        (true, _) => FlexDirection::RowReverse,
                        (false, 0) => FlexDirection::Column,
                        _ => FlexDirection::ColumnReverse,
                    },
                    flex_wrap: if n % 4 >= 2 {
                        FlexWrap::WrapReverse
                    } else {
                        FlexWrap::Wrap
                    },
                    size: Size {
                        width: auto(),
                        height: length(width),
                    },
                    padding: Rect {
                        left: length(3.),
                        right: length(3.),
                        top: length(4.),
                        bottom: length(4.),
                    },
                    gap: Size {
                        width: length(gap),
                        height: length(gap),
                    },
                    align_items: if n == 3 {
                        AlignItems::BASELINE
                    } else {
                        AlignItems::CENTER
                    },
                    align_content: [
                        J::FLEX_START,
                        J::CENTER,
                        J::FLEX_END,
                        J::SPACE_BETWEEN,
                        J::SPACE_AROUND,
                        J::SPACE_EVENLY,
                        J::STRETCH,
                    ][step % 7],
                    ..Default::default()
                };
                if scenario >= 240 {
                    flex.direction = taffy::style::Direction::Rtl;
                }
                tree.new_with_children(flex, &children)?
            } else if scenario >= 216 {
                let intrinsic = scenario < 272 && scenario % 8 == 6;
                let mut grid = Style {
                    display: Display::Grid,
                    flex_shrink: 0.,
                    gap: Size {
                        width: length(gap),
                        height: length(gap),
                    },
                    grid_template_columns: vec![
                        minmax(length(0.), fr(1.)),
                        minmax(length(0.), fr(2.)),
                        minmax(length(0.), fr(1.)),
                    ],
                    grid_template_rows: if intrinsic {
                        vec![auto(), auto()]
                    } else {
                        vec![minmax(length(0.), fr(1.)), minmax(length(0.), fr(2.))]
                    },
                    grid_auto_rows: vec![length(31.)],
                    ..Default::default()
                };
                if !intrinsic {
                    grid.size.height = length(width);
                }
                if (224..232).contains(&scenario) || scenario >= 276 {
                    grid.direction = taffy::style::Direction::Rtl;
                }
                tree.new_with_children(grid, &children)?
            } else if scenario >= 152 {
                let mut outer_style = Style {
                    flex_shrink: 0.,
                    align_items: AlignItems::BASELINE,
                    gap: Size {
                        width: length(2.),
                        height: length(2.),
                    },
                    ..Default::default()
                };
                if nested_rtl {
                    outer_style.direction = taffy::style::Direction::Rtl;
                }
                if scenario >= 200 {
                    outer_style.display = Display::Grid;
                    outer_style.grid_template_columns =
                        vec![minmax(length(0.), fr(1.)), length(10.), length(10.)];
                    outer_style.grid_template_rows = vec![auto()];
                }
                tree.set_children(children[0], &children[3..])?;
                tree.new_with_children(outer_style, &children[..3])?
            } else {
                tree.new_with_children(style, &children)?
            };
            let mut parent = root;
            let mut ancestors = vec![];
            if mode == 5 {
                for _ in 0..12 {
                    parent = tree.new_with_children(container(1.), &[parent])?;
                    ancestors.push(parent);
                }
            }
            let outer = tree.new_with_children(
                Style {
                    size: Size {
                        width: length(width + 6.),
                        height: length(width + 6.),
                    },
                    ..container(3.)
                },
                &[parent],
            )?;
            tree.compute_layout(outer, Size::MAX_CONTENT)?;
            let mut base = tree.layout(root)?.location;
            for ancestor in ancestors {
                let offset = tree.layout(ancestor)?.location;
                base.x += offset.x;
                base.y += offset.y;
            }
            let nested_offset = tree.layout(children[0])?.location;
            let origin = base;
            let other = tree.layout(children[1])?.location;
            let grandchild = tree.layout(children[3])?.location;
            for (i, id) in std::iter::once(root).chain(children).enumerate() {
                if (296..328).contains(&scenario) && scenario % 8 < 4 {
                    if i >= 3 {
                        let offset = if i < 5 { nested_offset } else { other };
                        base.x = origin.x + offset.x;
                        base.y = origin.y + offset.y;
                    }
                } else if (296..328).contains(&scenario) && i == 5 {
                    base.x += grandchild.x;
                    base.y += grandchild.y;
                } else if ((152..216).contains(&scenario)
                    || (248..272).contains(&scenario)
                    || scenario >= 280)
                    && i == 4
                {
                    base.x += nested_offset.x;
                    base.y += nested_offset.y;
                }
                let r = tree.layout(id)?;
                let x = base.x + if i == 0 { 0. } else { r.location.x };
                let y = base.y + if i == 0 { 0. } else { r.location.y };

                println!(
                    "{mode_id} {step} {i} {x} {y} {} {}",
                    r.size.width, r.size.height
                );
            }
        }
    }
    Ok(())
}

fn percentage_item(n: usize, i: usize, step: usize) -> Style {
    let mut s = Style::default();
    s.size.height = percent((1 + (step + i) % 5) as f32 * 0.25);
    if matches!(n, 1..=3 | 7) {
        s.size.width = percent((1 + (step + i) % 3) as f32 * 0.25);
        s.justify_self = Some(JustifySelf::CENTER);
        s.align_self = Some(if n == 2 {
            AlignSelf::END
        } else {
            AlignSelf::CENTER
        });
    }
    if n == 2 || n == 7 {
        s.min_size = Size {
            width: length(9.),
            height: length(13.),
        };
        s.max_size = Size {
            width: length(45.),
            height: length(54.),
        };
    }
    if n == 3 || n == 7 {
        s.margin.top = if i % 2 == 0 { auto() } else { percent(0.0625) };
        s.margin.bottom = length(2.);
        s.margin.left = length(3.);
    }
    if n == 4 && i == 0 {
        s.grid_row = span(2);
    }
    if n == 5 {
        s.aspect_ratio = Some(1.5);
    }
    if n == 6 {
        if i % 3 == 0 {
            s.size.height = length((27 + step % 60) as f32);
        } else {
            s.min_size.height = length(9.);
        }
    }
    s
}

fn intrinsic_item(scenario: usize, i: usize, step: usize) -> Style {
    let n = scenario % 8;
    let mut s = Style {
        flex_shrink: 0.,
        ..Default::default()
    };
    if i == 0 {
        if (288..296).contains(&scenario) || scenario >= 336 {
            s.direction = taffy::style::Direction::Rtl;
        }
        s.grid_column = Line {
            start: line(1),
            end: span(if scenario >= 328 || n >= 4 { 2 } else { 1 }),
        };
        s.grid_row = line(1);
        s.align_items = AlignItems::FLEX_START;
        s.align_content = AlignContent::FLEX_START;
        s.flex_wrap = if n == 3 || n == 7 {
            FlexWrap::WrapReverse
        } else {
            FlexWrap::Wrap
        };
        s.padding = Rect {
            left: length(2.),
            right: length(2.),
            top: length(2.),
            bottom: length(2.),
        };
        s.gap = Size {
            width: length(3.),
            height: length(3.),
        };
        if n == 3 || n == 7 {
            s.margin.left = length(5.);
            s.margin.right = length(3.);
        }
    } else if i == 1 {
        s.grid_column = line(2);
        s.grid_row = line(2);
        s.size.height = length(14.);
        if n != 4 {
            s.size.width = length((12 + step % 35) as f32);
        }
    } else if i == 2 {
        s.grid_column = line(3);
        s.grid_row = line(1);
    } else {
        s.size.width = length((15 + (i * 17 + step) % 41) as f32);
        s.size.height = length((10 + (i * 7 + step) % 20) as f32);
    }
    s
}

fn nested_track_item(scenario: usize, i: usize, step: usize) -> Style {
    let n = scenario % 8;
    let mut s = Style {
        flex_shrink: 0.,
        ..Default::default()
    };
    if (304..312).contains(&scenario) || scenario >= 320 {
        s.direction = taffy::style::Direction::Rtl;
    }
    if n >= 4 && i == 0 {
        s.flex_direction = FlexDirection::Column;
        s.gap = Size {
            width: length(3.),
            height: length(3.),
        };
        s.padding = Rect {
            left: length(2.),
            right: length(2.),
            top: length(3.),
            bottom: length(3.),
        };
        if n >= 6 {
            s.display = Display::Grid;
            s.grid_template_columns = vec![auto(), length(9.)];
            s.grid_template_rows = vec![auto()];
        }
    } else if (n < 4 && i < 2) || (n >= 4 && i == 3) {
        s.flex_wrap = FlexWrap::Wrap;
        s.align_items = AlignItems::FLEX_START;
        s.align_content = AlignContent::FLEX_START;
        s.gap = Size {
            width: length(2.),
            height: length(2.),
        };
        s.padding = Rect {
            left: length(1.),
            right: length(1.),
            top: length(1.),
            bottom: length(1.),
        };
        if n == 2 {
            s.margin.left = length(3.);
            s.margin.right = length(1.);
        }
        if n == 3 && i == 0 {
            s.max_size.width = length(57.);
        }
    } else if n >= 4 && i < 3 {
        s.size.height = length(16.);
    } else {
        s.size.width = length((12 + (step * 7 + i * 19) % 49) as f32);
        s.size.height = length((11 + (step + i * 5) % 23) as f32);
    }
    s
}
