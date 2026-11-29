#!/data/data/com.termux/files/usr/bin/bash
# ProxyGate 一键安装脚本（Termux）v5.1 —— 全自动版
# v5.1 改动（2026-11-29）：杀旧进程改成按二进制路径匹配。旧的
# "proxygate -config" 模式杀不掉已跑的主实例（22:08 旧主实例占着 1080、
# 隧道已死，新进程 bind 失败退出），改成按 "$DIR/proxygate" 路径匹配，
# 不管启动参数是什么都能杀掉；也不会误杀 n1..n10（它们的路径是
# proxygate-nN/proxygate，不含 proxygate/proxygate）。
# 跑一次就全自动：写入质量优先过滤规则 + 按评分自动选节点，重启后自动拉列表、
# 自动连最好节点、自动验出口 IP；之后每 30 分钟自动刷新、按评分自动换节点、挂了自动切换，不用再管。
# 网页端口 18080（不用 8080），SOCKS5 端口 1080
# 关键：ProxyGate 是 Go 程序，它只读 /etc/resolv.conf；Termux 里这个文件不存在，
# Go 会退回 localhost DNS，所以它自己解析不了 vpngate.net。
# 但读源码证实两点：① 节点列表下载用的是普通 http.Client，会走 HTTP_PROXY 环境变量；
# ② 连节点时直接用 CSV 里的节点 IP（不解析域名），所以节点连接根本不需要 DNS。
# 因此只要把 FlClash 的本地 HTTP 代理（默认 127.0.0.1:7890）设为 HTTP_PROXY，
# 节点列表就能拉下来，proot 不需要了（proot 在这台手机上根本跑不起来）。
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
FLCLASH_PORT=7890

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

echo "--- 检查 FlClash 代理（应返回 200） ---"
if curl -sf -o /dev/null -w "%{http_code}\n" --max-time 15 -x "http://127.0.0.1:$FLCLASH_PORT" http://www.vpngate.net/api/iphone/; then
  echo "FlClash 代理通"
else
  echo "警告：FlClash 代理不通。先打开 FlClash，或把脚本里的 FLCLASH_PORT 改成你 FlClash 的混合端口。先继续启动，之后在网页里点手动刷新。"
fi

cd "$DIR"
# 只杀主实例：按二进制路径匹配（不管启动参数），不碰 n1..n10
pkill -f "$DIR/proxygate" 2>/dev/null || true
sleep 1

# config.json 是首次启动时自动生成的；没有就先跑一次生成它，再写规则
if [ ! -f config.json ]; then
  echo "首次运行，先生成 config.json..."
  PROXYGATE_WEB_LISTEN_ADDRESS="127.0.0.1:$WEB_PORT" \
  PROXYGATE_SOCKS5_LISTEN_ADDRESS="127.0.0.1:$SOCKS_PORT" \
  HTTP_PROXY="http://127.0.0.1:$FLCLASH_PORT" \
  HTTPS_PROXY="http://127.0.0.1:$FLCLASH_PORT" \
  NO_PROXY="127.0.0.1,localhost" \
  nohup "$DIR/proxygate" -config ./config.json > proxygate.log 2>&1 < /dev/null &
  sleep 5
  echo "--- 首次生成的网页密码（只显示这一次，记下来） ---"
  grep "generated first-run web password" proxygate.log || echo "没找到密码行，看完整日志"
  pkill -f "$DIR/proxygate" 2>/dev/null || true
  sleep 1
fi

# 写入全自动规则：质量优先（评分/在线时长/负载当门槛），速度只当底线；自动排序按评分
echo "--- 写入全自动规则（质量优先、速度其次） ---"
python3 - <<'PYEOF'
import json
p = 'config.json'
d = json.load(open(p))
d['filterExpression'] = '(node.countryShort === "JP" || node.countryShort === "KR") && node.score > 1000000 && node.uptimeMs > 36000000 && node.sessions < 100 && node.pingMs > 0 && node.pingMs < 50 && node.speedBps > 50000000'
d['selectionMode'] = 'score'
json.dump(d, open(p, 'w'), indent=2)
print('filterExpression =', d['filterExpression'])
print('selectionMode =', d['selectionMode'])
PYEOF

PROXYGATE_WEB_LISTEN_ADDRESS="127.0.0.1:$WEB_PORT" \
PROXYGATE_SOCKS5_LISTEN_ADDRESS="127.0.0.1:$SOCKS_PORT" \
HTTP_PROXY="http://127.0.0.1:$FLCLASH_PORT" \
HTTPS_PROXY="http://127.0.0.1:$FLCLASH_PORT" \
NO_PROXY="127.0.0.1,localhost" \
nohup "$DIR/proxygate" -config ./config.json > proxygate.log 2>&1 < /dev/null &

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
