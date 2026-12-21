#include <SDL3/SDL.h>
#include <stdint.h>
bool kg_window_button(uint32_t id, float x, float y, bool down) {
    SDL_Event e = {0};
    e.type=down ? SDL_EVENT_MOUSE_BUTTON_DOWN : SDL_EVENT_MOUSE_BUTTON_UP;
    e.button.windowID=id;
    e.button.button=SDL_BUTTON_LEFT;
    e.button.down=down;
    e.button.x=x;
    e.button.y=y;
    return SDL_PushEvent(&e);
}
// SDL retains the text pointer until dispatch. Use static UTF-8 literals.
bool kg_test_ime(uint32_t id, bool commit) {
    SDL_Event e = {0};
    if (commit) {
        e.type=SDL_EVENT_TEXT_INPUT;
        e.text.windowID=id;
        e.text.text="中文";
    } else {
        e.type=SDL_EVENT_TEXT_EDITING;
        e.edit.windowID=id;
        e.edit.text="zhong";
        e.edit.start=5;
    }
    return SDL_PushEvent(&e);
}

bool kg_test_drop(uint32_t id, bool files, float x, float y) {
    SDL_Event e = {0};
    e.drop.windowID = id;
    e.drop.x = x;
    e.drop.y = y;
    e.type = SDL_EVENT_DROP_BEGIN;
    if (!SDL_PushEvent(&e)) return false;
    e.type = SDL_EVENT_DROP_POSITION;
    if (!SDL_PushEvent(&e)) return false;
    e.type = files ? SDL_EVENT_DROP_FILE : SDL_EVENT_DROP_TEXT;
    e.drop.data = files ? "/tmp/K UI.png" : "KUI";
    if (!SDL_PushEvent(&e)) return false;
    if (files) {
        e.drop.data = "/tmp/b.png";
        if (!SDL_PushEvent(&e)) return false;
    }
    e.type = SDL_EVENT_DROP_COMPLETE;
    e.drop.data = NULL;
    return SDL_PushEvent(&e);
}

bool kg_test_touch(uint32_t id) {
    SDL_Event e = {0};
    e.tfinger.windowID = id;
    e.tfinger.touchID = UINT64_C(0x8000000000000001);
    e.tfinger.fingerID = 1;
    e.tfinger.x = 0.25f;
    e.tfinger.y = 0.5f;
    e.type = SDL_EVENT_FINGER_DOWN;
    if (!SDL_PushEvent(&e)) return false;
    e.tfinger.fingerID = UINT64_C(0x100000001);
    e.tfinger.x = 0.5f;
    if (!SDL_PushEvent(&e)) return false;
    e.type = SDL_EVENT_FINGER_MOTION;
    e.tfinger.x = 0.75f;
    if (!SDL_PushEvent(&e)) return false;
    e.type = SDL_EVENT_FINGER_CANCELED;
    if (!SDL_PushEvent(&e)) return false;
    e.tfinger.fingerID = 1;
    e.tfinger.x = 0.25f;
    e.type = SDL_EVENT_FINGER_UP;
    if (!SDL_PushEvent(&e)) return false;
    e.type = SDL_EVENT_FINGER_DOWN;
    if (!SDL_PushEvent(&e)) return false;
    e.type = SDL_EVENT_FINGER_UP;
    if (!SDL_PushEvent(&e)) return false;
    SDL_Event mouse = {0};
    mouse.button.windowID = id;
    mouse.button.which = SDL_TOUCH_MOUSEID;
    mouse.button.button = SDL_BUTTON_LEFT;
    mouse.button.x = 65;
    mouse.button.y = 54;
    mouse.type = SDL_EVENT_MOUSE_BUTTON_DOWN;
    mouse.button.down = true;
    if (!SDL_PushEvent(&mouse)) return false;
    mouse.type = SDL_EVENT_MOUSE_BUTTON_UP;
    mouse.button.down = false;
    return SDL_PushEvent(&mouse);
}

bool kg_test_move(uint32_t id, float x, float y) {
    SDL_Event e = {0};
    e.type = SDL_EVENT_MOUSE_MOTION;
    e.motion.windowID = id;
    e.motion.x = x;
    e.motion.y = y;
    return SDL_PushEvent(&e);
}

bool kg_test_key(uint32_t id, int32_t key) {
    SDL_Event event = {0};
    event.type = SDL_EVENT_KEY_DOWN;
    event.key.windowID = id;
    event.key.scancode = (SDL_Scancode)key;
    event.key.down = true;
    return SDL_PushEvent(&event);
}

bool kg_test_visibility(uint32_t id, int32_t phase) {
    SDL_Event e = {0};
    switch (phase) {
    case 0: e.type = SDL_EVENT_WINDOW_MINIMIZED; break;
    case 1: e.type = SDL_EVENT_WINDOW_OCCLUDED; break;
    case 2: e.type = SDL_EVENT_WINDOW_RESTORED; break;
    case 3: e.type = SDL_EVENT_WINDOW_EXPOSED; break;
    default: return false;
    }
    e.window.windowID = id;
    return SDL_PushEvent(&e);
}
