#!/bin/bash

set -e

snapshot() {
    timestamp=$(date '+%F %T')
    read -r load _ < /proc/loadavg
    memory=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
    swap=$(awk '/^SwapFree:/ {print $2}' /proc/meminfo)
    disk=$(df -k --output=avail / | awk 'NR == 2 {print $1}')

    if [ -z "$load" ] || [ -z "$memory" ] || [ -z "$swap" ] || [ -z "$disk" ]; then
        echo "Не удалось получить показатели системы" >&2
        exit 1
    fi

    echo "$timestamp load1=$load memory_kib=$memory swap_kib=$swap disk_kib=$disk"
}

if [ "$#" -eq 0 ]; then
    while true
    do
        snapshot
        sleep 15
    done
elif [ "$#" -eq 1 ] && [ "$1" = "--once" ]; then
    snapshot
else
    echo "Использование: $0 [--once]" >&2
    exit 1
fi
