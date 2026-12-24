#!/usr/bin/env bash
# Upcoming event notice; depending on the action it opens the shell calendar on that day or joins the meeting.
# $1 title, $2 body, $3 meeting link (may be empty), $4 day (YYYY-MM-DD), $5 shell folder.
title=$1 body=$2 meeting=$3 day=$4 shell=$5
actions=(-A "default=Open calendar")
[[ -n $meeting ]] && actions+=(-A "join=Join meeting")
choice=$(notify-send -a Calendar -i x-office-calendar "${actions[@]}" -- "$title" "$body")
case $choice in
    join) xdg-open "$meeting" ;;
    default) exec qs -p "$shell" ipc call calendarEvents open "$day" ;;
esac
