//! Select a story in the desktop gallery or embed one named example on the web.
#[cfg(not(feature = "showcase-only"))]
use crate::{ButtonGallery, FAMILY_IDS, FamilyStory};
#[cfg(not(feature = "showcase-only"))]
use gpui::Entity;
use gpui::{Context, Window, div, prelude::*};
use kui::foundation::Theme;
#[cfg(not(feature = "showcase-only"))]
use kui::primitives::control::action;

#[cfg(not(feature = "showcase-only"))]
const THEME_VARIANTS: [(&str, &str); 3] = [
    ("theme-switch-eclipse", "theme-switch:eclipse"),
    ("theme-switch-split", "theme-switch:split"),
    ("theme-switch-rise", "theme-switch:rise"),
];

pub struct StoryHost {
    #[cfg(not(feature = "showcase-only"))]
    gallery: Entity<ButtonGallery>,
    selected: Option<gpui::AnyView>,
    #[cfg(not(feature = "showcase-only"))]
    embedded: bool,
}
impl StoryHost {
    fn select(id: &str, w: &mut Window, cx: &mut Context<Self>) -> Option<gpui::AnyView> {
        crate::ensure_story_fonts(cx);
        #[cfg(feature = "showcase-only")]
        {
            return crate::kense_showcase::story(id, w, cx);
        }
        #[cfg(not(feature = "showcase-only"))]
        {
            let id = THEME_VARIANTS
                .iter()
                .find(|(name, _)| *name == id)
                .map_or(id, |(_, story)| *story);
            if let Some(view) = crate::kense_showcase::story(id, w, cx) {
                return Some(view);
            }
            if let Some(view) = crate::extra_story::story(id, w, cx) {
                return Some(view);
            }
            if FAMILY_IDS.contains(&id.split(':').next().unwrap_or(id))
                || crate::COLLECTION_IDS.contains(&id)
                || crate::FIELD_IDS.contains(&id)
                || crate::WORKSPACE_IDS.contains(&id)
                || crate::LIBRARY_IDS.contains(&id)
            {
                Some(cx.new(|cx| FamilyStory::new(id, w, cx)).into())
            } else {
                None
            }
        }
    }
    /// Replace the mounted example while keeping the window and font system alive.
    pub fn show_story(&mut self, id: &str, w: &mut Window, cx: &mut Context<Self>) -> bool {
        let Some(view) = Self::select(id, w, cx) else {
            return false;
        };
        self.selected = Some(view);
        w.bounds_changed(cx);
        w.refresh();
        cx.notify();
        true
    }

    pub fn new(id: Option<&str>, w: &mut Window, cx: &mut Context<Self>) -> Self {
        crate::ensure_story_fonts(cx);
        let selected = id.and_then(|id| Self::select(id, w, cx));
        Self {
            #[cfg(not(feature = "showcase-only"))]
            gallery: cx.new(|_| ButtonGallery::new()),
            #[cfg(not(feature = "showcase-only"))]
            embedded: selected.is_some(),
            selected,
        }
    }
}
impl Render for StoryHost {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let c = Theme::global(cx).tokens.colors.clone();
        if let Some(view) = self.selected.clone() {
            let root = div()
                .size_full()
                .flex()
                .flex_col()
                .bg(c.surface)
                .text_color(c.foreground);
            #[cfg(not(feature = "showcase-only"))]
            let root = root.when(!self.embedded, |e| {
                e.child(action("back", "All components", cx, |v, _, cx| {
                    v.selected = None;
                    cx.notify();
                }))
            });
            return root
                .child(div().flex_1().min_h_0().child(view))
                .into_any_element();
        }
        #[cfg(feature = "showcase-only")]
        {
            div()
                .size_full()
                .bg(c.surface)
                .text_color(c.foreground)
                .into_any_element()
        }
        #[cfg(not(feature = "showcase-only"))]
        {
            let mut row = div().flex().flex_wrap().gap_2().p_4();
            for id in FAMILY_IDS
                .into_iter()
                .chain(crate::COLLECTION_IDS)
                .chain(crate::FIELD_IDS)
                .chain(crate::WORKSPACE_IDS)
                .chain(crate::LIBRARY_IDS)
                .chain(crate::extra_story::ids())
                .chain(THEME_VARIANTS.map(|(id, _)| id))
            {
                row = row.child(action(id, id, cx, move |v, w, cx| {
                    v.selected = Self::select(id, w, cx);
                    cx.notify();
                }));
            }
            div()
                .id("gallery")
                .size_full()
                .overflow_y_scroll()
                .bg(c.surface)
                .text_color(c.foreground)
                .child(row)
                .child(self.gallery.clone())
                .into_any_element()
        }
    }
}
