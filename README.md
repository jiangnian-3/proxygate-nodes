# proxygate-nodes

FlClash 订阅：VPNGate 家宽节点前十（质量优先排行，自动更新）。

## 订阅地址（FlClash 里添加订阅就贴这个）

```
https://raw.githubusercontent.com/jiangnian-3/proxygate-nodes/main/nodes.yaml
```

## 这是什么

- 名单每小时从 VPNGate 官方列表重拉，按质量优先排行：评分 100 万以上、在线 10 小时以上、
  会话不到 100、延迟 50ms 以内、速度 50Mbps 以上；按评分排，速度其次。
- 订阅里的 10 个节点不是直连地址，是手机上 10 个 ProxyGate 实例的 SOCKS5
  前端（127.0.0.1:1081-1090），每个实例钉住一个节点。FlClash 本身连不了
  VPNGate（没有 OpenVPN），必须经 ProxyGate 中转。
- 所以只加订阅不够，手机上还要跑 10 个实例（脚本见下）。前十变了就重跑脚本重新钉。

## 手机上跑 10 个实例

先跑主实例脚本（v5），再跑 10 节点脚本（两个脚本链接由 N 给，过期找 N 再发）。

## 自动更新

本仓库的 `nodes.yaml` 每 6 小时由定时任务重算重推。排行变了之后，
手机上重跑一次 10 节点脚本，把实例重新钉到新的前十。
