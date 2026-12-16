#!/bin/zsh -f
set -euo pipefail
unsetopt BG_NICE
export LC_ALL=C
path+=(/opt/homebrew/bin /usr/local/bin)
cd "$(dirname "$0")"

fail(){ print -u2 -r -- "$1"; exit 1; }
(( $# == 0 )) || fail '直接執行 Render-Crystal.command 即可，不需要參數。'
print 'Crystal Depths  ·  3840 × 2160  ·  60 fps  ·  40 秒'
xcrun --find clang++ >/dev/null 2>&1 || fail '需要 Apple 開發工具。請在終端機執行 xcode-select --install，安裝後再開啟腳本。'
(( $+commands[ffmpeg] && $+commands[ffprobe] )) || fail '需要 FFmpeg 和 ffprobe。若使用 Homebrew，請安裝 brew install ffmpeg。'
[[ $(ffmpeg -hide_banner -h encoder=libx265 2>&1) == *yuv420p10le* ]] || fail '請使用支援 libx265 10 位元編碼的 FFmpeg。'

# 連按兩次時，只允許第一個程序寫入這個專案。程序結束時系統會釋放鎖。
mkdir -p work/crystal output/crystal
zmodload zsh/system
: >>work/crystal/render.lock
zsystem flock -t 0 -f lock work/crystal/render.lock || fail '這份專案已經在渲染。'
caffeinate -i -w $$ &

w=3840 h=2160 fps=60 count=2400 spp=64 rays=128
base=output/crystal/Crystal-Depths
movie="$base-4K60.mp4"
wave="$base-Audio.wav"
part="$base-4K60.part.mp4"
mix="$base-Audio.part.wav"
trap 'rm -f -- "$part" "$mix"' EXIT

print '[1/3] 編譯渲染器，合成環境音與配樂'
make -s -j2 crystal
build/crystal-sound | ffmpeg -nostdin -v error -xerror -y -f f32le -ar 48000 -ac 2 -i pipe:0 \
    -af 'volume=7.6dB,aresample=osf=s32:dither_method=triangular:output_sample_bits=24' \
    -c:a pcm_s24le -metadata title='Crystal Depths' "$mix"
mv -f "$mix" "$wave"

# 場景或取樣參數不同就使用新的目錄。調整音軌與封裝時可沿用原始影格。
inputs=( src/common/math.hpp src/crystal/*.{metal,hpp,mm,cpp} assets/crystal/*.{jpg,bin,png} )
key=$({
    print -r -- "$w $h $fps $count $spp $rays"
    shasum -a 256 ${inputs:#src/crystal/sound.cpp}
} | shasum -a 256)
frames="work/crystal/master-${key[1,16]}"
print "[2/3] 渲染 $count 格，進度儲存在 $frames"
print '按 Control-C 可停止。下次開啟時會跳過已完成的影格。'
build/crystal "$frames" $w $h $spp 0 $count $rays

print '[3/3] 封裝 HEVC Main 10 與 AAC 立體聲'
files=()
for ((i=0; i<count; i++)); do
    printf -v file '%s/f.%04d.rgba' "$frames" "$i"
    files+=("$file")
done
cat "${files[@]}" | ffmpeg -nostdin -v error -xerror -y -nostats -stats_period 2 -progress pipe:1 \
    -f rawvideo -pixel_format rgba64le -video_size "${w}x$h" -framerate "$fps" -i pipe:0 \
    -i "$wave" -map 0:v:0 -map 1:a:0 -c:a aac -ar 48000 -b:a 320k \
    -vf 'scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p10le,setsar=1,setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709' \
    -c:v libx265 -profile:v main10 -preset slow -tag:v hvc1 -crf 13 \
    -x265-params 'log-level=warning:keyint=120:min-keyint=30:repeat-headers=0:open-gop=0:aq-mode=3:aq-strength=0.90:sao=0:deblock=-1,-1:level-idc=5.1:high-tier=1:vbv-maxrate=150000:vbv-bufsize=150000' \
    -fps_mode passthrough -video_track_timescale 60000 -movflags +faststart+write_colr \
    -metadata title='Crystal Depths' -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv "$part" |
    awk -F= -v n="$count" '$1=="frame"{printf "\r封裝 %6.2f%%  %d/%d",100*$2/n,$2,n; fflush()} END{print ""}'
n=$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$part")
[[ $n == $count ]] || fail "封裝未完成，影片只有 $n 格。原始影格已保留。"
mv -f "$part" "$movie"
print -r -- "完成  $PWD/$movie"
