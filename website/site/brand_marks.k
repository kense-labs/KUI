// Bespoke multi-facet folded-ribbon brand logomarks for the Kense product suite.
// Exact 1:1 port of KUI website/site/src/brand_marks.rs.

namespace kui_site;

import std;

fn silhouette_paths(kind: const u8[:]) -> const u8[:] {
    if kind == "kstack" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.92\" d=\"M32 7 55 18.5 32 30 9 18.5Z\"/><path fill=\"currentColor\" fill-opacity=\"0.64\" d=\"m15.6 26.8 16.4 8.2 16.4-8.2L55 30.2 32 41.8 9 30.2Z\"/><path fill=\"currentColor\" fill-opacity=\"0.42\" d=\"m15.6 38.6 16.4 8.2 16.4-8.2L55 42 32 53.6 9 42Z\"/>";
    }
    if kind == "kcode" {
        return "<rect x=\"7\" y=\"10\" width=\"50\" height=\"44\" rx=\"10\" fill=\"currentColor\" fill-opacity=\"0.88\"/><path d=\"m18 26 8 7-8 7m12 1h14\" stroke=\"var(--bg, #fff)\" stroke-width=\"4.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/>";
    }
    if kind == "kstudio" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.46\" fill-rule=\"evenodd\" d=\"M12 11h40a6 6 0 0 1 6 6v24a6 6 0 0 1-6 6H12a6 6 0 0 1-6-6V17a6 6 0 0 1 6-6Zm3 7v20h34V18H15Z\"/><path fill=\"currentColor\" fill-opacity=\"0.9\" d=\"M21 23h9v10h-9Zm13 0h9v4h-9Zm0 6h9v4h-9ZM20 51h24l3 4H17Z\"/>";
    }
    if kind == "kchat" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.88\" d=\"M14 11h36a7 7 0 0 1 7 7v22a7 7 0 0 1-7 7H29l-11 8v-8h-4a7 7 0 0 1-7-7V18a7 7 0 0 1 7-7Z\"/><circle cx=\"23\" cy=\"29\" r=\"3.2\" fill=\"var(--bg, #fff)\"/><circle cx=\"32\" cy=\"29\" r=\"3.2\" fill=\"var(--bg, #fff)\"/><circle cx=\"41\" cy=\"29\" r=\"3.2\" fill=\"var(--bg, #fff)\"/>";
    }
    if kind == "kui" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.44\" fill-rule=\"evenodd\" d=\"M18 8h16a10 10 0 0 1 10 10v16a10 10 0 0 1-10 10H18A10 10 0 0 1 8 34V18A10 10 0 0 1 18 8Zm1 9a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V19a2 2 0 0 0-2-2H19Z\"/><path fill=\"currentColor\" fill-opacity=\"0.88\" fill-rule=\"evenodd\" d=\"M30 20h16a10 10 0 0 1 10 10v16a10 10 0 0 1-10 10H30a10 10 0 0 1-10-10V30a10 10 0 0 1 10-10Zm1 9a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V31a2 2 0 0 0-2-2H31Z\"/>";
    }
    if kind == "kfik" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.54\" d=\"M9 17 24 9l4.2 6.8L17.5 22v20l10.7 6.2L24 55 9 47Z\"/><path fill=\"currentColor\" fill-opacity=\"0.9\" d=\"M55 17 40 9l-4.2 6.8L46.5 22v20l-10.7 6.2L40 55l15-8Z\"/><path fill=\"currentColor\" d=\"m32 21 10.5 11L32 43 21.5 32Z\"/>";
    }
    if kind == "kgame" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.88\" fill-rule=\"evenodd\" d=\"M18 16h28c7.2 0 12 5.4 12 12.6v9.8c0 5.4-4 9.6-9.2 9.6-3.1 0-5.8-1.5-7.6-4l-2.6-3.5H25.4L22.8 44c-1.8 2.5-4.5 4-7.6 4C10 48 6 43.8 6 38.4v-9.8C6 21.4 10.8 16 18 16Zm2 8.5v4.5h-4.5v4H20v4.5h4V33h4.5v-4H24v-4.5h-4Zm24 2a2.6 2.6 0 1 0 0 5.2 2.6 2.6 0 0 0 0-5.2Zm-6 5.2a2.6 2.6 0 1 0 0 5.2 2.6 2.6 0 0 0 0-5.2Z\"/>";
    }
    if kind == "klang" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.9\" d=\"M11 12a3 3 0 0 1 3-3h5a3 3 0 0 1 3 3v40a3 3 0 0 1-3 3h-5a3 3 0 0 1-3-3Z\"/><path fill=\"currentColor\" fill-opacity=\"0.54\" d=\"M23 29.5 40.5 9H52.5L33.5 31.5H23Z\"/><path fill=\"currentColor\" fill-opacity=\"0.88\" d=\"M32.5 29.5 53.5 55H40.5L23 34V29.5Z\"/>";
    }
    if kind == "krun" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.38\" d=\"M9 14h14l16 18-16 18H9l16-18Z\"/><path fill=\"currentColor\" fill-opacity=\"0.68\" d=\"M23 14h14l16 18-16 18H23l16-18Z\"/><path fill=\"currentColor\" fill-opacity=\"0.95\" d=\"m38 20 18 12-18 12 6.5-12Z\"/>";
    }
    if kind == "kact" {
        return "<rect x=\"7\" y=\"10\" width=\"50\" height=\"44\" rx=\"10\" fill=\"currentColor\" fill-opacity=\"0.88\"/><path d=\"m16 23 11 7-11 7Z\" fill=\"var(--bg, #fff)\"/><path d=\"M30 30h6l8-7M36 30l8 7\" stroke=\"var(--bg, #fff)\" stroke-width=\"3.6\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/><circle cx=\"46\" cy=\"23\" r=\"3.4\" fill=\"var(--bg, #fff)\"/><circle cx=\"46\" cy=\"37\" r=\"3.4\" fill=\"var(--bg, #fff)\"/>";
    }
    if kind == "kboot" {
        return "<rect x=\"7\" y=\"10\" width=\"50\" height=\"44\" rx=\"10\" fill=\"currentColor\" fill-opacity=\"0.88\"/><rect x=\"16\" y=\"21\" width=\"32\" height=\"5.5\" rx=\"2.75\" fill=\"var(--bg, #fff)\"/><rect x=\"16\" y=\"29.5\" width=\"25\" height=\"5.5\" rx=\"2.75\" fill=\"var(--bg, #fff)\"/><rect x=\"16\" y=\"38\" width=\"32\" height=\"5.5\" rx=\"2.75\" fill=\"var(--bg, #fff)\"/><circle cx=\"45.5\" cy=\"32.25\" r=\"2.8\" fill=\"var(--bg, #fff)\"/>";
    }
    if kind == "k3s" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.88\" d=\"M32 6 54 18.5v25L32 56 10 43.5v-25Z\"/><path stroke=\"var(--bg, #fff)\" stroke-width=\"4\" stroke-linecap=\"round\" d=\"M32 18v13m0 0-11 6.5M32 31l11 6.5\"/><circle cx=\"32\" cy=\"31\" r=\"5.6\" fill=\"var(--bg, #fff)\"/><circle cx=\"32\" cy=\"18\" r=\"3.2\" fill=\"var(--bg, #fff)\"/><circle cx=\"21\" cy=\"37.5\" r=\"3.2\" fill=\"var(--bg, #fff)\"/><circle cx=\"43\" cy=\"37.5\" r=\"3.2\" fill=\"var(--bg, #fff)\"/>";
    }
    if kind == "kstore" {
        return "<rect x=\"8\" y=\"12\" width=\"48\" height=\"42\" rx=\"11\" fill=\"currentColor\" fill-opacity=\"0.88\"/><rect x=\"17\" y=\"21\" width=\"12\" height=\"11\" rx=\"3\" fill=\"var(--bg, #fff)\"/><rect x=\"35\" y=\"21\" width=\"12\" height=\"11\" rx=\"3\" fill=\"var(--bg, #fff)\" fill-opacity=\"0.72\"/><rect x=\"17\" y=\"36\" width=\"30\" height=\"9\" rx=\"3\" fill=\"var(--bg, #fff)\" fill-opacity=\"0.9\"/>";
    }
    if kind == "ktrade" {
        return "<rect x=\"7\" y=\"10\" width=\"50\" height=\"44\" rx=\"10\" fill=\"currentColor\" fill-opacity=\"0.88\"/><path stroke=\"var(--bg, #fff)\" stroke-width=\"3.2\" stroke-linecap=\"round\" d=\"M19 20v24M32 17v28M45 22v20\"/><rect x=\"15.5\" y=\"25\" width=\"7\" height=\"12\" rx=\"2\" fill=\"var(--bg, #fff)\"/><rect x=\"28.5\" y=\"21\" width=\"7\" height=\"14\" rx=\"2\" fill=\"var(--bg, #fff)\"/><rect x=\"41.5\" y=\"28\" width=\"7\" height=\"10\" rx=\"2\" fill=\"var(--bg, #fff)\"/>";
    }
    if kind == "kx" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.46\" d=\"M32 7 54 19.5 32 32 10 19.5Z\"/><path fill=\"currentColor\" fill-opacity=\"0.72\" d=\"M54 19.5v25L32 57V32Z\"/><path fill=\"currentColor\" fill-opacity=\"0.94\" d=\"M10 19.5 32 32v25L10 44.5Z\"/>";
    }
    if kind == "kfs" {
        return "<rect x=\"9\" y=\"12\" width=\"46\" height=\"12\" rx=\"5\" fill=\"currentColor\" fill-opacity=\"0.92\"/><rect x=\"9\" y=\"27\" width=\"46\" height=\"12\" rx=\"5\" fill=\"currentColor\" fill-opacity=\"0.68\"/><rect x=\"9\" y=\"42\" width=\"46\" height=\"12\" rx=\"5\" fill=\"currentColor\" fill-opacity=\"0.46\"/>";
    }
    if kind == "kmq" {
        return "<rect x=\"7\" y=\"10\" width=\"50\" height=\"44\" rx=\"10\" fill=\"currentColor\" fill-opacity=\"0.88\"/><path d=\"m17 24 8 8-8 8m12-16 8 8-8 8m12-16 8 8-8 8\" stroke=\"var(--bg, #fff)\" stroke-width=\"3.6\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/>";
    }
    if kind == "aios" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.44\" d=\"M32 6 52 17.5 42.5 23 32 17 21.5 23 12 17.5Z\"/><path fill=\"currentColor\" fill-opacity=\"0.7\" d=\"M54 21v22L35 54v-11l9.5-5.5V26.5Z\"/><path fill=\"currentColor\" fill-opacity=\"0.92\" d=\"M10 21 19.5 26.5v11L29 43v11L10 43Z\"/><circle cx=\"32\" cy=\"32\" r=\"6.2\" fill=\"currentColor\"/>";
    }
    if kind == "acp" || kind == "dsh-acp" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.52\" d=\"M10 23c5.5-9.5 16-14 28-11l5-5 9 13-15 3 4.5-4.5c-8.2-1.8-15.4 1.2-19.8 8.5Z\"/><path fill=\"currentColor\" fill-opacity=\"0.9\" d=\"M54 41c-5.5 9.5-16 14-28 11l-5 5-9-13 15-3-4.5 4.5c8.2 1.8 15.4-1.2 19.8-8.5Z\"/><path fill=\"currentColor\" d=\"m32 26.2 5.8 5.8-5.8 5.8-5.8-5.8Z\"/>";
    }
    if kind == "kcl" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.55\" d=\"M25 9 8 32l17 23 6.8-5.4L19.4 32l12.4-17.6Z\"/><path fill=\"currentColor\" fill-opacity=\"0.9\" d=\"m39 9 17 23-17 23-6.8-5.4L44.6 32 32.2 14.4Z\"/><path fill=\"currentColor\" d=\"m32 24.5 6.2 7.5-6.2 7.5-6.2-7.5Z\"/>";
    }
    if kind == "docs" {
        return "<path fill=\"currentColor\" fill-opacity=\"0.4\" d=\"M18 9h28a6 6 0 0 1 6 6v34a6 6 0 0 1-6 6H18a6 6 0 0 1-6-6V15a6 6 0 0 1 6-6Z\"/><path fill=\"currentColor\" fill-opacity=\"0.88\" d=\"M12 15h28a6 6 0 0 1 6 6v30a6 6 0 0 1-6 6H12a6 6 0 0 1-6-6V21a6 6 0 0 1 6-6Z\"/>";
    }
    "<rect x=\"8\" y=\"10\" width=\"48\" height=\"44\" rx=\"11\" fill=\"currentColor\" fill-opacity=\"0.86\"/><path d=\"m21 24 8 8-8 8m12 0h10\" stroke=\"var(--bg, #fff)\" stroke-width=\"4.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/>"
}

fn detail_paths(kind: const u8[:]) -> const u8[:] {
    if kind == "kstack" {
        return "<path fill=\"#4F46E5\" d=\"m9 42 23-11.4L55 42 32 53.6Z\"/><path fill=\"#3730A3\" d=\"m32 53.6 23-11.6v4.2L32 57.8Z\"/><path fill=\"#6366F1\" d=\"m9 30.2 23-11.4 23 11.4L32 41.8Z\"/><path fill=\"#4338CA\" d=\"m32 41.8 23-11.6v4.2L32 46Z\"/><path fill=\"#A5B4FC\" d=\"M32 7 55 18.5 32 30 9 18.5Z\"/><path fill=\"#818CF8\" d=\"m32 30 23-11.5v4.2L32 34.2Z\"/><path fill=\"#EEF2FF\" d=\"m32 13.4 9.2 4.6-9.2 4.6-9.2-4.6Z\"/>";
    }
    if kind == "kcode" {
        return "<rect x=\"7\" y=\"13\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#9A3412\"/><rect x=\"7\" y=\"9\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#EA580C\"/><path fill=\"#FB923C\" d=\"M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z\"/><circle cx=\"15.5\" cy=\"16\" r=\"2.2\" fill=\"#FFF7ED\" opacity=\"0.9\"/><circle cx=\"22.5\" cy=\"16\" r=\"2.2\" fill=\"#FED7AA\" opacity=\"0.85\"/><path d=\"m17 27 8.5 7-8.5 7\" stroke=\"#FFF7ED\" stroke-width=\"4.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/><rect x=\"30\" y=\"38.5\" width=\"15\" height=\"4.2\" rx=\"2.1\" fill=\"#FDE68A\"/><circle cx=\"44\" cy=\"27.5\" r=\"3.2\" fill=\"#FFF7ED\"/><circle cx=\"35\" cy=\"27.5\" r=\"2.2\" fill=\"#FED7AA\"/>";
    }
    if kind == "kstudio" {
        return "<rect x=\"7\" y=\"10\" width=\"50\" height=\"36\" rx=\"8\" fill=\"#0F766E\"/><path fill=\"#14B8A6\" d=\"M15 10h34a8 8 0 0 1 8 8v5H7v-5a8 8 0 0 1 8-8Z\"/><rect x=\"13\" y=\"18\" width=\"16\" height=\"20\" rx=\"3.5\" fill=\"#CCFBF1\"/><rect x=\"33\" y=\"18\" width=\"18\" height=\"8.5\" rx=\"2.5\" fill=\"#5EEAD4\"/><rect x=\"33\" y=\"29.5\" width=\"18\" height=\"8.5\" rx=\"2.5\" fill=\"#99F6E4\"/><path fill=\"#115E59\" d=\"M24 46h16l4 7.5a2 2 0 0 1-1.8 2.9H21.8a2 2 0 0 1-1.8-2.9Z\"/>";
    }
    if kind == "kchat" {
        return "<path fill=\"#047857\" d=\"M14 14h36a7 7 0 0 1 7 7v22a7 7 0 0 1-7 7H29l-11 8v-8h-4a7 7 0 0 1-7-7V21a7 7 0 0 1 7-7Z\"/><path fill=\"#10B981\" d=\"M14 10h36a7 7 0 0 1 7 7v22a7 7 0 0 1-7 7H29l-11 8v-8h-4a7 7 0 0 1-7-7V17a7 7 0 0 1 7-7Z\"/><path fill=\"#6EE7B7\" d=\"M14 10h36a7 7 0 0 1 7 7v4H7v-4a7 7 0 0 1 7-7Z\" opacity=\"0.45\"/><circle cx=\"23\" cy=\"28\" r=\"3.2\" fill=\"#ECFDF5\"/><circle cx=\"32\" cy=\"28\" r=\"3.2\" fill=\"#ECFDF5\"/><circle cx=\"41\" cy=\"28\" r=\"3.2\" fill=\"#A7F3D0\"/>";
    }
    if kind == "kui" {
        return "<path fill=\"#60A5FA\" fill-rule=\"evenodd\" d=\"M18 8h16a10 10 0 0 1 10 10v16a10 10 0 0 1-10 10H18A10 10 0 0 1 8 34V18A10 10 0 0 1 18 8Zm1 9a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V19a2 2 0 0 0-2-2H19Z\"/><path fill=\"#2563EB\" fill-rule=\"evenodd\" d=\"M30 20h16a10 10 0 0 1 10 10v16a10 10 0 0 1-10 10H30a10 10 0 0 1-10-10V30a10 10 0 0 1 10-10Zm1 9a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V31a2 2 0 0 0-2-2H31Z\"/><path fill=\"#1E3A8A\" d=\"M35 20h9v9h-9z\" opacity=\"0.32\"/><path fill=\"#93C5FD\" d=\"M35 16h9v15h-9z\"/><path fill=\"#1D4ED8\" d=\"M20 35h9v9h-9z\"/><path fill=\"#DBEAFE\" d=\"m32 27.2 4.8 4.8-4.8 4.8-4.8-4.8Z\"/>";
    }
    if kind == "kfik" {
        return "<path fill=\"#6EE7B7\" d=\"M9 17 24 9l4.2 6.8L17.5 22v10H9Z\"/><path fill=\"#10B981\" d=\"M9 32h8.5v10l10.7 6.2L24 55 9 47Z\"/><path fill=\"#34D399\" d=\"M55 17 40 9l-4.2 6.8L46.5 22v10H55Z\"/><path fill=\"#047857\" d=\"M55 32h-8.5v10l-10.7 6.2L40 55l15-8Z\"/><path fill=\"#059669\" d=\"m32 21 10.5 11L32 43 21.5 32Z\"/><path fill=\"#A7F3D0\" d=\"m32 21 10.5 11H21.5Z\"/><path fill=\"#ECFDF5\" d=\"m32 26.8 5.2 5.2-5.2 5.2-5.2-5.2Z\"/>";
    }
    if kind == "kgame" {
        return "<path fill=\"#312E81\" d=\"M18 18h28c7.2 0 12 5.4 12 12.6v9.4c0 5.4-4 9.6-9.2 9.6-3.1 0-5.8-1.5-7.6-4l-2.6-3.6H25.4l-2.6 3.6c-1.8 2.5-4.5 4-7.6 4C10 49.6 6 45.4 6 40v-9.4C6 23.4 10.8 18 18 18Z\"/><path fill=\"#495DFC\" d=\"M18 14h28c7.2 0 12 5.2 12 12.2v8.8c0 5.2-4 9.2-9.2 9.2-3.1 0-5.8-1.4-7.6-3.8l-2.6-3.4H25.4l-2.6 3.4c-1.8 2.4-4.5 3.8-7.6 3.8C10 44.2 6 40.2 6 35v-8.8C6 19.2 10.8 14 18 14Z\"/><path fill=\"#818CF8\" d=\"M18 14h28c5.6 0 9.8 3.2 11.3 8H6.7C8.2 17.2 12.4 14 18 14Z\" opacity=\"0.55\"/><path fill=\"#EEF2FF\" d=\"M19.5 22h4v4.5H28v4h-4.5V35h-4v-4.5H15v-4h4.5V22Z\"/><circle cx=\"44.5\" cy=\"26\" r=\"2.8\" fill=\"#EEF2FF\"/><circle cx=\"38.5\" cy=\"31.5\" r=\"2.8\" fill=\"#A5B4FC\"/>";
    }
    if kind == "klang" {
        return "<path fill=\"var(--klang-stem, #18181B)\" d=\"M11 12a3 3 0 0 1 3-3h5a3 3 0 0 1 3 3v40a3 3 0 0 1-3 3h-5a3 3 0 0 1-3-3Z\"/><path fill=\"var(--klang-cap, #52525B)\" d=\"M11 12a3 3 0 0 1 3-3h5a3 3 0 0 1 3 3v8H11Z\"/><path fill=\"var(--klang-wing-top, #3F3F46)\" d=\"M23 29.5 40.5 9H52.5L33.5 31.5H23Z\"/><path fill=\"var(--klang-wing-bot, #09090B)\" d=\"M32.5 29.5 53.5 55H40.5L23 34V29.5Z\"/><path fill=\"var(--klang-fold, #000000)\" d=\"m32.5 29.5 6.8 8.2-9.5 1.8L23 34Z\"/><path fill=\"var(--klang-spark, #FFFFFF)\" d=\"m27.5 27.2 4.8 4.8-4.8 4.8-4.8-4.8Z\"/>";
    }
    if kind == "krun" {
        return "<path fill=\"#FDA4AF\" d=\"M8 14h14l16 18-16 18H8l16-18Z\"/><path fill=\"#FB7185\" d=\"M21 14h14.5l16 18-16 18H21l16-18Z\"/><path fill=\"#E11D48\" d=\"m35.5 18 20.5 14-20.5 14 7.5-14Z\"/><path fill=\"#9F1239\" d=\"m43 32 13 0-20.5 14Z\"/>";
    }
    if kind == "kact" {
        return "<rect x=\"7\" y=\"13\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#0369A1\"/><rect x=\"7\" y=\"9\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#0284C7\"/><path fill=\"#38BDF8\" d=\"M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z\"/><circle cx=\"15.5\" cy=\"16\" r=\"2.2\" fill=\"#F0F9FF\" opacity=\"0.9\"/><circle cx=\"22.5\" cy=\"16\" r=\"2.2\" fill=\"#BAE6FD\" opacity=\"0.85\"/><path fill=\"#FFFFFF\" d=\"m15 24 12 7-12 7Z\"/><path d=\"M29 31h6l8-7M35 31l8 7\" stroke=\"#BAE6FD\" stroke-width=\"3.6\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/><circle cx=\"46\" cy=\"24\" r=\"3.4\" fill=\"#F0F9FF\"/><circle cx=\"46\" cy=\"38\" r=\"3.4\" fill=\"#7DD3FC\"/>";
    }
    if kind == "kboot" {
        return "<rect x=\"7\" y=\"13\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#B45309\"/><rect x=\"7\" y=\"9\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#D97706\"/><path fill=\"#FBBF24\" d=\"M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z\"/><rect x=\"16\" y=\"23\" width=\"32\" height=\"5.5\" rx=\"2.75\" fill=\"#FFFBEB\"/><rect x=\"16\" y=\"31.5\" width=\"25\" height=\"5.5\" rx=\"2.75\" fill=\"#FEF3C7\"/><rect x=\"16\" y=\"40\" width=\"32\" height=\"5.5\" rx=\"2.75\" fill=\"#FDE68A\"/><circle cx=\"45.5\" cy=\"34.25\" r=\"2.8\" fill=\"#FFFBEB\"/>";
    }
    if kind == "k3s" {
        return "<path fill=\"#0E7490\" d=\"M32 10 54 22.5v25L32 60 10 47.5v-25Z\"/><path fill=\"#0891B2\" d=\"M32 6 54 18.5v25L32 56 10 43.5v-25Z\"/><path fill=\"#22D3EE\" d=\"M32 6 54 18.5 32 31 10 18.5Z\"/><path stroke=\"#ECFEFF\" stroke-width=\"4\" stroke-linecap=\"round\" d=\"M32 18v13m0 0-11 6.5M32 31l11 6.5\"/><circle cx=\"32\" cy=\"31\" r=\"6\" fill=\"#ECFEFF\"/><circle cx=\"32\" cy=\"18\" r=\"3.4\" fill=\"#CFFAFE\"/><circle cx=\"21\" cy=\"37.5\" r=\"3.4\" fill=\"#CFFAFE\"/><circle cx=\"43\" cy=\"37.5\" r=\"3.4\" fill=\"#CFFAFE\"/>";
    }
    if kind == "kstore" {
        return "<rect x=\"8\" y=\"14\" width=\"48\" height=\"42\" rx=\"11\" fill=\"#1D4ED8\"/><rect x=\"8\" y=\"10\" width=\"48\" height=\"42\" rx=\"11\" fill=\"#2563EB\"/><path fill=\"#60A5FA\" d=\"M19 10h26a11 11 0 0 1 11 11v4H8v-4a11 11 0 0 1 11-11Z\"/><rect x=\"16\" y=\"21\" width=\"13\" height=\"11\" rx=\"3\" fill=\"#EFF6FF\"/><rect x=\"35\" y=\"21\" width=\"13\" height=\"11\" rx=\"3\" fill=\"#BFDBFE\"/><rect x=\"16\" y=\"36\" width=\"32\" height=\"9\" rx=\"3\" fill=\"#DBEAFE\"/>";
    }
    if kind == "ktrade" {
        return "<rect x=\"7\" y=\"13\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#065F46\"/><rect x=\"7\" y=\"9\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#047857\"/><path fill=\"#34D399\" d=\"M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z\" opacity=\"0.35\"/><path stroke=\"#A7F3D0\" stroke-width=\"3\" stroke-linecap=\"round\" d=\"M19 19v24M32 16v28M45 21v20\"/><rect x=\"15.5\" y=\"25\" width=\"7\" height=\"12\" rx=\"2\" fill=\"#34D399\"/><rect x=\"28.5\" y=\"20\" width=\"7\" height=\"14\" rx=\"2\" fill=\"#ECFDF5\"/><rect x=\"41.5\" y=\"27\" width=\"7\" height=\"10\" rx=\"2\" fill=\"#F59E0B\"/>";
    }
    if kind == "kx" {
        return "<path fill=\"#A78BFA\" d=\"M32 7 54 19.5 32 32 10 19.5Z\"/><path fill=\"#6D28D9\" d=\"M54 19.5v25L32 57V32Z\"/><path fill=\"#4C1D95\" d=\"M10 19.5 32 32v25L10 44.5Z\"/><path fill=\"#EDE9FE\" d=\"M32 15 44 22 32 29 20 22Z\"/>";
    }
    if kind == "kfs" {
        return "<rect x=\"9\" y=\"42\" width=\"46\" height=\"12\" rx=\"5\" fill=\"#1E40AF\"/><rect x=\"9\" y=\"27\" width=\"46\" height=\"12\" rx=\"5\" fill=\"#2563EB\"/><rect x=\"9\" y=\"12\" width=\"46\" height=\"12\" rx=\"5\" fill=\"#60A5FA\"/><circle cx=\"46\" cy=\"18\" r=\"2.4\" fill=\"#EFF6FF\"/><circle cx=\"46\" cy=\"33\" r=\"2.4\" fill=\"#DBEAFE\"/><circle cx=\"46\" cy=\"48\" r=\"2.4\" fill=\"#BFDBFE\"/>";
    }
    if kind == "kmq" {
        return "<rect x=\"7\" y=\"13\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#6D28D9\"/><rect x=\"7\" y=\"9\" width=\"50\" height=\"42\" rx=\"10\" fill=\"#7C3AED\"/><path fill=\"#A78BFA\" d=\"M17 9h30a10 10 0 0 1 10 10v4H7v-4A10 10 0 0 1 17 9Z\" opacity=\"0.4\"/><path d=\"m16 23 8 8-8 8m12-16 8 8-8 8m12-16 8 8-8 8\" stroke=\"#F5F3FF\" stroke-width=\"3.6\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/>";
    }
    if kind == "aios" {
        return "<path fill=\"#C4B5FD\" d=\"M32 6 52.8 18 43 23.6 32 17.2 21 23.6 11.2 18Z\"/><path fill=\"#8B5CF6\" d=\"M54.5 21.2V45.2L33.8 57.2V45.8L44.7 39.5V26.8Z\"/><path fill=\"#5B21B6\" d=\"M9.5 21.2 19.3 26.8V39.5L30.2 45.8V57.2L9.5 45.2Z\"/><path fill=\"#EDE9FE\" d=\"m32 23.2 7.6 4.4v8.8L32 40.8l-7.6-4.4v-8.8Z\"/><circle cx=\"32\" cy=\"32\" r=\"3.6\" fill=\"#4C1D95\"/>";
    }
    if kind == "acp" || kind == "dsh-acp" {
        return "<path fill=\"#5EEAD4\" d=\"M10 24C15.5 13.5 26.5 9 39 12.2l4.6-4.7L53 21l-15.5 3.2 4.6-4.6c-8.2-1.8-15.6 1.2-20.1 8.6Z\"/><path fill=\"#0D9488\" d=\"M54 40c-5.5 10.5-16.5 15-29 11.8L20.4 56.5 11 43l15.5-3.2-4.6 4.6c8.2 1.8 15.6-1.2 20.1-8.6Z\"/><path fill=\"#14B8A6\" d=\"m32 24.8 7.2 7.2-7.2 7.2-7.2-7.2Z\"/><path fill=\"#CCFBF1\" d=\"m32 28.2 3.8 3.8-3.8 3.8-3.8-3.8Z\"/>";
    }
    if kind == "kcl" {
        return "<path fill=\"#94A3B8\" d=\"M25 9 8 32h11.4L31.8 14.4Z\"/><path fill=\"#475569\" d=\"M8 32l17 23 6.8-5.4L19.4 32Z\"/><path fill=\"#CBD5E1\" d=\"m39 9 17 23H44.6L32.2 14.4Z\"/><path fill=\"#64748B\" d=\"M56 32 39 55l-6.8-5.4L44.6 32Z\"/><path fill=\"#2DD4BF\" d=\"m32 23.5 6.8 8.5-6.8 8.5-6.8-8.5Z\"/><path fill=\"#0F766E\" d=\"m32 23.5 6.8 8.5-6.8 8.5Z\" opacity=\"0.42\"/>";
    }
    if kind == "docs" {
        return "<rect x=\"17\" y=\"8\" width=\"34\" height=\"42\" rx=\"7\" fill=\"#93C5FD\"/><rect x=\"11\" y=\"14\" width=\"35\" height=\"42\" rx=\"7\" fill=\"#2563EB\"/><rect x=\"18\" y=\"24\" width=\"19\" height=\"3.6\" rx=\"1.8\" fill=\"#EFF6FF\"/><rect x=\"18\" y=\"31.5\" width=\"14\" height=\"3.6\" rx=\"1.8\" fill=\"#BFDBFE\"/><rect x=\"18\" y=\"39\" width=\"16.5\" height=\"3.6\" rx=\"1.8\" fill=\"#93C5FD\"/>";
    }
    "<rect x=\"8\" y=\"10\" width=\"48\" height=\"44\" rx=\"11\" fill=\"#1E293B\"/><path fill=\"#334155\" d=\"M19 10h26a11 11 0 0 1 11 11v4H8v-4A11 11 0 0 1 19 10Z\"/><path d=\"m20 26 8.5 7-8.5 7\" stroke=\"#34D399\" stroke-width=\"4.6\" stroke-linecap=\"round\" stroke-linejoin=\"round\" fill=\"none\"/><rect x=\"33\" y=\"37\" width=\"11\" height=\"4.4\" rx=\"2.2\" fill=\"#FBBF24\"/>"
}

fn brand_emblem(kind: const u8[:], size: i64) -> u8[>..] {
    str(
        "<svg class=\"kense-emblem-svg\" width=\"", size, "\" height=\"", size,
        "\" viewBox=\"0 0 64 64\" fill=\"none\" aria-hidden=\"true\">",
        detail_paths(kind), "</svg>"
    )
}

fn brand_mega_logo(kind: const u8[:]) -> u8[>..] {
    str(
        "<span class=\"kense-mega-logo\" data-mega-logo aria-hidden=\"true\"><svg class=\"logo-silhouette\" viewBox=\"0 0 64 64\" fill=\"none\">",
        silhouette_paths(kind),
        "</svg><svg class=\"logo-detail\" viewBox=\"0 0 64 64\" fill=\"none\">",
        detail_paths(kind),
        "</svg></span>"
    )
}
