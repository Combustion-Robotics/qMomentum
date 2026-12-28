// Rings the phone and shows how strong its Bluetooth signal is.
//
// The two sides talk through two files on the SD card, because an app opened
// on the Flipper has no way to send the phone a message of its own:
//
//   request  written here: "ring" or "quiet". Gone when the search is over,
//            whichever side ended it.
//   rssi     written by the phone about once a second: "<dBm> <counter>".
//
// The phone looks for a request only for a while after it connects or after
// the last search. When it does not answer, Bluetooth is restarted here, and
// the phone looks again as it reconnects. The other half is
// lib/services/phone_finder/service.dart.
#include "phone_finder_icons.h"

#include <bt/bt_service/bt.h>
#include <furi.h>
#include <gui/elements.h>
#include <gui/gui.h>
#include <input/input.h>
#include <stdio.h>
#include <storage/storage.h>
#include <string.h>

#define TAG "PhoneFinder"

#define REQUEST_PATH APP_DATA_PATH("request")
#define RSSI_PATH    APP_DATA_PATH("rssi")

#define SAMPLES 4

// Longer than the phone takes to answer when it is still looking.
#define RESTART_AFTER_MS 3000
#define NO_ANSWER_MS     25000
#define SIGNAL_LOST_MS   5000

typedef enum {
    ScreenStart,
    ScreenCalling,
    ScreenSearching,
    ScreenStopped,
} Screen;

typedef struct {
    Screen screen;
    bool quiet;
    bool late; // No answer, or no signal, for longer than it should take.
    float signal; // dBm, averaged
    float trend; // dBm, averaged over longer
} View;

typedef struct {
    FuriMutex* mutex;
    View view; // What is drawn. Shared with the GUI thread, behind the mutex.

    Storage* storage;
    uint32_t since; // The start of the call, then the last reading.
    bool restarted;
    float samples[SAMPLES];
    int count;
    int last_counter;
} App;

static void draw_searching(Canvas* canvas, const View* view) {
    char text[16];
    snprintf(text, sizeof(text), "%d", (int)view->signal);
    canvas_set_font(canvas, FontBigNumbers);
    canvas_draw_str(canvas, 2, 18, text);
    uint16_t width = canvas_string_width(canvas, text);
    canvas_set_font(canvas, FontSecondary);
    canvas_draw_str(canvas, 5 + width, 18, "dBm");

    const char* hint = "Walk around";
    if(view->late) {
        hint = "Signal lost";
    } else if(view->signal > view->trend + 2) {
        hint = "Warmer";
    } else if(view->signal < view->trend - 2) {
        hint = "Colder";
    }
    canvas_set_font(canvas, FontPrimary);
    canvas_draw_str_aligned(canvas, 126, 18, AlignRight, AlignBottom, hint);

    // -100 dBm is about the edge of range, -40 is next to the phone.
    float level = (view->signal + 100) / 60;
    elements_progress_bar(canvas, 2, 28, 124, CLAMP(level, 1.0f, 0.0f));

    elements_button_center(canvas, view->quiet ? "Ring" : "Mute");
}

static void draw(Canvas* canvas, void* context) {
    App* app = context;
    furi_mutex_acquire(app->mutex, FuriWaitForever);
    View view = app->view;
    furi_mutex_release(app->mutex);

    if(view.screen == ScreenSearching) {
        draw_searching(canvas, &view);
        return;
    }

    bool stopped = view.screen == ScreenStopped;
    canvas_draw_icon(canvas, 2, 4, stopped ? &I_stopped_44x44 : &I_ringing_44x44);
    canvas_set_font(canvas, FontPrimary);
    if(view.screen == ScreenStart) {
        canvas_draw_str(canvas, 50, 18, "Phone Finder");
        canvas_set_font(canvas, FontSecondary);
        elements_multiline_text(canvas, 50, 30, "Make your\nphone ring");
        elements_button_center(canvas, "Ring");
    } else if(stopped) {
        canvas_draw_str(canvas, 50, 18, "Found it?");
        canvas_set_font(canvas, FontSecondary);
        elements_multiline_text(canvas, 50, 30, "Your phone\nstopped ringing");
        elements_button_center(canvas, "OK");
    } else {
        canvas_draw_str(canvas, 50, 18, "Calling...");
        canvas_set_font(canvas, FontSecondary);
        elements_multiline_text(
            canvas,
            50,
            30,
            view.late ? "No answer yet.\nIs it on, near,\nand set up?" : "Waiting for\nyour phone");
    }
}

static void input(InputEvent* event, void* context) {
    furi_message_queue_put(context, event, 0);
}

static void write_request(App* app) {
    const char* text = app->view.quiet ? "quiet" : "ring";
    File* file = storage_file_alloc(app->storage);
    if(!storage_file_open(file, REQUEST_PATH, FSAM_WRITE, FSOM_CREATE_ALWAYS) ||
       storage_file_write(file, text, strlen(text)) != strlen(text)) {
        FURI_LOG_E(TAG, "Could not write the request");
    }
    storage_file_close(file);
    storage_file_free(file);
}

// False while the phone has written nothing, or is writing it right now.
static bool read_rssi(App* app, int* rssi, int* counter) {
    char text[24] = {0};
    File* file = storage_file_alloc(app->storage);
    if(storage_file_open(file, RSSI_PATH, FSAM_READ, FSOM_OPEN_EXISTING)) {
        storage_file_read(file, text, sizeof(text) - 1);
    }
    storage_file_close(file);
    storage_file_free(file);
    return sscanf(text, "%d %d", rssi, counter) == 2;
}

static void show(App* app, View view) {
    furi_mutex_acquire(app->mutex, FuriWaitForever);
    app->view = view;
    furi_mutex_release(app->mutex);
}

static void call(App* app) {
    app->since = furi_get_tick();
    app->restarted = false;
    app->count = 0;
    app->last_counter = -1;
    show(app, (View){.screen = ScreenCalling});
    storage_simply_remove(app->storage, RSSI_PATH);
    write_request(app);
}

static void hang_up(App* app, Screen next) {
    // Gone is what tells the phone to stop.
    storage_simply_remove(app->storage, REQUEST_PATH);
    storage_simply_remove(app->storage, RSSI_PATH);
    show(app, (View){.screen = next});
}

static void restart_bluetooth(void) {
    Bt* bt = furi_record_open(RECORD_BT);
    if(!bt_profile_restore_default(bt)) FURI_LOG_E(TAG, "Bluetooth did not restart");
    furi_record_close(RECORD_BT);
}

static void on_reading(App* app, int rssi) {
    app->samples[app->count++ % SAMPLES] = rssi;
    int used = MIN(app->count, SAMPLES);
    float sum = 0;
    for(int i = 0; i < used; i++) {
        sum += app->samples[i];
    }
    View view = app->view;
    view.signal = sum / used;
    view.trend = app->count == 1 ? view.signal : view.trend * 0.8f + view.signal * 0.2f;
    view.screen = ScreenSearching;
    view.late = false;
    show(app, view);
}

// Four times a second while a search is on.
static void tick(App* app) {
    if(app->view.screen != ScreenCalling && app->view.screen != ScreenSearching) return;

    int rssi, counter;
    if(read_rssi(app, &rssi, &counter) && counter != app->last_counter) {
        app->last_counter = counter;
        app->since = furi_get_tick();
        on_reading(app, rssi);
        return;
    }

    bool calling = app->view.screen == ScreenCalling;
    if(!calling && !storage_file_exists(app->storage, REQUEST_PATH)) {
        hang_up(app, ScreenStopped);
        return;
    }

    uint32_t waited = furi_get_tick() - app->since;
    if(calling && !app->restarted && waited > furi_ms_to_ticks(RESTART_AFTER_MS)) {
        app->restarted = true;
        restart_bluetooth();
    }
    View view = app->view;
    view.late = waited > furi_ms_to_ticks(calling ? NO_ANSWER_MS : SIGNAL_LOST_MS);
    show(app, view);
}

// False when it is time to close.
static bool on_key(App* app, InputKey key) {
    Screen screen = app->view.screen;
    if(key == InputKeyBack) {
        if(screen == ScreenStart || screen == ScreenStopped) return false;
        hang_up(app, ScreenStart);
    } else if(key == InputKeyOk) {
        if(screen == ScreenStart) {
            call(app);
        } else if(screen == ScreenStopped) {
            show(app, (View){.screen = ScreenStart});
        } else if(screen == ScreenSearching) {
            View view = app->view;
            view.quiet = !view.quiet;
            show(app, view);
            write_request(app);
        }
    }
    return true;
}

int32_t phone_finder_app(void* p) {
    UNUSED(p);
    App* app = malloc(sizeof(App));
    app->mutex = furi_mutex_alloc(FuriMutexTypeNormal);
    app->storage = furi_record_open(RECORD_STORAGE);
    FuriMessageQueue* queue = furi_message_queue_alloc(8, sizeof(InputEvent));
    ViewPort* view_port = view_port_alloc();
    view_port_draw_callback_set(view_port, draw, app);
    view_port_input_callback_set(view_port, input, queue);
    Gui* gui = furi_record_open(RECORD_GUI);
    gui_add_view_port(gui, view_port, GuiLayerFullscreen);

    InputEvent event;
    bool open = true;
    while(open) {
        if(furi_message_queue_get(queue, &event, furi_ms_to_ticks(250)) != FuriStatusOk) {
            tick(app);
        } else if(event.type == InputTypeShort) {
            open = on_key(app, event.key);
        }
        view_port_update(view_port);
    }

    gui_remove_view_port(gui, view_port);
    furi_record_close(RECORD_GUI);
    view_port_free(view_port);
    furi_message_queue_free(queue);
    furi_record_close(RECORD_STORAGE);
    furi_mutex_free(app->mutex);
    free(app);
    return 0;
}
