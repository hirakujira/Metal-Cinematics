#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
make -s build/check
mkdir -p work/validation
if (( $# == 0 )); then
    set -- output/Alpenglow-4K60.mp4 output/Alpenglow-4K60-AVC.mp4 \
           output/Alpenglow-Scope-4K60.mp4 output/Alpenglow-4K60-ProRes.mov
fi
if [[ -f output/Alpenglow-Ambience.wav ]]; then
    wav=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name,sample_rate,channels,bits_per_sample,time_base,duration_ts -of csv=p=0 output/Alpenglow-Ambience.wav)
    [[ "$wav" == "pcm_s24le,48000,2,24,1/48000,1920000" ]] || { print -u2 "Invalid PCM master ($wav)"; exit 1; }
fi
for movie in "$@"; do
    name=${movie:t:r}
    report=work/validation/$name
    seconds=40
    if [[ $name == *-<1-39>s ]]; then
        seconds=${name##*-}
        seconds=${seconds%s}
    fi
    count=$((seconds*60))
    ffprobe -v error -show_streams -show_format -of json "$movie" > "$report.json"
    check_video=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate,avg_frame_rate,time_base,start_pts,duration,nb_frames -of csv=p=0 "$movie")
    [[ "$check_video" == "60/1,60/1,1/60000,0,$seconds.000000,$count" ]] || { print -u2 "Invalid timing in $movie ($check_video)"; exit 1; }
    check_image=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height,codec_tag_string,pix_fmt,sample_aspect_ratio,color_space,color_transfer,color_primaries -of csv=p=0 "$movie")
    rows=216
    case $name in
        *Scope*) expected=hvc1,4096,1716,1:1,yuv420p10le; rows=162 ;;
        *AVC*) expected=avc1,3840,2160,1:1,yuv420p ;;
        *ProRes*) expected=ap4h,3840,2160,1:1,yuv444p12le ;;
        *) expected=hvc1,3840,2160,1:1,yuv420p10le ;;
    esac
    [[ "$check_image" == "$expected,bt709,bt709,bt709" ]] || { print -u2 "Unexpected format in $movie ($check_image)"; exit 1; }
    print "$movie [$check_image]"
    # 編碼可能會重新排列 B 畫格，依顯示時間檢查格距與缺格。
    ffprobe -v error -select_streams v:0 -show_entries packet=pts,duration -of csv=p=0 "$movie" \
        | awk -F, -v n="$count" '
            $1 !~ /^[0-9]+$/ || $1 >= n*1000 || $1%1000 || $2 != 1000 || seen[$1]++ { bad++ }
            END { if(bad || NR != n) { print "Invalid presentation timestamps" > "/dev/stderr"; exit 1 } }
        '
    ffmpeg -hide_banner -nostdin -xerror -v error -i "$movie" -map 0:v:0 \
      -vf "scale=384:${rows}:flags=area,format=gray" -fps_mode passthrough -f rawvideo - \
      | build/check 384 "$rows" "$count" > "$report.csv"
    check_audio=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name,sample_rate,channels,time_base,start_pts,duration_ts -of csv=p=0 "$movie")
    if [[ "$movie" == *.mp4 ]]; then
        [[ "$check_audio" == "aac,48000,2,1/48000,0,$((seconds*48000))" ]] || { print -u2 "Invalid audio in $movie ($check_audio)"; exit 1; }
        ffmpeg -hide_banner -nostdin -xerror -nostats -i "$movie" -vn -af ebur128=peak=true \
            -f null - 2> "$report-audio.log"
        tail -14 "$report-audio.log"
    else
        [[ -z "$check_audio" ]] || { print -u2 "Unexpected audio in $movie"; exit 1; }
    fi
done
