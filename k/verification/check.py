"""Extract the K dispatch, hit-test decoder and coverage bodies, prove and mutation-test them."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
CBMC = os.environ.get("CBMC") or shutil.which("cbmc") or str(Path.home()/".kani/kani-0.68.0/bin/cbmc")


def extract(tmp, program):
    subprocess.run(["k", "build", f"{program}.k", "-O0", "--no-bce", "-o", tmp/"test"],
                   cwd=HERE.parents[1]/"k", env=dict(os.environ, K_HOME=str(tmp)), check=True)
    source, = (tmp/"build/prog").glob(f"{program}-*/{program}.c")
    code = source.read_text()
    def unique(pattern):
        match, = re.finditer(pattern, code, re.M | re.S)
        return match

    if program == "inbox_test":
        fn = unique(r"^static k_i64 (kui_inbox_next_\w+)\([^;\n]+\) \{\n.*?^\}")
        close = unique(r"^static k_i64 (kui_inbox_after_close_\w+)\([^;\n]+\) \{\n.*?^\}")
        width = unique(r"^static k_i64 (kui_inbox_list_width_\w+)\([^;\n]+\) \{\n.*?^\}")
        return fn[0]+close[0]+width[0]+f"\n#define list_width {width[1]}\n#define inbox_next {fn[1]}\n#define after_close {close[1]}\n"
    if program == "tasks_test":
        bodies = []
        for name in ("TaskString", "TaskStatus", "TaskRingTone", "AgentTask"):
            m = unique(r"^struct (kui_"+name+r"_g\d+) \{.*?^\};")
            if name == "TaskStatus":
                bodies.append(unique(r"^enum \{\n    "+m[1]+r"_Planning_g_k = [^}]+\};")[0])
            bodies.extend([f"typedef struct {m[1]} {m[1]};", m[0]])
        bodies.append(f"typedef {m[1]} Task;")
        bodies.append(unique(r"^static uint8_t k_eq_kui_TaskStatus_g\d+\([^;\n]+\) \{\n.*?^\}")[0])
        for name in ("task_done", "task_needs", "status_group", "task_whitespace"):
            fn = unique(r"^static \w+ (kui_"+name+r"_\w+)\([^;\n]+\) \{\n.*?^\}")
            bodies.extend([fn[0], f"#define {name} {fn[1]}"])
        return "\n".join(bodies)+"\n"
    if program == "shell_test":
        bodies = []
        for name in ("inline_sidebar", "inline_panel"):
            fn = unique(r"^static uint8_t (kui_"+name+r"_\w+)\([^;\n]+\) \{\n.*?^\}")
            bodies.extend([fn[0], f"#define {name} {fn[1]}"])
        for name in ("menu_step", "after_close", "guide_percent"):
            fn = unique(r"^static k_i64 (kui_"+name+r"_\w+)\([^;\n]+\) \{\n.*?^\}")
            bodies.extend([fn[0], f"#define {name} {fn[1]}"])
        return "\n".join(bodies)+"\n"
    if program == "counter_test":
        fn = unique(r"^static k_i64 (kui_wheel_target_\w+)\([^;\n]+\) \{\n.*?^\}")
        return fn[0]+f"\n#define wheel_target {fn[1]}\n"
    if program == "reveal_test":
        status = unique(r"^struct (kui_RevealStatus_g\d+) \{.*?^\};")
        fn = unique(r"^static uint8_t (kui_accepts_reveal_\w+)\([^;\n]+\) \{\n.*?^\}")
        fields = [unique(r"^    ("+status[1]+"_"+name+r"_g_k) = (\d+),?$")
                  for name in ("Queued", "Generating", "Done", "Error")]
        return "\n".join([f"typedef struct {status[1]} {status[1]}, Status;", status[0],
            *(f"#define {m[1]} {m[2]}" for m in fields), fn[0],
            f"#define accepts {fn[1]}\n"])
    if program == "reorder_test":
        bodies = []
        for name in ("embedding_level", "implicit_level"):
            fn = unique(r"^static k_i64 (kgpui_"+name+r"_\w+)\([^;\n]+\) \{\n.*?^\}")
            bodies.extend([fn[0], f"#define {name} {fn[1]}"])
        return "\n".join(bodies)+"\n"
    if program == "bidi_test":
        state = unique(r"^struct (kgpui_BaseDirection_g\d+) \{.*?^\};")
        ptr = unique(r"^typedef kgpui_BaseDirection_g\d+ \*r_kgpui_BaseDirection_g\d+")
        step = unique(r"^static void (kgpui_accept_class_\w+)\([^;\n]+\) \{\n.*?^\}")
        return "\n".join([f"typedef struct {state[1]} {state[1]}, BaseDirection;", state[0],
                          ptr[0]+";", step[0], f"#define accept_class {step[1]}\n"])
    if program == "line_test":
        bodies = [f"#define {name} {value}" for name, value in
                  re.findall(r"K_GL->kgpui_(LB_[A-Z0-9]+)_g\d+ = (\d+);", code)]
        for name in ("mandatory", "line_alpha", "line_affix", "line_ideo",
                     "line_korean", "aksara", "line_allowed"):
            fn = unique(r"^static uint8_t (kgpui_"+name+r"_\w+)\([^;\n]+\) \{\n.*?^\}")
            bodies.append(fn[0])
        bodies.append(f"#define line_allowed {fn[1]}\n")
        search = unique(r"^static uint8_t (kgpui_dictionary_letter_\w+)\([^;\n]+\) \{\n.*?^\}")
        table = unique(r"^    K_GL->(kgpui_LB_DICTIONARY_g\d+) = (t\d+);")
        prefix = table[2] + ".e["
        init = code[code.rindex(prefix + "0] =", 0, table.start()):table.start()]
        entries = re.findall(re.escape(prefix) + r"(\d+)\] = (\d+);", init)
        edges = [int(value) for _, value in entries]
        assert edges and len(edges) % 2 == 0 and edges == sorted(set(edges))
        assert [int(i) for i, _ in entries] == list(range(len(edges)))
        ranges = " || ".join(f"(cp >= {a} && cp < {b})" for a, b in zip(edges[::2], edges[1::2]))
        dictionary = "\n".join([
            "static const k_i64 edges[] = {" + ",".join(map(str, edges)) + "};",
            search[0].replace(f"K_GL->{table[1]}.e", "edges"),
            f"#define dictionary_letter {search[1]}",
            f"static _Bool in_intervals(k_u32 cp) {{ return {ranges}; }}"])
        return "\n".join(bodies), dictionary
    if program == "textarea_test":
        line = unique(r"^struct (kgpui_TextLine_g\d+) \{.*?^\};")
        span = unique(r"^typedef struct \{ kgpui_TextLine_g\d+ \*data; int64_t len; \} sl_kgpui_TextLine_g\d+;")
        m = unique(r"^static k_i64 (kgpui_caret_row_\w+)\([^;\n]+\) \{\n.*?^\}")
        parts = []
        for name in ("RowCursor", "ClusterMetric"):
            item = unique(r"^struct (kgpui_" + name + r"_g\d+) \{.*?^\};")
            parts.extend([f"typedef struct {item[1]} {item[1]}, {name};", item[0]])
        parts.append(unique(r"^typedef kgpui_RowCursor_g\d+ \*r_kgpui_RowCursor_g\d+")[0]+";")
        advance = unique(r"^static k_i64 (kgpui_advance_row_\w+)\([^;\n]+\) \{\n.*?^\}")
        cut = unique(r"^static k_i64 (kgpui_shorter_end_\w+)\([^;\n]+\) \{\n.*?^\}")
        parts.extend([cut[0], f"#define shorter_end {cut[1]}\n"])
        parts.extend([advance[0], f"#define advance_row {advance[1]}\n"])
        return "\n".join([f"typedef struct {line[1]} {line[1]}, TextLine;", line[0], span[0],
                          m[0], f"#define caret_row {m[1]}\n"]), "\n".join(parts)
    if program == "visual_test":
        lines = []
        for name in ("VisualCell", "Caret"):
            m = unique(r"^struct (kgpui_"+name+r"_g\d+) \{.*?^\};")
            lines.extend([f"typedef struct {m[1]} {m[1]}, {name};", m[0]])
        lines.append(unique(r"^typedef struct \{ kgpui_VisualCell_g\d+ \*data; int64_t len; \} sl_kgpui_VisualCell_g\d+;")[0])
        join = unique(r"^static uint8_t (kgpui_joins_run_\w+)\([^;\n]+\) \{\n.*?^\}")
        lines.extend([join[0], f"#define joins_run {join[1]}"])
        for name in ("edge_caret", "visual_hit"):
            m = unique(r"^static kgpui_Caret_g\d+ (kgpui_"+name+r"_\w+)\([^;\n]+\) \{\n.*?^\}")
            lines.extend([m[0], f"#define {name} {m[1]}"])
        return "\n".join(lines)+"\n"
    if program == "grid_test":
        m = unique(r"^static k_f64 (kgpui_fr_unit_\w+)\([^;\n]+\) \{\n.*?^\}")
        enum = unique(r"^struct (kgpui_Justify_g\d+) \{.*?^\};")
        tags = unique(r"^    kgpui_Justify_g\d+_Start_g_k = 0,.*?^    kgpui_Justify_g\d+_Stretch_g_k = 6,")
        spacing = unique(r"^static k_f32 (kgpui_spacing_\w+)\([^;\n]+\) \{\n.*?^\}")
        visual = unique(r"^static k_f32 (kgpui_visual_lead_\w+)\([^;\n]+\) \{\n.*?^\}")
        body = "\n".join([f"typedef struct {enum[1]} {enum[1]}, Justify;", enum[0],
                          "enum {\n"+tags[0]+"\n};", spacing[0], visual[0],
                          f"#define spacing {spacing[1]}\n#define visual_lead {visual[1]}\n"])
        align = unique(r"^struct (kgpui_Align_g\d+) \{.*?^\};")
        values = unique(r"^    kgpui_Align_g\d+_Stretch_g_k = 0,.*?^    kgpui_Align_g\d+_Baseline_g_k = 5,")
        offset = unique(r"^static k_f32 (kgpui_grid_offset_\w+)\([^;\n]+\) \{\n.*?^\}")
        placement = "\n".join([f"typedef struct {align[1]} {align[1]}, Align;", align[0],
                               "enum {\n"+values[0]+"\n};", offset[0], f"#define grid_offset {offset[1]}\n"])
        limit = unique(r"^static k_f32 (kgpui_grid_limit_\w+)\([^;\n]+\) \{\n.*?^\}")
        helpers = [unique(r"^static k_f32 "+name+r"_\w+\([^;\n]+\) \{\n.*?^\}")[0]
                   for name in ("min_g", "max_g", "kgpui_ratio_extent")]
        sizes = re.sub(r"&k_loc\d+", "0", "\n".join(helpers + [limit[0], f"#define grid_limit {limit[1]}\n"]))
        share = unique(r"^static k_f64 (kgpui_intrinsic_share_\w+)\([^;\n]+\) \{\n.*?^\}")
        span = unique(r"^typedef struct \{ k_f32 \*data; int64_t len; \} sl_f32;")
        sharing = "\n".join([span[0], share[0], f"#define intrinsic_share {share[1]}\n"])
        return m[0]+f"\n#define fr_unit {m[1]}\n", body, placement, sizes, sharing
    if program == "position_test":
        m = unique(r"^static k_i64 (kgpui_grid_jump_\w+)\([^;\n]+\) \{\n.*?^\}")
        edge = unique(r"^static k_i64 (kgpui_absolute_grid_line_\w+)\([^;\n]+\) \{\n.*?^\}")
        leading = unique(r"^static k_i64 (kgpui_leading_tracks_\w+)\([^;\n]+\) \{\n.*?^\}")
        start = unique(r"^static k_i64 (kgpui_grid_start_\w+)\([^;\n]+\) \{\n.*?^\}")
        maximum = unique(r"^static k_i64 max_g_\d+\([^;\n]+\) \{\n.*?^\}")
        # max's source location is only used for compiler diagnostics.
        prefix = re.sub(r"&k_loc\d+", "0", "\n".join([maximum[0], leading[0], start[0]]))
        return (m[0]+f"\n#define grid_jump {m[1]}\n",
                edge[0]+f"\n#define absolute_grid_line {edge[1]}\n",
                prefix+f"\n#define leading_tracks {leading[1]}\n#define grid_start {start[1]}\n")
    if program == "executor_test":
        m = unique(r"^static k_i64 (kgpui_sleep_delay_\w+)\([^;\n]+\) \{\n.*?^\}")
        parts = []
        for name in ("State", "Window", "WindowChange"):
            item = unique(r"^struct (kgpui_"+name+r"_g\d+) \{.*?^\};")
            parts.extend([f"typedef struct {item[1]} {item[1]}, {name};", item[0]])
        tags = unique(r"^    kgpui_WindowChange_g\d+_Minimize_g_k = 0,.*?^    kgpui_WindowChange_g\d+_Expose_g_k = 3,")
        parts.append("enum {\n"+tags[0]+"\n};")
        for name in ("drawable", "changed_visibility"):
            item = unique(r"^static \w+ (kgpui_"+name+r"_g\d+)\([^;\n]+\) \{\n.*?^\}")
            parts.extend([item[0], f"#define {name} {item[1]}"])
        return m[0]+f"\n#define sleep_delay {m[1]}\n", "\n".join(parts)+"\n"
    if program == "png_test":
        m = unique(r"^static k_i64 (kgpui_paeth_\w+)\([^;\n]+\) \{\n.*?^\}")
        return m[0]+f"\n#define paeth {m[1]}\n"
    if program == "clip_test":
        fn = unique(r"^static k_u32 (kgpui_clip_samples_\w+)\([^;\n]+\) \{\n.*?^\}")
        return fn[0]+f"\n#define clip_samples {fn[1]}\n"
    if program == "svg_test":
        m = unique(r"^static k_u32 (kgpui_sample_span_\w+)\([^;\n]+\) \{\n.*?^\}")
        return m[0]+f"\n#define sample_span {m[1]}\n"
    if program == "editor_test":
        m = unique(r"^static k_u32 (kgpui_utf8_decode_\w+)\([^;\n]+\) \{\n.*?^\}")
        b = unique(r"^static k_i64 (kgpui_boundary_at_or_after_\w+)\([^;\n]+\) \{\n.*?^\}")
        return b[0]+f"\n#define boundary {b[1]}\n", m[0]+f"\n#define decode {m[1]}\n"
    lines = []
    for name in ("Rect", "Target", "Input", "State"):
        m = unique(r"^struct (kgpui_"+name+r"_g\d+) \{.*?^\};")
        lines.extend([f"typedef struct {m[1]} {m[1]}, {name};", m[0]])
    lines.append(unique(r"^typedef struct \{ kgpui_Target_g\d+ \*data; int64_t len; \} sl_kgpui_Target_g\d+;")[0])
    lines.append(unique(r"^typedef kgpui_State_g\d+ \*r_kgpui_State_g\d+")[0]+";")
    lines.append(unique(r"^typedef struct \{ k_i64 \*data; int64_t len; \} sl_i64;")[0])
    for name in ("inside", "is_tab_stop", "adjacent_tab", "dispatch"):
        m = unique(r"^static \w+ (kgpui_"+name+r"_\w+)\([^;\n]+\) \{\n.*?^\}")
        lines.extend([m[0], f"#define {name} {m[1]}"])
    return "\n".join(lines)+"\n"


def check(tmp, code, mutant=None, harness="dispatch.c"):
    (tmp/"generated.h").write_text(code)
    run = subprocess.run([CBMC, HERE/harness, "-I", tmp, "--unwind", "9" if harness in ("boundary.c", "row.c", "dictionary.c") else "4",
                          "--unwinding-assertions", "--bounds-check", "--pointer-check",
                          "--signed-overflow-check", "--div-by-zero-check"],
                         text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if mutant:
        if run.returncode == 10 and f"{mutant}: FAILURE" in run.stdout:
            print(f"{harness} mutation detected by {mutant}")
            return
    elif run.returncode == 0 and "VERIFICATION SUCCESSFUL" in run.stdout:
        print("\n".join(run.stdout.splitlines()[-2:]))
        return
    raise SystemExit("\n".join(line for line in run.stdout.splitlines() if "FAILURE" in line) or run.stdout[-1500:])


with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    body = extract(tmp,"test")
    check(tmp, body)
    if body.count(".hover_g = hit_g;") != 1:
        raise SystemExit("Expected one hover assignment")
    check(tmp, body.replace(".hover_g = hit_g;", ".hover_g = 0;"), "top layer owns hover")
    if body.count("pressed_control_g = t_g.control_g;") != 1:
        raise SystemExit("Expected one captured control assignment")
    check(tmp, body.replace("pressed_control_g = t_g.control_g;", "pressed_control_g = 0;"),
          "release within a control activates its owner")
    boundary, decoder = extract(tmp,"editor_test")
    check(tmp, decoder, harness="decoder.c")
    if decoder.count(" = 65533;") != 1:
        raise SystemExit("Expected one replacement character")
    check(tmp, decoder.replace(" = 65533;", " = 0;"), "decode and recovery", "decoder.c")
    check(tmp, boundary, harness="boundary.c")
    if boundary.count("< (k_i64)(value_g)") != 1:
        raise SystemExit("Expected one lower-bound comparison")
    check(tmp, boundary.replace("< (k_i64)(value_g)", "<= (k_i64)(value_g)"),
          "first boundary or last", "boundary.c")
    clip = extract(tmp, "clip_test")
    check(tmp, clip, harness="clip.c")
    check(tmp, clip.replace(" & ", " | "), "clip retains exactly common samples", "clip.c")
    check(tmp, clip.replace(" & ", " ^ "), "repeated clips preserve coverage", "clip.c")

    span = extract(tmp, "svg_test")
    check(tmp, span, harness="span.c")
    if span.count("(int64_t)(right_g)") != 1:
        raise SystemExit("Expected a single upper sample bound")
    check(tmp, span.replace("(int64_t)(right_g)", "(int64_t)(left_g)"),
          "exact sample interval", "span.c")

    predictor = extract(tmp, "png_test")
    check(tmp, predictor, harness="paeth.c")
    check(tmp, predictor.replace("<= (k_i64)(c_g)", "< (k_i64)(c_g)"),
          "Paeth nearest byte and tie order", "paeth.c")

    sleep, visibility = extract(tmp, "executor_test")
    check(tmp, visibility, harness="visibility.c")
    check(tmp, visibility.replace("w_g.minimized_g = 0;", "w_g.occluded_g = 0;"),
          "independent signals", "visibility.c")
    check(tmp, visibility.replace("w_g.input_g.capture_g = 0;", ""),
          "pointer released", "visibility.c")
    check(tmp, visibility.replace("w_g.repaint_g = 1;", ""),
          "repaint retained", "visibility.c")
    check(tmp, sleep, harness="sleep.c")
    check(tmp, sleep.replace("= 1000;", "= 1001;"), "worker fallback", "sleep.c")

    fraction, spacing, offset, limit, share = extract(tmp, "grid_test")
    check(tmp, share, harness="intrinsic_share.c")
    check(tmp, share.replace("free_g - (", "free_g + ("),
          "conserve shared space", "intrinsic_share.c")
    check(tmp, share.replace("<= (k_f64)", "> (k_f64)"),
          "conserve shared space", "intrinsic_share.c")
    check(tmp, limit, harness="grid_limit.c")
    check(tmp, limit.replace("if (width_g)", "if (!width_g)"),
          "transfer opposite maximum", "grid_limit.c")
    check(tmp, limit.replace("(high_g)) == ", "(high_g)) != "),
          "explicit maximum wins", "grid_limit.c")
    check(tmp, offset, harness="grid_offset.c")
    check(tmp, offset.replace("if (auto_start_g)", "if (!auto_start_g)"),
          "physical auto margins", "grid_offset.c")
    check(tmp, offset.replace("> (k_f32)(0.0f)", "< (k_f32)(0.0f)"),
          "center on overflow", "grid_offset.c")
    check(tmp, offset.replace("if (reverse_g)", "if (!reverse_g)"),
          "logical edge alignment", "grid_offset.c")
    check(tmp, spacing, harness="spacing.c")
    check(tmp, spacing.replace("if (reverse_g)", "if (0)"),
          "physical start on overflow", "spacing.c")
    check(tmp, spacing.replace("(k_f32)(2.0f)", "(k_f32)(4.0f)"),
          "centered tracks", "spacing.c")
    check(tmp, spacing.replace("k_add_i64((k_i64)(count_g), 1,", "k_add_i64((k_i64)(count_g), 2,"),
          "even margins", "spacing.c")
    check(tmp, spacing.replace("k_sub_i64((k_i64)(count_g), 1,", "k_sub_i64((k_i64)(count_g), 0,"),
          "first visual offset", "spacing.c")
    check(tmp, fraction, harness="fraction.c")
    check(tmp, fraction.replace("(k_f64)(1.0)", "(k_f64)(0.5)"), "partial share", "fraction.c")
    check(tmp, fraction.replace("(k_f64)(1.0)", "(k_f64)(2.0)"), "two full shares", "fraction.c")
    grid, edge, prefix = extract(tmp, "position_test")
    check(tmp, prefix, harness="grid_prefix.c")
    check(tmp, prefix.replace(", 1, k_file", ", 0, k_file", 1),
          "minimal leading tracks", "grid_prefix.c")
    check(tmp, edge, harness="grid_line.c")
    check(tmp, edge.replace("> (k_i64)(count_g)", ">= (k_i64)(count_g)"),
          "absolute edge matches one-based grid", "grid_line.c")
    check(tmp, grid, harness="grid.c")
    check(tmp, grid.replace("<= (k_i64)(left_g)", "< (k_i64)(left_g)"),
          "exact half-open collision", "grid.c")

    visual = extract(tmp, "visual_test")
    check(tmp, visual, harness="visual.c")
    check(tmp, visual.replace("right_g == cell_g.rtl_g", "right_g != cell_g.rtl_g"),
          "visual nearest logical boundary", "visual.c")

    check(tmp, visual.replace("== (k_i64)(next_g)", "!= (k_i64)(next_g)"),
          "same embedding level for every joined pair", "visual.c")
    check(tmp, visual.replace("= -1;", "= 1;"),
          "RTL joins only decreasing adjacent indices", "visual.c")
    check(tmp, visual.replace("t4 = 1;", "t4 = 2;"),
          "LTR joins only increasing adjacent indices", "visual.c")

    levels = extract(tmp, "reorder_test")
    check(tmp, levels, harness="levels.c")
    check(tmp, levels.replace("== odd_g", "!= odd_g"),
          "least greater embedding level of requested parity", "levels.c")
    check(tmp, levels.replace(">= (k_i64)(3)", "> (k_i64)(3)"),
          "numbers use next even level", "levels.c")
    check(tmp, levels.replace("= 0;", "= 1;"),
          "resolved parity and maximum", "levels.c")

    direction = extract(tmp, "bidi_test")
    check(tmp, direction, harness="bidi.c")
    check(tmp, direction.replace("(*state_g) = t0;", "return;"),
          "reset at paragraph separator", "bidi.c")
    check(tmp, direction.replace("k_sub_i64((*state_g).depth_g, 1,", "k_sub_i64((*state_g).depth_g, 0,"),
          "balanced isolate depth", "bidi.c")
    check(tmp, direction.replace("depth_g)) == (k_i64)(0)", "depth_g)) >= (k_i64)(0)"),
          "ignore isolated strong characters", "bidi.c")
    check(tmp, direction.replace("strong_g)) == (k_i64)(0)", "strong_g)) >= (k_i64)(0)"),
          "retain first strong direction", "bidi.c")

    rules, dictionary = extract(tmp, "line_test")
    check(tmp, dictionary, harness="dictionary.c")
    check(tmp, dictionary.replace("<= (k_i64)(cp_g)", "< (k_i64)(cp_g)"),
          "dictionary lookup matches half-open intervals", "dictionary.c")
    check(tmp, dictionary.replace(">= (k_i64)(edges[", "< (k_i64)(edges["),
          "dictionary lookup matches half-open intervals", "dictionary.c")
    check(tmp, rules, harness="linebreak.c")
    check(tmp, rules.replace("if (!(odd_g))", "if (odd_g)"),
          "retain regional indicator pair", "linebreak.c")
    check(tmp, re.sub(r"kgpui_mandatory_\w+\(a_g\)", "0", rules),
          "consume mandatory breaks and join CRLF", "linebreak.c")
    check(tmp, re.sub(r"kgpui_mandatory_\w+\(b_g\)", "0", rules),
          "no break before separator", "linebreak.c")

    row, breaking = extract(tmp, "textarea_test")
    check(tmp, breaking, harness="paragraph.c")
    check(tmp, re.sub(r"(t\d+ = )split_g;", r"\1fit_g;", breaking),
          "prefer last legal break", "paragraph.c")
    check(tmp, re.sub(r"(t\d+ = )fit_g;", r"\1end_g;", breaking),
          "strictly shorten overflowing row", "paragraph.c")
    check(tmp, breaking.replace("k_add_i64((k_i64)(start_g), 1,", "k_add_i64((k_i64)(start_g), 0,"),
          "keep one grapheme", "paragraph.c")
    check(tmp, breaking.replace("if (metric_g.soft_g)", "if (!metric_g.soft_g)"),
          "retain break opportunity", "paragraph.c")
    check(tmp, breaking.replace("stop_g = (*cursor_g).split_g;", "stop_g = i_g;"),
          "replay after separator", "paragraph.c")
    check(tmp, breaking.replace("if (metric_g.hard_g)", "if (0)"),
          "consume line terminator", "paragraph.c")
    check(tmp, row, harness="row.c")
    check(tmp, row.replace("if (!(upstream_g))", "if (upstream_g)"),
          "caret follows hard and soft breaks", "row.c")

    inbox = extract(tmp, "inbox_test")
    check(tmp, inbox, harness="inbox.c")
    check(tmp, inbox.replace("= -1;", "= 0;"), "empty selection", "inbox.c")
    check(tmp, inbox.replace("< (k_i64)(count_g)", "<= (k_i64)(count_g)"),
          "remaining selection in bounds", "inbox.c")
    check(tmp, inbox.replace(">= (k_i64)(remaining_g)", "> (k_i64)(remaining_g)"),
          "active inspector tab", "inbox.c")
    for boundary in (620,740):
        check(tmp, inbox.replace(f"< (k_i64)({boundary})", f"<= (k_i64)({boundary})"),
              "responsive columns", "inbox.c")
    tasks = extract(tmp, "tasks_test")
    check(tmp, tasks, harness="tasks.c")
    check(tmp, tasks.replace("(k_u32)(12288)", "(k_u32)(12289)"),
          "Unicode whitespace membership", "tasks.c")
    check(tmp, tasks.replace("has_done_label_g != 0", "has_done_label_g == 0"),
          "terminal status or completion label", "tasks.c")
    check(tmp, tasks.replace("pending_g)) > ", "pending_g)) >= "),
          "waiting takes priority over queued", "tasks.c")
    shell = extract(tmp, "shell_test")
    check(tmp, shell, harness="shell.c")
    check(tmp, shell.replace("680.0f", "681.0f"), "expanded sidebar breakpoint", "shell.c")
    check(tmp, shell.replace("available_g != 0", "available_g == 0"), "bound panel breakpoint", "shell.c")
    check(tmp, shell.replace("if (backwards_g)", "if (!backwards_g)"), "cyclic menu step", "shell.c")
    check(tmp, shell.replace(">= (k_i64)(remaining_g)", "> (k_i64)(remaining_g)"),
          "active tab after close", "shell.c")
    check(tmp, shell.replace("= 13;", "= 25;"), "registry guide percentages", "shell.c")
    counter = extract(tmp, "counter_test")
    check(tmp, counter, harness="counter.c")
    check(tmp, counter.replace("if (upward_g)", "if (!upward_g)"),
          "wheel follows direction within one turn", "counter.c")
    reveal = extract(tmp, "reveal_test")
    check(tmp, reveal, harness="reveal.c")
    check(tmp, reveal.replace("== (k_u64)(run_g)", "!= (k_u64)(run_g)"),
          "only active run accepts results", "reveal.c")
