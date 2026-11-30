//! Gallery library shared with `kui-web`.

#[cfg(not(feature = "showcase-only"))]
mod base_buttons;
#[cfg(not(feature = "showcase-only"))]
pub mod gallery;

#[cfg(not(feature = "showcase-only"))]
pub use gallery::ButtonGallery;

#[cfg(not(feature = "showcase-only"))]
mod extra_story;
mod kense_showcase;
#[cfg(not(feature = "showcase-only"))]
pub use extra_story::{
    ControlCenterPreviewHost, HoloPreviewHost, HoloPreviewPreferences, OrbitPhotoHost,
};
mod host;
/// Focus and size integration for an embedded GPUI story.
pub struct StoryBridge {
    pub visible: fn() -> bool,
    pub min_height: fn() -> f32,
    pub frame: fn(f32, kui::foundation::ThemeMode),
    pub leave: fn(bool),
    pub theme_target: fn(gpui::Bounds<gpui::Pixels>, gpui::Pixels),
}
impl gpui::Global for StoryBridge {}
pub use host::StoryHost;

#[cfg(not(feature = "showcase-only"))]
mod family_story;
#[cfg(not(feature = "showcase-only"))]
pub use family_story::{FAMILY_IDS, FamilyStory, ThemeBridge};

#[cfg(not(feature = "showcase-only"))]
pub use family_story::collections::{AccountHost, IDS as COLLECTION_IDS};

#[cfg(not(feature = "showcase-only"))]
pub use family_story::fields::IDS as FIELD_IDS;
#[cfg(not(feature = "showcase-only"))]
pub use family_story::workspace::IDS as WORKSPACE_IDS;

/// The web host has loaded its optional user-input font.
pub struct InputFontLoaded;
impl gpui::Global for InputFontLoaded {}
#[cfg(not(feature = "showcase-only"))]
pub use family_story::LIBRARY_IDS;

pub(crate) fn ensure_story_fonts(cx: &mut gpui::App) {
    struct StoryFonts;
    impl gpui::Global for StoryFonts {}
    if !cx.has_global::<StoryFonts>() {
        let _ = cx.text_system().add_fonts(vec![
            std::borrow::Cow::Borrowed(include_bytes!("../assets/LatinRegular.ttf")),
            std::borrow::Cow::Borrowed(include_bytes!("../assets/LatinMedium.ttf")),
            std::borrow::Cow::Borrowed(include_bytes!("../assets/LatinSemiBold.ttf")),
            std::borrow::Cow::Borrowed(include_bytes!("../assets/LatinBold.ttf")),
            std::borrow::Cow::Borrowed(include_bytes!("../assets/FiraCode-Regular.ttf")),
        ]);
        cx.set_global(StoryFonts);
    }
}
