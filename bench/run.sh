#!/bin/sh
# Builds each benchmark twice, with libc's heap and with this one, and prints the median user time
# and instructions of five runs, and the largest peak memory. macOS: it reads `/usr/bin/time -l`.
#
#   sh bench/run.sh [name...]
set -e
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

median() { sort -n | sed -n 3p; }

echo "| benchmark | heap | user s | wall s | instructions (G) | peak MB |"
echo "|---|---|---|---|---|---|"

for name in ${*:-tree threads pipe text phases spawn}; do
    mkdir "$work/$name"
    grep -v '^import sh.sysl.smallheap$' "$here/$name/main.sysl" > "$work/$name/main.sysl"
    sed '/^dependencies/,$d' "$here/$name/sysl.hocon" > "$work/$name/sysl.hocon"
    (cd "$work/$name" && sysl build . --release -o "$work/$name.libc" > "$work/log" 2>&1) || { cat "$work/log"; exit 1; }
    (cd "$here/$name" && sysl build . --release -o "$work/$name.smallheap" > "$work/log" 2>&1) || { cat "$work/log"; exit 1; }

    for heap in libc smallheap; do
        : > "$work/u"; : > "$work/w"; : > "$work/i"; : > "$work/m"
        for _ in 1 2 3 4 5; do
            /usr/bin/time -l "$work/$name.$heap" > "$work/out.$heap" 2> "$work/t"
            awk '/ real /{print $3}' "$work/t" >> "$work/u"
            awk '/ real /{print $1}' "$work/t" >> "$work/w"
            awk '/instructions retired/{print $1 / 1e9}' "$work/t" >> "$work/i"
            awk '/peak memory footprint/{print $1 / 1048576}' "$work/t" >> "$work/m"
        done
        printf '| %s | %s | %.2f | %.2f | %.2f | %.1f |\n' "$name" "$heap" \
            "$(median < "$work/u")" "$(median < "$work/w")" "$(median < "$work/i")" "$(sort -n "$work/m" | tail -1)"
    done
    cmp "$work/out.libc" "$work/out.smallheap"
done
