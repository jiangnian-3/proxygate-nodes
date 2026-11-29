#!/data/data/com.termux/files/usr/bin/bash
# 唤醒一个休眠的 ProxyGate 实例：bash ~/proxygate-wake.sh <编号 1-10>
# 比如 bash ~/proxygate-wake.sh 7  —— 起 n7。
# FlClash 自己不会唤醒实例（它没有这种钩子），所以唤醒要手动跑这一行，
# 或者把这个脚本放进 Termux 桌面小部件（~/.shortcuts/），一点就醒。
# 实例不钉死 IP，用分桶（IP 末段 % 10 == 编号%10 的节点里按质量自动选），
# 所以唤醒不需要知道节点 IP，直接起就行。
# v2.3 改动（2026-11-29）：名单改走本机直连（vpn-csv-serve.sh 提供
# 127.0.0.1:8901/vpn.csv），不再经 FlClash；杀旧进程按二进制路径匹配。
set -e

N="${1:?用法：bash ~/proxygate-wake.sh <编号 1-10>，比如 bash ~/proxygate-wake.sh 7}"
MAIN_DIR="$HOME/proxygate"
DIR="$HOME/proxygate-n$N"
SPORT=$((1080+N))
WPORT=$((18080+N))
BUCKET=$((N % 10))
CSV_URL="http://127.0.0.1:8901/vpn.csv"
SERVE_SCRIPT_URL="https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/vpn-csv-serve.sh"

command -v python3 >/dev/null 2>&1 || pkg install -y python
cd "$HOME"

if [ ! -f "$MAIN_DIR/config.json" ]; then
  echo "主实例没跑过：先跑一次 ~/install-proxygate.sh（v5）。"
  exit 1
fi

curl -sL --max-time 30 "$SERVE_SCRIPT_URL" -o "$HOME/vpn-csv-serve.sh" || { echo "下载 vpn-csv-serve.sh 失败，检查网络。"; exit 1; }
chmod +x "$HOME/vpn-csv-serve.sh"
nohup bash "$HOME/vpn-csv-serve.sh" > "$HOME/vpn-csv-serve.log" 2>&1 < /dev/null &
OK=0
for i in $(seq 1 15); do
  sleep 2
  if curl -sf --max-time 10 "$CSV_URL" -o /dev/null; then OK=1; break; fi
done
if [ "$OK" -ne 1 ]; then
  echo "本机名单服务没起来，看日志：tail -20 ~/vpn-csv-serve.log"
  exit 1
fi

termux-wake-lock 2>/dev/null || true
mkdir -p "$DIR/data"
pkill -f "$DIR/proxygate" 2>/dev/null || true
sleep 1
rm -f "$DIR/proxygate"
ln "$MAIN_DIR/proxygate" "$DIR/proxygate" 2>/dev/null || cp "$MAIN_DIR/proxygate" "$DIR/proxygate"
chmod +x "$DIR/proxygate"
cp "$MAIN_DIR/config.json" "$DIR/config.json"
CFG="$DIR/config.json" SPORT="$SPORT" WPORT="$WPORT" BUCKET="$BUCKET" CSV_URL="$CSV_URL" python3 - <<'PYEOF'
import json, os
cfg = os.environ['CFG']
d = json.load(open(cfg))
d['socks5']['listenAddress'] = "127.0.0.1:" + os.environ['SPORT']
d['web']['listenAddress'] = "127.0.0.1:" + os.environ['WPORT']
d['sourceUrl'] = os.environ['CSV_URL']
base = '(node.countryShort === "JP" || node.countryShort === "KR") && node.score > 1000000 && node.uptimeMs > 36000000 && node.sessions < 100 && node.pingMs > 0 && node.pingMs < 50 && node.speedBps > 50000000'
d['filterExpression'] = base + ' && parseInt(node.ip.split(".")[3]) % 10 === ' + os.environ['BUCKET']
d['selectionMode'] = 'score'
d['databasePath'] = 'data/proxygate.db'
json.dump(d, open(cfg, 'w'), indent=2)
PYEOF
cd "$DIR"
PROXYGATE_WEB_LISTEN_ADDRESS="127.0.0.1:$WPORT" \
PROXYGATE_SOCKS5_LISTEN_ADDRESS="127.0.0.1:$SPORT" \
NO_PROXY="127.0.0.1,localhost" \
nohup env -u HTTP_PROXY -u HTTPS_PROXY "$DIR/proxygate" -config ./config.json > proxygate.log 2>&1 < /dev/null &
cd "$HOME"
sleep 30
ACTIVE=$(grep -o 'active node=[^ ]*' "$DIR/proxygate.log" 2>/dev/null | tail -1 || true)
echo "n$N 已唤醒：$ACTIVE，SOCKS5 127.0.0.1:$SPORT"
