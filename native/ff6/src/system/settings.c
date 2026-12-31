/* settings.c: the settings of the program itself, their file, full screen and the filter (settings.h). */
#include <string.h>

#include "input/controls.h"
#include "nshvc/nshvc.h"
#include "system/settings.h"

/* FILE_VERSION goes up when SavedSettings changes. */
enum { FILE_VERSION = 1 };
typedef struct SavedSettings {
    u32 version, size;                  /* FILE_VERSION, and that of this record */
    u8 full_screen;
    u8 japanese;                        /* 0 in the files from before both languages were in one game */
    Bindings bindings[PLAYERS];
    u8 filter;                          /* Filter; 0 in the files from before there was a filter */
} SavedSettings;
_Static_assert(sizeof(SavedSettings) == 84, "the files from before the filter still load");

static const char settings_file[] = "settings.sav";
static bool wants_full_screen = true;   /* until the player chooses a window */
static bool wants_japanese;
static Filter wants_filter;

/* A file that is not whole, or whose controls could not be played with, is left alone, and everything is as usual. */
static void settings_load(void)
{
    SavedSettings file;

    if (nshvc_save_read(settings_file, &file, sizeof file) != (int)sizeof file || file.version != FILE_VERSION
        || file.size != sizeof file || !controls_valid(file.bindings)) {
        return;
    }
    wants_full_screen = file.full_screen != 0;
    wants_japanese = file.japanese != 0;
    wants_filter = file.filter < FILTERS ? (Filter)file.filter : FILTER_OFF;
    memcpy(bindings, file.bindings, sizeof bindings);
}

void settings_save(void)
{
    SavedSettings file;

    memset(&file, 0, sizeof file);
    file.version = FILE_VERSION;
    file.size = sizeof file;
    file.full_screen = wants_full_screen;
    file.japanese = wants_japanese;
    file.filter = (u8)wants_filter;
    memcpy(file.bindings, bindings, sizeof file.bindings);
    nshvc_save_write(settings_file, &file, sizeof file);
}

static void show_filter(void)
{
    nshvc_picture_shader_set(wants_filter == FILTER_OFF ? NSHVC_SHADER_NONE : NSHVC_SHADER_CATHODE);
    nshvc_cathode_beam_scan(wants_filter == FILTER_BEAM_SCAN);
}

void settings_start(void)
{
    controls_start();
    settings_load();
    show_filter();
    if (settings_has_window() && settings_full_screen() != wants_full_screen) {
        nshvc_full_screen(wants_full_screen);
    }
}

void settings_update(void)
{
    if (settings_has_window() && settings_full_screen() != wants_full_screen) {
        wants_full_screen = !wants_full_screen;
        settings_save();
    }
}

bool settings_has_window(void)
{
    return nshvc_display_info().full_screen_switch != 0;
}

bool settings_full_screen(void)
{
    return nshvc_display_info().full_screen != 0;
}

void settings_switch_full_screen(void)
{
    if (settings_has_window()) {
        wants_full_screen = !settings_full_screen();
        nshvc_full_screen(wants_full_screen);
        settings_save();
    }
}

Filter settings_filter(void)
{
    return wants_filter == FILTER_BEAM_SCAN && !nshvc_cathode_beam_offered() ? FILTER_CATHODE : wants_filter;
}

bool settings_switch_filter(void)
{
    static bool refused;                /* Cathode stands since Beam Scan was asked for: Off comes after it */
    Filter now = settings_filter();
    bool wants_beam = now == FILTER_CATHODE && !refused;

    refused = wants_beam && !nshvc_cathode_beam_offered();
    if (now == FILTER_OFF || refused) {
        wants_filter = FILTER_CATHODE;
    } else {
        wants_filter = wants_beam ? FILTER_BEAM_SCAN : FILTER_OFF;
    }
    show_filter();
    settings_save();
    return !refused;
}

bool settings_japanese(void)
{
    return wants_japanese;
}

void settings_switch_language(void)
{
    wants_japanese = !wants_japanese;
    settings_save();
}
