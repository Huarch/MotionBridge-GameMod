# 衣装 BeginPlay 隔离记录

`clothing-beginplay-isolation.patch` 是当前保留在游戏里的单文件改动记录，目标是独立衣装 Mod 的 `Scripts/events.lua`。它不属于姿势替换实现，不会由本目录自动应用。

- 原文件 SHA-256：`fe9cad68c6a0e33f0cab31f3222127ea502bc32175955b1e12aecbd74f16c554`
- 隔离文件 SHA-256：`f23129f27ac398832bb1c6a56441ccf7a4a04ac232a87593caa06561add01432`
- 修改范围：移除 BeginPlayPost 自动 Actor 类型查询，保留 LoadMap 和原按钮 bridge；既有轮询、原生保护文件未改。
- 用户反馈：本轮进房稳定，随后完成 017 诊断采样。Lua 状态此前损坏的原因尚未确认。

备份、严格单文件恢复脚本和收据保留在本地分析目录 `runtime-probe/crash-017-20261003/`；游戏里的原衣装备份位于 `FDClothingGuard-backups/guard-isolation-20261003-165300-2280ed610ae240e694411469af546969/`。恢复须先退出游戏并验证旧/新文件哈希，不能把研究 diff 自动套用到其他衣装版本。
