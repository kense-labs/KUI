// Resolution-independent line icons (all 62 KUI Glyphs on the 24x24 grid),
// spinner, countdown ring, and reversible icon morph.
// Exact 1:1 vector geometry extracted from KUI registry/src/primitives/glyph.rs.

namespace kui;

import std;
import math;
import engine.color;
import engine.geom;
import engine.draw;
import engine.path;
import engine.element;

enum Glyph {
    More,
    Arrow,
    ArrowUp,
    Send,
    Down,
    Up,
    Check,
    Close,
    Menu,
    Play,
    Pause,
    Plus,
    Minus,
    Copy,
    Link,
    Archive,
    Undo,
    Redo,
    Comment,
    Mic,
    Search,
    Slash,
    ZoomIn,
    ZoomOut,
    Fit,
    Lock,
    Eye,
    Pin,
    Trash,
    Clock,
    Download,
    Edit,
    Globe,
    Save,
    Sun,
    Moon,
    Bell,
    BellOff,
    Heart,
    User,
    Folder,
    FolderKanban,
    ClosedFolder,
    FolderCheck,
    HelpCircle,
    FileText,
    SmilePlus,
    Celebrate,
    Like,
    Bulb,
    Curious,
    Rocket,
    Monitor,
    Settings,
    Card,
    LogOut,
    Spinner,
    Alert,
    Book,
    Plane,
    Wallet,
    Bag,
}

fn glyph_svg(g: Glyph) -> const u8[:] {
    match g {
        More => "<path d=\"M4 12 L6 12 M11 12 L13 12 M18 12 L20 12\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Arrow => "<path d=\"M5 12 L19 12 M13 6 L19 12 L13 18\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        ArrowUp => "<path d=\"M12 19 L12 5 M5 12 L12 5 L19 12\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Send => "<path d=\"M3 10 L21 3 L16 21 L11 14 L3 10 M11 14 L21 3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Down => "<path d=\"M5 9 L12 16 L19 9\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Up => "<path d=\"M5 15 L12 8 L19 15\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Check => "<path d=\"M3 12 L9 18 L21 5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Close => "<path d=\"M5 5 L19 19 M5 19 L19 5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Menu => "<path d=\"M3 6 L21 6 M3 12 L21 12 M3 18 L21 18\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Play => "<path d=\"M6 4 L20 12 L6 20 Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Pause => "<path d=\"M8 4 L8 20 M16 4 L16 20\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Plus => "<path d=\"M4 12 L20 12 M12 4 L12 20\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Minus => "<path d=\"M4 12 L20 12\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Copy => "<rect x=\"8\" y=\"8\" width=\"13\" height=\"13\" rx=\"2\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></rect><path d=\"M5 16H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v1\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Link => "<path d=\"M10 14a4.2 4.2 0 0 0 6 0l3.2-3.2a4.2 4.2 0 0 0-6-6L11.5 6.5M14 10a4.2 4.2 0 0 0-6 0l-3.2 3.2a4.2 4.2 0 0 0 6 6l1.7-1.7\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Archive => "<rect x=\"3\" y=\"4\" width=\"18\" height=\"5\" rx=\"1\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></rect><path d=\"M5 9v10a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V9M10 13h4\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Undo => "<path d=\"M4 7v5h5M4.5 11.8A7.5 7.5 0 1 1 7.2 19.2\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Redo => "<path d=\"M20 7v5h-5M19.5 11.8A7.5 7.5 0 1 0 16.8 19.2\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Comment => "<path d=\"M5 4h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H9l-5 4v-4H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Mic => "<rect x=\"9\" y=\"2.5\" width=\"6\" height=\"11\" rx=\"3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></rect><path d=\"M5.5 10.5a6.5 6.5 0 0 0 13 0M12 17v4.5M9 21.5h6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Search => "<circle cx=\"10.5\" cy=\"10.5\" r=\"7\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></circle><path d=\"M15.6 15.6L21 21\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Slash => "<path d=\"M3 3 L21 21\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        ZoomIn => "<circle cx=\"10.5\" cy=\"10.5\" r=\"7\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></circle><path d=\"M15.6 15.6L21 21M7.5 10.5h6M10.5 7.5v6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        ZoomOut => "<circle cx=\"10.5\" cy=\"10.5\" r=\"7\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></circle><path d=\"M15.6 15.6L21 21M7.5 10.5h6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Fit => "<path d=\"M3 8 L3 3 L8 3 M16 3 L21 3 L21 8 M21 16 L21 21 L16 21 M8 21 L3 21 L3 16\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Lock => "<rect x=\"4\" y=\"10\" width=\"16\" height=\"11\" rx=\"2.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></rect><path d=\"M8 10V7a4 4 0 0 1 8 0v3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Eye => "<path d=\"M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path><circle cx=\"12\" cy=\"12\" r=\"3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle>",
        Pin => "<path d=\"M8 3 L19 3 L17 6 L17 11 L20 15 L6 15 L9 10 L9 6 Z M13 15 L10 22\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Trash => "<path d=\"M3 6 L21 6 M8 6 L9 3 L15 3 L16 6 M5 7 L6 21 L18 21 L19 7 M10 10 L10 17 M14 10 L14 17\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Clock => "<circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></circle><path d=\"M12 6.5V12l3.5 2\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Download => "<path d=\"M12 3 L12 15 M7 10 L12 15 L17 10 M3 16 L3 21 L21 21 L21 16\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Edit => "<path d=\"M4 16 L16 4 L20 8 L8 20 L3 21 Z M13 7 L17 11\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Globe => "<circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><ellipse cx=\"12\" cy=\"12\" rx=\"4.2\" ry=\"9\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></ellipse><path d=\"M3 12h18\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\"></path>",
        Save => "<path d=\"M5 3h12l4 4v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Z M7 3v6h9V3 M7 21v-7h10v7\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Sun => "<circle cx=\"12\" cy=\"12\" r=\"4\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><path d=\"M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Moon => "<path d=\"M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Bell => "<path d=\"M18 9a6 6 0 0 0-12 0c0 5-2 6.8-2.8 7.8h17.6C20 15.8 18 14 18 9Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path><path d=\"M10.2 20a2.1 2.1 0 0 0 3.6 0\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        BellOff => "<path d=\"M8.6 4.2A6 6 0 0 1 18 9c0 3 .8 5 1.6 6.2M6 9c0 5-2 6.8-2.8 7.8H16M10.2 20a2.1 2.1 0 0 0 3.6 0M3 3l18 18\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Heart => "<path d=\"M12 20.6C12 20.6 3.5 15.1 3.5 8.8A4.7 4.7 0 0 1 12 6.1a4.7 4.7 0 0 1 8.5 2.7c0 6.3-8.5 11.8-8.5 11.8Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        User => "<circle cx=\"9.5\" cy=\"7.5\" r=\"3.8\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><path d=\"M3 20.5c.8-3.4 3.4-5.5 6.5-5.5s5.7 2.1 6.5 5.5M19 9v6M16 12h6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Folder => "<path d=\"M3 6a2 2 0 0 1 2-2h4.2l2 2.4H19a2 2 0 0 1 2 2v9.6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        FolderKanban => "<path d=\"M3 6a2 2 0 0 1 2-2h4.2l2 2.4H19a2 2 0 0 1 2 2v9.6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6Z M8 10.5v5M12 10.5v2.5M16 10.5v6.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        ClosedFolder => "<path d=\"M3 6a2 2 0 0 1 2-2h4.2l2 2.4H19a2 2 0 0 1 2 2v9.6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        FolderCheck => "<path d=\"M3 6a2 2 0 0 1 2-2h4.2l2 2.4H19a2 2 0 0 1 2 2v9.6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6Z M8.5 14l2.5 2.5 5-5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        HelpCircle => "<circle cx=\"12\" cy=\"12\" r=\"9.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><path d=\"M9.2 9.2a2.8 2.8 0 0 1 5.4.9c0 1.9-2.6 2.5-2.6 3.7M12 17.2v.3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        FileText => "<path d=\"M6 2h8l6 6v12a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2Z M14 2v6h6M8 12.5h8M8 16.5h8M8 8.5h3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        SmilePlus => "<path d=\"M20.4 13.5A8.5 8.5 0 1 1 11.5 3.6M8.5 10.2h.2M14.5 10.2h.2M8.2 14.5a4.5 4.5 0 0 0 6.6 0M18 3v6M15 6h6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Celebrate => "<path d=\"M3 21 L7 9 L15 17 Z M6 14 L10 18 M10 6 L12 3 M15 10 L18 7 L20 7 M16 14 L21 13 M15 3 L16 4 L15 7 M20 3 L21 3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Like => "<path d=\"M3 10h4v11H3Z M7 11l4-7a2 2 0 0 1 3 1.8V10h5.2a2 2 0 0 1 1.9 2.4l-1.5 6.8A2 2 0 0 1 17.6 21H7\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Bulb => "<path d=\"M9 17.5v-1.2c0-.9-.6-1.7-1.3-2.4a6 6 0 1 1 8.6 0c-.7.7-1.3 1.5-1.3 2.4v1.2Z M9.5 20h5M10.5 22h3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Curious => "<circle cx=\"12\" cy=\"12\" r=\"9.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><path d=\"M9.2 9.2a2.8 2.8 0 0 1 5.4.9c0 1.9-2.6 2.5-2.6 3.7M12 17.2v.3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Rocket => "<path d=\"M5 14 L8 9 L13 5 L17 3 L21 3 L21 7 L19 12 L14 17 L10 19 Z M7 10 L4 10 L2 14 L5 14 M14 16 L14 20 L10 22 L10 19 M6 18 L3 21\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path><circle cx=\"15\" cy=\"8.5\" r=\"1.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.6\"></circle>",
        Monitor => "<rect x=\"3\" y=\"4\" width=\"18\" height=\"12\" rx=\"2\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></rect><path d=\"M12 16v4M8 20h8\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\"></path>",
        Settings => "<circle cx=\"12\" cy=\"12\" r=\"3\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></circle><path d=\"M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Card => "<rect x=\"2\" y=\"5\" width=\"20\" height=\"14\" rx=\"2\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"></rect><path d=\"M2 10h20M6 15h4\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\"></path>",
        LogOut => "<path d=\"M9 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h4M10 12h11M16 7l5 5-5 5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Spinner => "<path d=\"M12 3a9 9 0 0 1 9 9\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\"></path>",
        Alert => "<path d=\"M12 4 L12 14 M12 19 L12 20\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Book => "<path d=\"M3 5a1 1 0 0 1 1-1h6l2 2 2-2h6a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6l-2 2-2-2H4a1 1 0 0 1-1-1V5Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Plane => "<path d=\"M17.8 19.2 L16 11 L19.5 7.5 L21 5 L21 3 L19 4 L16.5 5.5 L13 8 L4.8 6.2 L4 7 L9 12 L7 15 L4 15 L3 16 L6 18 L8 21 L9 20 L9 17 L12 15 L16.3 20.3 Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Wallet => "<path d=\"M21 12V8a2 2 0 0 0-2-2H5a2 2 0 0 1 0-4h14v4M3 5v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-3M18 12h4v4h-4Z\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
        Bag => "<path d=\"M6 2L3 6v13a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4Z M3 6h18M16 10a4 4 0 0 1-8 0\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"></path>",
    }
}

fn glyph_icon(ui: kui_ui::Ui&, g: Glyph, size_px: f32, color: kgpui::Hsla) -> kui_ui::El {
    kui_ui::svg_el(ui, glyph_svg(g), size_px, 24.0, color)
}

fn glyph_spinner(ui: kui_ui::Ui&, size_px: f32, phase: f32, color: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = size_px * 0.5;
    let cy = size_px * 0.5;
    let r = size_px * 0.36;
    let a0 = phase * TAU;
    pb.add_arc(cx, cy, r, a0, a0 + TAU * 31.0 / 42.0, 36);
    pb.stroke_into(dl, 1.6, color, true);
    kui_ui::canvas_dl_el(ui, size_px, size_px, dl)
}

fn glyph_countdown_ring(ui: kui_ui::Ui&, size_px: f32, fraction: f32, track: kgpui::Hsla, fill: kgpui::Hsla) -> kui_ui::El {
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    let cx = size_px * 0.5;
    let cy = size_px * 0.5;
    let r = size_px * 0.40;
    let sw = max(1.8, size_px * 0.10);
    pb.add_circle(cx, cy, r, 36);
    pb.stroke_into(dl, sw, track, true);
    let f = kui_ui::clamp01(fraction);
    if f > 0.005 {
        pb.reset();
        let a0 = -(PI as f32) * 0.5;
        pb.add_arc(cx, cy, r, a0, a0 + f * TAU, 36);
        pb.stroke_into(dl, sw, fill, true);
    }
    kui_ui::canvas_dl_el(ui, size_px, size_px, dl)
}

fn morph_mix_f(a: f32, b: f32, t: f32) -> f32 { a + (b - a) * t }

fn morph_rot_pt(x: f32, y: f32, cx: f32, cy: f32, ang: f32) -> f32, f32 {
    let s = sin(ang);
    let c = cos(ang);
    return cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c;
}

fn morph_g_pt(x: f32, y: f32, sc: f32) -> kgpui::Point {
    kgpui::Point { x: x * sc, y: y * sc }
}

fn morph_stroke_line(pb: kui_ui::PathBuilder&, dl: kui_ui::DrawList&, x0: f32, y0: f32, x1: f32, y1: f32, sc: f32, sw: f32, col: kgpui::Hsla) {
    if col.a <= 0.002 { return; }
    pb.reset();
    pb.move_to(morph_g_pt(x0, y0, sc));
    pb.line_to(morph_g_pt(x1, y1, sc));
    pb.stroke_into(dl, sw, col, true);
}

fn morph_stroke_progress(pb: kui_ui::PathBuilder&, dl: kui_ui::DrawList&, pts: const kgpui::Point[:], progress: f32, sw: f32, col: kgpui::Hsla) {
    if pts.len < 2 || progress <= 0.001 || col.a <= 0.002 { return; }
    var total: f32 = 0.0;
    for i in 0..pts.len - 1 {
        let dx = pts[i + 1].x - pts[i].x;
        let dy = pts[i + 1].y - pts[i].y;
        total += sqrt(dx * dx + dy * dy);
    }
    var left = total * kui_ui::clamp01(progress);
    pb.reset();
    pb.move_to(pts[0]);
    for i in 0..pts.len - 1 {
        let a = pts[i];
        let b = pts[i + 1];
        let dx = b.x - a.x;
        let dy = b.y - a.y;
        let seg = sqrt(dx * dx + dy * dy);
        if left < seg && seg > 0.0001 {
            let f = left / seg;
            pb.line_to(kgpui::Point { x: a.x + dx * f, y: a.y + dy * f });
            break;
        }
        pb.line_to(b);
        left -= seg;
    }
    pb.stroke_into(dl, sw, col, true);
}

// Pair-specific paths from glyph.rs::morph_mark, in 24-unit coordinates.
fn morph_mark_canvas(
    ui: kui_ui::Ui&,
    pair_a: Glyph,
    pair_b: Glyph,
    t_in: f32,
    age: f32,
    side: f32,
    ink: kgpui::Hsla,
    accent: kgpui::Hsla,
    surface: kgpui::Hsla,
) -> kui_ui::El {
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    let t = kui_ui::clamp01(t_in);
    let sc = side / 24.0;
    let sw = 1.75 * sc;

    if pair_a == Glyph.Menu && pair_b == Glyph.Close {
        let signs: f32[2] = [-1.0, 1.0];
        for j in signs {
            let y = 12.0 + j * 5.0 * (1.0 - t);
            let ang = -j * t * (PI * 0.25);
            let ax, ay = morph_rot_pt(4.0, y, 12.0, y, ang);
            let bx, by = morph_rot_pt(20.0, y, 12.0, y, ang);
            morph_stroke_line(pb, dl, ax, ay, bx, by, sc, sw, ink);
        }
        morph_stroke_line(pb, dl, morph_mix_f(4.0, 12.0, t), 12.0, morph_mix_f(20.0, 12.0, t), 12.0, sc, sw, ink.opacity(1.0 - t));
    } else if pair_a == Glyph.Play && pair_b == Glyph.Pause {
        // Left half of Play -> left bar of Pause (filled quad)
        pb.reset();
        pb.move_to(morph_g_pt(morph_mix_f(5.0, 5.0, t), morph_mix_f(3.0, 4.0, t), sc));
        pb.line_to(morph_g_pt(morph_mix_f(11.5, 10.0, t), morph_mix_f(6.7, 4.0, t), sc));
        pb.line_to(morph_g_pt(morph_mix_f(11.5, 10.0, t), morph_mix_f(17.3, 20.0, t), sc));
        pb.line_to(morph_g_pt(morph_mix_f(5.0, 5.0, t), morph_mix_f(21.0, 20.0, t), sc));
        pb.close();
        pb.fill_into(dl, ink);

        // Right half of Play -> right bar of Pause (filled quad)
        pb.reset();
        pb.move_to(morph_g_pt(morph_mix_f(11.5, 14.0, t), morph_mix_f(6.7, 4.0, t), sc));
        pb.line_to(morph_g_pt(morph_mix_f(21.0, 19.0, t), morph_mix_f(12.0, 4.0, t), sc));
        pb.line_to(morph_g_pt(morph_mix_f(21.0, 19.0, t), morph_mix_f(12.0, 20.0, t), sc));
        pb.line_to(morph_g_pt(morph_mix_f(11.5, 14.0, t), morph_mix_f(17.3, 20.0, t), sc));
        pb.close();
        pb.fill_into(dl, ink);
    } else if pair_a == Glyph.Plus && pair_b == Glyph.Check {
        morph_stroke_line(pb, dl, morph_mix_f(4.0, 3.0, t), 12.0, morph_mix_f(20.0, 8.8, t), morph_mix_f(12.0, 17.8, t), sc, sw, ink);
        morph_stroke_line(pb, dl, morph_mix_f(12.0, 20.8, t), morph_mix_f(4.0, 5.8, t), morph_mix_f(12.0, 8.8, t), morph_mix_f(20.0, 17.8, t), sc, sw, ink);
    } else if pair_a == Glyph.Copy && pair_b == Glyph.Check {
        let copy_op = max(0.0, 1.0 - 1.8 * t);
        if copy_op > 0.01 {
            let cs = 1.0 - 0.3 * t;
            // Front square: (8,7)-(21,7)-(21,21)-(8,21)-(8,7)
            pb.reset();
            pb.move_to(morph_g_pt(12.0 + (8.0 - 12.0) * cs, 12.0 + (7.0 - 12.0) * cs, sc));
            pb.line_to(morph_g_pt(12.0 + (21.0 - 12.0) * cs, 12.0 + (7.0 - 12.0) * cs, sc));
            pb.line_to(morph_g_pt(12.0 + (21.0 - 12.0) * cs, 12.0 + (21.0 - 12.0) * cs, sc));
            pb.line_to(morph_g_pt(12.0 + (8.0 - 12.0) * cs, 12.0 + (21.0 - 12.0) * cs, sc));
            pb.close();
            pb.stroke_into(dl, sw, ink.opacity(copy_op), true);
            // Back corner: (4,16)-(3,16)-(3,3)-(16,3)-(16,4)
            pb.reset();
            pb.move_to(morph_g_pt(12.0 + (4.0 - 12.0) * cs, 12.0 + (16.0 - 12.0) * cs, sc));
            pb.line_to(morph_g_pt(12.0 + (3.0 - 12.0) * cs, 12.0 + (16.0 - 12.0) * cs, sc));
            pb.line_to(morph_g_pt(12.0 + (3.0 - 12.0) * cs, 12.0 + (3.0 - 12.0) * cs, sc));
            pb.line_to(morph_g_pt(12.0 + (16.0 - 12.0) * cs, 12.0 + (3.0 - 12.0) * cs, sc));
            pb.line_to(morph_g_pt(12.0 + (16.0 - 12.0) * cs, 12.0 + (4.0 - 12.0) * cs, sc));
            pb.stroke_into(dl, sw, ink.opacity(copy_op), true);
        }
        let chk_pts: kgpui::Point[3] = [morph_g_pt(3.0, 12.0, sc), morph_g_pt(9.0, 18.0, sc), morph_g_pt(21.0, 5.0, sc)];
        let chk_prog = kui_ui::clamp01((t - 0.13) / 0.87);
        morph_stroke_progress(pb, dl, chk_pts, chk_prog, 1.85 * sc, ink);
    } else if pair_a == Glyph.Down && pair_b == Glyph.Up {
        let ang = t * PI;
        let ax, ay = morph_rot_pt(5.0, 9.0, 12.0, 12.0, ang);
        let bx, by = morph_rot_pt(12.0, 16.0, 12.0, 12.0, ang);
        let cx, cy = morph_rot_pt(19.0, 9.0, 12.0, 12.0, ang);
        pb.reset();
        pb.move_to(morph_g_pt(ax, ay, sc));
        pb.line_to(morph_g_pt(bx, by, sc));
        pb.line_to(morph_g_pt(cx, cy, sc));
        pb.stroke_into(dl, sw, ink, true);
    } else if pair_a == Glyph.Sun && pair_b == Glyph.Moon {
        let rad = morph_mix_f(4.0, 8.6, t);
        pb.reset();
        pb.add_circle(12.0 * sc, 12.0 * sc, rad * sc, 48);
        pb.stroke_into(dl, sw, ink, true);
        for i in 0..8 {
            let a = i * (PI * 0.25);
            let ax, ay = morph_rot_pt(12.0, morph_mix_f(2.0, 5.0, t), 12.0, 12.0, a);
            let bx, by = morph_rot_pt(12.0, 5.0, 12.0, 12.0, a);
            morph_stroke_line(pb, dl, ax, ay, bx, by, sc, sw, ink.opacity(1.0 - t));
        }
        if t > 0.0001 {
            let d = morph_mix_f(17.2, 8.6, t);
            let q = kui_ui::clampf(d / (2.0 * rad), -1.0, 1.0);
            if q < 1.0 {
                let s2: f32 = 0.70710678;
                let ccx = 12.0 + d * s2;
                let ccy = 12.0 - d * s2;
                pb.reset();
                pb.add_circle(ccx * sc, ccy * sc, (rad + 0.7) * sc, 48);
                pb.fill_into(dl, surface);
                let mid = PI * 0.75;
                let half = acos(q);
                pb.reset();
                for j in 0..33 {
                    let ang = mid - half + 2.0 * half * (j / 32.0);
                    let px_c = (ccx + rad * cos(ang)) * sc;
                    let py_c = (ccy + rad * sin(ang)) * sc;
                    if j == 0 { pb.move_to(kgpui::Point { x: px_c, y: py_c }); }
                    else { pb.line_to(kgpui::Point { x: px_c, y: py_c }); }
                }
                pb.stroke_into(dl, sw, ink, true);
            }
        }
    } else if pair_a == Glyph.Bell && pair_b == Glyph.BellOff {
        let sway0: f32 = if age >= 0.0 && age < 0.9 { sin(age * 31.0) * exp(-4.0 * age) * 0.34 } else { 0.0 };
        let a_cl = age - 0.04;
        let sway1: f32 = if a_cl >= 0.0 && a_cl < 0.9 { sin(a_cl * 31.0) * exp(-4.0 * a_cl) * 0.34 * 1.35 } else { 0.0 };

        let bell_x: f32[10] = [3.0, 5.0, 6.0, 8.0, 12.0, 16.0, 18.0, 19.0, 21.0, 3.0];
        let bell_y: f32[10] = [18.0, 15.0, 8.0, 5.0, 4.0, 5.0, 8.0, 15.0, 18.0, 18.0];
        pb.reset();
        for i in 0..10 {
            let rx, ry = morph_rot_pt(bell_x[i], bell_y[i], 12.0, 3.0, sway0);
            if i == 0 { pb.move_to(morph_g_pt(rx, ry, sc)); }
            else { pb.line_to(morph_g_pt(rx, ry, sc)); }
        }
        pb.stroke_into(dl, sw, ink, true);

        let clap_x: f32[3] = [10.0, 12.0, 14.0];
        let clap_y: f32[3] = [21.0, 22.0, 21.0];
        pb.reset();
        for i in 0..3 {
            let rx, ry = morph_rot_pt(clap_x[i], clap_y[i], 12.0, 3.0, sway1);
            if i == 0 { pb.move_to(morph_g_pt(rx, ry, sc)); }
            else { pb.line_to(morph_g_pt(rx, ry, sc)); }
        }
        pb.stroke_into(dl, sw, ink, true);

        if t > 0.005 {
            let slash: kgpui::Point[2] = [morph_g_pt(3.0, 3.0, sc), morph_g_pt(21.0, 21.0, sc)];
            morph_stroke_progress(pb, dl, slash, t, 4.4 * sc, surface);
            morph_stroke_progress(pb, dl, slash, t, sw, ink);
        }
    } else if pair_a == Glyph.Heart && pair_b == Glyph.Heart {
        // Heart <-> Heart: parametric heart with elastic pop + danger fill
        let pop: f32 = if age >= 0.0 && age < 0.45 {
            1.0 + 0.21 * sin(age * 18.0) * exp(-6.0 * age)
        } else {
            1.0
        };
        pb.reset();
        for j in 0..80 {
            let a: f32 = j * TAU / 80.0;
            let sa = sin(a);
            let hx = 16.0 * sa * sa * sa;
            let hy = 13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a);
            let px_h = (12.0 + 0.62 * hx * pop) * sc;
            let py_h = (10.5 - 0.65 * hy * pop) * sc;
            if j == 0 { pb.move_to(kgpui::Point { x: px_h, y: py_h }); }
            else { pb.line_to(kgpui::Point { x: px_h, y: py_h }); }
        }
        pb.close();
        if t < 1.0 { pb.stroke_into(dl,sw,ink.opacity(1.0-t),true); }
        if t > 0.0 { pb.fill_into(dl,accent.opacity(t)); }
        if age >= 0.0 && age < 0.55 {
            let f = kui_ui::clamp01(age/0.55);
            let fade = accent.opacity(1.0-f);
            pb.reset();
            pb.add_circle(12.0*sc,12.0*sc,(5.0+10.0*f)*sc,48);
            pb.stroke_into(dl,1.5*(1.0-f)*sc,fade,true);
            for j in 0..7 {
                let angle: f32 = j*0.8976;
                let radius: f32 = 8.0+8.0*f;
                pb.reset();
                pb.add_circle((12.0+cos(angle)*radius)*sc,(12.0+sin(angle)*radius)*sc,(1.0-f)*1.15*sc,48);
                pb.fill_into(dl,fade);
            }
        }
    } else {
        // Custom pairs keep their own outlines during the crossfade.
        return kui_ui::div(ui).relative().flex_none().size(side)
            .child(kui_ui::div(ui).absolute().inset_0().opacity(1.0-t).child(glyph_icon(ui,pair_a,side,ink)))
            .child(kui_ui::div(ui).absolute().inset_0().opacity(t).child(glyph_icon(ui,pair_b,side,ink)));
    }

    kui_ui::canvas_dl_el(ui, side, side, dl)
}

fn glyph_morph_mark(ui: kui_ui::Ui&, from: Glyph, to: Glyph, t: f32, size_px: f32, color: kgpui::Hsla) -> kui_ui::El {
    morph_mark_canvas(ui,from,to,t,1.0,size_px,color,color,kgpui::transparent_black())
}

// Draw the two strokes in order along the original 24-unit path.
fn glyph_reveal(ui: kui_ui::Ui&, g: Glyph, side: f32, ink: kgpui::Hsla, progress: f32) -> kui_ui::El {
    if g != Glyph.Check || progress >= 0.999 { return glyph_icon(ui,g,side,ink); }
    if progress <= 0.001 { return kui_ui::div(ui).size(side); }
    let unit = side/24.0;
    let first: f32 = 8.485281;
    let second: f32 = 17.691807;
    let distance = progress*(first+second);
    let a = min(1.0,distance/first);
    let b = max(0.0,(distance-first)/second);
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(3.0*unit,12.0*unit));
    pb.line_to(kui_ui::point((3.0+6.0*a)*unit,(12.0+6.0*a)*unit));
    if b > 0.0 { pb.line_to(kui_ui::point((9.0+12.0*b)*unit,(18.0-13.0*b)*unit)); }
    pb.stroke_into(dl,1.8*unit,ink,true);
    kui_ui::canvas_dl_el(ui,side,side,dl)
}

// Rotated Down chevron (0 rad = pointing down, PI rad = pointing up) matching Rust `glyph::transformed(Glyph::Down, ...)`.
fn glyph_chevron_rotated(ui: kui_ui::Ui&, size_px: f32, color: kgpui::Hsla, angle: f32) -> kui_ui::El {
    let sc = size_px / 24.0;
    let sw = 1.8 * sc;
    let cx: f32 = 12.0;
    let cy: f32 = 12.0;
    let x0, y0 = morph_rot_pt(6.0, 9.0, cx, cy, angle);
    let x1, y1 = morph_rot_pt(12.0, 15.0, cx, cy, angle);
    let x2, y2 = morph_rot_pt(18.0, 9.0, cx, cy, angle);
    var dl = kui_ui::DrawList { record_vec: true, .. };
    var pb = kui_ui::PathBuilder { .. };
    pb.move_to(kui_ui::point(x0 * sc, y0 * sc));
    pb.line_to(kui_ui::point(x1 * sc, y1 * sc));
    pb.line_to(kui_ui::point(x2 * sc, y2 * sc));
    pb.stroke_into(dl, sw, color, true);
    kui_ui::canvas_dl_el(ui, size_px, size_px, dl)
}
