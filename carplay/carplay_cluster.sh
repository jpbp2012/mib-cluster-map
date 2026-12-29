#!/bin/ksh
# CarPlay map on the cluster: runs stream-player while CarPlay sends its
# cluster video, and stops it when CarPlay stops.
#
#   carplay_cluster.sh <dio_manager pid>
#
# Started by libcarplay_cluster.so when dio_manager (CarPlay) starts; ends
# when that dio_manager does. harman-f's libaltscreen111.so, in the same
# process, receives CarPlay's cluster stream and serves it as H.264 on
# 127.0.0.1:19820, at the cluster map window's size (set by the installer).
# While it does, it writes "streaming" to its state file.
# The player draws that stream on the cluster exactly as it draws Android
# Auto's, and on SIGTERM gives the cluster back to the stock map.
# expr is in /mnt/app/armle/usr/bin on this unit (Golf R log: "expr: cannot execute").
PATH=/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/eso/bin:/mnt/app/eso/bin:/mnt/app/navigation:/mnt/app/armle/bin:/mnt/app/armle/usr/bin
export PATH

OWNER=${1:-}
PLAYER=/mnt/app/navigation/stream-player
SOURCE=tcp://127.0.0.1:19820
STATE=/tmp/mibr-carplay111.state
PIDFILE=/tmp/carplay_cluster.pid
PLAYER_LOG=/tmp/stream-player-carplay.log
# Another app (MIBDash) asks for the cockpit window with this file, as with
# Android Auto (src/fc_yield.h, docs/Development.md#yield-file). Until v1.2.24
# only the Android Auto side looked at it (#386).
YIELD=/tmp/clustermap.yield
YIELD_MAX=600        # passes of the 1 s loop without a touch: about 10 minutes
YIELD_LEFT=0
YIELD_SEEN=
YIELDING=0
# The owner hid the phone's map (scripts/map_hide.sh): no time limit.
OFF=/tmp/clustermap.off
# The kept one (scripts/map_keep.sh): hidden across restarts too.
OFF_KEEP=/mnt/app/eso/lib/gal_dualscreen/clustermap.off
HIDDEN=0
PLAYER_PID=
PLAYER_START=0
# CarPlay's cover art for the cockpit's media page (carplay/cover); optional.
COVER=/mnt/app/eso/lib/gal_dualscreen/carplay_cover
COVER_PID=

log() { echo "carplay_cluster $*"; }

[ -n "$OWNER" ] || { log "no dio_manager pid given"; exit 2; }
[ -x "$PLAYER" ] || { log "no player at $PLAYER"; exit 3; }

# One supervisor at a time: a dio_manager restart starts a new one.
if [ -r "$PIDFILE" ]; then
    OLD=`cat "$PIDFILE" 2>/dev/null`
    if [ -n "$OLD" ] && [ "$OLD" != $$ ] && kill -0 "$OLD" 2>/dev/null; then
        kill "$OLD" 2>/dev/null
        sleep 1
    fi
fi
echo $$ > "$PIDFILE"

player_running() { [ -n "$PLAYER_PID" ] && kill -0 "$PLAYER_PID" 2>/dev/null; }

stop_player() {
    player_running || { PLAYER_PID=; return; }
    log "stopping player $PLAYER_PID ($1)"
    kill -TERM "$PLAYER_PID" 2>/dev/null
    n=0
    # It restores the stock map before it exits; allow it the time.
    while player_running && [ $n -lt 8 ]; do sleep 1; n=`expr $n + 1`; done
    player_running && kill -9 "$PLAYER_PID" 2>/dev/null
    wait "$PLAYER_PID" 2>/dev/null
    PLAYER_PID=
}

# True while the owner has the phone's map hidden.
owner_hid() {
    if [ -f "$OFF" ] || [ -f "$OFF_KEEP" ]; then
        if [ $HIDDEN -eq 0 ]; then log "hidden by the owner"; fi
        HIDDEN=1
        return 0
    fi
    if [ $HIDDEN -eq 1 ]; then log "shown again by the owner"; fi
    HIDDEN=0
    return 1
}

# True while the other app has the window. The time left is counted in passes,
# not by the clock, which jumps when GPS sets it.
yield_wanted() {
    if [ ! -f "$YIELD" ]; then
        if [ $YIELDING -eq 1 ]; then log "yield file gone: the cockpit window is ours again"; fi
        YIELDING=0
        return 1
    fi
    if [ $YIELDING -eq 0 ]; then
        YIELDING=1
        YIELD_LEFT=$YIELD_MAX
        YIELD_SEEN=`ls -l "$YIELD" 2>/dev/null`
        log "yield file there: another app wants the cockpit window"
        return 0
    fi
    YIELD_LEFT=`expr $YIELD_LEFT - 1`
    if [ `expr $YIELD_LEFT % 30` -eq 0 ]; then
        YIELD_NOW=`ls -l "$YIELD" 2>/dev/null`
        if [ "$YIELD_NOW" != "$YIELD_SEEN" ]; then
            YIELD_SEEN=$YIELD_NOW
            YIELD_LEFT=$YIELD_MAX
        fi
    fi
    if [ $YIELD_LEFT -le 0 ]; then
        log "yield file untouched for 10 minutes: removed"
        rm -f "$YIELD"
        YIELDING=0
        return 1
    fi
    return 0
}

cleanup() {
    [ -n "$COVER_PID" ] && kill -TERM "$COVER_PID" 2>/dev/null
    stop_player "supervisor exit"
    [ "`cat $PIDFILE 2>/dev/null`" = $$ ] && rm -f "$PIDFILE"
}
trap cleanup 0
trap 'exit 0' 1 2 15

log "started for dio_manager $OWNER"
if [ -x "$COVER" ]; then
    "$COVER" "$OWNER" &
    COVER_PID=$!
fi
FAILS=0
RETRY_AT=0
while kill -0 "$OWNER" 2>/dev/null; do
    CUR=`cat "$STATE" 2>/dev/null`
    if owner_hid || yield_wanted; then
        # Not a failure of ours: no count, no longer wait afterwards.
        if [ -n "$PLAYER_PID" ]; then stop_player "yield or hidden"; fi
        FAILS=0
        RETRY_AT=0
    elif [ "$CUR" = streaming ]; then
        if ! player_running; then
            if [ -n "$PLAYER_PID" ]; then
                # It ended on its own while CarPlay still streams. Only a
                # player that dies within 30 s counts as a quick failure: one
                # that ran for minutes before the hook reset its stream is
                # not failing, and counting those made the cluster stay on
                # the car's map after the fifth reset of a drive (#10, #43).
                wait "$PLAYER_PID" 2>/dev/null
                PLAYER_PID=
                if [ `expr ${SECONDS%%.*} - $PLAYER_START` -ge 30 ]; then
                    FAILS=0
                fi
                FAILS=`expr $FAILS + 1`
                # From the fifth quick failure in a row, wait longer before
                # each new try (5, 10, 20, 40, then every 60 s) for as long as
                # CarPlay streams. Up to v1.2.20 it gave up here, and a lag
                # burst from a wireless adapter (five resets in a minute after
                # an 18-minute run) left the car's map up until CarPlay was
                # reconnected (#307).
                if [ $FAILS -ge 5 ]; then
                    case $FAILS in
                        5) DELAY=5 ;; 6) DELAY=10 ;; 7) DELAY=20 ;; 8) DELAY=40 ;; *) DELAY=60 ;;
                    esac
                    RETRY_AT=`expr ${SECONDS%%.*} + $DELAY`
                    log "player failed $FAILS times in a row; next try in $DELAY s while CarPlay streams"
                else
                    sleep 2
                fi
            fi
            if [ ${SECONDS%%.*} -lt $RETRY_AT ]; then
                sleep 1
                continue
            fi
            log "CarPlay cluster stream is up; starting player"
            # /tmp is the unit's RAM: start the log over past 1 MB, as the
            # Android Auto player does (vc_player_mgr.c).
            if [ -f "$PLAYER_LOG" ] && [ "`wc -c < "$PLAYER_LOG" | sed 's/ //g'`" -gt 1048576 ]; then
                : > "$PLAYER_LOG"
            fi
            echo "==== stream-player for CarPlay ====" >> "$PLAYER_LOG"
            "$PLAYER" --no-ack "$SOURCE" >> "$PLAYER_LOG" 2>&1 &
            PLAYER_PID=$!
            PLAYER_START=${SECONDS%%.*}
        fi
    else
        [ -n "$PLAYER_PID" ] && stop_player "stream state ${CUR:-none}"
        FAILS=0
        RETRY_AT=0
    fi
    sleep 1
done
log "dio_manager $OWNER is gone"
