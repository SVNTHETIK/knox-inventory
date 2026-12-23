#!/usr/bin/env bash
# The winter bar's frame on the real video card, without the game (see Harness.java):
#   run.sh <classes dir> out.png width height [time] [high|low] [frames]
#   run.sh <classes dir> --walk
#   BARJAVA=-Dbar.story=2 run.sh <classes dir> talk.png 1440 810 12 high 6
# The built mod supplies KnoxBarLua's OpenGL check, no game process needed.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
MOD="$(cd "$HERE/../.." && pwd)"
JDK="/c/Users/pielo/Zomboid/tools/jdk-25/bin"
GAME="C:/Program Files (x86)/Steam/steamapps/common/ProjectZomboid/projectzomboid.jar"
CP="$GAME;$(cygpath -m "$MOD/42/media/java/client/KnoxInventoryJava.jar")"
OUT="$(cygpath -m "$1")"; shift
mkdir -p "$OUT"
"$JDK/javac.exe" --release 17 -encoding UTF-8 -nowarn -cp "$CP" -d "$OUT" \
  "$(cygpath -m "$MOD/java/src/knox/java/KnoxBarWalk.java")" \
  "$(cygpath -m "$MOD/java/src/knox/java/KnoxBarMesh.java")" \
  "$(cygpath -m "$MOD/java/src/knox/java/KnoxBarLife.java")" \
  "$(cygpath -m "$MOD/java/src/knox/java/GarlandPalette.java")" \
  "$(cygpath -m "$MOD/java/src/knox/java/GarlandProgram.java")" \
  "$(cygpath -m "$MOD/java/src/knox/java/KnoxBarFrame.java")" \
  "$(cygpath -m "$MOD/java/src/knox/java/KnoxMenuSwipe.java")" \
  "$(cygpath -m "$HERE/BarOverlay.java")" \
  "$(cygpath -m "$HERE/BarInspection.java")" \
  "$(cygpath -m "$HERE/Harness.java")"
"$JDK/java.exe" -Djava.awt.headless=true -Dknox.mod="$(cygpath -m "$MOD")" $BARJAVA -cp "$OUT;$CP" Harness "$@"
