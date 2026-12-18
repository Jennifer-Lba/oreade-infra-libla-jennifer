#!/bin/bash
# Sonde la VIP toutes les 0,5 s : heure, code HTTP, noeud qui repond.
# Une ligne contenant " 000" = sonde en echec.
URL=${1:-http://192.168.56.100/}
while true; do
  r=$(curl -s -o /dev/null --max-time 1 -w '%{http_code} %header{x-served-by}' "$URL")
  printf '%s %s\n' "$(date +%T.%3N)" "$r"
  sleep 0.5
done
