#!/bin/bash
# VCViewSwitch.jar (A3 8V P5153): a new gal's "event=init build=" in its log is
# seen, acks and helper-process lines are not, so the view is sent again after
# a reconnect and not on every log line.
#   tests/vcview_resend_test.sh [VCViewSwitch.jar]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JAR=${1:-"$ROOT/build/VCViewSwitch.jar"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/s/com/mhi2/vcview" "$T/c" "$T/d"
cat > "$T/s/com/mhi2/vcview/Run.java" <<'J'
package com.mhi2.vcview;
import java.io.*;
public class Run {
    static int fails;
    static void check(boolean ok, String what) { System.out.println((ok ? "ok   " : "FAIL ") + what); if (!ok) fails++; }
    static void add(File f, String s) throws Exception { FileWriter w = new FileWriter(f, true); w.write(s); w.close(); }
    public static void main(String[] a) throws Exception {
        File log = new File(a[0], "gal.log");
        add(log, "gal t=1 event=init build=v1\nack\n");
        check(VCViewWatcher.newSessionIn(log, 0, log.length()), "a new gal is seen");
        long at = log.length();
        add(log, "gal t=2 event=own.ack count=300\n");
        check(!VCViewWatcher.newSessionIn(log, at, log.length()), "acks are not a new gal");
        at = log.length();
        add(log, "gal t=3 event=init result=skipped reason=helper_process\n");
        check(!VCViewWatcher.newSessionIn(log, at, log.length()), "a helper process is not a new gal");
        at = log.length();
        add(log, "gal t=4 event=init build=v1.2.26\n");
        check(VCViewWatcher.newSessionIn(log, at, log.length()), "the next gal is seen");
        System.exit(fails == 0 ? 0 : 1);
    }
}
J
javac --release 8 -nowarn -cp "$JAR" -d "$T/c" "$T/s/com/mhi2/vcview/Run.java"
java -XX:+UnlockDiagnosticVMOptions -XX:-BytecodeVerificationRemote -XX:-BytecodeVerificationLocal \
    -cp "$JAR:$T/c" com.mhi2.vcview.Run "$T/d"
