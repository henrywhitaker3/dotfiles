#!/bin/bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 || ( $# -eq 2 && $2 != -ns ) ]]; then
    echo 'Usage: audidown <title> [-ns]' >&2
    exit 1
fi

download_dir=$(mktemp -d "${TMPDIR:-/tmp}/audidown.XXXXXXXX")
cleanup() {
    status=$?
    if [[ $status -eq 0 ]]; then
        rm -rf "$download_dir"
    else
        echo "Downloaded files retained in: $download_dir" >&2
    fi
}
trap cleanup EXIT

audible library sync
if [[ ${2:-} == -ns ]]; then
    audible download --title "$1" --kind audio --decrypt --remove-source --no-db-write --dir "$download_dir"
else
    audible download --title "$1" --kind audio,chapter --chapter-type flat --decrypt --remove-source --no-db-write --dir "$download_dir"
fi

books=()
while IFS= read -r -d '' book; do books+=("$book"); done < <(find "$download_dir" -type f -name '*.m4b' -print0)
if [[ ${#books[@]} -ne 1 ]]; then
    echo 'Expected one book. Use a more specific title and try again.' >&2
    exit 1
fi
book=${books[0]}
name=${book##*/}
name=${name%.m4b}
chapter_name=${name%.AAX_*}
chapter_name=${chapter_name//_/ }

if [[ ${2:-} == -ns ]]; then
    if [[ -e $PWD/$name.m4b ]]; then
        echo "File already exists: $PWD/$name.m4b" >&2
        exit 1
    fi
    cp "$book" "$PWD/$name.m4b"
    exit 0
fi

chapter_files=()
while IFS= read -r -d '' file; do chapter_files+=("$file"); done < <(find "$download_dir" -type f -name '*.json' -print0)
if [[ ${#chapter_files[@]} -ne 1 ]]; then
    echo 'Expected one chapter metadata file; cannot safely split this book.' >&2
    exit 1
fi

duration=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$book")
chapters_file="$download_dir/chapters.txt"
jq -er --argjson duration "$duration" '
    (.content_metadata.chapter_info.chapters // .chapter_info.chapters // .chapters) as $chapters
    | if ($chapters | type) != "array" or ($chapters | length) == 0 then error("no chapters") else $chapters end
    | sort_by(.start_offset_ms)
    | if any(.[]; (.start_offset_ms | type) != "number" or .start_offset_ms < 0) then error("invalid chapter start") else . end
    | if .[0].start_offset_ms > 1000 or .[-1].start_offset_ms >= ($duration * 1000) then error("chapter starts outside audio") else . end
    | [.[].start_offset_ms / 1000] as $starts
    | if any(range(1; $starts | length); $starts[.] <= $starts[.-1]) then error("duplicate chapter starts") else . end
    | range(0; $starts | length) as $i
    | [$starts[$i], ($starts[$i + 1] // $duration), (.[ $i ].title // "Chapter \($i + 1)" | gsub("[\t\r\n]"; " "))] | @tsv
' "${chapter_files[0]}" > "$chapters_file"

output_dir="$PWD/$name"
if [[ -e $output_dir ]]; then
    echo "Output already exists: $output_dir" >&2
    exit 1
fi
mkdir "$output_dir"
playlist="$output_dir/$chapter_name.m3u"
printf '#EXTM3U\n#PLAYLIST:%s\n' "$chapter_name" > "$playlist"
index=0
while IFS=$'\t' read -r start end chapter_title; do
    index=$((index + 1))
    printf -v number '%03d' "$index"
    safe_title=$(printf '%s' "$chapter_title" | tr '/:' '--')
    filename="$chapter_name - $number - $safe_title.m4b"
    ffmpeg -nostdin -loglevel error -n -i "$book" -ss "$start" -to "$end" -map 0:a:0 -map_metadata 0 -map_chapters -1 -metadata title="$chapter_title" -metadata track="$index" -c:a copy "$output_dir/$filename"
    chapter_duration=$(awk -v start="$start" -v end="$end" 'BEGIN { printf "%d", end - start }')
    printf '#EXTINF:%s,%s\n%s\n' "$chapter_duration" "$chapter_title" "$filename" >> "$playlist"
done < "$chapters_file"
