// AccessEditor (ShareAccess) — Invite collaborators by validated email, edit per-person
// permissions with animated Fold role menus, remove + undo removal, toggle general link access,
// and copy link with clipboard result feedback.
// Exact 1:1 pure-K port of KUI registry/src/components/share_access.rs
// and apps/story/src/family_story/operations.rs.

namespace kui_share_access;

import std;
import engine.color;
import engine.motion;
import engine.style;
import engine.state;
import engine.element;
import foundation.theme;
import primitives.control;
import primitives.family;
import primitives.editor;
import primitives.glyph;
import primitives.clipboard;
import primitives.ops_surface;

enum AccessRole {
    Owner,
    Edit,
    Comment,
    View,
}

struct Person {
    name: u8[..96] = [],
    email: u8[..128] = [],
    role: AccessRole = AccessRole.View,
}

enum AccessEventKind {
    None,
    Invite,
    RoleChanged,
    Remove,
    Undo,
    LinkAccess,
}

struct AccessEvent {
    kind: AccessEventKind = AccessEventKind.None,
    email: u8[..128] = [],
    role: AccessRole = AccessRole.View,
    public_link: bool = false,
}

struct AccessEditor {
    id_str: const u8[:] = "share-access",
    document: const u8[:] = "Q3 launch plan",
    url: const u8[:] = "https://workspace.example/q3-launch",
    people: Person[..16] = [],
    open: bool = true,
    public_link: bool = false,
    open_menu_idx: i64 = -1,
    has_removed: bool = false,
    removed_pos: i64 = 0,
    removed_person: Person = Person {},
    invite_error: bool = false,
    copied_state: i32 = 0, // 0 = none, 1 = ok, -1 = failed
    editor: kui::Editor = kui::Editor { id: 0 },
    editor_init: bool = false,
}

fn person_make(name: const u8[:], email: const u8[:], role: AccessRole) -> Person {
    var nb: u8[..96] = [];
    let nn = min(name.len, 96);
    if nn > 0 { nb.append(name[0..nn]); }
    var eb: u8[..128] = [];
    let en = min(email.len, 128);
    if en > 0 { eb.append(email[0..en]); }
    Person { name: nb, email: eb, role: role }
}

fn role_label(ui: const kui_ui::Ui&, r: AccessRole) -> const u8[:] {
    match r {
        Owner => kui::tr(ui, "Owner", "所有者"),
        Edit => kui::tr(ui, "Can edit", "可编辑"),
        Comment => kui::tr(ui, "Can comment", "可评论"),
        View => kui::tr(ui, "Can view", "可查看"),
    }
}

fn lower_ascii(b: u8) -> u8 {
    if b >= 'A' && b <= 'Z' { return b + 32; }
    b
}

fn eq_ascii_ci(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    var i: i64 = 0;
    while i < a.len {
        if lower_ascii(a[i]) != lower_ascii(b[i]) { return false; }
        i += 1;
    }
    true
}

fn is_valid_email(s: const u8[:]) -> bool {
    var at_pos: i64 = -1;
    var i: i64 = 0;
    while i < s.len {
        let b = s[i];
        if b == ' ' || b == '\t' || b == '\n' || b == '\r' { return false; }
        if b == '@' {
            if at_pos >= 0 { return false; }
            at_pos = i;
        }
        i += 1;
    }
    if at_pos <= 0 || at_pos + 3 > s.len { return false; }
    var has_dot = false;
    var j = at_pos + 1;
    while j < s.len {
        if s[j] == '.' && j > at_pos + 1 && j + 1 < s.len {
            has_dot = true;
            break;
        }
        j += 1;
    }
    has_dot
}

fn utf8_initials(name: const u8[:]) -> u8[..16] {
    var out: u8[..16] = [];
    var words: i64 = 0;
    var in_word = false;
    var off: i64 = 0;
    while off < name.len && words < 2 {
        let cp, nxt = kui_ui::utf8_next(name, off);
        let is_sp = cp == 32 || cp == 9 || cp == 10 || cp == 13;
        if is_sp {
            in_word = false;
        } else if !in_word {
            in_word = true;
            words += 1;
            let span = nxt - off;
            if out.len + span <= 16 {
                out.append(name[off..nxt]);
            }
        }
        if nxt <= off { off += 1; } else { off = nxt; }
    }
    out
}

fn ops_avatar_el(ui: kui_ui::Ui&, name: const u8[:], idx: i64) -> kui_ui::El {
    let p = kui::paint_get();
    let hues: u32[5] = [0x8a65ac, 0x327982, 0xab6b49, 0x5f71a1, 0x997536];
    kui_ui::div(ui)
        .size(28.0)
        .flex_none()
        .rounded_full()
        .bg(kui_ui::rgb(hues[max(0, idx) % 5]).opacity(0.18))
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, utf8_initials(name)).text_size(10.0).text_color(p.ink).whitespace_nowrap())
}

fn ops_badge_el(ui: kui_ui::Ui&, text: const u8[:]) -> kui_ui::El {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    kui_ui::div(ui)
        .flex_none()
        .px_pad(6.0)
        .py_pad(2.0)
        .rounded(r)
        .bg(p.stage)
        .flex_row()
        .items_center()
        .justify_center()
        .child(kui_ui::text_el(ui, text).text_size(11.0).text_color(p.ink).whitespace_nowrap())
}

fn new(
    id: const u8[:] = "share-access",
    document: const u8[:] = "Q3 launch plan",
    url: const u8[:] = "https://workspace.example/q3-launch",
    ph: const u8[:] = "Add people by email…",
) -> AccessEditor {
    let ed = kui::editor_new(str(id, "-email"), kui::InputMode.Single, ph);
    AccessEditor {
        id_str: id,
        document: document,
        url: url,
        people: [],
        open: true,
        public_link: false,
        open_menu_idx: -1,
        has_removed: false,
        removed_pos: 0,
        removed_person: Person {},
        invite_error: false,
        copied_state: 0,
        editor: ed,
        editor_init: true,
    }
}

fn with_people(ae: AccessEditor, list: const Person[:]) -> AccessEditor {
    var out = ae;
    let n = min(16, list.len);
    out.people.resize(n, Person {});
    var i: i64 = 0;
    while i < n {
        out.people[i] = list[i];
        i += 1;
    }
    out
}

fn add_invited_person(ae: AccessEditor&, email: const u8[:]) {
    if ae.people.len >= 16 { return; }
    var at: i64 = email.len;
    var i: i64 = 0;
    while i < email.len {
        if email[i] == '@' { at = i; break; }
        i += 1;
    }
    let local_name = if at > 0 { email[0..at] } else { email };
    let idx = ae.people.len;
    ae.people.resize(idx + 1, Person {});
    ae.people[idx] = person_make(local_name, email, AccessRole.View);
}

fn remove_person_at(ae: AccessEditor&, idx: i64) -> Person {
    let removed = ae.people[idx];
    let n = ae.people.len;
    var i = idx;
    while i + 1 < n {
        ae.people[i] = ae.people[i + 1];
        i += 1;
    }
    ae.people.resize(n - 1, Person {});
    removed
}

fn insert_person_at(ae: AccessEditor&, pos_in: i64, person: Person) {
    if ae.people.len >= 16 { return; }
    let n = ae.people.len;
    let pos = max(0, min(n, pos_in));
    ae.people.resize(n + 1, Person {});
    var i = n;
    while i > pos {
        ae.people[i] = ae.people[i - 1];
        i -= 1;
    }
    ae.people[pos] = person;
}

fn render(ae: AccessEditor&, ui: kui_ui::Ui&) -> kui_ui::El, AccessEvent {
    let p = kui::paint_get();
    let r = kui::surface_radius();
    let rm = kui::disabled_motion() || ui.reduced_motion;
    let base = kui_ui::eid_hash(ae.id_str);
    let share_id = kui_ui::eid_child(base, "share");
    let invite_id = kui_ui::eid_child(base, "invite");
    let undo_id = kui_ui::eid_child(base, "undo");
    let access_id = kui_ui::eid_child(base, "access");
    let copy_id = kui_ui::eid_child(base, "copy");
    let done_id = kui_ui::eid_child(base, "done");
    let role_ns = kui_ui::eid_child(base, "role");
    let set_ns = kui_ui::eid_child(base, "set");
    let rem_ns = kui_ui::eid_child(base, "remove");
    let panel_fold_id = kui_ui::eid_child(base, "share-panel");
    let panel_body_id = kui_ui::eid_child(base, "share-panel-body");
    let menu_fold_ns = kui_ui::eid_child(base, "access-menu");
    let menu_body_ns = kui_ui::eid_child(base, "access-menu-body");

    if !ae.editor_init || ae.editor.id == 0 {
        ae.editor = kui::editor_new(str(ae.id_str, "-email"), kui::InputMode.Single, kui::tr(ui, "Add people by email…", "输入邀请邮箱…"));
        ae.editor_init = true;
    }

    var ev = AccessEvent {};

    if ui.was_clicked(share_id) {
        ae.open = !ae.open;
    }
    if ui.was_clicked(done_id) {
        ae.open = false;
        ae.open_menu_idx = -1;
    }
    if ae.open && ui.key_pressed_named("Escape") {
        if ae.open_menu_idx >= 0 {
            let prev = ae.open_menu_idx;
            ae.open_menu_idx = -1;
            ui.set_focus(kui_ui::eid_index(role_ns, prev), true);
        } else if !ui.is_focused(ae.editor.id) {
            ae.open = false;
            ui.set_focus(share_id, true);
        }
    }

    if ae.open {
        let ed_ev = ae.editor.handle_input(ui);
        if ui.was_clicked(invite_id) || ed_ev == kui::EditEvent.Submitted {
            let raw_trim = trim(ae.editor.text_value());
            var norm: u8[..128] = [];
            let lim = min(raw_trim.len, 128);
            var li: i64 = 0;
            while li < lim {
                norm.push(lower_ascii(raw_trim[li]));
                li += 1;
            }
            var dup = false;
            var di: i64 = 0;
            while di < ae.people.len {
                if eq_ascii_ci(ae.people[di].email, norm) {
                    dup = true;
                    break;
                }
                di += 1;
            }
            if !is_valid_email(norm) || dup {
                ae.invite_error = true;
            } else {
                ae.invite_error = false;
                ae.editor.set_text("");
                ev = AccessEvent { kind: AccessEventKind.Invite, email: norm, .. };
            }
        }

        if ae.has_removed && ui.was_clicked(undo_id) {
            let restored = ae.removed_person;
            let pos = ae.removed_pos;
            ae.has_removed = false;
            insert_person_at(ae, pos, restored);
            ev = AccessEvent { kind: AccessEventKind.Undo, email: restored.email, .. };
        }

        if ui.was_clicked(access_id) {
            ae.public_link = !ae.public_link;
            ev = AccessEvent { kind: AccessEventKind.LinkAccess, public_link: ae.public_link, .. };
        }

        if ui.was_clicked(copy_id) {
            let ok = kui::clipboard_write(ui, ae.url);
            ae.copied_state = if ok { 1 } else { -1 };
        }

        // Per-person role menu buttons
        var pi: i64 = 0;
        while pi < ae.people.len {
            if ae.people[pi].role != AccessRole.Owner {
                let role_btn_id = kui_ui::eid_index(role_ns, pi);
                if ui.was_clicked(role_btn_id) {
                    ae.open_menu_idx = if ae.open_menu_idx == pi { -1 } else { pi };
                }
                if ae.open_menu_idx == pi {
                    let choices: AccessRole[3] = [AccessRole.View, AccessRole.Comment, AccessRole.Edit];
                    var cj: i64 = 0;
                    while cj < 3 {
                        let set_id = kui_ui::eid_index(set_ns, pi * 4 + cj);
                        if ui.was_clicked(set_id) {
                            ae.people[pi].role = choices[cj];
                            ae.open_menu_idx = -1;
                            ev = AccessEvent { kind: AccessEventKind.RoleChanged, email: ae.people[pi].email, role: choices[cj], .. };
                            break;
                        }
                        cj += 1;
                    }
                    let rem_id = kui_ui::eid_index(rem_ns, pi);
                    if ui.was_clicked(rem_id) {
                        let rem = remove_person_at(ae, pi);
                        ae.removed_person = rem;
                        ae.removed_pos = pi;
                        ae.has_removed = true;
                        ae.open_menu_idx = -1;
                        ev = AccessEvent { kind: AccessEventKind.Remove, email: rem.email, .. };
                        break;
                    }
                }
            }
            pi += 1;
        }
    }

    let share_lbl = kui::tr(ui, "Share", "分享");

    var root = kui_ui::div(ui)
        .id_u64(base)
        .w_full()
        .max_w(520.0)
        .p(16.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_col()
        .gap(12.0)
        .child(
            kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0)
                .child(kui::ops_title(ui, ae.document).flex_1().truncate())
                .child(kui::ops_text_action(ui, share_id, share_lbl, false).expanded(ae.open))
        );

    // Measured-height Fold on "share-panel" (0.24s, estimate 390, wrap(12))
    var anim_active = false;
    var panel_a: f32 = if ae.open { 1.0 } else { 0.0 };
    var panel_saved_h: f32 = 390.0;
    let pb = ui.bounds_of(panel_body_id);
    {
        let ps .= ui.state_of(panel_fold_id);
        if !ps.initialized {
            ps.initialized = true;
            ps.primary_slide.reset(panel_a);
            ps.float_val = 390.0;
        }
        if pb.size.height > 1.0 { ps.float_val = pb.size.height; }
        panel_saved_h = max(1.0, ps.float_val);
        ps.primary_slide.duration(if ae.open { 1.0 } else { 0.0 }, 0.24, rm);
        let pv, pa = ps.primary_slide.value(rm);
        panel_a = kui_ui::clamp01(pv);
        if pa { anim_active = true; }
    }

    if !ae.open && panel_a <= 0.001 {
        if anim_active { ui.request_animation_frame(); }
        return root, ev;
    }

    let email_box = kui_ui::div(ui)
        .flex_1()
        .min_w(0.0)
        .h(36.0)
        .px_pad(8.0)
        .rounded(r)
        .bg(p.panel)
        .border_1()
        .border_color(p.line)
        .flex_row()
        .items_center()
        .child(kui::input_line(ui, ae.editor, ae.editor.placeholder, 13.0, 20.0, p.ink, p.faint, p.bright.opacity(0.18)));

    let invite_btn = kui::ops_text_action(ui, invite_id, kui::tr(ui, "Invite", "邀请"), true);

    var body = kui_ui::div(ui)
        .id_u64(panel_body_id)
        .w_full()
        .flex_none()
        .flex_col()
        .gap(8.0)
        .child(kui::ops_divider(ui))
        .child(kui::ops_title(ui, str(share_lbl, " “", ae.document, "”")))
        .child(
            kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0)
                .child(email_box)
                .child(invite_btn)
        );

    if ae.invite_error {
        body = body.child(kui::ops_note(ui, kui::tr(ui, "Enter a new, valid email address.", "请输入尚未加入的有效邮箱。")));
    }

    body = body.child(kui::ops_note(ui, str(kui::tr(ui, "People with access", "拥有访问权限的成员"), " · ", ae.people.len)));

    var ri: i64 = 0;
    while ri < ae.people.len {
        let person = ae.people[ri];
        var row = kui_ui::div(ui)
            .w_full()
            .flex_row()
            .flex_wrap()
            .items_center()
            .gap(8.0)
            .child(ops_avatar_el(ui, person.name, ri))
            .child(
                kui_ui::div(ui).flex_1().min_w(0.0).flex_col().gap(0.0)
                    .child(kui::ops_title(ui, person.name).truncate())
                    .child(kui::ops_note(ui, person.email).truncate())
            );

        if person.role == AccessRole.Owner {
            row = row.child(ops_badge_el(ui, role_label(ui, person.role)));
        } else {
            let role_btn_id = kui_ui::eid_index(role_ns, ri);
            let rlbl = role_label(ui, person.role);
            row = row.child(kui::ops_text_action(ui, role_btn_id, rlbl, false).expanded(ae.open_menu_idx == ri));
        }
        body = body.child(row);

        // Per-person Fold ("access-menu", i, 0.20s, estimate 34, wrap(8))
        let menu_open = ae.open_menu_idx == ri && person.role != AccessRole.Owner;
        let mfid = kui_ui::eid_index(menu_fold_ns, ri);
        let mbid = kui_ui::eid_index(menu_body_ns, ri);
        var menu_a: f32 = if menu_open { 1.0 } else { 0.0 };
        var menu_saved_h: f32 = 34.0;
        let mb = ui.bounds_of(mbid);
        {
            let ms .= ui.state_of(mfid);
            if !ms.initialized {
                ms.initialized = true;
                ms.primary_slide.reset(menu_a);
                ms.float_val = 34.0;
            }
            if mb.size.height > 1.0 { ms.float_val = mb.size.height; }
            menu_saved_h = max(1.0, ms.float_val);
            ms.primary_slide.duration(if menu_open { 1.0 } else { 0.0 }, 0.20, rm);
            let mv, ma = ms.primary_slide.value(rm);
            menu_a = kui_ui::clamp01(mv);
            if ma { anim_active = true; }
        }

        if menu_open || menu_a > 0.001 {
            let choices: AccessRole[3] = [AccessRole.View, AccessRole.Comment, AccessRole.Edit];
            var sub_row = kui_ui::div(ui)
                .id_u64(mbid)
                .w_full()
                .flex_none()
                .flex_row()
                .flex_wrap()
                .items_center()
                .gap(8.0);
            var cj: i64 = 0;
            while cj < 3 {
                let set_id = kui_ui::eid_index(set_ns, ri * 4 + cj);
                sub_row = sub_row.child(kui::ops_text_action(ui, set_id, role_label(ui, choices[cj]), person.role == choices[cj]));
                cj += 1;
            }
            let rem_id = kui_ui::eid_index(rem_ns, ri);
            sub_row = sub_row.child(
                kui::ops_action(ui, rem_id, kui::tr(ui, "Remove", "移除"), false)
                    .size(30.0)
                    .child(kui::glyph_icon(ui, kui::Glyph.Trash, 16.0, p.secondary))
            );

            var menu_shell = kui_ui::div(ui)
                .w_full()
                .flex_none()
                .mt(-8.0 * (1.0 - menu_a))
                .opacity(menu_a)
                .child(sub_row);
            if menu_a < 0.999 {
                menu_shell = menu_shell.h(menu_saved_h * menu_a).overflow_hidden();
            }
            body = body.child(menu_shell);
        }
        ri += 1;
    }

    body = body.child(kui::ops_divider(ui));

    if ae.has_removed {
        body = body.child(
            kui_ui::div(ui).w_full().flex_row().items_center()
                .child(kui::ops_text_action(ui, undo_id, kui::tr(ui, "Undo removal", "撤销移除"), false))
        );
    }

    let access_lbl = if ae.public_link {
        kui::tr(ui, "Anyone with the link", "获得链接的任何人")
    } else {
        kui::tr(ui, "Restricted", "访问受限")
    };

    body = body.child(
        kui_ui::div(ui).w_full().flex_row().flex_wrap().items_center().gap(8.0)
            .child(kui::ops_note(ui, kui::tr(ui, "General access", "链接权限")))
            .child(kui::ops_text_action(ui, access_id, access_lbl, false))
    );

    let copy_lbl = if ae.copied_state > 0 {
        kui::tr(ui, "Copied", "已复制")
    } else if ae.copied_state < 0 {
        kui::tr(ui, "Copy failed · Retry", "复制失败 · 重试")
    } else {
        kui::tr(ui, "Copy link", "复制链接")
    };
    let done_lbl = kui::tr(ui, "Done", "完成");

    body = body.child(
        kui_ui::div(ui).w_full().flex_row().items_center().gap(8.0)
            .child(kui::ops_text_action(ui, copy_id, copy_lbl, false))
            .child(kui::ops_text_action(ui, done_id, done_lbl, true))
    );

    var panel_shell = kui_ui::div(ui)
        .w_full()
        .flex_none()
        .mt(-12.0 * (1.0 - panel_a))
        .opacity(panel_a)
        .child(body);
    if panel_a < 0.999 {
        panel_shell = panel_shell.h(panel_saved_h * panel_a).overflow_hidden();
    }

    if anim_active { ui.request_animation_frame(); }
    return root.child(panel_shell), ev;
}

// --- Session-Isolated Preview Demo (previews[16] + begin_demo) ---

var demo_previews: AccessEditor[16] = [AccessEditor {}; 16];

let DEMO_KEYS: (const u8[:])[16] = [
    "demo:share-access:0", "demo:share-access:1", "demo:share-access:2", "demo:share-access:3",
    "demo:share-access:4", "demo:share-access:5", "demo:share-access:6", "demo:share-access:7",
    "demo:share-access:8", "demo:share-access:9", "demo:share-access:10", "demo:share-access:11",
    "demo:share-access:12", "demo:share-access:13", "demo:share-access:14", "demo:share-access:15",
];

fn demo(ui: kui_ui::Ui&) -> kui_ui::El {
    let slot = if ui.preview_slot >= 0 && ui.preview_slot < 16 { ui.preview_slot } else { 0 };
    let ae .= demo_previews[slot];
    if ui.begin_demo(DEMO_KEYS[slot]) {
        let people: Person[4] = [
            person_make("Jasmine Brooks", "jasmine@workspace.example", AccessRole.Owner),
            person_make("Nathan Cole", "nathan@workspace.example", AccessRole.Edit),
            person_make("Chloe Nguyen", "chloe@workspace.example", AccessRole.Comment),
            person_make("Daniel Kim", "daniel@workspace.example", AccessRole.View),
        ];
        ae = new(
            "share-access",
            kui::tr(ui, "Q3 launch plan", "第三季度发布计划"),
            "https://workspace.example/q3-launch",
            kui::tr(ui, "Add people by email…", "输入邀请邮箱…"),
        ).with_people(people);
    }
    ae.document = kui::tr(ui, "Q3 launch plan", "第三季度发布计划");
    ae.editor.placeholder = kui::tr(ui, "Add people by email…", "输入邀请邮箱…");

    let el, ev = ae.render(ui);
    if ev.kind == AccessEventKind.Invite {
        add_invited_person(ae, ev.email);
    }
    el
}
