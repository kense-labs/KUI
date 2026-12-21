namespace kui;
import shell_data;
import std;

let workspace_menu = 100000;
let user_menu = 100001;
let command_menu = 100002;
let dismiss_menu = 100003;
let command_input = 100004;
let workspace_option = 100010;
let account_option = 100020;
let workspaces = ["Acme", "Fieldwork", "Northwind"];
let accounts = ["Preferences", "Integrations", "Workspace settings"];
let accounts_zh = ["偏好设置", "集成", "工作区设置"];
struct ShellMenu {
    open: i64, workspace: i64 = -1, selected: i64,
}
fn workspace_label(menu: ShellMenu, config: ShellPreset) -> const u8[:] {
    if menu.workspace >= 0 && menu.workspace < workspaces.len { return workspaces[menu.workspace]; }
    config.workspace
}
fn shell_route(config: ShellPreset, index: i64, zh: bool = false) -> const u8[:] {
    if index < 0 { return ""; }
    if index < config.items.len {
        let item = config.items[index];
        if zh { return item.zh; }
        return item.label;
    }
    let account = index - config.items.len;
    if account >= accounts.len { return ""; }
    if zh { return accounts_zh[account]; }
    accounts[account]
}
fn folded_byte(c: u8) -> u8 {
    if c >= 'A' && c <= 'Z' { return c + 32; }
    c
}
fn shell_matches(label: const u8[:], query: const u8[:]) -> bool {
    if query.len == 0 { return true; }
    if query.len > label.len { return false; }
    for i in label.len - query.len + 1 {
        var j = 0;
        while j < query.len && folded_byte(label[i + j]) == folded_byte(query[j]) { j++; }
        if j == query.len { return true; }
    }
    false
}
struct ShellResults { rows: i64[7], count: i64 }
fn shell_results(config: ShellPreset, query: const u8[:], zh: bool = false) -> ShellResults {
    var result = ShellResults { .. };
    for i in config.items.len {
        if shell_matches(config.shell_route(i, zh), query) {
            result.rows[result.count] = i;
            result.count++;
            if result.count == result.rows.len { break; }
        }
    }
    result
}
fn menu_step(selected: i64, count: i64, backwards: bool) -> i64 {
    if count == 0 { return 0; }
    if backwards {
        if selected == 0 { return count - 1; }
        return selected - 1;
    }
    if selected + 1 >= count { return 0; }
    selected + 1
}
fn menu_option(menu: ShellMenu, results: ShellResults) -> i64 {
    if menu.open == workspace_menu { return workspace_option + menu.selected; }
    if menu.open == user_menu { return account_option + menu.selected; }
    if menu.open == command_menu && menu.selected >= 0 && menu.selected < results.count {
        return 10 + results.rows[menu.selected];
    }
    0
}
fn menu_move(menu: ShellMenu&, results: ShellResults, backwards: bool) {
    if menu.open == 0 { return; }
    let count = if menu.open == command_menu { results.count } else { 3 };
    menu.selected = menu_step(menu.selected, count, backwards);
}

let dismiss_news = 100040;
let guide_head = 100041;
let guide_step = 100042;
let changelog = 100046;
let guide_labels = ["Create workspace", "Connect first integration", "Invite a teammate", "Run your first task"];
let guide_zh = ["创建工作区", "连接首个应用", "邀请团队成员", "运行首个任务"];
struct Guide { news: i64 = 2, expanded: bool, checks: i64 = 1, scroll: f32 }
fn guide_percent(checks: i64) -> i64 {
    let done = (checks & 1) + ((checks >> 1) & 1) + ((checks >> 2) & 1) + ((checks >> 3) & 1);
    if done == 1 { return 13; }
    done * 25
}
fn guide_action(g: Guide&, id: i64) {
    if id == dismiss_news { g.news = max(0, g.news - 1); }
    if id == guide_head {
        g.expanded = !g.expanded;
        g.scroll = if g.expanded { 100000 } else { 0 };
    }
    if id >= guide_step && id < guide_step + 4 { g.checks ^= 1 << (id - guide_step); }
}
