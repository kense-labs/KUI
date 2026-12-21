#include <SDL3/SDL.h>
#include <stdint.h>
#include <string.h>

typedef struct { const uint8_t *data; int64_t len; } Bytes;
typedef struct Surface {
    SDL_Window *window;
    SDL_GPUTexture *texture;
    SDL_GPUTransferBuffer *upload;
    int width, height;
    struct Surface *next;
} Surface;
static Surface *surfaces;
// Set before spawning workers. The wake event never owns a window pointer.
static uint32_t wake_type;
bool kg_window_wake(void) {
    SDL_Event event = {0};
    event.type = wake_type;
    return event.type && SDL_PushEvent(&event);
}
static SDL_GPUDevice *device;
static Surface *lookup(uint32_t id) {
    for (Surface *s = surfaces; s; s = s->next)
        if (SDL_GetWindowID(s->window) == id) return s;
    return NULL;
}
static void release_device(void) {
    if (device && !surfaces) {
        SDL_DestroyGPUDevice(device);
        device = NULL;
    }
}
uint32_t kg_window_open(Bytes title, int32_t width, int32_t height, bool hidden) {
    if (width <= 0 || height <= 0 || width > 16384 || height > 16384 ||
        title.len < 0 || title.len > 4096) return 0;
    if (!wake_type) wake_type = SDL_RegisterEvents(1);
    if (!wake_type) return 0;
    char name[4097];
    if (title.len) memcpy(name, title.data, title.len);
    name[title.len] = 0;
    if (!device) device = SDL_CreateGPUDevice(SDL_GPU_SHADERFORMAT_MSL |
        SDL_GPU_SHADERFORMAT_DXIL | SDL_GPU_SHADERFORMAT_SPIRV, false, NULL);
    if (!device) return 0;
    Surface *s = SDL_calloc(1, sizeof *s);
    if (!s) { release_device(); return 0; }
    s->window = SDL_CreateWindow(name,width,height,hidden ? SDL_WINDOW_HIDDEN : 0);
    s->width = width;
    s->height = height;
    SDL_GPUTextureCreateInfo ti = {
        .format = SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM, .usage = SDL_GPU_TEXTUREUSAGE_SAMPLER,
        .width = width, .height = height, .layer_count_or_depth = 1, .num_levels = 1
    };
    SDL_GPUTransferBufferCreateInfo bi = {
        .usage = SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD, .size = width*height*4
    };
    s->texture = SDL_CreateGPUTexture(device,&ti);
    s->upload = SDL_CreateGPUTransferBuffer(device,&bi);
    if (!s->window || !s->texture || !s->upload || !SDL_ClaimWindowForGPUDevice(device,s->window)) {
        if (s->window) SDL_DestroyWindow(s->window);
        if (s->texture) SDL_ReleaseGPUTexture(device,s->texture);
        if (s->upload) SDL_ReleaseGPUTransferBuffer(device,s->upload);
        SDL_free(s);
        release_device();
        return 0;
    }
    s->next = surfaces;
    surfaces = s;
    return SDL_GetWindowID(s->window);
}
void kg_window_close(uint32_t id) {
    Surface **link = &surfaces;
    while (*link && SDL_GetWindowID((*link)->window) != id) link = &(*link)->next;
    Surface *s = *link;
    if (!s) return;
    *link = s->next;
    SDL_ReleaseWindowFromGPUDevice(device,s->window);
    SDL_ReleaseGPUTexture(device,s->texture);
    SDL_ReleaseGPUTransferBuffer(device,s->upload);
    SDL_DestroyWindow(s->window);
    SDL_free(s);
    release_device();
}
bool kg_window_present(uint32_t id, Bytes rgba, int32_t width, int32_t height) {
    Surface *s = lookup(id);
    if (!s || s->width != width || s->height != height || rgba.len != (int64_t)width*height*4)
        return false;
    void *map = SDL_MapGPUTransferBuffer(device,s->upload,true);
    if (!map) return false;
    memcpy(map,rgba.data,rgba.len);
    SDL_UnmapGPUTransferBuffer(device,s->upload);
    SDL_GPUCommandBuffer *cb = SDL_AcquireGPUCommandBuffer(device);
    if (!cb) return false;
    SDL_GPUCopyPass *copy = SDL_BeginGPUCopyPass(cb);
    if (!copy) { SDL_CancelGPUCommandBuffer(cb); return false; }
    SDL_GPUTextureTransferInfo src = {.transfer_buffer=s->upload};
    SDL_GPUTextureRegion dst = {.texture=s->texture,.w=width,.h=height,.d=1};
    SDL_UploadToGPUTexture(copy,&src,&dst,true);
    SDL_EndGPUCopyPass(copy);
    SDL_GPUTexture *swap = NULL;
    Uint32 w,h;
    if (!SDL_WaitAndAcquireGPUSwapchainTexture(cb,s->window,&swap,&w,&h)) {
        SDL_CancelGPUCommandBuffer(cb);
        return false;
    }

    if (swap) {
        SDL_GPUBlitInfo info = {
            .source={.texture=s->texture,.w=width,.h=height},
            .destination={.texture=swap,.w=w,.h=h}, .filter=SDL_GPU_FILTER_LINEAR
        };
        SDL_BlitGPUTexture(cb,&info);
    }
    return SDL_SubmitGPUCommandBuffer(cb);
}

// gfx owns one headless render target. The multiwindow host owns the SDL
// event pump after initialization so a window close never quits its peers.
#include "klang.h"
enum EventKind { KG_NONE, KG_QUIT, KG_CLOSE, KG_FOCUSED, KG_BLUR, KG_EXPOSE, KG_MOVE, KG_DOWN, KG_UP, KG_WHEEL, KG_KEY_DOWN, KG_KEY_UP, KG_TEXT, KG_COMPOSITION,
    KG_DROP_BEGIN, KG_DROP_POSITION, KG_DROP_TEXT, KG_DROP_FILE, KG_DROP_COMPLETE,
    KG_TOUCH_BEGIN, KG_TOUCH_MOVE, KG_TOUCH_END, KG_TOUCH_CANCEL, KG_WAKE, KG_MINIMIZE, KG_RESTORE, KG_OCCLUDE };
typedef struct {
    uint32_t id;
    int32_t kind;
    float x,y;
    int32_t key,mods;
    uint64_t device, finger;
} Event;

bool kg_window_poll(Event *out, k_rref text, int32_t wait_ms) {
    SDL_Event e;
    while (SDL_WaitEventTimeout(&e,wait_ms)) {
        wait_ms = 0;
        *out = (Event){0};
        if (e.type == wake_type) { out->kind = KG_WAKE; return true; }
        SDL_WindowID id = 0;
        switch (e.type) {
        case SDL_EVENT_QUIT: out->kind=KG_QUIT; return true;
        case SDL_EVENT_WINDOW_CLOSE_REQUESTED: id=e.window.windowID; out->kind=KG_CLOSE; break;
        case SDL_EVENT_WINDOW_FOCUS_GAINED: id=e.window.windowID; out->kind=KG_FOCUSED; break;
        case SDL_EVENT_WINDOW_FOCUS_LOST: id=e.window.windowID; out->kind=KG_BLUR; break;
        case SDL_EVENT_WINDOW_MINIMIZED: id=e.window.windowID; out->kind=KG_MINIMIZE; break;
        case SDL_EVENT_WINDOW_RESTORED: id=e.window.windowID; out->kind=KG_RESTORE; break;
        case SDL_EVENT_WINDOW_OCCLUDED: id=e.window.windowID; out->kind=KG_OCCLUDE; break;
        case SDL_EVENT_WINDOW_EXPOSED: id=e.window.windowID; out->kind=KG_EXPOSE; break;
        case SDL_EVENT_FINGER_DOWN:
        case SDL_EVENT_FINGER_MOTION:
        case SDL_EVENT_FINGER_UP:
        case SDL_EVENT_FINGER_CANCELED: {
            if (e.tfinger.touchID == SDL_MOUSE_TOUCHID) continue;
            id = e.tfinger.windowID;
            Surface *s = lookup(id);
            if (!s) continue;
            out->device = e.tfinger.touchID;
            out->finger = e.tfinger.fingerID;
            out->x = e.tfinger.x * s->width;
            out->y = e.tfinger.y * s->height;
            out->kind = e.type == SDL_EVENT_FINGER_DOWN ? KG_TOUCH_BEGIN :
                        e.type == SDL_EVENT_FINGER_MOTION ? KG_TOUCH_MOVE :
                        e.type == SDL_EVENT_FINGER_UP ? KG_TOUCH_END : KG_TOUCH_CANCEL;
            break;
        }
        case SDL_EVENT_MOUSE_MOTION:
            if (e.motion.which == SDL_TOUCH_MOUSEID) continue;
            id=e.motion.windowID; out->kind=KG_MOVE; out->x=e.motion.x; out->y=e.motion.y; break;
        case SDL_EVENT_MOUSE_BUTTON_DOWN:
        case SDL_EVENT_MOUSE_BUTTON_UP:
            if (e.button.which == SDL_TOUCH_MOUSEID || e.button.button!=SDL_BUTTON_LEFT) continue;
            id=e.button.windowID; out->kind=e.type==SDL_EVENT_MOUSE_BUTTON_DOWN?KG_DOWN:KG_UP;
            out->x=e.button.x; out->y=e.button.y; break;
        case SDL_EVENT_MOUSE_WHEEL:
            id=e.wheel.windowID; out->kind=KG_WHEEL; out->x=e.wheel.x; out->y=e.wheel.y;
            if (e.wheel.direction==SDL_MOUSEWHEEL_FLIPPED) {out->x=-out->x;out->y=-out->y;}
            break;
        case SDL_EVENT_KEY_DOWN:
        case SDL_EVENT_KEY_UP:
            if (e.key.repeat) continue;
            id=e.key.windowID; out->kind=e.type==SDL_EVENT_KEY_DOWN?KG_KEY_DOWN:KG_KEY_UP;
            out->key=e.key.scancode; out->mods=(e.key.mod & SDL_KMOD_SHIFT ? 1 : 0) |
                (e.key.mod & SDL_KMOD_CTRL ? 2 : 0) |
                (e.key.mod & SDL_KMOD_ALT ? 4 : 0) |
                (e.key.mod & SDL_KMOD_GUI ? 8 : 0); break;
        case SDL_EVENT_DROP_BEGIN:
        case SDL_EVENT_DROP_POSITION:
        case SDL_EVENT_DROP_TEXT:
        case SDL_EVENT_DROP_FILE:
        case SDL_EVENT_DROP_COMPLETE:
            id = e.drop.windowID;
            out->x = e.drop.x;
            out->y = e.drop.y;
            out->kind = e.type == SDL_EVENT_DROP_BEGIN ? KG_DROP_BEGIN :
                        e.type == SDL_EVENT_DROP_POSITION ? KG_DROP_POSITION :
                        e.type == SDL_EVENT_DROP_TEXT ? KG_DROP_TEXT :
                        e.type == SDL_EVENT_DROP_FILE ? KG_DROP_FILE : KG_DROP_COMPLETE;
            break;
        case SDL_EVENT_TEXT_INPUT:
            id=e.text.windowID; out->kind=KG_TEXT; break;
        case SDL_EVENT_TEXT_EDITING:
            id=e.edit.windowID; out->kind=KG_COMPOSITION;
            out->key=e.edit.start; out->mods=e.edit.length; break;
        default: continue;
        }
        if (!lookup(id)) continue;
        out->id=id;
        const char *value = out->kind==KG_TEXT ? e.text.text : out->kind==KG_COMPOSITION ? e.edit.text : NULL;
        // The SDL event payload is temporary. Copy it before polling again.
        if (out->kind == KG_DROP_TEXT || out->kind == KG_DROP_FILE) value = e.drop.data;
        if (value) k_bld_append(text, value, strlen(value));
        return true;
    }
    return false;
}

bool kg_window_input(uint32_t id, bool enable) {
    Surface *s=lookup(id);
    return s && (enable ? SDL_StartTextInput(s->window) : SDL_StopTextInput(s->window));
}

bool kg_input_area(uint32_t id,int32_t x,int32_t y,int32_t w,int32_t h,int32_t caret) {
    Surface *s=lookup(id);
    SDL_Rect area={x,y,w,h};
    return s && SDL_SetTextInputArea(s->window,&area,caret);
}

// During OS mouse capture SDL may report source-relative coordinates even
// after the pointer leaves the client area. Only consider our own surfaces.
uint32_t kg_window_under(uint32_t id, float *x, float *y) {
    Surface *source = lookup(id);
    if (!source) return 0;
    if (*x >= 0 && *x < source->width && *y >= 0 && *y < source->height) return id;
    int sx, sy;
    if (!SDL_GetWindowPosition(source->window, &sx, &sy)) return 0;
    for (Surface *s = surfaces; s; s = s->next) {
        if (s == source || (SDL_GetWindowFlags(s->window) & (SDL_WINDOW_HIDDEN | SDL_WINDOW_MINIMIZED))) continue;
        int dx, dy;
        if (!SDL_GetWindowPosition(s->window, &dx, &dy)) continue;
        float local_x = *x + sx - dx, local_y = *y + sy - dy;
        if (local_x >= 0 && local_x < s->width && local_y >= 0 && local_y < s->height) {
            *x = local_x;
            *y = local_y;
            return SDL_GetWindowID(s->window);
        }
    }
    return 0;
}
