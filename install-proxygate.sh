#!/data/data/com.termux/files/usr/bin/bash
# ProxyGate 一键安装脚本（Termux）v5.2 —— 全自动版
# v5.2 改动（2026-11-29）：名单改走本机直连。经 FlClash（CF 节点）拉名单返回
# 200 但内容 0 字节，实例拿不到名单；手机直接拉是正常的（200，1.3MB）。所以
# 名单由 vpn-csv-serve.sh 直连下载、存在本机、经 127.0.0.1:8901 提供；主实例
# 的 sourceUrl 指到本机，不再经过 FlClash，也不需要 DNS（127.0.0.1 是字面 IP）。
# v5.1 改动：杀旧进程改成按二进制路径匹配（旧的 "proxygate -config" 模式杀不掉
# 已跑的主实例，改成按 "$DIR/proxygate" 路径匹配；不会误杀 n1..n10）。
# 跑一次就全自动：写入质量优先过滤规则 + 按评分自动选节点，重启后自动拉列表、
# 自动连最好节点、自动验出口 IP；之后每 30 分钟自动刷新、按评分自动换节点、挂了自动切换，不用再管。
# 网页端口 18080（不用 8080），SOCKS5 端口 1080
# 关键：名单不再经 FlClash 拉（CF 节点返回空内容），改由 vpn-csv-serve.sh
# 直连下载、存在本机、经 127.0.0.1:8901 提供；sourceUrl 指到本机。
# 连节点时直接用 CSV 里的节点 IP（不解析域名），所以节点连接不需要 DNS；
# 拉名单走本机字面 IP，也不需要 DNS。proot 不需要（这台手机上跑不起来）。
# 注意：主实例用绝对路径启动，pkill 只认主实例自己的命令行，不会误杀
# proxygate-n1..n10 那 10 个实例（各有自己的命令行路径）。
# 用法：bash install-proxygate.sh；重复跑会重启服务，配置和节点数据保留
set -e

URL="https://github.com/ExpTechTW/proxygate/releases/download/v0.0.7/proxygate_0.0.7_linux_arm64.tar.gz"
SHA="fd556a996697b2e53fca1f489458c4e0b2e6bf343e54c39d1e260c37a46632d4"
TGZ="$HOME/proxygate_0.0.7_linux_arm64.tar.gz"
DIR="$HOME/proxygate"
WEB_PORT=18080
SOCKS_PORT=1080
CSV_URL="http://127.0.0.1:8901/vpn.csv"
SERVE_SCRIPT_URL="https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/vpn-csv-serve.sh"

command -v curl >/dev/null 2>&1 || pkg install -y curl
cd "$HOME"

if [ ! -f "$TGZ" ] || ! echo "$SHA  $TGZ" | sha256sum -c - >/dev/null 2>&1; then
  echo "下载 ProxyGate..."
  curl -LO "$URL"
fi
echo "$SHA  $TGZ" | sha256sum -c -
echo "校验通过"

mkdir -p "$DIR"
tar -xzf "$TGZ" -C "$DIR"
chmod +x "$DIR/proxygate"

termux-wake-lock 2>/dev/null || true

echo "--- 确保本机名单服务在跑（直连下载，不走 FlClash） ---"
curl -sL --max-time 30 "$SERVE_SCRIPT_URL" -o "$HOME/vpn-csv-serve.sh" || { echo "下载 vpn-csv-serve.sh 失败，检查网络。"; exit 1; }
chmod +x "$HOME/vpn-csv-serve.sh"
nohup bash "$HOME/vpn-csv-serve.sh" > "$HOME/vpn-csv-serve.log" 2>&1 < /dev/null &
sleep 3
if ! curl -sf --max-time 10 "$CSV_URL" -o /dev/null; then
  echo "本机名单服务没起来，看日志：tail -20 ~/vpn-csv-serve.log"
  exit 1
fi
echo "本机名单服务通：$CSV_URL"

cd "$DIR"
# 只杀主实例：按二进制路径匹配（不管启动参数），不碰 n1..n10
pkill -f "$DIR/proxygate" 2>/dev/null || true
sleep 1

# config.json 是首次启动时自动生成的；没有就先跑一次生成它，再写规则
if [ ! -f config.json ]; then
  echo "首次运行，先生成 config.json..."
  PROXYGATE_WEB_LISTEN_ADDRESS="127.0.0.1:$WEB_PORT" \
  PROXYGATE_SOCKS5_LISTEN_ADDRESS="127.0.0.1:$SOCKS_PORT" \
  NO_PROXY="127.0.0.1,localhost" \
  nohup env -u HTTP_PROXY -u HTTPS_PROXY "$DIR/proxygate" -config ./config.json > proxygate.log 2>&1 < /dev/null &
  sleep 5
  echo "--- 首次生成的网页密码（只显示这一次，记下来） ---"
  grep "generated first-run web password" proxygate.log || echo "没找到密码行，看完整日志"
  pkill -f "$DIR/proxygate" 2>/dev/null || true
  sleep 1
fi

# 写入全自动规则：质量优先（评分/在线时长/负载当门槛），速度只当底线；自动排序按评分
echo "--- 写入全自动规则（质量优先、速度其次） ---"
CSV_URL="$CSV_URL" python3 - <<'PYEOF'
import json, os
p = 'config.json'
d = json.load(open(p))
d['sourceUrl'] = os.environ['CSV_URL']
d['filterExpression'] = '(node.countryShort === "JP" || node.countryShort === "KR") && node.score > 1000000 && node.uptimeMs > 36000000 && node.sessions < 100 && node.pingMs > 0 && node.pingMs < 50 && node.speedBps > 50000000'
d['selectionMode'] = 'score'
json.dump(d, open(p, 'w'), indent=2)
print('sourceUrl =', d['sourceUrl'])
print('filterExpression =', d['filterExpression'])
print('selectionMode =', d['selectionMode'])
PYEOF

PROXYGATE_WEB_LISTEN_ADDRESS="127.0.0.1:$WEB_PORT" \
PROXYGATE_SOCKS5_LISTEN_ADDRESS="127.0.0.1:$SOCKS_PORT" \
NO_PROXY="127.0.0.1,localhost" \
nohup env -u HTTP_PROXY -u HTTPS_PROXY "$DIR/proxygate" -config ./config.json > proxygate.log 2>&1 < /dev/null &

echo "--- 等节点连上（最多 90 秒） ---"
ACTIVE=""
for i in $(seq 1 18); do
  sleep 5
  ACTIVE=$(grep -o 'active node=[^ ]* country=[A-Z]* protocol=[a-z_]*' proxygate.log 2>/dev/null | tail -1 || true)
  if [ -n "$ACTIVE" ]; then break; fi
done
grep -o 'stored [0-9]* filtered nodes' proxygate.log 2>/dev/null | tail -1 || true
if [ -n "$ACTIVE" ]; then
  echo "已连上：$ACTIVE"
else
  echo "还没连上，看日志："
  tail -15 proxygate.log
fi

if [ -n "$ACTIVE" ]; then
  echo "--- 自动验出口 IP ---"
  curl -s -m 20 -x "socks5h://127.0.0.1:$SOCKS_PORT" "http://ip-api.com/json/?fields=status,country,isp,org,hosting,proxy,query" || echo "出口验证失败，稍后手动验"
  echo
fi

echo "---"
echo "网页: http://127.0.0.1:$WEB_PORT  账号 admin，密码见上面日志"
echo "SOCKS5: 127.0.0.1:$SOCKS_PORT"
echo "之后全自动：每 30 分钟刷新列表、按评分自动选节点、节点挂了自动切换，不用再管。"
