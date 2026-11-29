#!/data/data/com.termux/files/usr/bin/bash
# ProxyGate ×10 节点版（Termux）v4.3 —— 给 FlClash 订阅用的 10 个节点
# FlClash 本身连不了 VPNGate（它没有 OpenVPN），节点只能由 ProxyGate 中转。
# 所以这里起 N 个 ProxyGate 实例，各占一个 SOCKS5 端口（1081-1090），
# FlClash 里就能看到 10 个节点，随便挑、自动测速切换。
# 主实例（1080，自动选最好节点）不动。10 个实例的网页密码和主实例一样（admin）。
#
# 只跑几个、其余休眠：默认只跑前 3 个（省电），其余实例停着不占资源。
# 想跑几个就传几个：bash install-proxygate-10.sh 5   就跑前 5 个。
# 唤醒某一个休眠的：bash ~/proxygate-wake.sh <编号>，比如 bash ~/proxygate-wake.sh 7。
# FlClash 自己不会唤醒实例（它没有这种钩子），所以唤醒要手动跑一行命令，
# 或者把 proxygate-wake.sh 放进 Termux 桌面小部件，一点就醒。
#
# 分节点不用钉死 IP，改用“分桶”：实例 n 只在 IP 末段 % 10 == n%10 的节点里
# 按质量自动选最好的。原因（2026-11-29 实测）：VPNGate 的 API 每次返回的名单
# 都不一样，相隔几秒两次拉取只重合 7/96 个节点；钉死某个 IP 时，那个 IP 很
# 可能不在这次拉到的名单里，实例就 0 个候选、永远连不上（n1-n3 就是这么空的）。
# 分桶后只要桶里还有一个节点在名单里，实例就能连上；10 个桶互不重叠，
# 各实例连的节点不会撞车。FlClash 里的名字是通用的“家宽节点1-10”，
# 具体连上哪个节点看脚本输出、或实例网页 127.0.0.1:1808n。
#
# v4.3 改动（2026-11-29）：名单改走本机直连。经 FlClash（CF 节点）拉名单返回
# 200 但内容 0 字节，实例拿不到名单；手机直接拉是正常的（200，1.3MB）。所以
# 名单由 vpn-csv-serve.sh 直连下载、存在本机、经 127.0.0.1:8901 提供；实例的
# sourceUrl 指到本机，不再经过 FlClash，也不需要 DNS（127.0.0.1 是字面 IP）。
# 杀旧进程按二进制路径匹配（旧的 "proxygate -config" 模式杀不掉已跑的实例）。
#
# 用法：bash install-proxygate-10.sh [个数，默认 3]
set -e

MAIN_DIR="$HOME/proxygate"
BASE="$HOME/proxygate-n"
CSV_URL="http://127.0.0.1:8901/vpn.csv"
SERVE_SCRIPT_URL="https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/vpn-csv-serve.sh"
COUNT=10
RUN="${1:-3}"

command -v python3 >/dev/null 2>&1 || pkg install -y python
cd "$HOME"

if [ ! -f "$MAIN_DIR/config.json" ]; then
  echo "主实例没跑过：先跑一次 ~/install-proxygate.sh（v5），再跑这个脚本。"
  exit 1
fi

echo "--- 确保本机名单服务在跑（直连下载，不走 FlClash） ---"
curl -sL --max-time 30 "$SERVE_SCRIPT_URL" -o "$HOME/vpn-csv-serve.sh" || { echo "下载 vpn-csv-serve.sh 失败，检查网络。"; exit 1; }
chmod +x "$HOME/vpn-csv-serve.sh"
nohup bash "$HOME/vpn-csv-serve.sh" > "$HOME/vpn-csv-serve.log" 2>&1 < /dev/null &
echo "等本机名单服务起来（最多 30 秒，服务要先直连下载名单再起）..."
OK=0
for i in $(seq 1 15); do
  sleep 2
  if curl -sf --max-time 10 "$CSV_URL" -o /dev/null; then OK=1; break; fi
done
if [ "$OK" -ne 1 ]; then
  echo "本机名单服务没起来，看日志：tail -20 ~/vpn-csv-serve.log"
  exit 1
fi
echo "本机名单服务通：$CSV_URL"

termux-wake-lock 2>/dev/null || true

echo "--- 起前 $RUN 个实例（分桶选节点），其余休眠 ---"
for i in $(seq 1 $COUNT); do
  DIR="$BASE$i"
  SPORT=$((1080+i))
  WPORT=$((18080+i))
  BUCKET=$((i % 10))
  if [ "$i" -gt "$RUN" ]; then
    pkill -f "$DIR/proxygate" 2>/dev/null || true
    echo "n$i: 休眠（没起，需要时 bash ~/proxygate-wake.sh $i）"
    continue
  fi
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
  echo "n$i: 在跑，SOCKS5 127.0.0.1:$SPORT，网页 127.0.0.1:$WPORT（桶 $BUCKET）"
done

echo "--- 等 $RUN 个实例连上（约 60 秒） ---"
sleep 60
for i in $(seq 1 $RUN); do
  DIR="$BASE$i"
  ACTIVE=$(grep -o 'active node=[^ ]*' "$DIR/proxygate.log" 2>/dev/null | tail -1 || true)
  FILTERED=$(grep -o 'stored [0-9]* filtered nodes' "$DIR/proxygate.log" 2>/dev/null | tail -1 || true)
  echo "n$i: $ACTIVE（$FILTERED）"
done

echo "---"
echo "$RUN 个实例在跑（SOCKS5 1081-$((1080+RUN))），其余休眠，主实例 1080 不动。"
echo "想跑几个就重跑本脚本带个数，如 bash install-proxygate-10.sh 5。"
echo "唤醒某一个休眠的：bash ~/proxygate-wake.sh <编号>，比如 bash ~/proxygate-wake.sh 7。"
