// TypewriterTerminal — A scriptable terminal replay with syntax highlighting, spinners,
// progress meters, interactive step-snapping scrubber, and playback controls.
// Source-to-source pure-K port of KUI registry/src/components/typewriter_terminal.rs
// and apps/story/src/extra_story/typewriter_terminal.rs.

namespace kui_typewriter_terminal;

import std;
import math;
import kgpui;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.motion;
import engine.style;
import engine.text;
import engine.state;
import engine.element;
import foundation.init;
import foundation.tokens;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.glyph;
import components.copy_button;

let MAX_WIDTH: f32 = 760.0;
let STEP_PAUSE: f32 = 0.90;
let OUTPUT_DELAY: f32 = 0.18;
let LOOP_REST: f32 = 0.70;
let SNAP_PIXELS: f32 = 7.0;

enum TerminalTone {
    Default,
    Muted,
    Success,
    Warning,
    Danger,
    Accent,
}

enum TerminalOutputKind {
    Text,
    Progress,
    Task,
}

struct TerminalOutput {
    kind: TerminalOutputKind = TerminalOutputKind.Text,
    text: const u8[:] = "",
    done_text: const u8[:] = "",
    tone: TerminalTone = TerminalTone.Default,
    delay: f32 = -1.0,
    duration: f32 = -1.0,
}

fn output_text(text: const u8[:], tone: TerminalTone = TerminalTone.Default, delay: f32 = -1.0) -> TerminalOutput {
    TerminalOutput { kind: TerminalOutputKind.Text, text: text, tone: tone, delay: delay, .. }
}

fn output_progress(label: const u8[:], duration: f32 = -1.0) -> TerminalOutput {
    TerminalOutput { kind: TerminalOutputKind.Progress, text: label, duration: duration, .. }
}

fn output_task(label: const u8[:], done: const u8[:] = "", duration: f32 = -1.0) -> TerminalOutput {
    TerminalOutput { kind: TerminalOutputKind.Task, text: label, done_text: done, duration: duration, .. }
}

struct TerminalStep {
    command: const u8[:] = "",
    output: TerminalOutput[..32] = [],
    cwd: const u8[:] = "",
    has_cwd: bool = false,
    pause: f32 = -1.0,
}

fn step_new(command: const u8[:]) -> TerminalStep {
    TerminalStep { command: command, .. }
}

fn step_add_output(st: TerminalStep&, out: TerminalOutput) {
    if st.output.len < 32 { st.output.push(out); }
}

fn step_set_cwd(st: TerminalStep&, cwd: const u8[:]) {
    st.cwd = cwd;
    st.has_cwd = true;
}

fn step_set_pause(st: TerminalStep&, pause_secs: f32) {
    st.pause = max(0.0, pause_secs);
}

enum TerminalAction {
    None,
    Seek,
    Play,
    Pause,
    Replay,
}

enum Syntax {
    Ink,
    Muted,
    Flag,
    Path,
    String,
    Package,
    Assignment,
    Operator,
    Success,
    Warning,
    Danger,
    Accent,
    Link,
}

struct Span {
    start: i64 = 0,
    end: i64 = 0,
    syntax: Syntax = Syntax.Ink,
}

struct TextLink {
    start: i64 = 0,
    end: i64 = 0,
    url: u8[..256] = [],
}

struct KeyTick {
    at: f32 = 0.0,
    end_byte: i64 = 0,
}

enum LineKind {
    Prompt,
    Text,
    Progress,
    Task,
    Gap,
}

struct TimedLine {
    at: f32 = 0.0,
    end: f32 = 0.0,
    kind: LineKind = LineKind.Gap,
    cwd: u8[..64] = [],
    symbol: u8[..16] = [],
    text: u8[..256] = [],
    done_text: u8[..64] = [],
    tone: TerminalTone = TerminalTone.Default,
    keys: KeyTick[..256] = [],
    spans: Span[..64] = [],
    links: TextLink[..16] = [],
}

struct Mark {
    at: f32 = 0.0,
    command: u8[..128] = [],
}

struct Session {
    marks: Mark[..32] = [],
    duration: f32 = 0.0,
    commands: u8[..1024] = [],
    transcript: u8[..4096] = [],
    lines: TimedLine[>..] = [],
}

struct Journey {
    active: bool = false,
    from: f32 = 0.0,
    to: f32 = 0.0,
    duration: f32 = 0.0,
    elapsed: f32 = 0.0,
    clearing: bool = false,
}

fn journey_progress(j: Journey) -> f32 {
    let x = kui_ui::clamp01(j.elapsed / max(0.001, j.duration));
    x * x * (3.0 - 2.0 * x)
}

struct Playback {
    position: f32 = 0.0,
    playing: bool = true,
    velocity: f32 = 0.0,
    rate: f32 = 0.0,
    last_secs: f64 = -1.0,
    journey: Journey = Journey {},
    rest: f32 = 0.0,
}

fn playback_jump(pb: Playback&, to: f32, dur: f32, clearing: bool) {
    pb.rest = 0.0;
    pb.rate = 0.0;
    pb.velocity = 0.0;
    pb.last_secs = -1.0;
    pb.journey = Journey {};
    if dur > 0.0 && abs(pb.position - to) > 0.001 {
        pb.journey = Journey {
            active: true,
            from: pb.position,
            to: to,
            duration: dur,
            elapsed: 0.0,
            clearing: clearing,
        };
    } else {
        pb.position = to;
    }
}

fn playback_step(pb: Playback&, now: f64, duration: f32, speed: f32, repeat: bool) -> bool {
    var dt: f32 = 0.0;
    if pb.last_secs >= 0.0 && now > pb.last_secs {
        dt = min(0.1, (now - pb.last_secs) as f32);
    }
    pb.last_secs = now;

    if pb.journey.active {
        pb.journey.elapsed += dt;
        pb.position = pb.journey.from + (pb.journey.to - pb.journey.from) * journey_progress(pb.journey);
        if pb.journey.elapsed >= pb.journey.duration {
            pb.position = pb.journey.to;
            pb.journey.active = false;
        }
        return true;
    }

    if pb.position >= duration && pb.playing {
        if repeat && duration > 0.0 {
            pb.rest += dt;
            if pb.rest >= LOOP_REST {
                playback_jump(pb, 0.0, 0.5, true);
            }
        } else {
            pb.playing = false;
            pb.rate = 0.0;
            pb.velocity = 0.0;
        }
        return pb.playing;
    }

    let target: f32 = if pb.playing { 1.0 } else { 0.0 };
    let old = pb.rate;
    let disp = pb.rate - target;
    let omega: f32 = 24.0;
    let slope = pb.velocity + omega * disp;
    let decay = exp(-omega * dt);
    pb.rate = target + (disp + slope * dt) * decay;
    pb.velocity = (slope - omega * (disp + slope * dt)) * decay;
    pb.position = kui_ui::clampf(pb.position + (old + pb.rate) * dt * 0.5 * speed, 0.0, duration);

    let active = pb.playing || pb.rate > 0.005 || abs(pb.velocity) > 0.005;
    if !active {
        pb.rate = 0.0;
        pb.velocity = 0.0;
        pb.last_secs = -1.0;
    }
    active
}

fn is_op_byte(b: u8) -> bool {
    b == '|' || b == '&' || b == ';' || b == '<' || b == '>'
}

fn is_ident_byte(b: u8) -> bool {
    (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_'
}

fn is_ws_byte(b: u8) -> bool {
    b == ' ' || b == '\t' || b == '\n' || b == '\r'
}

fn shell_spans(command: const u8[:]) -> Span[..64] {
    var spans: Span[..64] = [];
    var i: i64 = 0;
    var first = true;
    while i < command.len && spans.len < 64 {
        while i < command.len && (command[i] == ' ' || command[i] == '\t') { i += 1; }
        if i >= command.len { break; }
        let start = i;
        let c = command[i];
        let starts_quoted = c == '\'' || c == '"';
        var quote: u8 = if starts_quoted { c } else { 0 };
        let op = is_op_byte(c);
        var escaped = c == '\\';
        i += 1;
        while i < command.len {
            let nxt = command[i];
            if !escaped && quote == 0 {
                if nxt == ' ' || nxt == '\t' || is_op_byte(nxt) != op { break; }
                if !op && (nxt == '\'' || nxt == '"') { quote = nxt; }
            } else if !escaped && quote == nxt {
                quote = 0;
            }
            escaped = !escaped && nxt == '\\';
            i += 1;
        }
        let end = i;
        let word = command[start..end];

        var syn = Syntax.Ink;
        if op {
            var resets = false;
            var wi: i64 = 0;
            while wi < word.len {
                let b = word[wi];
                if b == '|' || b == '&' || b == ';' { resets = true; break; }
                wi += 1;
            }
            first = resets;
            syn = Syntax.Operator;
        } else if starts_quoted {
            syn = Syntax.String;
        } else {
            var eq_pos: i64 = -1;
            var wi: i64 = 0;
            while wi < word.len {
                if word[wi] == '=' { eq_pos = wi; break; }
                wi += 1;
            }
            var valid_assign = eq_pos > 0;
            if valid_assign {
                var ai: i64 = 0;
                while ai < eq_pos {
                    if !is_ident_byte(word[ai]) { valid_assign = false; break; }
                    ai += 1;
                }
            }
            var has_slash = false;
            var has_at = false;
            wi = 0;
            while wi < word.len {
                if word[wi] == '/' { has_slash = true; }
                if word[wi] == '@' { has_at = true; }
                wi += 1;
            }
            if valid_assign {
                syn = Syntax.Assignment;
            } else if word[0] == '-' {
                syn = Syntax.Flag;
            } else if word[0] == '/' || word[0] == '~' || word[0] == '.' || (has_slash && word[0] != '@') {
                syn = Syntax.Path;
            } else if !first && has_at {
                syn = Syntax.Package;
            } else {
                first = false;
                syn = Syntax.Ink;
            }
        }
        spans.push(Span { start: start, end: end, syntax: syn });
    }
    spans
}

fn starts_with_at(text: const u8[:], at: i64, pat: const u8[:]) -> bool {
    if at < 0 || at + pat.len > text.len { return false; }
    var i: i64 = 0;
    while i < pat.len {
        if text[at + i] != pat[i] { return false; }
        i += 1;
    }
    true
}

fn is_link_trim_byte(b: u8) -> bool {
    b == '.' || b == ',' || b == ';' || b == ')' || b == ']' || b == '}'
}

// Detect all http:// and https:// links matching typewriter_terminal.rs::links().
fn find_links(text: const u8[:]) -> TextLink[..16] {
    var out: TextLink[..16] = [];
    var offset: i64 = 0;
    while offset < text.len && out.len < 16 {
        var found: i64 = -1;
        var si = offset;
        while si + 4 <= text.len {
            if text[si] == 'h' && text[si + 1] == 't' && text[si + 2] == 't' && text[si + 3] == 'p' {
                found = si;
                break;
            }
            si += 1;
        }
        if found < 0 { break; }
        let from = found;
        offset = from + 4;
        var scheme_len: i64 = 0;
        if starts_with_at(text, from, "https://") {
            scheme_len = 8;
        } else if starts_with_at(text, from, "http://") {
            scheme_len = 7;
        } else {
            continue;
        }
        var end = from + scheme_len;
        while end < text.len {
            let b = text[end];
            if is_ws_byte(b) || b == '"' || b == '\'' || b == '<' || b == '>' { break; }
            end += 1;
        }
        var trim_end = end;
        while trim_end > from + scheme_len && is_link_trim_byte(text[trim_end - 1]) {
            trim_end -= 1;
        }
        let host_start = from + scheme_len;
        if trim_end > host_start && text[host_start] != '/' {
            var ubuf: u8[..256] = [];
            let ulen = min(256, trim_end - from);
            if ulen > 0 { ubuf.append(text[from..(from + ulen)]); }
            out.push(TextLink { start: from, end: trim_end, url: ubuf });
        }
        offset = end;
    }
    out
}

// Grapheme-aware deterministic typing schedule matching typewriter_terminal.rs::key_schedule().
fn key_schedule(command: const u8[:]) -> KeyTick[..256] {
    var hash: u32 = 0x811c9dc5;
    var bi: i64 = 0;
    while bi < command.len {
        hash = (hash ^ command[bi]) * 0x01000193;
        bi += 1;
    }
    if hash == 0 { hash = 1; }

    var ticks: KeyTick[..256] = [];
    var time: f32 = 0.24;
    var pos: i64 = 0;
    while pos < command.len && ticks.len < 256 {
        var nxt = kgpui::next_grapheme(command, pos);
        if nxt <= pos { nxt = pos + 1; }
        hash ^= hash << 13;
        hash ^= hash >> 17;
        hash ^= hash << 5;
        let b0 = command[pos];
        var pause: f32 = 0.0;
        if b0 == ' ' || b0 == '\t' {
            pause = 0.048;
        } else if (b0 >= 'A' && b0 <= 'Z') || b0 == '|' || b0 == '&' || b0 == '@' || b0 == '-' {
            pause = 0.024;
        }
        time += 0.036 + (hash % 39) / 1000.0 + pause;
        ticks.push(KeyTick { at: time, end_byte: nxt });
        pos = nxt;
    }
    ticks
}

fn fill_cap16(s: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    let n = min(16, s.len);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn fill_cap64(s: const u8[:]) -> u8[..64] {
    var out: u8[..64] = [];
    let n = min(64, s.len);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn fill_cap128(s: const u8[:]) -> u8[..128] {
    var out: u8[..128] = [];
    let n = min(128, s.len);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn fill_cap256(s: const u8[:]) -> u8[..256] {
    var out: u8[..256] = [];
    let n = min(256, s.len);
    if n > 0 { out.append(s[0..n]); }
    out
}

fn append_cap1024(dst: u8[..1024]&, s: const u8[:]) {
    let rem = 1024 - dst.len;
    let n = min(rem, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn append_cap4096(dst: u8[..4096]&, s: const u8[:]) {
    let rem = 4096 - dst.len;
    let n = min(rem, s.len);
    if n > 0 { dst.append(s[0..n]); }
}

fn push_prompt_line(sess: Session&, at: f32&, cwd: const u8[:], symbol: const u8[:], cmd: const u8[:]) {
    let keys = key_schedule(cmd);
    let spans = shell_spans(cmd);
    let last_t: f32 = if keys.len > 0 { keys[keys.len - 1].at } else { 0.22 };
    let end = at + last_t;
    if cmd.len > 0 {
        if sess.marks.len < 32 { sess.marks.push(Mark { at: at, command: fill_cap128(cmd) }); }
        if sess.commands.len > 0 { append_cap1024(sess.commands, "\n"); }
        append_cap1024(sess.commands, cmd);
    }
    if sess.transcript.len > 0 { append_cap4096(sess.transcript, "\n"); }
    append_cap4096(sess.transcript, cwd);
    append_cap4096(sess.transcript, " ");
    append_cap4096(sess.transcript, symbol);
    append_cap4096(sess.transcript, " ");
    append_cap4096(sess.transcript, cmd);

    sess.lines.push(TimedLine {
        at: at,
        end: end,
        kind: LineKind.Prompt,
        cwd: fill_cap64(cwd),
        symbol: fill_cap16(symbol),
        text: fill_cap256(cmd),
        keys: keys,
        spans: spans,
        ..
    });
    at = end + 0.26;
}

fn push_text_line(sess: Session&, at: f32&, text: const u8[:], tone: TerminalTone, delay: f32 = -1.0) {
    at += if delay >= 0.0 { delay } else { OUTPUT_DELAY };
    if sess.transcript.len > 0 { append_cap4096(sess.transcript, "\n"); }
    append_cap4096(sess.transcript, text);
    sess.lines.push(TimedLine {
        at: at,
        end: at,
        kind: LineKind.Text,
        text: fill_cap256(text),
        tone: tone,
        links: find_links(text),
        ..
    });
}

fn push_progress_line(sess: Session&, at: f32&, label: const u8[:], dur: f32) {
    let d = if dur >= 0.0 { dur } else { 1.4 };
    at += OUTPUT_DELAY;
    if sess.transcript.len > 0 { append_cap4096(sess.transcript, "\n"); }
    append_cap4096(sess.transcript, label);
    sess.lines.push(TimedLine {
        at: at,
        end: at + d,
        kind: LineKind.Progress,
        text: fill_cap256(label),
        ..
    });
    at += d;
}

fn push_task_line(sess: Session&, at: f32&, label: const u8[:], done: const u8[:], dur: f32) {
    let d = if dur >= 0.0 { dur } else { 0.55 };
    at += OUTPUT_DELAY;
    if sess.transcript.len > 0 { append_cap4096(sess.transcript, "\n"); }
    append_cap4096(sess.transcript, label);
    sess.lines.push(TimedLine {
        at: at,
        end: at + d,
        kind: LineKind.Task,
        text: fill_cap256(label),
        done_text: fill_cap64(done),
        ..
    });
    at += d;
}

fn push_gap_line(sess: Session&, at: f32&, pause: f32) {
    let prev_end: f32 = if sess.lines.len > 0 { sess.lines[sess.lines.len - 1].end } else { 0.0 };
    at += pause;
    sess.lines.push(TimedLine {
        at: max(at - 0.20, prev_end),
        end: at,
        kind: LineKind.Gap,
        ..
    });
}

fn compile_steps(steps: const TerminalStep[:], default_cwd: const u8[:], symbol: const u8[:]) -> Session {
    var sess = Session {};
    var at: f32 = 0.30;
    var cur_cwd = fill_cap64(default_cwd);

    var si: i64 = 0;
    while si < steps.len {
        let st = steps[si];
        if st.has_cwd { cur_cwd = fill_cap64(st.cwd); }
        push_prompt_line(sess, at, cur_cwd, symbol, st.command);
        var oi: i64 = 0;
        while oi < st.output.len {
            let o = st.output[oi];
            match o.kind {
                Text => { push_text_line(sess, at, o.text, o.tone, o.delay); },
                Progress => { push_progress_line(sess, at, o.text, o.duration); },
                Task => { push_task_line(sess, at, o.text, o.done_text, o.duration); },
            }
            oi += 1;
        }
        let pause = if st.pause >= 0.0 { st.pause } else { STEP_PAUSE };
        if si + 1 < steps.len {
            push_gap_line(sess, at, pause);
        } else {
            at += pause;
        }
        si += 1;
    }

    if steps.len > 0 {
        sess.lines.push(TimedLine {
            at: at,
            end: at,
            kind: LineKind.Prompt,
            cwd: cur_cwd,
            symbol: fill_cap16(symbol),
            ..
        });
        sess.duration = at + 0.32;
    }
    sess
}

fn default_steps() -> TerminalStep[>..] {
    var steps: TerminalStep[>..] = [];

    var s1 = step_new("cargo new acme --bin --vcs none");
    s1.step_add_output(output_text("Creating a binary package in ~/acme", TerminalTone.Muted));
    s1.step_add_output(output_progress("Preparing workspace", 1.43));
    s1.step_add_output(output_text("Created acme", TerminalTone.Success));
    s1.step_set_pause(1.93);
    steps.push(s1);

    var s2 = step_new("cd acme && kui init && kui add button");
    s2.step_add_output(output_task("Resolving button", "0.4s", 0.44));
    s2.step_add_output(output_task("Writing ui/components/button", "0.2s", 0.26));
    s2.step_add_output(output_text("Added Button and shared tokens", TerminalTone.Success));
    s2.step_set_pause(1.58);
    steps.push(s2);

    var s3 = step_new("cargo run");
    s3.step_set_cwd("~/acme");
    s3.step_add_output(output_text("Compiling acme v0.1.0", TerminalTone.Muted));
    s3.step_add_output(output_text("Finished dev profile", TerminalTone.Success));
    s3.step_add_output(output_text("Running target/debug/acme", TerminalTone.Default));
    s3.step_add_output(output_text("Hello, world!", TerminalTone.Default));
    s3.step_add_output(output_text("Guide: https://kense-labs.github.io/kui/", TerminalTone.Muted));
    s3.step_set_pause(1.60);
    steps.push(s3);

    steps
}

fn compile_default_session() -> Session {
    let steps = default_steps();
    compile_steps(steps, "~", "$")
}

fn nearest_mark_start(sess: const Session&, pos: f32, tol: f32) -> f32 {
    var best = pos;
    var best_d = tol + 1.0;
    if abs(pos) <= tol && abs(pos) < best_d {
        best = 0.0;
        best_d = abs(pos);
    }
    if abs(sess.duration - pos) <= tol && abs(sess.duration - pos) < best_d {
        best = sess.duration;
        best_d = abs(sess.duration - pos);
    }
    var i: i64 = 0;
    while i < sess.marks.len {
        let d = abs(sess.marks[i].at - pos);
        if d <= tol && d < best_d {
            best = sess.marks[i].at;
            best_d = d;
        }
        i += 1;
    }
    best
}

fn next_mark(sess: const Session&, pos: f32) -> f32 {
    var i: i64 = 0;
    while i < sess.marks.len {
        if sess.marks[i].at > pos + 0.05 {
            return sess.marks[i].at;
        }
        i += 1;
    }
    sess.duration
}

fn previous_mark(sess: const Session&, pos: f32) -> f32 {
    var i: i64 = sess.marks.len - 1;
    while i >= 0 {
        if sess.marks[i].at < pos - 0.05 {
            return sess.marks[i].at;
        }
        i -= 1;
    }
    0.0
}

fn progress_at(t_in: f32) -> f32 {
    let t = kui_ui::clamp01(t_in);
    if t < 0.38 {
        let u = 1.0 - t / 0.38;
        return 0.58 * (1.0 - u * u);
    }
    if t < 0.68 {
        return 0.58 + (t - 0.38) * 0.32;
    }
    0.676 + (t - 0.68) * (0.324 / 0.32)
}

struct Palette {
    ink: kgpui::Hsla,
    muted: kgpui::Hsla,
    flag: kgpui::Hsla,
    path: kgpui::Hsla,
    str_c: kgpui::Hsla,
    package: kgpui::Hsla,
    assignment: kgpui::Hsla,
    accent: kgpui::Hsla,
    success: kgpui::Hsla,
    warning: kgpui::Hsla,
    danger: kgpui::Hsla,
}

fn palette_new(p: kui::Paint, accent: kgpui::Hsla, dark: bool) -> Palette {
    if dark {
        return Palette {
            ink: p.ink,
            muted: p.faint,
            flag: kui_ui::rgb(0xe4bc78),
            path: kui_ui::rgb(0xb4a0e3),
            str_c: kui_ui::rgb(0x96c69f),
            package: kui_ui::rgb(0x7ac9eb),
            assignment: kui_ui::rgb(0xb3bbee),
            accent: accent,
            success: p.success,
            warning: kui_ui::rgb(0xe8ae5e),
            danger: p.danger,
        };
    }
    Palette {
        ink: p.ink,
        muted: p.faint,
        flag: kui_ui::rgb(0x875516),
        path: kui_ui::rgb(0x6538a6),
        str_c: kui_ui::rgb(0x226b3b),
        package: kui_ui::rgb(0x006d91),
        assignment: kui_ui::rgb(0x4f508f),
        accent: accent,
        success: p.success,
        warning: kui_ui::rgb(0x875516),
        danger: p.danger,
    }
}

fn syntax_color(pal: Palette, s: Syntax) -> kgpui::Hsla {
    match s {
        Ink => pal.ink,
        Muted => pal.muted,
        Operator => pal.muted,
        Flag => pal.flag,
        Path => pal.path,
        String => pal.str_c,
        Package => pal.package,
        Assignment => pal.assignment,
        Success => pal.success,
        Warning => pal.warning,
        Danger => pal.danger,
        Accent => pal.accent,
        Link => pal.accent,
    }
}

fn spinner_icon_el(ui: kui_ui::Ui&, side: f32, frame_idx: i64, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let sw = max(1.3, side / 14.0);
    let turn = (frame_idx % 10) / 10.0;
    var s: i64 = 0;
    while s < 24 {
        let a = (turn + (s as f32) / 32.0) * TAU;
        let pt = kui_ui::point(side * (0.5 + 0.36 * cos(a)), side * (0.5 + 0.36 * sin(a)));
        if s == 0 { pb.move_to(pt); } else { pb.line_to(pt); }
        s += 1;
    }
    pb.stroke_into(dl, sw, color, true);
    kui_ui::canvas_el(ui, side, side, dl.vertices)
}

fn replay_icon_el(ui: kui_ui::Ui&, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx: f32 = 9.0;
    let cy: f32 = 9.0;
    let r: f32 = 6.0;
    pb.add_arc(cx, cy, r, -2.25, 2.90, 22);
    pb.stroke_into(dl, 1.35, color, true);
    pb.reset();
    pb.move_to(kui_ui::point(cx - 6.5, cy - 6.0));
    pb.line_to(kui_ui::point(cx - 6.5, cy - 2.7));
    pb.line_to(kui_ui::point(cx - 3.0, cy - 2.7));
    pb.stroke_into(dl, 1.35, color, true);
    kui_ui::canvas_el(ui, 18.0, 18.0, dl.vertices)
}

fn format_mmss(secs_in: f32) -> u8[..16] {
    let s = max(0, floor(secs_in) as i64);
    let mins = s / 60;
    let rem = s % 60;
    var out: u8[..16] = [];
    format(out, mins, ":");
    if rem < 10 { out.push('0'); }
    format(out, rem);
    out
}

fn format_pct3(pct: i64) -> u8[..8] {
    var out: u8[..8] = [];
    if pct < 10 { out.push(' '); out.push(' '); }
    else if pct < 100 { out.push(' '); }
    format(out, pct, "%");
    out
}

struct WrappedSlice {
    start: i64 = 0,
    end: i64 = 0,
    width: f32 = 0.0,
}

// Wrap a UTF-8 string into grapheme-aligned rows fitting inside `max_w` (px) using monospace metrics.
fn wrap_mono_text(text: const u8[:], max_w: f32, em: f32) -> WrappedSlice[>..] {
    var rows: WrappedSlice[>..] = [];
    let lim = max(1.0, max_w);
    var para_start: i64 = 0;
    var p: i64 = 0;
    while true {
        while p < text.len && text[p] != '\n' { p += 1; }
        let para_end = p;
        if para_end == para_start {
            rows.push(WrappedSlice { start: para_start, end: para_end, width: 0.0 });
        } else {
            var r_start = para_start;
            var r_w: f32 = 0.0;
            var pos = para_start;
            while pos < para_end {
                var nxt = kgpui::next_grapheme(text, pos);
                if nxt <= pos { nxt = pos + 1; }
                if nxt > para_end { nxt = para_end; }
                let gw = kui_ui::measure_text_width(text[pos..nxt], em, kui_ui::FontFamily.Mono, kui_ui::FontWeight.Regular);
                if r_w + gw > lim && pos > r_start {
                    rows.push(WrappedSlice { start: r_start, end: pos, width: r_w });
                    r_start = pos;
                    r_w = gw;
                } else {
                    r_w += gw;
                }
                pos = nxt;
            }
            rows.push(WrappedSlice { start: r_start, end: para_end, width: r_w });
        }
        if p >= text.len { break; }
        p += 1;
        para_start = p;
    }
    rows
}

struct RenderedRow {
    line_idx: i64 = 0,
    is_first_of_line: bool = false,
    is_last_of_line: bool = false,
    text: u8[..512] = [],
    base_syn: Syntax = Syntax.Ink,
    spans: Span[..64] = [],
    links: TextLink[..16] = [],
    row_width: f32 = 0.0,
    has_meter: bool = false,
    meter_x: f32 = 0.0,
    meter_frac: f32 = 0.0,
    lead_kind: i32 = 0, // 0=none, 1=check, 2=spinner
    spin_frame: i64 = 0,
}

fn build_line_rows(
    line: const TimedLine&,
    line_idx: i64,
    time: f32,
    geom_w: f32,
    em: f32,
    out_rows: RenderedRow[>..]&,
) {
    var full_text: u8[>..] = [];
    var full_spans: Span[>..] = [];
    var full_links: TextLink[>..] = [];
    var base_syn = Syntax.Ink;
    var lead_kind: i32 = 0;
    var spin_frame: i64 = 0;

    if line.kind == LineKind.Prompt {
        full_text.append(line.cwd);
        full_text.push(' ');
        full_text.append(line.symbol);
        full_text.push(' ');
        let indent = full_text.len;
        full_spans.push(Span { start: 0, end: indent, syntax: Syntax.Muted });

        var shown_end: i64 = 0;
        let rel = time - line.at;
        var ki: i64 = 0;
        while ki < line.keys.len {
            if line.keys[ki].at <= rel { shown_end = line.keys[ki].end_byte; } else { break; }
            ki += 1;
        }
        if shown_end > 0 {
            full_text.append(line.text[0..min(shown_end, line.text.len)]);
        }
        var si: i64 = 0;
        while si < line.spans.len {
            let sp = line.spans[si];
            if sp.start >= shown_end { break; }
            let e_pos = min(sp.end, shown_end);
            if e_pos > sp.start {
                full_spans.push(Span { start: indent + sp.start, end: indent + e_pos, syntax: sp.syntax });
            }
            si += 1;
        }
    } else if line.kind == LineKind.Text {
        var sym: const u8[:] = "";
        var mark = Syntax.Ink;
        match line.tone {
            Default => { sym = ""; mark = Syntax.Ink; base_syn = Syntax.Ink; },
            Muted => { sym = ""; mark = Syntax.Muted; base_syn = Syntax.Muted; },
            Accent => { sym = ""; mark = Syntax.Accent; base_syn = Syntax.Accent; },
            Success => { sym = "  "; mark = Syntax.Success; base_syn = Syntax.Ink; lead_kind = 1; },
            Warning => { sym = "! "; mark = Syntax.Warning; base_syn = Syntax.Ink; },
            Danger => { sym = "× "; mark = Syntax.Danger; base_syn = Syntax.Ink; },
        }
        let sym_len = sym.len;
        if sym_len > 0 {
            full_text.append(sym);
            full_spans.push(Span { start: 0, end: sym_len, syntax: mark });
        }
        full_text.append(line.text);
        var li: i64 = 0;
        while li < line.links.len {
            let lk = line.links[li];
            let ls = lk.start + sym_len;
            let le = lk.end + sym_len;
            full_links.push(TextLink { start: ls, end: le, url: lk.url });
            full_spans.push(Span { start: ls, end: le, syntax: Syntax.Link });
            li += 1;
        }
    } else if line.kind == LineKind.Progress {
        base_syn = Syntax.Muted;
        full_text.append(line.text);
    } else if line.kind == LineKind.Task {
        let done = time >= line.end;
        lead_kind = if done { 1 } else { 2 };
        if !done {
            spin_frame = max(0, ((time - line.at) / 0.08) as i64) % 10;
        }
        full_text.append("  ");
        full_text.append(line.text);
        if done && line.done_text.len > 0 {
            let ds = full_text.len;
            full_text.push(' ');
            full_text.append(line.done_text);
            full_spans.push(Span { start: ds, end: full_text.len, syntax: Syntax.Muted });
        }
    }

    let wrapped = wrap_mono_text(full_text, geom_w, em);
    let base_row_count = out_rows.len;
    var wi: i64 = 0;
    while wi < wrapped.len {
        let ws = wrapped[wi];
        var r = RenderedRow {
            line_idx: line_idx,
            is_first_of_line: wi == 0,
            is_last_of_line: wi + 1 == wrapped.len,
            base_syn: base_syn,
            row_width: ws.width,
            lead_kind: if wi == 0 { lead_kind } else { 0 },
            spin_frame: spin_frame,
            ..
        };
        if ws.end > ws.start {
            let n = min(512, ws.end - ws.start);
            if n > 0 { r.text.append(full_text[ws.start..(ws.start + n)]); }
        }
        var si: i64 = 0;
        while si < full_spans.len {
            let sp = full_spans[si];
            let cs = max(sp.start, ws.start);
            let ce = min(sp.end, ws.end);
            if ce > cs && r.spans.len < 64 {
                r.spans.push(Span { start: cs - ws.start, end: ce - ws.start, syntax: sp.syntax });
            }
            si += 1;
        }
        var li: i64 = 0;
        while li < full_links.len {
            let lk = full_links[li];
            let cs = max(lk.start, ws.start);
            let ce = min(lk.end, ws.end);
            if ce > cs && r.links.len < 16 {
                r.links.push(TextLink { start: cs - ws.start, end: ce - ws.start, url: lk.url });
            }
            li += 1;
        }
        out_rows.push(r);
        wi += 1;
    }

    if line.kind == LineKind.Progress && out_rows.len > base_row_count {
        let frac = if line.end <= line.at { 1.0 } else { progress_at((time - line.at) / (line.end - line.at)) };
        let last_i = out_rows.len - 1;
        let start_x = out_rows[last_i].row_width + 10.0;
        if geom_w - start_x < 96.0 {
            out_rows[last_i].is_last_of_line = false;
            out_rows.push(RenderedRow {
                line_idx: line_idx,
                is_first_of_line: false,
                is_last_of_line: true,
                base_syn: Syntax.Muted,
                has_meter: true,
                meter_x: 0.0,
                meter_frac: frac,
                ..
            });
        } else {
            out_rows[last_i].has_meter = true;
            out_rows[last_i].meter_x = start_x;
            out_rows[last_i].meter_frac = frac;
        }
    }
}

fn render_wrapped_row(
    ui: kui_ui::Ui&,
    rr: const RenderedRow&,
    geom_w: f32,
    em: f32,
    line_h: f32,
    p: kui::Paint,
    pal: Palette,
    show_caret: bool,
    cursor_alpha: f32,
    row_idx: i64,
    base_eid: u64,
) -> kui_ui::El {
    var row = kui_ui::div(ui)
        .w_full()
        .h(line_h)
        .relative()
        .flex_row()
        .items_center()
        .overflow_hidden();

    let side = em * 0.92;
    if rr.lead_kind == 1 {
        row = row.child(
            kui_ui::div(ui)
                .absolute().left(0.0).top((line_h - side) * 0.5).size(side)
                .flex_row().items_center().justify_center()
                .child(kui::glyph_icon(ui, kui::Glyph.Check, side, pal.success))
        );
    } else if rr.lead_kind == 2 {
        row = row.child(
            kui_ui::div(ui)
                .absolute().left(0.0).top((line_h - side) * 0.5).size(side)
                .flex_row().items_center().justify_center()
                .child(spinner_icon_el(ui, side, rr.spin_frame, pal.accent))
        );
    }

    var cur: i64 = 0;
    var si: i64 = 0;
    while si < rr.spans.len {
        let sp = rr.spans[si];
        if sp.start > cur && sp.start <= rr.text.len {
            row = row.child(
                kui_ui::text_el(ui, rr.text[cur..sp.start])
                    .text_size(em).line_height(line_h).font_mono()
                    .text_color(syntax_color(pal, rr.base_syn)).whitespace_nowrap()
            );
        }
        let s_pos = max(cur, sp.start);
        let e_pos = min(sp.end, rr.text.len);
        if e_pos > s_pos {
            if sp.syntax == Syntax.Link {
                let lk_id = kui_ui::eid_index(kui_ui::eid_child(base_eid, "link"), row_idx * 16 + si);
                var url_lbl: const u8[:] = rr.text[s_pos..e_pos];
                var li: i64 = 0;
                while li < rr.links.len {
                    if rr.links[li].start == s_pos { url_lbl = rr.links[li].url; break; }
                    li += 1;
                }
                row = row.child(
                    kui_ui::div(ui)
                        .id_u64(lk_id)
                        .role(kgpui::Role.Link)
                        .aria_label(url_lbl)
                        .tab_index(0)
                        .rounded(2.0)
                        .border_b_1()
                        .border_color(pal.accent.opacity(0.62))
                        .hover_bg(p.ink.opacity(0.06))
                        .cursor_pointer()
                        .focus_ring(p.focus)
                        .child(
                            kui_ui::text_el(ui, rr.text[s_pos..e_pos])
                                .text_size(em).line_height(line_h).font_mono()
                                .text_color(pal.accent).whitespace_nowrap()
                        )
                );
            } else {
                row = row.child(
                    kui_ui::text_el(ui, rr.text[s_pos..e_pos])
                        .text_size(em).line_height(line_h).font_mono()
                        .text_color(syntax_color(pal, sp.syntax)).whitespace_nowrap()
                );
            }
            cur = e_pos;
        }
        si += 1;
    }
    if cur < rr.text.len {
        row = row.child(
            kui_ui::text_el(ui, rr.text[cur..rr.text.len])
                .text_size(em).line_height(line_h).font_mono()
                .text_color(syntax_color(pal, rr.base_syn)).whitespace_nowrap()
        );
    }

    if rr.has_meter {
        let bar_w = kui_ui::clampf(geom_w - rr.meter_x - 40.0, 8.0, 96.0);
        let pct_i = round(rr.meter_frac * 100.0) as i64;
        let pct_s = format_pct3(pct_i);
        row = row.child(
            kui_ui::div(ui)
                .absolute().left(rr.meter_x).top((line_h - 4.0) * 0.5)
                .w(bar_w).h(4.0).rounded(2.0).bg(p.line).overflow_hidden()
                .child(kui_ui::div(ui).w(bar_w * rr.meter_frac).h_full().rounded(2.0).bg(pal.accent))
        );
        row = row.child(
            kui_ui::div(ui)
                .absolute().left(rr.meter_x + bar_w + 8.0).top(0.0).w(30.0).h(line_h)
                .flex_row().items_center().justify_end()
                .child(
                    kui_ui::text_el(ui, pct_s)
                        .text_size(em * 0.88).line_height(line_h).font_mono()
                        .text_color(p.secondary).whitespace_nowrap()
                )
        );
    }

    if show_caret {
        row = row.child(
            kui_ui::div(ui)
                .w(8.0)
                .h(em * 1.26)
                .rounded(1.5)
                .flex_none()
                .bg(pal.accent.opacity(cursor_alpha))
        );
    }
    row
}

struct TypewriterTerminal {
    id_str: const u8[:] = "typewriter-terminal",
    title: const u8[:] = "zsh",
    cwd: const u8[:] = "~",
    symbol: const u8[:] = "$",
    label: const u8[:] = "",
    playback: Playback = Playback {},
    speed: f32 = 1.0,
    repeat: bool = true,
    rows: i64 = 11,
    copyable: bool = true,
    has_accent: bool = false,
    accent: kgpui::Hsla = kgpui::Hsla { .. },
    copy_btn: kui_copy_button::CopyButton = kui_copy_button::CopyButton { id_str: "terminal-copy", .. },
    scroll: kui_ui::Slide = kui_ui::Slide {},
    scroll_inited: bool = false,
    dragging: bool = false,
    drag_start_pos: f32 = 0.0,
    drag_resume: bool = false,
    last_reduced: bool = false,
    reduced_inited: bool = false,
    announcement: u8[..128] = [],
    last_action: TerminalAction = TerminalAction.None,
    session: Session = Session {},
}

fn new(id: const u8[:] = "typewriter-terminal") -> TypewriterTerminal {
    var pb = Playback {};
    pb.position = 0.0;
    pb.playing = true;
    pb.rate = 0.0;
    var tt = TypewriterTerminal {
        id_str: id,
        title: "zsh",
        cwd: "~",
        symbol: "$",
        playback: pb,
        speed: 1.0,
        repeat: true,
        rows: 11,
        copyable: true,
        scroll: kui_ui::slide_new(0.0),
        session: compile_default_session(),
        ..
    };
    tt.copy_btn = kui_copy_button::new("terminal-copy", "", "Copy commands").icon_only();
    tt
}

fn with_id(st: TypewriterTerminal&, id: const u8[:]) { st.id_str = id; }
fn with_title(st: TypewriterTerminal&, title: const u8[:]) { st.title = title; }
fn with_cwd(st: TypewriterTerminal&, cwd: const u8[:]) { st.cwd = cwd; }
fn with_symbol(st: TypewriterTerminal&, symbol: const u8[:]) { st.symbol = symbol; }
fn with_label(st: TypewriterTerminal&, label: const u8[:]) { st.label = label; }
fn with_copyable(st: TypewriterTerminal&, copyable: bool) { st.copyable = copyable; }
fn with_loop(st: TypewriterTerminal&, repeat: bool) { st.repeat = repeat; }
fn with_rows(st: TypewriterTerminal&, rows: i64) { st.rows = max(1, rows); }
fn with_accent(st: TypewriterTerminal&, accent: kgpui::Hsla) { st.accent = accent; st.has_accent = true; }

fn set_speed(st: TypewriterTerminal&, speed: f32) {
    if speed == speed && speed > 0.0 && speed < 100.0 {
        st.speed = kui_ui::clampf(speed, 0.25, 4.0);
    }
}

fn with_speed(st: TypewriterTerminal&, speed: f32) { set_speed(st, speed); }

fn set_paused(st: TypewriterTerminal&, paused: bool) {
    st.playback.playing = !paused;
    st.playback.last_secs = -1.0;
}

fn with_paused(st: TypewriterTerminal&, paused: bool) { set_paused(st, paused); }

fn set_steps(st: TypewriterTerminal&, steps: const TerminalStep[:]) {
    st.session = compile_steps(steps, st.cwd, st.symbol);
    st.playback.position = 0.0;
    st.playback.rate = 0.0;
    st.playback.velocity = 0.0;
    st.playback.journey = Journey {};
    st.playback.last_secs = -1.0;
    st.scroll.reset(0.0);
    st.scroll_inited = false;
    st.copy_btn = kui_copy_button::new("terminal-copy", "", "Copy commands").icon_only();
}

fn with_steps(st: TypewriterTerminal&, steps: const TerminalStep[:]) { set_steps(st, steps); }

fn position(st: const TypewriterTerminal&) -> f32 { st.playback.position }
fn duration(st: const TypewriterTerminal&) -> f32 { st.session.duration }
fn is_paused(st: const TypewriterTerminal&) -> bool { !st.playback.playing }

fn seek(st: TypewriterTerminal&, pos: f32) {
    let target = kui_ui::clampf(pos, 0.0, st.session.duration);
    playback_jump(st.playback, target, 0.0, false);
}

fn user_seek(st: TypewriterTerminal&, pos: f32, dur: f32, reduced: bool) {
    let target = kui_ui::clampf(pos, 0.0, st.session.duration);
    playback_jump(st.playback, target, if reduced { 0.0 } else { dur }, false);
    st.last_action = TerminalAction.Seek;
}

fn toggle(st: TypewriterTerminal&, reduced: bool) {
    if st.playback.playing {
        st.playback.playing = false;
        st.playback.last_secs = -1.0;
        st.last_action = TerminalAction.Pause;
    } else {
        st.playback.playing = !reduced && st.session.duration > 0.0;
        st.playback.last_secs = -1.0;
        if st.playback.position >= st.session.duration {
            playback_jump(st.playback, if reduced { st.session.duration } else { 0.0 }, if reduced { 0.0 } else { 0.38 }, false);
        }
        st.last_action = TerminalAction.Play;
    }
}

fn replay(st: TypewriterTerminal&, reduced: bool) {
    st.playback.playing = !reduced && st.session.duration > 0.0;
    playback_jump(st.playback, 0.0, if reduced { 0.0 } else { 0.38 }, false);
    st.last_action = TerminalAction.Replay;
}

fn render(st: TypewriterTerminal&, ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let dark = kui::theme_global().mode == kui::ThemeMode.Dark;
    let reduced = kui::disabled_motion() || ui.reduced_motion;
    let radius = kui::surface_radius();
    let now = kui_ui::now_secs();
    let accent = if st.has_accent { st.accent } else { p.bright };
    let pal = palette_new(p, accent, dark);
    let base_eid = kui_ui::eid_hash(st.id_str);

    st.last_action = TerminalAction.None;

    // Only jump to full session when reduced-motion transitions false -> true (allows seeking under reduced motion!).
    if !st.reduced_inited || reduced != st.last_reduced {
        st.reduced_inited = true;
        st.last_reduced = reduced;
        if reduced {
            st.playback.playing = false;
            playback_jump(st.playback, st.session.duration, 0.0, false);
        }
    }

    let play_id = kui_ui::eid_hash("terminal-play");
    let replay_id = kui_ui::eid_hash("terminal-replay");
    let scrub_id = kui_ui::eid_hash("terminal-scrubber");

    // Interactive buttons
    if ui.was_clicked(play_id) {
        st.toggle(reduced);
        st.announcement.resize(0);
        st.announcement.append(if st.playback.playing { kui::tr(ui, "Playing", "播放中") } else { kui::tr(ui, "Paused", "已暂停") });
    }
    if ui.was_clicked(replay_id) {
        st.replay(reduced);
        st.announcement.resize(0);
        st.announcement.append(kui::tr(ui, "Replaying from start", "从头播放"));
    }

    // Continuous scrubber mouse drag & click-seek with mark snapping
    let sb = ui.bounds_of(scrub_id);
    if st.session.duration > 0.0 {
        var ei: i64 = 0;
        while ei < ui.events.len {
            let uev = ui.events[ei];
            if uev.kind == kui_ui::UiEventKind.MouseDown && uev.button == 1 && sb.size.width > 10.0 {
                if sb.contains(kui_ui::point(uev.x, uev.y)) {
                    st.dragging = true;
                    st.drag_start_pos = st.playback.position;
                    st.drag_resume = st.playback.playing;
                    st.playback.playing = false;
                    let frac = kui_ui::clamp01((uev.x - sb.origin.x) / sb.size.width);
                    let tol = st.session.duration * SNAP_PIXELS / sb.size.width;
                    let snapped = nearest_mark_start(st.session, frac * st.session.duration, tol);
                    playback_jump(st.playback, snapped, 0.0, false);
                    ui.set_focus(scrub_id, false);
                }
            } else if uev.kind == kui_ui::UiEventKind.MouseMove && st.dragging && sb.size.width > 10.0 {
                let frac = kui_ui::clamp01((uev.x - sb.origin.x) / sb.size.width);
                let tol = st.session.duration * SNAP_PIXELS / sb.size.width;
                let snapped = nearest_mark_start(st.session, frac * st.session.duration, tol);
                playback_jump(st.playback, snapped, 0.0, false);
            } else if (uev.kind == kui_ui::UiEventKind.MouseUp && uev.button == 1) || uev.cancelled {
                if st.dragging {
                    st.dragging = false;
                    if uev.cancelled {
                        playback_jump(st.playback, st.drag_start_pos, 0.0, false);
                    } else if sb.size.width > 10.0 {
                        let frac = kui_ui::clamp01((uev.x - sb.origin.x) / sb.size.width);
                        let tol = st.session.duration * SNAP_PIXELS / sb.size.width;
                        let snapped = nearest_mark_start(st.session, frac * st.session.duration, tol);
                        playback_jump(st.playback, snapped, 0.0, false);
                        st.last_action = TerminalAction.Seek;
                    }
                    if st.drag_resume && !reduced && st.playback.position < st.session.duration {
                        st.playback.playing = true;
                        st.playback.last_secs = -1.0;
                    }
                }
            }
            ei += 1;
        }
        if !ui.mouse_down_left && st.dragging {
            st.dragging = false;
            if st.drag_resume && !reduced && st.playback.position < st.session.duration {
                st.playback.playing = true;
                st.playback.last_secs = -1.0;
            }
        }
        if ui.was_clicked_pointer(scrub_id) && !st.dragging && sb.size.width > 10.0 {
            let frac = kui_ui::clamp01((ui.mouse_pos.x - sb.origin.x) / sb.size.width);
            let tol = st.session.duration * SNAP_PIXELS / sb.size.width;
            let snapped = nearest_mark_start(st.session, frac * st.session.duration, tol);
            st.user_seek(snapped, 0.18, reduced);
        }
    }

    // Scrubber keyboard controls (Left/Down/PageUp, Right/Up/PageDown, Home, End, Space, k)
    if ui.is_focused(scrub_id) && st.session.duration > 0.0 {
        var kei: i64 = 0;
        while kei < ui.events.len {
            let uev = ui.events[kei];
            if uev.kind == kui_ui::UiEventKind.KeyDown && !uev.ctrl && !uev.alt && !uev.meta {
                let kname = ui.event_key_name(uev);
                if kname == "Left" || kname == "Down" || kname == "PageUp" {
                    st.user_seek(previous_mark(st.session, st.playback.position), 0.26, reduced);
                } else if kname == "Right" || kname == "Up" || kname == "PageDown" {
                    st.user_seek(next_mark(st.session, st.playback.position), 0.26, reduced);
                } else if kname == "Home" {
                    st.user_seek(0.0, 0.26, reduced);
                } else if kname == "End" {
                    st.user_seek(st.session.duration, 0.26, reduced);
                } else if kname == "Space" || kname == " " || kname == "k" || kname == "K" {
                    st.toggle(reduced);
                }
            }
            kei += 1;
        }
    }

    // Step playback clock
    var anim = false;
    if !reduced && !st.dragging && st.session.duration > 0.0 {
        if playback_step(st.playback, now, st.session.duration, st.speed, st.repeat) {
            anim = true;
        }
    } else {
        st.playback.last_secs = -1.0;
    }

    let fb = ui.bounds_of(base_eid);
    let fallback_w = min(MAX_WIDTH, max(280.0, ui.viewport_w - 24.0));
    let vw = if fb.size.width > 1.0 { min(MAX_WIDTH, fb.size.width) } else { fallback_w };
    let compact = vw < 560.0;
    let inset_px: f32 = if compact { 16.0 } else { 20.0 };
    let em: f32 = if compact { 12.0 } else { 14.0 };
    let line_h: f32 = if compact { 21.0 } else { 24.5 };
    let geom_w = max(1.0, vw - inset_px * 2.0 - 2.0);
    let screen_h = line_h * st.rows + inset_px * 2.0;

    let clearing = st.playback.journey.active && st.playback.journey.clearing;
    let display_time = if clearing { st.session.duration } else { st.playback.position };
    let clear_frac: f32 = if clearing { journey_progress(st.playback.journey) } else { 0.0 };
    let direct = reduced || st.dragging || st.playback.journey.active;

    // Build wrapped rows for all visible lines up to display_time.
    var visible_lines: i64 = 0;
    var li: i64 = 0;
    while li < st.session.lines.len {
        if st.session.lines[li].at <= display_time { visible_lines = li + 1; } else { break; }
        li += 1;
    }

    var all_rows: RenderedRow[>..] = [];
    li = 0;
    while li < visible_lines {
        build_line_rows(st.session.lines[li], li, display_time, geom_w, em, all_rows);
        li += 1;
    }

    let visible_h = screen_h - inset_px * 2.0;
    let scroll_target = max(0.0, line_h * all_rows.len - visible_h);
    if !st.scroll_inited || direct {
        st.scroll.reset(scroll_target);
        st.scroll_inited = true;
    } else if abs(st.scroll.to - scroll_target) > 0.5 {
        st.scroll.duration(scroll_target, 0.26, reduced);
    }
    let scroll_val, scroll_act = st.scroll.value(reduced);
    if scroll_act { anim = true; }
    let scroll_off = max(0.0, scroll_val) + screen_h * clear_frac;

    var screen_el = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(screen_h)
        .overflow_hidden();

    var ri: i64 = 0;
    while ri < all_rows.len {
        let rr = all_rows[ri];
        let line = st.session.lines[rr.line_idx];
        var y = inset_px + line_h * ri - scroll_off;
        if y + line_h > 0.0 && y < screen_h {
            let is_output = line.kind != LineKind.Prompt && line.kind != LineKind.Gap;
            let rise: f32 = if direct || !is_output {
                0.0
            } else {
                kui_ui::clamp01(1.0 - (display_time - line.at) / 0.16)
            };
            y += 4.0 * rise;
            let fade_top: f32 = if scroll_off > 1.0 {
                kui_ui::clamp01((y + line_h * 0.75) / 16.0)
            } else {
                1.0
            };
            let alpha = (1.0 - rise) * fade_top;

            let is_final_row = (ri + 1) == all_rows.len;
            let show_caret = is_final_row && line.kind == LineKind.Prompt;
            let cursor_a: f32 = if direct || !st.playback.playing {
                0.46
            } else if display_time < line.end {
                1.0
            } else {
                0.26 + 0.68 * (0.5 + cos(display_time * 5.7) * 0.5)
            };

            let row_content = render_wrapped_row(
                ui, rr, geom_w, em, line_h, p, pal, show_caret, cursor_a, ri, base_eid,
            );
            screen_el = screen_el.child(
                kui_ui::div(ui)
                    .absolute()
                    .left(inset_px)
                    .right(inset_px)
                    .top(y)
                    .h(line_h)
                    .opacity(alpha)
                    .child(row_content)
            );
        }
        ri += 1;
    }

    if anim { ui.request_animation_frame(); }

    // Title bar with real CopyButton (36x36 at top: 4, right: 8) and no bottom border
    let copy_label = kui::tr(ui, "Copy commands", "复制命令");

    var dots = kui_ui::div(ui).absolute().left(12.0).top(16.0).flex_row().gap(7.0);
    var di: i64 = 0;
    while di < 3 {
        dots = dots.child(
            kui_ui::div(ui).size(11.0).rounded_full().bg(p.ink.opacity(0.04)).border_1().border_color(p.ink.opacity(0.06))
        );
        di += 1;
    }

    var title_bar = kui_ui::div(ui)
        .relative()
        .w_full()
        .h(44.0)
        .bg(p.panel)
        .flex_row()
        .items_center()
        .justify_center()
        .child(dots)
        .child(
            kui_ui::div(ui)
                .px_pad(96.0)
                .min_w_0()
                .truncate()
                .child(
                    kui_ui::text_el(ui, st.title)
                        .text_size(13.0)
                        .font_medium()
                        .text_color(p.secondary)
                        .whitespace_nowrap()
                )
        );

    if st.copyable && st.session.commands.len > 0 {
        var tmp_cb = st.copy_btn;
        tmp_cb.text = st.session.commands;
        tmp_cb.label_str = copy_label;
        let cb_el, _ = tmp_cb.render(ui);
        st.copy_btn.result = tmp_cb.result;
        st.copy_btn.previous = tmp_cb.previous;
        st.copy_btn.clock = tmp_cb.clock;
        st.copy_btn.reset_at = tmp_cb.reset_at;
        st.copy_btn.busy = tmp_cb.busy;
        st.copy_btn.epoch = tmp_cb.epoch;
        title_bar = title_bar.child(
            kui_ui::div(ui)
                .absolute()
                .right(8.0)
                .top(4.0)
                .child(cb_el)
        );
    }

    let terminal_card = kui_ui::div(ui)
        .w_full()
        .flex_col()
        .bg(p.panel)
        .rounded(radius)
        .border_1()
        .border_color(p.line)
        .overflow_hidden()
        .shadow(kui_ui::box_shadow(kgpui::black().opacity(if dark { 0.34 } else { 0.12 }), kui_ui::point(0.0, 22.0), 55.0))
        .child(title_bar)
        .child(screen_el);

    // Scrubber vector canvas using actual measured scrubber width (fallback matches controls layout).
    let frac = if st.session.duration > 0.0 { kui_ui::clamp01(st.playback.position / st.session.duration) } else { 0.0 };
    let est_scrub_w = max(60.0, vw - (if vw >= 400.0 { 196.0 } else { 108.0 }));
    let scrub_w = if sb.size.width > 20.0 { sb.size.width } else { est_scrub_w };
    let scrub_h: f32 = 44.0;
    let cy = scrub_h * 0.5;
    var sdl = kui_ui::DrawList { .. };
    var spb = kui_ui::PathBuilder { .. };
    spb.add_rounded_rect(0.0, cy - 1.5, scrub_w, 3.0, 2.0, 2.0);
    spb.fill_into(sdl, p.line);
    if frac > 0.005 {
        spb.reset();
        spb.add_rounded_rect(0.0, cy - 1.5, scrub_w * frac, 3.0, 2.0, 2.0);
        spb.fill_into(sdl, accent.opacity(0.74));
    }
    var mi: i64 = 1;
    while mi < st.session.marks.len {
        let mx = (st.session.marks[mi].at / max(0.001, st.session.duration)) * scrub_w;
        spb.reset();
        spb.add_rounded_rect(mx - 0.5, cy - 3.0, 1.0, 6.0, 0.5, 0.5);
        spb.fill_into(sdl, p.faint.opacity(0.48));
        mi += 1;
    }
    let tx = kui_ui::clampf(scrub_w * frac, 7.0, max(7.0, scrub_w - 7.0));
    spb.reset();
    spb.add_circle(tx, cy, 7.0, 20);
    spb.fill_into(sdl, p.line.blend(p.ink.opacity(0.16)));
    spb.reset();
    spb.add_circle(tx, cy, 6.0, 20);
    spb.fill_into(sdl, p.panel);

    let cur_s = format_mmss(st.playback.position);
    let dur_s = format_mmss(st.session.duration);
    var time_str: u8[..32] = [];
    format(time_str, cur_s, " / ", dur_s);

    let scrubber = kui_ui::div(ui)
        .id_u64(scrub_id)
        .role(kgpui::Role.Slider)
        .aria_label(kui::tr(ui, "Session position", "会话位置"))
        .aria_min_numeric_value(0.0)
        .aria_max_numeric_value(st.session.duration)
        .aria_numeric_value(st.playback.position)
        .aria_value(time_str)
        .tab_index(0)
        .flex_1()
        .min_w(44.0)
        .h(scrub_h)
        .flex_row()
        .items_center()
        .justify_center()
        .rounded(radius)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui_ui::canvas_el(ui, scrub_w, scrub_h, sdl.vertices));

    let play_lbl = if st.playback.playing {
        kui::tr(ui, "Pause typing", "暂停打字")
    } else if st.playback.position >= st.session.duration && !st.repeat {
        kui::tr(ui, "Replay typing", "重新播放")
    } else {
        kui::tr(ui, "Play typing", "播放打字")
    };

    let play_btn = kui_ui::div(ui)
        .id_u64(play_id)
        .role(kgpui::Role.Button)
        .aria_label(play_lbl)
        .aria_toggled(if st.playback.playing { kgpui::Toggled.True } else { kgpui::Toggled.False })
        .tab_index(0)
        .size(44.0)
        .mr(8.0)
        .flex_none()
        .rounded_full()
        .flex_row()
        .items_center()
        .justify_center()
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(kui::glyph_icon(ui, if st.playback.playing { kui::Glyph.Pause } else { kui::Glyph.Play }, 15.0, p.secondary));

    let replay_btn = kui_ui::div(ui)
        .id_u64(replay_id)
        .role(kgpui::Role.Button)
        .aria_label(kui::tr(ui, "Replay from the start", "从头播放"))
        .tab_index(0)
        .size(44.0)
        .flex_none()
        .rounded_full()
        .flex_row()
        .items_center()
        .justify_center()
        .hover_bg(p.hover)
        .cursor_pointer()
        .focus_ring(p.focus)
        .child(replay_icon_el(ui, p.secondary));

    var controls = kui_ui::div(ui)
        .w_full()
        .h(44.0)
        .flex_row()
        .items_center()
        .gap(4.0)
        .child(play_btn)
        .child(scrubber);

    if vw >= 400.0 {
        controls = controls.child(
            kui_ui::div(ui)
                .w(84.0)
                .flex_none()
                .flex_row()
                .items_center()
                .justify_center()
                .child(kui_ui::text_el(ui, time_str).text_size(12.0).text_color(p.faint).whitespace_nowrap())
        );
    }
    controls = controls.child(replay_btn);

    let fig_label = if st.label.len > 0 { st.label } else { kui::tr(ui, "Terminal session", "终端会话") };
    var figure = kui_ui::div(ui)
        .id_u64(base_eid)
        .role(kgpui::Role.Figure)
        .aria_label(fig_label)
        .aria_description(st.session.transcript)
        .relative()
        .w_full()
        .max_w(MAX_WIDTH)
        .flex_col()
        .gap(16.0)
        .child(terminal_card)
        .child(controls);

    if st.announcement.len > 0 {
        figure = figure.child(
            kui_ui::div(ui)
                .id("terminal-status")
                .absolute().size(0.0)
                .role(kgpui::Role.Status)
                .aria_label(st.announcement)
        );
    }
    figure
}

var g_term: TypewriterTerminal = TypewriterTerminal {};
var g_term_session: i64 = -1;

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let p = kui::paint_get();
    let fresh = ui.begin_demo("demo:typewriter-terminal:session", false) || g_term_session != ui.kg_session_id;
    if fresh {
        g_term = new("typewriter-terminal");
        g_term_session = ui.kg_session_id;
    }
    let pad_x: f32 = if ui.viewport_w >= 600.0 { 53.2 } else { 12.0 };
    kui_ui::div(ui)
        .w_full()
        .min_h(520.0)
        .px_pad(pad_x)
        .py_pad(36.0)
        .bg(p.stage)
        .flex_col()
        .items_center()
        .justify_center()
        .child(g_term.render(ui))
}
