#!/bin/bash
cd /workspaces/deneme/site || exit 1
LOG=/tmp/site.log
echo "otostart: $(date)" >> $LOG
if ! (echo > /dev/tcp/127.0.0.1/3001) 2>/dev/null; then
  [ -d node_modules ] || npm install >> $LOG 2>&1
  (setsid nohup npm start >> $LOG 2>&1 &)
fi
for i in 1 2 3 4 5 6; do
  sleep 5
  gh codespace ports visibility 3001:public -c "$CODESPACE_NAME" >> $LOG 2>&1 && break
done
