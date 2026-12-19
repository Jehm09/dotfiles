#!/usr/bin/env bash
# Aviso de un evento próximo; según la acción abre el calendario del shell en ese día o se une a la reunión.
# $1 título, $2 cuerpo, $3 enlace de la reunión (puede ir vacío), $4 día (YYYY-MM-DD), $5 carpeta del shell.
title=$1 body=$2 meeting=$3 day=$4 shell=$5
actions=(-A "default=Open calendar")
[[ -n $meeting ]] && actions+=(-A "join=Join meeting")
choice=$(notify-send -a Calendar -i x-office-calendar "${actions[@]}" -- "$title" "$body")
case $choice in
    join) xdg-open "$meeting" ;;
    default) exec qs -p "$shell" ipc call calendarEvents open "$day" ;;
esac
