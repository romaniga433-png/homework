#!/bin/bash

set -e
set -o pipefail

name=osmon-162203
dir=/opt/os-course-monitor
unit=os-course-monitor.service
service=/etc/systemd/system/$unit
testdir=/run/systemd/system/$unit.d
error=$testdir/90-lab-test.conf

if [ "$#" -ne 1 ]; then
    echo "Использование: sudo bash lab.sh install|report|remove" >&2
    exit 1
fi

if [ "$EUID" -ne 0 ] || [ ! -d /run/systemd/system ]; then
    echo "Требуются права root и systemd" >&2
    exit 1
fi

cd -- "$(dirname -- "$0")"

install_lab() {
    if id "$name" >/dev/null 2>&1 || getent group "$name" >/dev/null ||
       [ -e "$dir" ] || systemctl cat "$unit" >/dev/null 2>&1; then
        echo "Пользователь, группа, каталог или служба уже существуют." >&2
        exit 1
    fi

    apt-get update
    apt-get install -y sysstat procps shellcheck
    shellcheck monitor.sh lab.sh

    groupadd --system "$name"
    useradd --system -g "$name" -M -d "$dir" -s /usr/sbin/nologin "$name"
    install -d -o root -g "$name" -m 750 "$dir"
    install -o root -g "$name" -m 750 monitor.sh "$dir/monitor.sh"
    install -o root -g root -m 644 "$unit" "$service"

    systemctl daemon-reload
    systemctl enable --now "$unit"
}

restore() {
    rm -f "$error"
    rmdir "$testdir" 2>/dev/null || true
    systemctl daemon-reload
    systemctl reset-failed "$unit" || true
    systemctl restart "$unit"
}

diagnose() {
    echo "5. Диагностика. Временно задан несуществующий рабочий каталог."
    mkdir -p "$testdir"
    trap restore EXIT
    printf '[Service]\nWorkingDirectory=%s/missing\nRestart=no\n' "$dir" > "$error"
    systemctl daemon-reload
    if systemctl restart "$unit"; then
        echo "Ошибка не воспроизвелась" >&2
        exit 1
    fi
    systemctl status "$unit" --no-pager -l || true
    journalctl -u "$unit" -n 10 --no-pager
    systemctl show "$unit" -p ExecMainStatus
    if [ "$(systemctl show "$unit" -p ExecMainStatus --value)" != 200 ]; then
        echo "Ожидался код 200/CHDIR. Подробности в журнале." >&2
        exit 1
    fi

    echo "Причина 200/CHDIR — systemd не смог перейти в каталог $dir/missing."
    echo "6. Удаление временной настройки и повторный запуск"
    restore
    trap - EXIT
    sleep 2
    systemctl status "$unit" --no-pager -l
    systemctl show "$unit" -p WorkingDirectory -p Restart
    journalctl -u "$unit" -n 5 --no-pager
}

report() {
    echo "SysAdminLab. Системный монитор"
    date
    grep '^PRETTY_NAME=' /etc/os-release
    echo "1. Пользователь, группа и права"
    id "$name"
    getent passwd "$name"
    getent group "$name"
    stat -c '%A %a %U:%G %n' "$dir" "$dir/monitor.sh" "$service"

    echo "2. Пакеты и показатели системы"
    dpkg-query -W sysstat procps systemd shellcheck
    sar -V
    echo "vmstat 1 3"
    vmstat 1 3
    free -m
    df -h /
    runuser -u "$name" -- "$dir/monitor.sh" --once
    shellcheck monitor.sh lab.sh
    echo "ShellCheck прошёл без замечаний."

    echo "3. Автозапуск, состояние, процесс и перезапуск"
    systemctl is-enabled "$unit"
    systemctl is-active "$unit"
    systemctl status "$unit" --no-pager -l
    systemctl show "$unit" -p User -p Group -p Restart -p WorkingDirectory
    ps -o user,group,pid,args -p "$(systemctl show "$unit" -p MainPID --value)"

    echo "4. Записи монитора за текущий запуск"
    invocation=$(systemctl show "$unit" -p InvocationID --value)
    echo "Интервал наблюдения — 32 секунды" >&2
    sleep 32
    records=$(journalctl -u "$unit" "_SYSTEMD_INVOCATION_ID=$invocation" -n 8 --no-pager)
    echo "$records"
    if [ "$(grep -c 'load1=' <<< "$records")" -lt 3 ]; then
        echo "В журнале меньше трёх записей" >&2
        exit 1
    fi

    diagnose
    echo "Служба восстановлена, работает и включена в автозапуск."
}

case "$1" in
    install)
        install_lab
        ;;
    report)
        if ! cmp -s "$unit" "$service" || [ -e "$error" ]; then
            echo "Конфигурация службы отличается от исходной" >&2
            exit 1
        fi
        ;;
    remove)
        if ! cmp -s "$unit" "$service" || ! cmp -s monitor.sh "$dir/monitor.sh"; then
            echo "Файлы отличаются или работа не установлена" >&2
            exit 1
        fi
        systemctl disable --now "$unit"
        rm -f "$service" "$dir/monitor.sh" "$error"
        systemctl daemon-reload
        rmdir "$dir"
        userdel "$name"
        if getent group "$name" >/dev/null; then
            groupdel "$name"
        fi
        exit 0
        ;;
    *)
        echo "Использование: sudo bash lab.sh install|report|remove" >&2
        exit 1
        ;;
esac

report |& tee report.txt
