/*
 * The steering-wheel roller zooms the Android Auto map on the cockpit
 * (CLUSTERMAP_AA_WHEEL_ZOOM, off by default).
 *
 * Android Auto has no zoom for the map it draws for the cluster: no input on
 * the cluster channel moves it (docs/Development.md, "Zoom"). So the zoom is
 * done here, on the picture: a smaller part of the phone's frame is shown
 * over the whole cockpit window, around a fixed point (the car's arrow sits
 * in the middle of Android Auto's safe area). The phone keeps drawing the
 * whole frame; nothing is sent to it.
 *
 * The roller step reaches the HMI's Java side (java/bapzoom on the BAP
 * cockpits: A3 8V, A4 B9, Q2, Q5...; java/wheelzoom on the A6/A7 C7.5), which
 * adds it to a level in AA_ZOOM_FILE while no CarPlay map is on the cockpit.
 * The player reads that file a few times a second:
 *
 *   level 0          the whole picture (as without this feature)
 *   level n          the picture enlarged by 1 + n * step / 100
 *
 * The level is kept until the next reboot, also across phone connections.
 * The picture loses sharpness as it is enlarged, so it looks best with the
 * 720p or 1080p cluster stream (CLUSTERMAP_720P / CLUSTERMAP_1080P).
 *
 * Settings, read at each phone connection (gal_dualscreen.conf):
 *   GAL_PLAYER_ZOOM_STEP    percent per roller step, 5-50 (default 10)
 *   GAL_PLAYER_ZOOM_MAX     the largest enlargement in percent, 110-300 (default 200)
 *   GAL_PLAYER_ZOOM_CENTRE  the point zoomed into, x,y in thousandths of the
 *                           shown picture from its top left (default 500,500)
 *
 * Plain C, no GL or decoder here, so tests/aa_zoom_test.c runs it on a PC.
 */
#ifndef CLUSTERMAP_AA_ZOOM_H
#define CLUSTERMAP_AA_ZOOM_H

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>

#define AA_ZOOM_FILE "/tmp/clustermap-aa.zoom"
#define AA_ZOOM_ON_FILE "/tmp/clustermap-aa.zoom.on"   /* while a player zooms Android Auto */
#define AA_ZOOM_LEVEL_MAX 40            /* the Java side keeps to the same */

typedef struct {
    int x, y, w, h;
} AaZoomRect;

typedef struct {
    int step;          /* percent per level */
    int max;           /* largest enlargement, percent */
    int cx, cy;        /* the fixed point, thousandths of the shown picture */
} AaZoomConf;

static AaZoomConf g_aaZoom = { 10, 200, 500, 500 };

/* The enlargement in percent for a level: 100 = none. */
static int aa_zoom_percent(const AaZoomConf* c, int level)
{
    if (level <= 0)
        return 100;
    if (level > AA_ZOOM_LEVEL_MAX)
        level = AA_ZOOM_LEVEL_MAX;
    int p = 100 + level * c->step;
    return p > c->max ? c->max : p;
}

/*
 * The part of `base` shown at `percent`: base's size divided by the
 * enlargement (even numbers, as the decoder's crop wants them), placed so
 * that the fixed point stays where it was in the window, and kept inside
 * base. percent <= 100 gives base itself.
 */
static AaZoomRect aa_zoom_rect(AaZoomRect base, int percent, int cx, int cy)
{
    if (percent <= 100 || base.w <= 0 || base.h <= 0)
        return base;
    AaZoomRect r;
    r.w = (int)((long long)base.w * 100 / percent) & ~1;
    r.h = (int)((long long)base.h * 100 / percent) & ~1;
    if (r.w < 16) r.w = 16;
    if (r.h < 16) r.h = 16;
    if (cx < 0) cx = 0;
    if (cx > 1000) cx = 1000;
    if (cy < 0) cy = 0;
    if (cy > 1000) cy = 1000;
    /* The fixed point is at cx/1000 of base and must be at cx/1000 of r too. */
    long long px = (long long)base.x * 1000 + (long long)base.w * cx;   /* thousandths of a unit */
    long long py = (long long)base.y * 1000 + (long long)base.h * cy;
    r.x = (int)((px - (long long)r.w * cx) / 1000) & ~1;
    r.y = (int)((py - (long long)r.h * cy) / 1000) & ~1;
    if (r.x < base.x) r.x = base.x;
    if (r.y < base.y) r.y = base.y;
    if (r.x + r.w > base.x + base.w) r.x = base.x + base.w - r.w;
    if (r.y + r.h > base.y + base.h) r.y = base.y + base.h - r.h;
    return r;
}

/* One setting line; true when the key is one of these. */
static bool aa_zoom_conf_key(const char* key, const char* val)
{
    if (strcmp(key, "GAL_PLAYER_ZOOM_STEP") == 0) {
        int v = atoi(val);
        if (v >= 5 && v <= 50) g_aaZoom.step = v;
        return true;
    }
    if (strcmp(key, "GAL_PLAYER_ZOOM_MAX") == 0) {
        int v = atoi(val);
        if (v >= 110 && v <= 300) g_aaZoom.max = v;
        return true;
    }
    if (strcmp(key, "GAL_PLAYER_ZOOM_CENTRE") == 0 || strcmp(key, "GAL_PLAYER_ZOOM_CENTER") == 0) {
        int x, y;
        if (sscanf(val, "%d,%d", &x, &y) == 2 && x >= 0 && x <= 1000 && y >= 0 && y <= 1000) {
            g_aaZoom.cx = x;
            g_aaZoom.cy = y;
        }
        return true;
    }
    return false;
}

/*
 * The level in `path` ("<level>\n" written by the Java side), read every
 * `everyUs` (a few bytes; no mtime test, as two roller steps can come within
 * the second it counts in). A missing file is level 0; a file being written
 * keeps the last level. Returns the level, and through *changed whether it
 * differs from the last one returned.
 */
typedef struct {
    unsigned long long atUs;
    int level;
} AaZoomPoll;

static int aa_zoom_poll(AaZoomPoll* p, const char* path, unsigned long long nowUs,
                        unsigned long long everyUs, bool* changed)
{
    *changed = false;
    if (p->atUs && nowUs - p->atUs < everyUs)
        return p->level;
    p->atUs = nowUs ? nowUs : 1;
    int level = 0;
    FILE* f = fopen(path, "r");
    if (f) {
        if (fscanf(f, "%d", &level) != 1)
            level = p->level;
        fclose(f);
    }
    if (level < 0) level = 0;
    if (level > AA_ZOOM_LEVEL_MAX) level = AA_ZOOM_LEVEL_MAX;
    if (level != p->level) {
        p->level = level;
        *changed = true;
    }
    return level;
}

#endif
