import kgpui from "github.com/kense-labs/kgpui@6a3a3d7d43fe19168e728a03bc9b5c8675d79d6d";
import kgpui.browser;
import os;
import std;

fn main() {
    let trace = args().len > 1;
    var image: u8[>..<] = [];
    let cases = [
        "<rect width='64' height='64' clip-path='url(#c)'/><defs><clipPath id='c'><circle cx='32' cy='32' r='22'/></clipPath></defs>",
        "<clipPath id='c'><rect x='5' y='2' width='20' height='19'/><rect x='13' y='4' width='40' height='20'/></clipPath><rect width='64' height='64' clip-path='url(#c)'/>",
        "<clipPath id='a'><rect x='5' y='4' width='32' height='40'/></clipPath><clipPath id='b'><rect x='15' y='2' width='35' height='24'/></clipPath><g clip-path='url(#a)' opacity='.5'><rect width='64' height='64' clip-path='url(#b)'/></g><rect x='46' y='22' width='8' height='12'/>",
        "<clipPath id='c' transform='translate(2 4)'><path clip-rule='evenodd' d='M1 1H51V50H1Z M10 10H20V30H10Z'/></clipPath><g transform='translate(2 1)' clip-path='url(#c)'><rect width='64' height='64'/></g>",
        "<clipPath id='c' clipPathUnits='objectBoundingBox'><rect x='.25' y='.5' width='.5' height='.5'/></clipPath><rect x='4' y='8' width='56' height='40' clip-path='url(#c)'/>",
        "<clipPath id='c' clipPathUnits='objectBoundingBox'><rect width='.5' height='1'/></clipPath><g clip-path='url(#c)' transform='translate(6 7)'><rect width='24' height='12'/><rect transform='translate(20 15)' width='24' height='22'/></g>",
        "<defs><rect id='r' width='28' height='30'/><clipPath id='c'><use href='#r' x='8' y='12'/></clipPath></defs><path d='M0 30H60' stroke='blue' stroke-width='8' clip-path='url(#c)'/>",
        "<defs><linearGradient id='g'><stop offset='0' stop-color='red'/><stop offset='1' stop-color='blue'/></linearGradient><clipPath id='c'><rect x='8' y='8' width='48' height='48' rx='10'/></clipPath></defs><rect width='64' height='64' fill='url(#g)' clip-path='url(#c)'/>",
        "<clipPath id='a'><rect x='4' y='8' width='32' height='36'/></clipPath><clipPath id='b' clip-path='url(#a)'><rect x='20' y='20' width='36' height='28'/></clipPath><rect width='64' height='64' clip-path='url(#b)'/>",
    ];
    for body in cases {
        let xml = str("<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64'>", body, "</svg>");
        assert(kgpui::raster_svg(image, xml, 64, 64));
        if trace { print(browser::encode(xml), " ", browser::encode(image)); }
    }
    // Shared subpixel samples must not be multiplied as independent alphas.
    assert(kgpui::raster_svg(image, "<svg><clipPath id='c'><rect width='.5' height='1'/></clipPath><g clip-path='url(#c)'><rect width='.5' height='1' clip-path='url(#c)'/></g></svg>", 1, 1));
    assert(image[3] == 128);
    for broken in ["<clipPath id='a' clip-path='url(#a)'/>", "<clipPath id='a'/><clipPath id='a'/>", "<clipPath id='a'><use href='#missing'/></clipPath>", "<clipPath id='a' clipPathUnits='bad'/>", "<clipPath id='a'><rect width='1' height='1' clip-rule='bad'/></clipPath>", "<clipPath id='a'><use href='other.svg#id'/></clipPath>"] {
        assert(!kgpui::raster_svg(image, str("<svg>", broken, "<rect width='1' height='1' clip-path='url(#a)'/></svg>"), 1, 1));
        assert(image.len == 4 && image[3] == 128);
    }
    if !trace { print(cases.len, " SVG clip scenes, sample intersection and invalid references passed"); }
}
