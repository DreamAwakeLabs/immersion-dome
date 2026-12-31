#!/bin/sh
# Writes the two labelled test patterns the app ships with:
#   dome-master-test.mp4  square fisheye dome master, rings every 15° of elevation
#   equirect-test.mp4     2:1 360 equirect, grid lines every 15°
# A running clock shows that the video is playing and where it loops.
# Usage: tools/make_test_patterns.sh [output folder] [frame height]
#        (default: App/Samples 2048). Needs ffmpeg with drawtext; set FONT to a .ttf if
#        ffmpeg can't find a default font.
set -eu

out="${1:-$(dirname "$0")/../App/Samples}"
size="${2:-2048}"
text="fontsize=$((size / 16)):fontcolor=white${FONT:+:fontfile=$FONT}"
clock="drawtext=text='%{pts\:flt}':fontsize=$((size / 32)):fontcolor=white${FONT:+:fontfile=$FONT}"
mkdir -p "$out"

# encode <width> <luma expression> <labels> <clock> <file>: draw one frame, hold it for 10 s.
encode() {
    ffmpeg -hide_banner -loglevel error -y -f lavfi -i "color=c=black:s=${1}x${size}:r=30:d=1" \
        -vf "format=gray,geq=lum='$2',format=yuv420p,$3,loop=loop=299:size=1,setpts=N/30/TB,$4" \
        -frames:v 300 -c:v libx264 -preset slow -pix_fmt yuv420p -tag:v avc1 -movflags +faststart \
        -map_metadata -1 -fflags +bitexact -flags:v +bitexact "$out/$5"
    echo "wrote $out/$5"
}

# Dome master: r is the distance from the frame centre (1 = the dome's rim).
r="hypot(X-W/2,Y-H/2)/(W/2)"
rings="lt(abs(mod($r*6+0.5,1)-0.5),0.012)"
cross="lt(min(abs(X-W/2),abs(Y-H/2)),W/600)"
encode "$size" "if(gt($r,1),0,if(max($rings,$cross),235,40+60*$r))" \
    "drawtext=text=FRONT:$text:x=(w-tw)/2:y=h*0.80,\
drawtext=text=BACK:$text:x=(w-tw)/2:y=h*0.20-th,\
drawtext=text=LEFT:$text:x=w*0.12:y=(h-th)/2,\
drawtext=text=RIGHT:$text:x=w*0.88-tw:y=(h-th)/2" \
    "$clock:x=(w-tw)/2:y=h*0.88" dome-master-test.mp4

# Equirect: 24 columns by 12 rows of 15° cells, thicker line on the horizon. The labels sit
# above it, where the dome shows them. BACK is split across the frame's left and right edges.
columns="lt(abs(mod(X/W*24+0.5,1)-0.5),0.012)"
rows="lt(abs(mod(Y/H*12+0.5,1)-0.5),0.012)"
horizon="lt(abs(Y-H/2),H/250)"
encode $((size * 2)) "if(max(max($columns,$rows),$horizon),235,40+60*Y/H)" \
    "drawtext=text=FRONT:$text:x=(w-tw)/2:y=h*0.40,\
drawtext=text=RIGHT:$text:x=w*0.75-tw/2:y=h*0.40,\
drawtext=text=LEFT:$text:x=w*0.25-tw/2:y=h*0.40,\
drawtext=text=BACK:$text:x=-tw/2:y=h*0.40,\
drawtext=text=BACK:$text:x=w-tw/2:y=h*0.40" \
    "$clock:x=(w-tw)/2:y=h*0.34" equirect-test.mp4
