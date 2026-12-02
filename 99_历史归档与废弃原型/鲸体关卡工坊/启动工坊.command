#!/bin/zsh
cd "${0:A:h}" || exit 1
if curl -fsS http://127.0.0.1:8130/index.html 2>/dev/null | grep -q WhaleForge; then
  open "http://127.0.0.1:8130/"
  exit 0
fi
python3 -m http.server 8130 --bind 127.0.0.1 &
server_pid=$!
for attempt in {1..30}; do
  if curl -fsS http://127.0.0.1:8130/index.html 2>/dev/null | grep -q WhaleForge; then
    open "http://127.0.0.1:8130/"
    wait "$server_pid"
    exit $?
  fi
  if ! kill -0 "$server_pid" 2>/dev/null; then
    print '端口 8130 已被占用，无法启动工坊。'
    exit 1
  fi
  sleep 0.1
done
print '工坊服务未能启动。'
kill "$server_pid" 2>/dev/null
exit 1
