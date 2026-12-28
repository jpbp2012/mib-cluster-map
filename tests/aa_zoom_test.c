/*
 * The roller's zoom of the Android Auto picture (player/aa_zoom.h): the
 * enlargement per level, the part shown, the settings and the level file.
 *
 *   cc -std=c99 -Wall -Wextra -Werror -Iplayer tests/aa_zoom_test.c -o /tmp/az && /tmp/az
 */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "aa_zoom.h"

static int failures;

static void check(int ok, const char *what)
{
    if (!ok) { ++failures; printf("FAIL: %s\n", what); }
}

static int inside(AaZoomRect r, AaZoomRect b)
{
    return r.x >= b.x && r.y >= b.y && r.x + r.w <= b.x + b.w && r.y + r.h <= b.y + b.h;
}

int main(void)
{
    AaZoomConf c = { 10, 200, 500, 500 };
    check(aa_zoom_percent(&c, 0) == 100, "level 0 is the whole picture");
    check(aa_zoom_percent(&c, -3) == 100, "below 0 is the whole picture");
    check(aa_zoom_percent(&c, 1) == 110, "one step is 10 %");
    check(aa_zoom_percent(&c, 5) == 150, "five steps are 50 %");
    check(aa_zoom_percent(&c, 30) == 200, "kept to the largest");

    /* 1080p frame less A3 margins: the window's shape. */
    AaZoomRect base = { 0, 312, 1920, 606 };
    AaZoomRect r = aa_zoom_rect(base, 100, 500, 500);
    check(memcmp(&r, &base, sizeof r) == 0, "100 % is base itself");

    r = aa_zoom_rect(base, 200, 500, 500);
    check(r.w == 960 && r.h == 302, "200 % halves the size (even)");
    check(inside(r, base), "200 % inside base");
    check(r.x == 480, "centred across");
    check(r.y >= 312 + 150 && r.y <= 312 + 154, "centred down");
    check((r.x & 1) == 0 && (r.y & 1) == 0, "even corner");

    /* The fixed point stays at the same place of the window. */
    r = aa_zoom_rect(base, 150, 500, 700);
    {
        long px = base.y * 1000L + base.h * 700L;            /* the point in the frame */
        long at = (px - r.y * 1000L) / r.h;                    /* where in r, thousandths */
        check(at > 690 && at < 710, "the point stays at 700 of the height");
    }
    check(inside(r, base), "150 % low centre inside base");

    /* A point at the edge: kept inside, not off the frame. */
    r = aa_zoom_rect(base, 300, 1000, 0);
    check(inside(r, base), "corner point inside base");
    check(r.x + r.w == base.x + base.w && r.y == base.y, "corner point goes to the corner");

    /* Texture units (hundred-thousandths), as the GL path uses them. */
    AaZoomRect t = { 0, 20000, 100000, 60000 };
    r = aa_zoom_rect(t, 125, 500, 500);
    check(inside(r, t) && r.w == 80000 && r.h == 48000, "texture units");

    /* Settings */
    g_aaZoom.step = 10; g_aaZoom.max = 200; g_aaZoom.cx = 500; g_aaZoom.cy = 500;
    check(aa_zoom_conf_key("GAL_PLAYER_ZOOM_STEP", "25") && g_aaZoom.step == 25, "step read");
    check(aa_zoom_conf_key("GAL_PLAYER_ZOOM_STEP", "99") && g_aaZoom.step == 25, "step out of range kept");
    check(aa_zoom_conf_key("GAL_PLAYER_ZOOM_MAX", "250") && g_aaZoom.max == 250, "max read");
    check(aa_zoom_conf_key("GAL_PLAYER_ZOOM_MAX", "50") && g_aaZoom.max == 250, "max out of range kept");
    check(aa_zoom_conf_key("GAL_PLAYER_ZOOM_CENTRE", "500,650") && g_aaZoom.cy == 650, "centre read");
    check(aa_zoom_conf_key("GAL_PLAYER_ZOOM_CENTER", "400,600") && g_aaZoom.cx == 400, "center spelling read");
    check(aa_zoom_conf_key("GAL_PLAYER_ZOOM_CENTRE", "2000,1") && g_aaZoom.cx == 400, "centre out of range kept");
    check(!aa_zoom_conf_key("GAL_PLAYER_OTHER", "1"), "other keys not taken");

    /* The level file */
    char path[] = "/tmp/aa_zoom_test_XXXXXX";
    int fd = mkstemp(path);
    check(fd >= 0, "temp file");
    close(fd);
    unlink(path);
    AaZoomPoll p = { 0, 0 };
    bool changed;
    check(aa_zoom_poll(&p, path, 1000, 200000, &changed) == 0 && !changed, "no file: level 0");
    FILE *f = fopen(path, "w"); fprintf(f, "3\n"); fclose(f);
    check(aa_zoom_poll(&p, path, 100000, 200000, &changed) == 0 && !changed, "not looked at before its time");
    check(aa_zoom_poll(&p, path, 300000, 200000, &changed) == 3 && changed, "level 3 read");
    f = fopen(path, "w"); fprintf(f, "4\n"); fclose(f);
    check(aa_zoom_poll(&p, path, 600000, 200000, &changed) == 4 && changed, "a second step within the same second");
    f = fopen(path, "w"); fclose(f);
    check(aa_zoom_poll(&p, path, 900000, 200000, &changed) == 4 && !changed, "empty (being written) keeps the last");
    f = fopen(path, "w"); fprintf(f, "999\n"); fclose(f);
    check(aa_zoom_poll(&p, path, 1200000, 200000, &changed) == AA_ZOOM_LEVEL_MAX, "kept to the largest level");
    unlink(path);
    check(aa_zoom_poll(&p, path, 1500000, 200000, &changed) == 0 && changed, "file gone: whole picture");

    if (failures) { printf("aa_zoom_test: %d failed\n", failures); return 1; }
    printf("aa_zoom_test: ok\n");
    return 0;
}
