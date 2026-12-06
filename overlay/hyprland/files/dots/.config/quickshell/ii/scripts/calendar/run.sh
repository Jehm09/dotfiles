#!/usr/bin/env bash
# Corre calendar_sync.py y avisa a todos los procesos del shell que relean las cuentas y eventos:
# el FileView no ve archivos que no existían al arrancar (primera cuenta) y Settings, la barra y la
# ventana de calendario son procesos distintos. $1 = carpeta del shell (ii), resto = argumentos del script.
ii=$1
shift
python3 "$ii/scripts/calendar/calendar_sync.py" "$@"
status=$?
for qml in "" settings.qml calendar.qml; do
    qs -p "$ii/$qml" ipc call calendarEvents reload >/dev/null 2>&1 &
done
wait
exit $status
