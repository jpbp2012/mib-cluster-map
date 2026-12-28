#!/bin/bash
# Build ClusterMapA3Turns.jar: Android Auto's turns in the Audi A3 8V Virtual
# Cockpit's own turn tile (src/local/clustermap/A3Turns.java), with
# java/gfxkeep's ManeuverMapper and SideStreets, which turn the phone's
# manoeuvres into the cockpit's symbols. No stock class replaced: the A3
# listener replacement (java/a3bootstrap) starts it.
#
#   java/a3turns/build.sh [output dir]      default: build/ at the repo root
#
# Same rules as java/bapzoom/build.sh: class version 46, every StackMapTable
# removed (tools/StripFrames.java), and none of StringBuilder, invokedynamic,
# class literals or boxing.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT=${1:-"$ROOT/build"}
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
command -v javac >/dev/null && command -v javap >/dev/null && command -v jar >/dev/null || {
    echo "ERROR: javac, javap and jar are needed for the A3 turns jar (any JDK 8 or newer)"; exit 1; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/classes" "$T/tools"
OURS=('local/clustermap/A3Turns.class'
      'local/clustermap/ManeuverMapper.class'
      'local/clustermap/SideStreets.class')

ASM_JAR=${ASM_JAR:-}
if [ -z "$ASM_JAR" ]; then
  for f in /usr/share/java/asm.jar /usr/share/java/asm-all.jar /opt/gradle/lib/asm*.jar /usr/share/gradle/lib/asm*.jar \
           /usr/local/*/candidates/*/*/lib/asm-[0-9]*.jar /usr/share/java/asm-[0-9]*.jar /opt/*/lib/asm-[0-9]*.jar \
           "$HOME"/.gradle/caches/modules-2/files-2.1/org.ow2.asm/asm/*/*/asm-[0-9]*.jar "$HOME"/.m2/repository/org/ow2/asm/*/asm-[0-9]*.jar; do
    [ -f "$f" ] && ASM_JAR=$f && break
  done
fi
[ -n "$ASM_JAR" ] && [ -f "$ASM_JAR" ] || { echo "ERROR: ASM jar not found; set ASM_JAR"; exit 1; }

javac --release 8 -nowarn -encoding UTF-8 -d "$T/classes" \
    "$HERE/src/local/clustermap/A3Turns.java" \
    "$ROOT/java/gfxkeep/src/local/clustermap/ManeuverMapper.java" \
    "$ROOT/java/gfxkeep/src/local/clustermap/SideStreets.java"
javac --class-path "$ASM_JAR" -d "$T/tools" "$ROOT/tools/StripFrames.java"

for c in "${OURS[@]}"; do
    f="$T/classes/$c"
    [ -f "$f" ] || { echo "ERROR: $c was not built"; exit 1; }
    java -cp "$ASM_JAR:$T/tools" StripFrames "$f"
    v=$(javap -v "$f" | sed -n 's/^ *major version: //p')
    [ "$v" = 46 ] || { echo "ERROR: $c is class version $v, not 46"; exit 1; }
    bad=$(javap -c -p -v "$f" | grep -E 'StackMapTable|StringBuilder|invokedynamic|InvokeDynamic|MethodHandle|ldc[_w]* +#[0-9]+ +// class|java/lang/(Boolean|Byte|Character|Double|Float|Integer|Long|Short)\.valueOf|BootstrapMethods' || true)
    [ -z "$bad" ] || { echo "ERROR: $c has something the unit's J9 cannot take:"; echo "$bad" | sort -u; exit 1; }
done

rm -f "$OUT/ClusterMapA3Turns.jar"
(cd "$T/classes" && jar cf "$OUT/ClusterMapA3Turns.jar" "${OURS[@]}")
echo "Built $OUT/ClusterMapA3Turns.jar: version 46, no StackMapTable"
