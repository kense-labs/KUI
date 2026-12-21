namespace kui;
import kgpui;
struct Theme {
    surface:   kgpui::Color, foreground: kgpui::Color, muted: kgpui::Color,
    secondary: kgpui::Color, border: kgpui::Color, danger: kgpui::Color,
}
fn theme(dark: bool) -> Theme {
    if dark {
        return Theme { kgpui::gray(0), kgpui::gray(255), kgpui::gray(26), kgpui::gray(163), kgpui::gray(42), kgpui::Color { 249, 112, 102 } };
    }
    Theme { kgpui::gray(255), kgpui::gray(0), kgpui::gray(245), kgpui::gray(82), kgpui::gray(229), kgpui::Color { 180, 35, 24 } }
}
