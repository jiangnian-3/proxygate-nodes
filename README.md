# proxygate-nodes

ProxyGate ×10 节点：给 FlClash 订阅用的 10 个 VPNGate 节点，外加主实例一键脚本。

## 文件

| 文件 | 说明 |
|---|---|
| `install-proxygate.sh` | 主实例一键脚本（v5.1）：起一个 ProxyGate 主实例，SOCKS5 127.0.0.1:1080，网页 127.0.0.1:18080，质量优先、按评分自动选节点 |
| `install-proxygate-10.sh` | 10 个节点实例一键脚本（v4.2）：起 N 个 ProxyGate 实例，各占 SOCKS5 端口 1081–1090，默认跑前 3 个、其余休眠 |
| `proxygate-wake.sh` | 唤醒一个休眠的实例：`bash ~/proxygate-wake.sh <编号 1-10>` |
| `nodes.yaml` | FlClash 订阅：10 个通用节点（家宽节点1–10，对应 1081–1090），`apikey.casa` 直连 |

## 订阅地址（FlClash 里添加）

```
https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/nodes.yaml
```

## 脚本下载（Termux 里跑，链接固定不变，改版后重新 curl 同一条就行）

```
curl -L -o ~/install-proxygate.sh "https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/install-proxygate.sh"
```

```
curl -L -o ~/install-proxygate-10.sh "https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/install-proxygate-10.sh"
```

```
curl -L -o ~/proxygate-wake.sh "https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/proxygate-wake.sh"
```

```
chmod +x ~/install-proxygate.sh ~/install-proxygate-10.sh ~/proxygate-wake.sh && ~/install-proxygate.sh && ~/install-proxygate-10.sh 3
```

## 节点怎么分

不钉死 IP，改用“分桶”：实例 n 只在 IP 末段 % 10 == n%10 的节点里按质量自动选最好的。VPNGate 的 API 每次返回的名单都不一样，钉死某个 IP 时那个 IP 很可能不在名单里，实例就 0 个候选、连不上；分桶后只要桶里还有一个节点在名单里就能连上，10 个桶互不重叠，不会撞车。

节点过滤：日本/韩国、评分 > 1,000,000、在线 > 10 小时、会话 < 100、ping 0–50ms、速度 > 50Mbps；按评分自动选，质量优先、速度其次。

## 说明

- FlClash 本身连不了 VPNGate（没有 OpenVPN），节点由 ProxyGate 中转。
- 主实例 1080 不动；10 个实例的网页密码和主实例一样（admin）。
- FlClash 自己不会唤醒实例，唤醒要手动跑 `proxygate-wake.sh`，或放进 Termux 桌面小部件。
