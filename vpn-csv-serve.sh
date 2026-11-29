#!/data/data/com.termux/files/usr/bin/bash
# vpn-csv-serve.sh —— 直连下载 VPNGate 名单，在本机 127.0.0.1:8901 上提供，30 分钟刷新一次
# 为什么需要它（2026-11-29 实测）：经 FlClash（CF 节点）拉名单返回 200 但内容 0 字节，
# 实例拿不到名单；手机直接拉是正常的（200，1.3MB）。所以名单改走直连下载，
# 存在本机、由本机 HTTP 服务提供；实例的 sourceUrl 指到本机，不再经过 FlClash，
# 也不需要 DNS（127.0.0.1 是字面 IP，Go 不用解析）。
# 用法：bash ~/vpn-csv-serve.sh（后台常驻；重复跑不会起两个，靠 PID 文件去重）
set -e
DIR="$HOME/vpn-csv"
PIDF="$DIR/serve.pid"
mkdir -p "$DIR"

# 去重：如果已有实例在跑就退出
if [ -f "$PIDF" ]; then
  OLD=$(cat "$PIDF" 2>/dev/null || true)
  if [ -n "$OLD" ] && kill -0 "$OLD" 2>/dev/null; then
    echo "vpn-csv-serve 已在跑（PID $OLD），不重复起。"
    exit 0
  fi
fi
echo $$ > "$PIDF"

download() {
  tmp="$DIR/vpn.csv.tmp"
  if curl -s --max-time 30 "http://www.vpngate.net/api/iphone/" -o "$tmp" \
     && [ "$(wc -c < "$tmp" 2>/dev/null || echo 0)" -gt 100000 ] \
     && grep -q "^\*vpn_servers" "$tmp"; then
    mv "$tmp" "$DIR/vpn.csv"
    echo "$(date '+%F %T') 名单已更新：$(wc -c < "$DIR/vpn.csv") 字节"
    return 0
  fi
  rm -f "$tmp"
  echo "$(date '+%F %T') 名单下载失败或内容不对，保留旧文件。"
  return 1
}

# 先下一次（失败也不退出，旧文件还能用）
download || true

# 起本机 HTTP 服务（只提供 ~/vpn-csv 这一个目录）
if ! curl -sf --max-time 5 "http://127.0.0.1:8901/vpn.csv" -o /dev/null; then
  cd "$DIR"
  nohup python3 -m http.server 8901 --bind 127.0.0.1 > "$DIR/server.log" 2>&1 < /dev/null &
  sleep 1
  echo "本机名单服务已起：http://127.0.0.1:8901/vpn.csv"
fi

# 每 30 分钟刷新一次名单
while true; do
  sleep 1800
  download || true
done
