#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
zmodload zsh/stat
mkdir -p output work

kind=${1:-4k}
folder=${2:-work/uhd}
seconds=${3:-40}
[[ $seconds == <1-40> ]] || { print -u2 'Duration must be 1 to 40 seconds'; exit 2; }
count=$((60*seconds))
width=4096
height=2304
filter_size=3840:2160
crop=''
pixel_format=yuv420p10le
audio=( -i output/Alpenglow-Ambience.wav )
sound=( -map 1:a:0 -c:a aac -ar 48000 -b:a 320k )
if (( seconds<40 )); then
    sound+=( -af "afade=t=out:st=$((seconds-1)):d=1" )
fi

case $kind in
  4k|scope)
    if [[ $kind == scope ]]; then
        file=output/Alpenglow-Scope-4K60.mp4
        crop='crop=4096:1716:0:294,'
        filter_size=4096:1716
    else
        file=output/Alpenglow-4K60.mp4
    fi
    codec=( -c:v libx265 -preset slower -profile:v main10 -crf 13 -tag:v hvc1
            -x265-params 'log-level=warning:keyint=120:min-keyint=30:repeat-headers=0:open-gop=0:aq-mode=3:aq-strength=0.90:sao=0:deblock=-1,-1:level-idc=5.1:high-tier=1:vbv-maxrate=150000:vbv-bufsize=150000' )
    ;;
  avc)
    file=output/Alpenglow-4K60-AVC.mp4
    pixel_format=yuv420p
    codec=( -c:v libx264 -preset slower -refs 5 -tune grain -crf 15 -profile:v high -level:v 5.2
            -maxrate 175M -bufsize 215M
            -x264-params 'keyint=120:min-keyint=30:open-gop=0:aq-mode=3:aq-strength=0.90' )
    ;;
  edit)
    file=output/Alpenglow-4K60-ProRes.mov
    pixel_format=yuv444p10le
    audio=()
    sound=( -an )
    codec=( -c:v prores_ks -profile:v 4 -alpha_bits 0 )
    ;;
  *)
    print -u2 'Usage: scripts/encode.zsh {4k|scope|avc|edit} [frame_folder|-] [seconds]'
    exit 2
    ;;
esac

# 可從標準輸入串流 RGBA64LE。從資料夾編碼時，先確認每格都已寫入。
spec=( -framerate 60 -pixel_format rgba64le -video_size "${width}x${height}" )
if [[ $folder == - ]]; then
    input=( -f rawvideo "${spec[@]}" -i pipe:0 )
else
    for ((i=0; i<count; i++)); do
        printf -v frame '%s/f.%04d.rgba' "$folder" "$i"
        if ! zstat -A bytes +size "$frame" || (( bytes[1] != width*height*8 )); then
            print -u2 "Invalid frame $frame"
            exit 1
        fi
    done
    input=( -f image2 "${spec[@]}" -start_number 0 -codec:v rawvideo -i "$folder/f.%04d.rgba" )
fi
if (( seconds<40 )); then
    file="work/${file:t:r}-${seconds}s.${file:e}"
fi
tmp="${file:r}.part.${file:e}"
filter="${crop}scale=${filter_size}:out_color_matrix=bt709:out_range=tv:flags=lanczos+accurate_rnd+full_chroma_int,format=${pixel_format},setsar=1,setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709"
ffmpeg -nostdin -hide_banner -loglevel warning -xerror -y \
    "${input[@]}" "${audio[@]}" -map 0:v:0 "${sound[@]}" -vf "$filter" "${codec[@]}" \
    -t "$seconds" -fps_mode passthrough -video_track_timescale 60000 -movflags +faststart+write_colr -metadata title=Alpenglow \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv "$tmp"
n=$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$tmp")
[[ "$n" == "$count" ]] || { print -u2 "Frame count: $n"; exit 1; }
mv -f "$tmp" "$file"
ffprobe -v error -show_entries stream=codec_name,codec_tag_string,profile,width,height,pix_fmt,r_frame_rate,nb_frames,duration,bit_rate,sample_rate -of compact "$file"
