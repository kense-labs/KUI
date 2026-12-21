namespace notify;
// Thread-safe worker endpoint supplied by the SDL host. Start workers after
// opening the first surface and join them before shutting down SDL.
extern fn wake_ui() -> bool = "kg_window_wake";
