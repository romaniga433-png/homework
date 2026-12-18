#!/bin/bash

set -e
set -o pipefail
shopt -s lastpipe
export LC_ALL=C

directory="."

case "$1" in
    -h|--help)
        if [ "$#" -ne 1 ]; then
            echo "Invalid arguments" >&2
            exit 1
        fi

        echo "Usage: ./fsinspect.sh [-h|--help] [-d DIR|--directory DIR]"
        echo "Default directory: current directory"
        exit 0
        ;;

    -d|--directory)
        if [ "$#" -ne 2 ]; then
            echo "Invalid arguments" >&2
            exit 1
        fi

        directory="$2"
        ;;

    *)
        if [ "$#" -ne 0 ]; then
            echo "Unknown argument" >&2
            exit 1
        fi
        ;;
esac

if [ ! -d "$directory" ] || [ ! -r "$directory" ] ||
   [ ! -x "$directory" ] || [ -L "${directory%/}" ]; then
    echo "Directory is unavailable" >&2
    exit 1
fi

unset CDPATH
cd -P -- "$directory"
directory="$PWD"

opened=$(mktemp)
trap 'rm -f -- "$opened" "$opened.err"' EXIT

code=0
lsof -F0fn +D "$directory" > "$opened" 2> "$opened.err" || code=$?

if [ "$code" -gt 1 ] || [ -s "$opened.err" ]; then
    cat "$opened.err" >&2
    echo "Cannot check open files" >&2
    exit 1
fi

printf 'DIR\tFILES\tFOLDERS\tLINKS\tSIZE\tMAX_FILE\tMAX_SIZE\tINODE_GROUPS\tSTATE\n'

find "$directory" -mindepth 1 -maxdepth 1 -type d -print0 | sort -z |
while IFS= read -r -d '' dir
do
    files=$(find "$dir" -type f -printf '.\n' | wc -l)
    folders=$(find "$dir" -mindepth 1 -type d -printf '.\n' | wc -l)
    links=$(find "$dir" -type l -printf '.\n' | wc -l)

    inode_groups=$(find "$dir" -type f -links +1 -printf '%D %i\n' |
        sort -u | wc -l)

    state="NOT_OPEN"

    while IFS= read -r -d '' field
    do
        if [[ "$field" == n"$dir/"* ]]; then
            state="OPEN"
            break
        fi
    done < "$opened"

    size=0
    max_size=0
    max_file="-"

    find "$dir" -type f -print0 | sort -z |
    while IFS= read -r -d '' file
    do
        current_size=$(stat -c '%s' -- "$file")
        size=$((size + current_size))

        if [ "$max_file" = "-" ] || [ "$current_size" -gt "$max_size" ]; then
            max_size="$current_size"
            max_file="$file"
        fi
    done

    printf '%q\t%d\t%d\t%d\t%d\t%q\t%d\t%d\t%s\n' \
        "$dir" "$files" "$folders" "$links" "$size" \
        "$max_file" "$max_size" "$inode_groups" "$state"
done
