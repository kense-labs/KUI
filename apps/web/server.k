// KUI Pure-K Live Interactive Preview & Static Site Server (`kui-web-server`).
// Serves:
//   - All static files from `<root>/website/dist/` (exact MIME types, index.html resolution)
//   - `POST /api/story` — Live stateful pure-K KUI engine endpoint accepting real mouse/wheel/keyboard
//     events, theme/accent/locale updates, and returning live `DrawList` JSON in <1ms!

import std;
import os;
import net;
import json;
import kui.engine.state;
import kui.engine.draw;
import .story_api;

fn parse_i64_str(s: const u8[:], fallback: i64) -> i64 {
    if s.len == 0 { return fallback; }
    var neg = false;
    var i: i64 = 0;
    if s[0] == '-' { neg = true; i = 1; }
    if i >= s.len { return fallback; }
    var v: i64 = 0;
    while i < s.len {
        let ch = s[i];
        if ch < '0' || ch > '9' { return fallback; }
        v = v * 10 + (ch - '0');
        i += 1;
    }
    if neg { -v } else { v }
}

fn ends_with(s: const u8[:], suf: const u8[:]) -> bool {
    if s.len < suf.len { return false; }
    s[s.len - suf.len..s.len] == suf
}

fn mime_for(path: const u8[:]) -> const u8[:] {
    if ends_with(path, ".html") { return "text/html; charset=utf-8"; }
    if ends_with(path, ".css") { return "text/css; charset=utf-8"; }
    if ends_with(path, ".js") || ends_with(path, ".mjs") { return "application/javascript; charset=utf-8"; }
    if ends_with(path, ".json") { return "application/json; charset=utf-8"; }
    if ends_with(path, ".svg") { return "image/svg+xml"; }
    if ends_with(path, ".png") { return "image/png"; }
    if ends_with(path, ".jpg") || ends_with(path, ".jpeg") { return "image/jpeg"; }
    if ends_with(path, ".webp") { return "image/webp"; }
    if ends_with(path, ".ico") { return "image/x-icon"; }
    if ends_with(path, ".ttf") { return "font/ttf"; }
    if ends_with(path, ".woff2") { return "font/woff2"; }
    if ends_with(path, ".wasm") { return "application/wasm"; }
    if ends_with(path, ".txt") || ends_with(path, ".md") { return "text/plain; charset=utf-8"; }
    "application/octet-stream"
}

fn write_all(conn: i64, data: const u8[:]) {
    var off: i64 = 0;
    while off < data.len {
        let n = net::write(conn, data[off..data.len]);
        if n <= 0 { return; }
        off += n;
    }
}

fn send_response(conn: i64, status: const u8[:], content_type: const u8[:], body: const u8[:], extra_headers: const u8[:] = "") {
    let hdr = str(
        "HTTP/1.1 ", status, "\r\n",
        "Content-Type: ", content_type, "\r\n",
        "Content-Length: ", body.len, "\r\n",
        "Cache-Control: no-cache\r\n",
        extra_headers,
        "Connection: close\r\n\r\n"
    );
    write_all(conn, hdr);
    if body.len > 0 { write_all(conn, body); }
}

fn find_header_end(buf: const u8[:]) -> i64 {
    if buf.len < 4 { return -1; }
    for i in 0..(buf.len - 3) {
        if buf[i] == '\r' && buf[i + 1] == '\n' && buf[i + 2] == '\r' && buf[i + 3] == '\n' {
            return i + 4;
        }
    }
    -1
}

fn ascii_lower_eq(a: const u8[:], b: const u8[:]) -> bool {
    if a.len != b.len { return false; }
    for i in 0..a.len {
        var ca = a[i];
        var cb = b[i];
        if ca >= 'A' && ca <= 'Z' { ca += 32; }
        if cb >= 'A' && cb <= 'Z' { cb += 32; }
        if ca != cb { return false; }
    }
    true
}

fn parse_content_length(hdrs: const u8[:]) -> i64 {
    var i: i64 = 0;
    while i < hdrs.len {
        var eol = i;
        while eol < hdrs.len && hdrs[eol] != '\r' && hdrs[eol] != '\n' { eol += 1; }
        let line = hdrs[i..eol];
        var colon: i64 = -1;
        for k in 0..line.len {
            if line[k] == ':' { colon = k; break; }
        }
        if colon > 0 && ascii_lower_eq(line[0..colon], "content-length") {
            var vstart = colon + 1;
            while vstart < line.len && (line[vstart] == ' ' || line[vstart] == '\t') { vstart += 1; }
            return parse_i64_str(line[vstart..line.len], 0);
        }
        i = eol;
        while i < hdrs.len && (hdrs[i] == '\r' || hdrs[i] == '\n') { i += 1; }
    }
    0
}

fn url_decode_path(raw: const u8[:]) -> u8[>..] {
    var out: u8[>..] = [];
    var i: i64 = 0;
    while i < raw.len {
        let ch = raw[i];
        if ch == '?' || ch == '#' { break; }
        if ch == '%' && i + 2 < raw.len {
            let h1 = raw[i + 1];
            let h2 = raw[i + 2];
            var v1: i64 = -1;
            var v2: i64 = -1;
            if h1 >= '0' && h1 <= '9' { v1 = h1 - '0'; }
            else if h1 >= 'a' && h1 <= 'f' { v1 = h1 - 'a' + 10; }
            else if h1 >= 'A' && h1 <= 'F' { v1 = h1 - 'A' + 10; }
            if h2 >= '0' && h2 <= '9' { v2 = h2 - '0'; }
            else if h2 >= 'a' && h2 <= 'f' { v2 = h2 - 'a' + 10; }
            else if h2 >= 'A' && h2 <= 'F' { v2 = h2 - 'A' + 10; }
            if v1 >= 0 && v2 >= 0 {
                out.push(((v1 << 4) | v2) as! u8);
                i += 3;
                continue;
            }
        }
        out.push(ch);
        i += 1;
    }
    out
}

fn has_dotdot(path: const u8[:]) -> bool {
    var i: i64 = 0;
    while i + 1 < path.len {
        if path[i] == '.' && path[i + 1] == '.' { return true; }
        i += 1;
    }
    false
}

fn handle_api_story(
    conn: i64,
    root_j: json::Node?,
    evicted: bool,
    ui: kui_ui::Ui&,
    dl: kui_ui::DrawList&,
    last_story: u8[..64]&,
    slot: i64,
) {
    var resp: u8[>..] = [];
    story_api::render_story_response(root_j, evicted, ui, dl, last_story, slot, resp);
    send_response(conn, "200 OK", "application/json; charset=utf-8", resp, "Access-Control-Allow-Origin: *\r\n");
}

fn handle_static(conn: i64, dist_dir: const u8[:], req_path: const u8[:]) {
    let clean = url_decode_path(req_path);
    if has_dotdot(clean) {
        send_response(conn, "403 Forbidden", "text/plain", "Forbidden");
        return;
    }

    var fs_path: u8[>..] = [];
    fs_path.append(dist_dir);
    if clean.len == 0 || clean[0] != '/' { fs_path.push('/'); }
    fs_path.append(clean);

    if is_dir(fs_path) {
        if clean.len > 0 && clean[clean.len - 1] != '/' {
            let loc = str("Location: ", clean, "/\r\n");
            send_response(conn, "301 Moved Permanently", "text/plain", "", loc);
            return;
        }
        if fs_path[fs_path.len - 1] != '/' { fs_path.push('/'); }
        fs_path.append("index.html");
    }

    var data: u8[>..] = [];
    if !read_file(fs_path, data) {
        send_response(conn, "404 Not Found", "text/plain; charset=utf-8", str("Not Found: ", clean));
        return;
    }

    send_response(conn, "200 OK", mime_for(fs_path), data);
}

fn main() {
    let argv = args();
    var root_dir: const u8[:] = ".";
    var port: i32 = 4173;
    var i: i64 = 1;
    while i < argv.len {
        if argv[i] == "--root" && i + 1 < argv.len {
            root_dir = argv[i + 1];
            i += 2;
        } else if argv[i] == "--port" && i + 1 < argv.len {
            port = parse_i64_str(argv[i + 1], 4173) as! i32;
            i += 2;
        } else {
            i += 1;
        }
    }

    let dist_dir = str(root_dir, "/website/dist");
    let listener = net::listen_tcp("127.0.0.1", port);
    if listener <= 0 {
        write_stderr(str("error: failed to bind 127.0.0.1:", port, "\n"));
        exit(1);
    }

    write_stdout(str("KUI pure-K live server listening on http://127.0.0.1:", port, " (dist=", dist_dir, ")\n"));

    var meta: story_api::SessionMeta[24] = [story_api::SessionMeta { .. }; 24];
    var ui0 = kui_ui::Ui { .. };
    var ui1 = kui_ui::Ui { .. };
    var ui2 = kui_ui::Ui { .. };
    var ui3 = kui_ui::Ui { .. };
    var ui4 = kui_ui::Ui { .. };
    var ui5 = kui_ui::Ui { .. };
    var ui6 = kui_ui::Ui { .. };
    var ui7 = kui_ui::Ui { .. };
    var ui8 = kui_ui::Ui { .. };
    var ui9 = kui_ui::Ui { .. };
    var ui10 = kui_ui::Ui { .. };
    var ui11 = kui_ui::Ui { .. };
    var ui12 = kui_ui::Ui { .. };
    var ui13 = kui_ui::Ui { .. };
    var ui14 = kui_ui::Ui { .. };
    var ui15 = kui_ui::Ui { .. };
    var ui16 = kui_ui::Ui { .. };
    var ui17 = kui_ui::Ui { .. };
    var ui18 = kui_ui::Ui { .. };
    var ui19 = kui_ui::Ui { .. };
    var ui20 = kui_ui::Ui { .. };
    var ui21 = kui_ui::Ui { .. };
    var ui22 = kui_ui::Ui { .. };
    var ui23 = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { vec_only: true, record_vec: true, .. };
    var tick: i64 = 0;

    while true {
        let conn = net::accept(listener, -1);
        if conn <= 0 { continue; }
        let _ = net::set_timeout(conn, 2500, 2500);

        var req: u8[>..] = [];
        var hdr_end: i64 = -1;
        var content_len: i64 = 0;

        while req.len < 524288 {
            let n = net::read(conn, req, 65536);
            if n <= 0 { break; }
            if hdr_end < 0 {
                hdr_end = find_header_end(req);
                if hdr_end >= 0 {
                    content_len = parse_content_length(req[0..hdr_end]);
                }
            }
            if hdr_end >= 0 && req.len >= hdr_end + content_len { break; }
        }

        if hdr_end > 0 {
            var sp1: i64 = -1;
            var sp2: i64 = -1;
            for k in 0..hdr_end {
                if req[k] == ' ' {
                    if sp1 < 0 { sp1 = k; }
                    else if sp2 < 0 { sp2 = k; break; }
                } else if req[k] == '\r' || req[k] == '\n' {
                    break;
                }
            }
            if sp1 > 0 && sp2 > sp1 {
                let method = req[0..sp1];
                let path = req[(sp1 + 1)..sp2];
                if method == "OPTIONS" {
                    send_response(conn, "204 No Content", "text/plain", "", "Access-Control-Allow-Origin: *\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nAccess-Control-Allow-Headers: Content-Type\r\n");
                } else if method == "POST" && path == "/api/story" {
                    let body = if hdr_end < req.len { req[hdr_end..req.len] } else { "" };
                    tick += 1;
                    var jnodes: json::Node[>..] = [];
                    var jdec: u8[>..] = [];
                    let rj, jerr = json::parse(body, jnodes, jdec);
                    if jerr.len > 0 || !rj {
                        send_response(conn, "400 Bad Request", "application/json", "{\"error\":\"invalid json\"}");
                    } else {
                        let st_name = story_api::j_str(rj, "story", "gallery");
                        let sid_raw = story_api::j_str(rj, "sid", "");
                        let sid_key = if sid_raw.len > 0 { str(sid_raw) } else { str("default:", st_name) };
                        let slot, evicted = story_api::pick_session24(meta, sid_key, tick);
                        if slot == 0 { handle_api_story(conn, rj, evicted, ui0, dl, meta[0].story, slot); }
                        else if slot == 1 { handle_api_story(conn, rj, evicted, ui1, dl, meta[1].story, slot); }
                        else if slot == 2 { handle_api_story(conn, rj, evicted, ui2, dl, meta[2].story, slot); }
                        else if slot == 3 { handle_api_story(conn, rj, evicted, ui3, dl, meta[3].story, slot); }
                        else if slot == 4 { handle_api_story(conn, rj, evicted, ui4, dl, meta[4].story, slot); }
                        else if slot == 5 { handle_api_story(conn, rj, evicted, ui5, dl, meta[5].story, slot); }
                        else if slot == 6 { handle_api_story(conn, rj, evicted, ui6, dl, meta[6].story, slot); }
                        else if slot == 7 { handle_api_story(conn, rj, evicted, ui7, dl, meta[7].story, slot); }
                        else if slot == 8 { handle_api_story(conn, rj, evicted, ui8, dl, meta[8].story, slot); }
                        else if slot == 9 { handle_api_story(conn, rj, evicted, ui9, dl, meta[9].story, slot); }
                        else if slot == 10 { handle_api_story(conn, rj, evicted, ui10, dl, meta[10].story, slot); }
                        else if slot == 11 { handle_api_story(conn, rj, evicted, ui11, dl, meta[11].story, slot); }
                        else if slot == 12 { handle_api_story(conn, rj, evicted, ui12, dl, meta[12].story, slot); }
                        else if slot == 13 { handle_api_story(conn, rj, evicted, ui13, dl, meta[13].story, slot); }
                        else if slot == 14 { handle_api_story(conn, rj, evicted, ui14, dl, meta[14].story, slot); }
                        else if slot == 15 { handle_api_story(conn, rj, evicted, ui15, dl, meta[15].story, slot); }
                        else if slot == 16 { handle_api_story(conn, rj, evicted, ui16, dl, meta[16].story, slot); }
                        else if slot == 17 { handle_api_story(conn, rj, evicted, ui17, dl, meta[17].story, slot); }
                        else if slot == 18 { handle_api_story(conn, rj, evicted, ui18, dl, meta[18].story, slot); }
                        else if slot == 19 { handle_api_story(conn, rj, evicted, ui19, dl, meta[19].story, slot); }
                        else if slot == 20 { handle_api_story(conn, rj, evicted, ui20, dl, meta[20].story, slot); }
                        else if slot == 21 { handle_api_story(conn, rj, evicted, ui21, dl, meta[21].story, slot); }
                        else if slot == 22 { handle_api_story(conn, rj, evicted, ui22, dl, meta[22].story, slot); }
                        else { handle_api_story(conn, rj, evicted, ui23, dl, meta[23].story, slot); }
                    }
                } else if method == "GET" || method == "HEAD" {
                    handle_static(conn, dist_dir, path);
                } else {
                    send_response(conn, "405 Method Not Allowed", "text/plain", "Method Not Allowed");
                }
            }
        }
        net::close(conn);
    }
}
