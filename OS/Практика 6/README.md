# Практическая работа № 6. SysAdminLab

Служба `os-course-monitor.service` каждые 15 секунд записывает в журнал systemd время, среднюю нагрузку за минуту, доступную память, свободный swap и свободное место на корневой файловой системе. Объёмы указаны в КиБ.

## Установка

На отдельной виртуальной машине Ubuntu или Debian с systemd из каталога проекта выполняется команда

```bash
sudo bash lab.sh install
```

Скрипт устанавливает sysstat, procps и ShellCheck, создаёт системного пользователя и группу `osmon-162203`, включает автозапуск и формирует `report.txt`. Интерактивный вход отключён. Каталог службы и монитор имеют права `750` и владельца `root:osmon-162203`, файл службы — `644` и `root:root`.

## Проверка

```bash
sudo -u osmon-162203 /opt/os-course-monitor/monitor.sh --once
systemctl is-enabled os-course-monitor.service
systemctl status os-course-monitor.service --no-pager
sudo journalctl -u os-course-monitor.service -n 15 --no-pager
```

## Диагностика

При установке и повторном формировании отчёта скрипт временно задаёт несуществующий рабочий каталог и отключает автоматический перезапуск. Ожидаемый код ошибки — `200/CHDIR`. После удаления временной настройки скрипт перезапускает службу и повторно проверяет её состояние. В штатном режиме после сбоя служба перезапускается через 5 секунд.

Повторное формирование отчёта с диагностикой

```bash
sudo bash lab.sh report
```

## Остановка и запуск

```bash
sudo systemctl stop os-course-monitor.service
sudo systemctl start os-course-monitor.service
```

## Удаление службы, пользователя и группы

```bash
sudo bash lab.sh remove
```
