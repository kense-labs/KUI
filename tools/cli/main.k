// KUI Copy-Source Registry CLI (`kui`) in pure K, powered by `kcli`.
// Subcommands:
//   kui init [--path DIR] [--registry DIR] [--registry-url URL]
//   kui add <IDS...> [--path DIR] [--registry DIR] [--force]
//   kui doctor [--path DIR]
//   kui sync-mod [--path DIR]
//   kui list [--category CAT]
// Built-in via kcli: --help, --version, --json, completion bash|zsh|fish.

import std;
import os;
import json;
import kcli;
import kui_catalog;
import kui_catalog.catalog;

const KUI_VERSION: const u8[:]          = "0.2.0";
const DEFAULT_REGISTRY_URL: const u8[:] = "https://kense-labs.github.io/KUI/r/{name}.json";
const RAW_GITHUB_BASE: const u8[:]      = "https://raw.githubusercontent.com/kense-labs/KUI/main/";

struct GlobalFlags {
    @kcli::Flag("json", "Emit machine-readable JSON output")
    @kcli::Global
    json_out: bool = false,
}

@kcli::Command("init", "Initialize kui.toml, k.kcl, and KUI foundation source in a project")
struct InitArgs {
    @kcli::Flag("path", "Target project directory")
    @kcli::Short('p')
    path: u8[..511] = ".",

    @kcli::Flag("registry", "Local KUI source directory override")
    @kcli::Short('r')
    @kcli::Env("KUI_REGISTRY")
    registry: u8[..511] = "",

    @kcli::Flag("registry-url", "Remote registry item JSON URL template")
    @kcli::Env("KUI_REGISTRY_URL")
    registry_url: u8[..511] = "",
}

@kcli::Command("add", "Install one or more KUI components and dependencies into ui/")
struct AddArgs {
    @kcli::Flag("path", "Target project directory")
    @kcli::Short('p')
    path: u8[..511] = ".",

    @kcli::Flag("registry", "Local KUI source directory override")
    @kcli::Short('r')
    @kcli::Env("KUI_REGISTRY")
    registry: u8[..511] = "",

    @kcli::Flag("force", "Overwrite existing component files")
    @kcli::Short('f')
    force: bool = false,

    @kcli::Positional("IDS", "Component IDs to install")
    @kcli::Required
    @kcli::Variadic
    ids: u8[..127] = "",
}

@kcli::Command("doctor", "Verify kui.toml, k.kcl, foundation, engine bridge, and ui/mod.k")
struct DoctorArgs {
    @kcli::Flag("path", "Target project directory")
    @kcli::Short('p')
    path: u8[..511] = ".",
}

@kcli::Command("sync-mod", "Regenerate ui/mod.k and ui/kui.k from installed components")
struct SyncModArgs {
    @kcli::Flag("path", "Target project directory")
    @kcli::Short('p')
    path: u8[..511] = ".",
}

@kcli::Command("list", "List available KUI registry components")
struct ListArgs {
    @kcli::Flag("category", "Filter components by category")
    @kcli::Short('c')
    category: u8[..127] = "",
}

root struct KuiConfig {
    ui_install_dir: u8[>..],
    local_registry: u8[>..],
    registry_url: u8[>..],
    klang_version: u8[>..],
}

fn out_ln(ctx: kcli::Context&, msg: const u8[:]) {
    kcli::ctx_write_out(ctx, msg);
    kcli::ctx_write_out(ctx, "\n");
}

fn err_ln(ctx: kcli::Context&, msg: const u8[:]) {
    kcli::ctx_write_err(ctx, msg);
    kcli::ctx_write_err(ctx, "\n");
}

fn trim_spaces(s: const u8[:]) -> const u8[:] {
    var a: i64 = 0;
    var b = s.len;
    while a < b && (s[a] == ' ' || s[a] == '\t' || s[a] == '\r' || s[a] == '\n') { a += 1; }
    while b > a && (s[b - 1] == ' ' || s[b - 1] == '\t' || s[b - 1] == '\r' || s[b - 1] == '\n') { b -= 1; }
    s[a..b]
}

fn unquote(s: const u8[:]) -> const u8[:] {
    let t = trim_spaces(s);
    if t.len >= 2 && t[0] == '"' && t[t.len - 1] == '"' {
        return t[1..(t.len - 1)];
    }
    t
}

fn parse_kui_toml(path: const u8[:], cfg: KuiConfig&) -> bool {
    var raw: u8[>..] = [];
    let toml_path = kui_catalog::path_join(path, "kui.toml");
    if !read_file(toml_path, raw) { return false; }

    cfg.ui_install_dir.resize(0);
    cfg.ui_install_dir.append("ui");
    cfg.local_registry.resize(0);
    cfg.registry_url.resize(0);
    cfg.registry_url.append(DEFAULT_REGISTRY_URL);
    cfg.klang_version.resize(0);
    cfg.klang_version.append(">=0.8.3");

    var start: i64 = 0;
    for i in 0..(raw.len + 1) {
        if i == raw.len || raw[i] == '\n' {
            let line = trim_spaces(raw[start..i]);
            start = i + 1;
            if line.len == 0 || line[0] == '#' { continue; }
            var eq: i64 = -1;
            for j in 0..line.len {
                if line[j] == '=' { eq = j; break; }
            }
            if eq > 0 {
                let k = trim_spaces(line[0..eq]);
                let v = unquote(line[(eq + 1)..]);
                if k == "ui_install_dir" {
                    cfg.ui_install_dir.resize(0);
                    cfg.ui_install_dir.append(v);
                } else if k == "local_registry" {
                    cfg.local_registry.resize(0);
                    cfg.local_registry.append(v);
                } else if k == "registry_url" && v.len > 0 {
                    cfg.registry_url.resize(0);
                    cfg.registry_url.append(v);
                } else if k == "klang_version" {
                    cfg.klang_version.resize(0);
                    cfg.klang_version.append(v);
                }
            }
        }
    }
    true
}

fn has_local_registry(dir: const u8[:]) -> bool {
    if dir.len == 0 || !is_dir(dir) { return false; }
    file_exists(kui_catalog::path_join(dir, "foundation/theme.k"))
}

fn resolve_registry_root(app_path: const u8[:], cfg: const KuiConfig&, reg_override: const u8[:]) -> u8[>..] {
    if reg_override.len > 0 {
        if has_local_registry(reg_override) { return str(reg_override); }
        let joined = kui_catalog::path_join(app_path, reg_override);
        if has_local_registry(joined) { return joined; }
        return str(reg_override);
    }
    if cfg.local_registry.len > 0 {
        if cfg.local_registry[0] == '/' && has_local_registry(cfg.local_registry) {
            return str(cfg.local_registry);
        }
        let joined = kui_catalog::path_join(app_path, cfg.local_registry);
        if has_local_registry(joined) { return joined; }
    }
    let cands: (const u8[:])[6] = [".", "..", "../..", "registry", "../registry", "../../registry"];
    for c in cands {
        let p = kui_catalog::path_join(app_path, c);
        if has_local_registry(p) { return p; }
        if has_local_registry(c) { return str(c); }
    }
    str("")
}

// Guard against path traversal in remote registry JSON entries.
fn safe_rel_path(rel: const u8[:]) -> bool {
    if rel.len == 0 || rel[0] == '/' || rel[0] == '\\' { return false; }
    for part in split(rel, '/') {
        if part.len == 0 || part == "." || part == ".." { return false; }
    }
    true
}

fn expand_item_url(tmpl: const u8[:], id: const u8[:]) -> u8[>..] {
    let needle = "{name}";
    var out: u8[>..] = [];
    var i: i64 = 0;
    while i < tmpl.len {
        if i + needle.len <= tmpl.len && tmpl[i..(i + needle.len)] == needle {
            out.append(id);
            i += needle.len;
        } else {
            out.push(tmpl[i]);
            i += 1;
        }
    }
    out
}

fn http_get_to_buf(ui_root: const u8[:], url: const u8[:], out: u8[>..]&) -> bool {
    let _ = kui_catalog::ensure_dir_all(ui_root);
    let tmp = kui_catalog::path_join(ui_root, ".kui-fetch.tmp");
    let err_tmp = kui_catalog::path_join(ui_root, ".kui-fetch.err");
    let argv = str("curl\0-fsSL\0", url, "\0\0");
    let pid = spawn(argv, tmp, err_tmp, 30000);
    if pid < 0 { return false; }
    let rc = wait(pid as u64);
    child_close(pid as u64);
    defer {
        let _ = delete_file(tmp);
        let _ = delete_file(err_tmp);
    }
    if rc != 0 { return false; }
    out.resize(0);
    read_file(tmp, out)
}

fn write_ui_file(ctx: kcli::Context&, ui_root: const u8[:], rel: const u8[:], content: const u8[:], force: bool) -> bool {
    if !safe_rel_path(rel) {
        err_ln(ctx, str("error: unsafe registry file path ", rel));
        return false;
    }
    let dst = kui_catalog::path_join(ui_root, rel);
    if file_exists(dst) && !force {
        out_ln(ctx, str("exists ", dst, ", skipping (use --force)"));
        return true;
    }
    let parent = kui_catalog::parent_dir(dst);
    let _ = kui_catalog::ensure_dir_all(parent);
    if !write_file(dst, content) {
        err_ln(ctx, str("error: failed to write ", dst));
        return false;
    }
    out_ln(ctx, str("wrote ", dst));
    true
}

fn copy_registry_file(ctx: kcli::Context&, reg_root: const u8[:], ui_root: const u8[:], rel: const u8[:], force: bool) -> bool {
    let dst = kui_catalog::path_join(ui_root, rel);
    if file_exists(dst) && !force {
        out_ln(ctx, str("exists ", dst, ", skipping (use --force)"));
        return true;
    }
    let src = kui_catalog::path_join(reg_root, rel);
    var buf: u8[>..] = [];
    if !read_file(src, buf) {
        err_ln(ctx, str("error: missing source file ", src));
        return false;
    }
    write_ui_file(ctx, ui_root, rel, buf, force)
}

fn install_item_from_json(ctx: kcli::Context&, ui_root: const u8[:], raw_json: const u8[:], force: bool) -> bool {
    var doc: json::Node[>..] = [];
    var decoded: u8[>..] = [];
    let root, perr = json::parse(raw_json, doc, decoded);
    if perr.len > 0 || root == null { return false; }
    let files = json::member(root, "files");
    guard files else { return false; }
    var ok = true;
    var count: i64 = 0;
    json::each(files) { item =>
        if ok {
            let p_node = json::member(item, "path");
            let c_node = json::member(item, "content");
            let p_str, p_ok = json::as_string(p_node);
            let c_str, c_ok = json::as_string(c_node);
            if !p_ok || !c_ok {
                ok = false;
            } else {
                count += 1;
                if !write_ui_file(ctx, ui_root, p_str, c_str, force) {
                    ok = false;
                }
            }
        }
    };
    ok && count > 0
}

fn install_item_files(ctx: kcli::Context&, reg_root: const u8[:], cfg: const KuiConfig&, ui_root: const u8[:], id: const u8[:], force: bool) -> bool {
    let entry, ok = kui_catalog::find_item(id);
    if !ok {
        err_ln(ctx, str("error: unknown KUI registry item: ", id));
        return false;
    }
    if reg_root.len > 0 {
        let file_n = kui_catalog::split_csv_count(entry.files_csv);
        for i in 0..file_n {
            let rel = kui_catalog::split_csv_at(entry.files_csv, i);
            if !copy_registry_file(ctx, reg_root, ui_root, rel, force) { return false; }
        }
        return true;
    }

    // Remote mode: try published registry JSON first, then fall back to raw GitHub files.
    let url = expand_item_url(cfg.registry_url, id);
    var body: u8[>..] = [];
    if http_get_to_buf(ui_root, url, body) && install_item_from_json(ctx, ui_root, body, force) {
        return true;
    }
    let file_n = kui_catalog::split_csv_count(entry.files_csv);
    for i in 0..file_n {
        let rel = kui_catalog::split_csv_at(entry.files_csv, i);
        let dst = kui_catalog::path_join(ui_root, rel);
        if file_exists(dst) && !force {
            out_ln(ctx, str("exists ", dst, ", skipping (use --force)"));
            continue;
        }
        let raw_url = str(RAW_GITHUB_BASE, rel);
        if !http_get_to_buf(ui_root, raw_url, body) {
            err_ln(ctx, str("error: failed to fetch ", rel, " from ", url, " and ", raw_url));
            return false;
        }
        if !write_ui_file(ctx, ui_root, rel, body, force) { return false; }
    }
    true
}

fn ends_with_k(s: const u8[:]) -> bool {
    s.len > 2 && s[s.len - 2] == '.' && s[s.len - 1] == 'k'
}

fn write_kcl_manifests(ctx: kcli::Context&, app_path: const u8[:], ui_dir_rel: const u8[:], ui_root: const u8[:]) -> bool {
    let app_kcl_path = kui_catalog::path_join(app_path, "k.kcl");
    if !file_exists(app_kcl_path) {
        let app_kcl = str(
            "package {\n",
            "    name = \"app\"\n",
            "    version = \"0.1.0\"\n",
            "    license = \"MIT\"\n",
            "    edition = \"2026\"\n",
            "}\n",
            "toolchain { version = \">=0.8.3\" }\n",
            "dependencies {\n",
            "    kgpui = { git = \"kense-labs/KGPUI\" version = \"^1.1.2\" }\n",
            "    kui = { path = \"", ui_dir_rel, "\" }\n",
            "}\n",
            "dev_dependencies {}\n",
            "build { entry = \"main.k\" output = \"build\" }\n"
        );
        if !write_file(app_kcl_path, app_kcl) {
            err_ln(ctx, "error: failed to write k.kcl");
            return false;
        }
        out_ln(ctx, str("wrote ", app_kcl_path));
    }
    let ui_kcl_path = kui_catalog::path_join(ui_root, "k.kcl");
    let _ = kui_catalog::ensure_dir_all(ui_root);
    if !file_exists(ui_kcl_path) {
        let ui_kcl = str(
            "package {\n",
            "    name = \"kui\"\n",
            "    version = \"", KUI_VERSION, "\"\n",
            "    license = \"MIT\"\n",
            "    edition = \"2026\"\n",
            "}\n",
            "dependencies {\n",
            "    kgpui = { git = \"kense-labs/KGPUI\" version = \"^1.1.2\" }\n",
            "}\n",
            "dev_dependencies {}\n",
            "build { entry = \"kui.k\" output = \"build\" }\n"
        );
        if !write_file(ui_kcl_path, ui_kcl) {
            err_ln(ctx, "error: failed to write ui/k.kcl");
            return false;
        }
        out_ln(ctx, str("wrote ", ui_kcl_path));
    }
    true
}

fn sync_mod(ui_root: const u8[:]) -> bool {
    let _ = kui_catalog::ensure_dir_all(ui_root);
    var out: u8[>..] = [];
    out.append("// Installed KUI source. Owned by this application.\n");
    out.append("// Powered by official kense-labs/KGPUI (`kgpui`). Regenerated by `kui sync-mod`.\n\n");
    out.append("namespace kui;\n\n");
    out.append("import kgpui;\n");

    let sections: (const u8[:])[4] = ["engine", "foundation", "primitives", "components"];
    for sec in sections {
        let dir = kui_catalog::path_join(ui_root, sec);
        if !is_dir(dir) { continue; }
        var listing: u8[>..] = [];
        if !list_dir(dir, listing) { continue; }
        var start: i64 = 0;
        for i in 0..listing.len {
            if listing[i] == '\n' {
                let name = listing[start..i];
                start = i + 1;
                if name.len == 0 || name == "mod.k" || (sec == "engine" && name == "gpu.k") { continue; }
                let full = kui_catalog::path_join(dir, name);
                if is_dir(full) {
                    var sub: u8[>..] = [];
                    if list_dir(full, sub) {
                        var s2: i64 = 0;
                        for j in 0..sub.len {
                            if sub[j] == '\n' {
                                let n2 = sub[s2..j];
                                s2 = j + 1;
                                if ends_with_k(n2) {
                                    let stem = n2[0..(n2.len - 2)];
                                    out.append(str("import ", sec, ".", name, ".", stem, ";\n"));
                                }
                            }
                        }
                    }
                } else if ends_with_k(name) {
                    let stem = name[0..(name.len - 2)];
                    out.append(str("import ", sec, ".", stem, ";\n"));
                }
            }
        }
    }

    let mod_path = kui_catalog::path_join(ui_root, "mod.k");
    if !write_file(mod_path, out) { return false; }

    let pkg_path = kui_catalog::path_join(ui_root, "kui.k");
    let pkg_body = "// KUI local installed UI package entry point (owned by this application).\n\nnamespace kui;\n\nimport kgpui;\nimport .mod;\n";
    let _ = write_file(pkg_path, pkg_body);
    true
}

fn cmd_init(ctx: kcli::Context&, path: const u8[:], registry_override: const u8[:], registry_url_override: const u8[:]) -> i32 {
    let _ = kui_catalog::ensure_dir_all(path);
    let toml_path = kui_catalog::path_join(path, "kui.toml");
    var reg_str: u8[>..] = [];
    if registry_override.len > 0 {
        reg_str.append(registry_override);
    } else if has_local_registry(kui_catalog::path_join(path, "../..")) {
        reg_str.append("../..");
    } else if has_local_registry(kui_catalog::path_join(path, "../../registry")) {
        reg_str.append("../../registry");
    }

    let reg_url: const u8[:] = if registry_url_override.len > 0 { registry_url_override } else { DEFAULT_REGISTRY_URL };

    if !file_exists(toml_path) {
        let toml = str(
            "name = \"app\"\n",
            "namespace = \"@kui\"\n",
            "klang_version = \">=0.8.3\"\n",
            "kgpui_repo = \"https://github.com/kense-labs/KGPUI\"\n",
            "kgpui_version = \"1.1.2\"\n",
            "kgpui_rev = \"f61ea79\"\n",
            "ui_install_dir = \"ui\"\n",
            "registry_url = \"", reg_url, "\"\n",
            "local_registry = \"", reg_str, "\"\n"
        );
        if !write_file(toml_path, toml) {
            err_ln(ctx, "error: failed to write kui.toml");
            return kcli::EXIT_ERR;
        }
        out_ln(ctx, str("wrote ", toml_path));
    }

    var cfg = KuiConfig { ui_install_dir: [], local_registry: [], registry_url: [], klang_version: [] };
    if !parse_kui_toml(path, cfg) {
        err_ln(ctx, "error: failed to read kui.toml");
        return kcli::EXIT_ERR;
    }
    let reg_root = resolve_registry_root(path, cfg, registry_override);
    let ui_root = kui_catalog::path_join(path, cfg.ui_install_dir);
    if !write_kcl_manifests(ctx, path, cfg.ui_install_dir, ui_root) { return kcli::EXIT_ERR; }
    if !install_item_files(ctx, reg_root, cfg, ui_root, "kui-foundation", true) { return kcli::EXIT_ERR; }
    if !sync_mod(ui_root) { return kcli::EXIT_ERR; }
    out_ln(ctx, str("initialized KUI ui tree + k.kcl (kgpui ^1.1.2) at ", path));
    kcli::EXIT_OK
}

fn contains_id(list_blob: const u8[:], id: const u8[:]) -> bool {
    var start: i64 = 0;
    for i in 0..list_blob.len {
        if list_blob[i] == '\n' {
            if list_blob[start..i] == id { return true; }
            start = i + 1;
        }
    }
    false
}

fn collect_deps_iter(ctx: kcli::Context&, id: const u8[:], planned: u8[>..]&) -> bool {
    if contains_id(planned, id) { return true; }
    let entry, ok = kui_catalog::find_item(id);
    if !ok {
        err_ln(ctx, str("error: unknown KUI registry item: ", id));
        return false;
    }
    let dep_n = kui_catalog::split_csv_count(entry.deps_csv);
    for i in 0..dep_n {
        let dep = kui_catalog::split_csv_at(entry.deps_csv, i);
        if !contains_id(planned, dep) {
            let d_entry, d_ok = kui_catalog::find_item(dep);
            if d_ok {
                let d2_n = kui_catalog::split_csv_count(d_entry.deps_csv);
                for j in 0..d2_n {
                    let dep2 = kui_catalog::split_csv_at(d_entry.deps_csv, j);
                    if !contains_id(planned, dep2) {
                        planned.append(str(dep2, "\n"));
                    }
                }
            }
            planned.append(str(dep, "\n"));
        }
    }
    if !contains_id(planned, id) {
        planned.append(str(id, "\n"));
    }
    true
}

fn cmd_add(ctx: kcli::Context&, path: const u8[:], reg_override: const u8[:], inv: const kcli::Invocation&, force: bool) -> i32 {
    if inv.positionals.len == 0 {
        err_ln(ctx, "error: pass at least one component id");
        return kcli::EXIT_USAGE;
    }
    var cfg = KuiConfig { ui_install_dir: [], local_registry: [], registry_url: [], klang_version: [] };
    if !parse_kui_toml(path, cfg) {
        err_ln(ctx, str("error: missing kui.toml in ", path, " — run `kui init` first"));
        return kcli::EXIT_ERR;
    }
    let reg_root = resolve_registry_root(path, cfg, reg_override);
    let ui_root = kui_catalog::path_join(path, cfg.ui_install_dir);

    var planned: u8[>..] = [];
    for idx in 0..inv.positionals.len {
        let id = kcli::positional_text(inv, idx);
        if !collect_deps_iter(ctx, id, planned) { return kcli::EXIT_ERR; }
    }

    var start: i64 = 0;
    for i in 0..planned.len {
        if planned[i] == '\n' {
            let id = planned[start..i];
            start = i + 1;
            if id.len == 0 { continue; }
            if id == "kui-foundation" && !force && is_dir(kui_catalog::path_join(ui_root, "foundation")) {
                out_ln(ctx, "skip kui-foundation (already installed)");
                continue;
            }
            if !install_item_files(ctx, reg_root, cfg, ui_root, id, force) { return kcli::EXIT_ERR; }
        }
    }
    if !sync_mod(ui_root) { return kcli::EXIT_ERR; }
    kcli::EXIT_OK
}

fn cmd_doctor(ctx: kcli::Context&, path: const u8[:], json_out: bool) -> i32 {
    var cfg = KuiConfig { ui_install_dir: [], local_registry: [], registry_url: [], klang_version: [] };
    if !parse_kui_toml(path, cfg) {
        err_ln(ctx, str("error: missing kui.toml in ", path, " — run `kui init`"));
        return kcli::EXIT_ERR;
    }
    let ui_root = kui_catalog::path_join(path, cfg.ui_install_dir);
    let foundation = kui_catalog::path_join(ui_root, "foundation/theme.k");
    let engine = kui_catalog::path_join(ui_root, "engine/element.k");
    let kcl_file = kui_catalog::path_join(path, "k.kcl");
    let mod_file = kui_catalog::path_join(ui_root, "mod.k");
    if !file_exists(kcl_file) {
        err_ln(ctx, str("error: missing k.kcl at ", kcl_file, " — run `kui init`"));
        return kcli::EXIT_ERR;
    }
    if !file_exists(foundation) {
        err_ln(ctx, str("error: missing ", foundation, " — run `kui init`"));
        return kcli::EXIT_ERR;
    }
    if !file_exists(engine) {
        err_ln(ctx, str("error: missing ", engine, " — run `kui init`"));
        return kcli::EXIT_ERR;
    }
    if !file_exists(mod_file) {
        err_ln(ctx, str("error: missing ", mod_file, " — run `kui sync-mod`"));
        return kcli::EXIT_ERR;
    }
    if json_out {
        var buf: u8[>..] = [];
        buf.append("{\"ok\":true,\"klang_version\":");
        json::format_string(buf, cfg.klang_version);
        buf.append(",\"manifest\":");
        json::format_string(buf, kcl_file);
        buf.append(",\"ui_dir\":");
        json::format_string(buf, ui_root);
        buf.append("}\n");
        kcli::ctx_write_out(ctx, buf[..]);
    } else {
        out_ln(ctx, str("ok: KUI klang_version ", cfg.klang_version, " configured"));
        out_ln(ctx, str("ok: k.kcl manifest at ", kcl_file, " (kgpui via kense-labs/KGPUI)"));
        out_ln(ctx, str("ok: foundation at ", kui_catalog::path_join(ui_root, "foundation")));
        out_ln(ctx, str("ok: kui_ui engine bridge at ", kui_catalog::path_join(ui_root, "engine")));
    }
    kcli::EXIT_OK
}

fn cmd_list(ctx: kcli::Context&, category_filter: const u8[:], json_out: bool) -> i32 {
    let items = kui_catalog::all_items();
    var count: i64 = 0;
    if json_out {
        var buf: u8[>..] = [];
        buf.append("[\n");
        for i in 0..items.len {
            let it = items[i];
            if category_filter.len > 0 && it.category != category_filter { continue; }
            if count > 0 { buf.append(",\n"); }
            buf.append("  {\"name\":");
            json::format_string(buf, it.name);
            buf.append(",\"category\":");
            json::format_string(buf, it.category);
            buf.append(",\"title\":");
            json::format_string(buf, it.title);
            buf.append("}");
            count += 1;
        }
        buf.append("\n]\n");
        kcli::ctx_write_out(ctx, buf[..]);
        return kcli::EXIT_OK;
    }
    if ctx.stdout_tty {
        var tbl = kcli::Table { .. };
        let hdrs: (const u8[:])[3] = ["ID", "Category", "Title"];
        kcli::table_init(tbl, hdrs[..]);
        for i in 0..items.len {
            let it = items[i];
            if category_filter.len > 0 && it.category != category_filter { continue; }
            let row: (const u8[:])[3] = [it.name, it.category, it.title];
            kcli::table_add_row(tbl, row[..]);
            count += 1;
        }
        kcli::table_render(tbl, ctx);
        out_ln(ctx, str("total: ", count, " items"));
        return kcli::EXIT_OK;
    }
    for i in 0..items.len {
        let it = items[i];
        if category_filter.len > 0 && it.category != category_filter { continue; }
        out_ln(ctx, str(it.name, "\t[", it.category, "]\t", it.title));
        count += 1;
    }
    out_ln(ctx, str("total: ", count, " items"));
    kcli::EXIT_OK
}

fn main() {
    var app = kcli::AppSpec { .. };
    kcli::app_init(app, "kui", KUI_VERSION, "KUI copy-source registry CLI for K (klang)");
    app.commands[0].require_subcommand = true;
    kcli::register_fields_of<GlobalFlags>(app, 0, true);

    let c_init = kcli::register_command<InitArgs>(app, "", "  kui init\n  kui init --path ./my-app");
    let c_add  = kcli::register_command<AddArgs>(app, "", "  kui add button switch tabs kanban");
    let c_doc  = kcli::register_command<DoctorArgs>(app, "", "  kui doctor");
    let c_sync = kcli::register_command<SyncModArgs>(app, "", "  kui sync-mod");
    let c_list = kcli::register_command<ListArgs>(app, "ls", "  kui list --category controls");

    var ctx = kcli::Context { .. };
    kcli::ctx_init_stdio(ctx);

    let empty_cfg: kcli::ConfigEntry[0] = [];
    let argv = args();
    let rc = kcli::run_app(app, ctx, argv[1..], empty_cfg[..]) { spec, c, inv =>
        var out_rc: i32 = kcli::EXIT_ERR;
        var g = GlobalFlags { .. };
        if !kcli::bind_struct(spec, inv, g) {
            out_rc = kcli::handle_builtin_or_error(spec, c, inv, false);
        } else if inv.command == c_init {
            var a = InitArgs { .. };
            if !kcli::bind_struct(spec, inv, a) {
                out_rc = kcli::handle_builtin_or_error(spec, c, inv, g.json_out);
            } else {
                out_rc = cmd_init(c, a.path[..], a.registry[..], a.registry_url[..]);
            }
        } else if inv.command == c_add {
            var a = AddArgs { .. };
            if !kcli::bind_struct(spec, inv, a) {
                out_rc = kcli::handle_builtin_or_error(spec, c, inv, g.json_out);
            } else {
                out_rc = cmd_add(c, a.path[..], a.registry[..], inv, a.force);
            }
        } else if inv.command == c_doc {
            var a = DoctorArgs { .. };
            if !kcli::bind_struct(spec, inv, a) {
                out_rc = kcli::handle_builtin_or_error(spec, c, inv, g.json_out);
            } else {
                out_rc = cmd_doctor(c, a.path[..], g.json_out);
            }
        } else if inv.command == c_sync {
            var a = SyncModArgs { .. };
            if !kcli::bind_struct(spec, inv, a) {
                out_rc = kcli::handle_builtin_or_error(spec, c, inv, g.json_out);
            } else {
                var cfg = KuiConfig { ui_install_dir: [], local_registry: [], registry_url: [], klang_version: [] };
                if !parse_kui_toml(a.path[..], cfg) {
                    err_ln(c, "error: missing kui.toml");
                    out_rc = kcli::EXIT_ERR;
                } else if sync_mod(kui_catalog::path_join(a.path[..], cfg.ui_install_dir)) {
                    out_ln(c, str("synced ", cfg.ui_install_dir, "/mod.k"));
                    out_rc = kcli::EXIT_OK;
                } else {
                    out_rc = kcli::EXIT_ERR;
                }
            }
        } else if inv.command == c_list {
            var a = ListArgs { .. };
            if !kcli::bind_struct(spec, inv, a) {
                out_rc = kcli::handle_builtin_or_error(spec, c, inv, g.json_out);
            } else {
                out_rc = cmd_list(c, a.category[..], g.json_out);
            }
        }
        kcli::ctx_flush(c);
        out_rc
    };
    exit(rc);
}
