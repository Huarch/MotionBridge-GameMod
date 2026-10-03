# 进度记录：Playtest 姿势共享

记录日期：2026-10-03，Asia/Hong_Kong。状态：**按用户要求暂存，已从游戏目录移除；未实现角色替换**。

## 已确定的设计与编号

- 选择实验时只替换原始主女性，用当前操作的女性角色；保留其他参与者和原动画。
- 优先从当前 Playtest 解包内容取证，剩余未知项才用实机诊断。
- 卡面 **No.801「舔睾侍奉」**对应内部 **CardID 482 / AnimID 553**，原参与者为 Galatea 和 TchoTcho。
- 卡面 **No.815「踩凳子后入」**对应内部 **CardID 496 / AnimID 567**。
- 卡面编号来自 `TTranslationHCard_New.CodeID` 与本地名称拼接，内部 CardID 不能直接当作界面编号，也不能用固定算式换算。

## 已取得的证据

| 范围 | 已证实内容 | 仍不代表 |
| --- | --- | --- |
| 当前角色来源 | 015 与 017 桌面采样获得 YanShi，原生 role ID 32；Avatar 与其现有 AC_Suit 来源关联成立 | 全部女性、VR 或完整设置可复制 |
| 017 选卡 | CardID 482 已直接读取，选卡 generation 1 | 该 generation 与异步正式生成已经绑定 |
| 017 生成观察 | MinHook 三个返回码均为 0；5 对原生生成观察，包括预览 3 对及正式 2 对；正式 Galatea/TchoTcho 生成确实发生 | 原始 source ordinal、所属玩家、主女性替换许可已证明 |
| 正式播放 | OnHCheckPlayHCard、OnHPrePlayHCard、Server_PlayHCard、OnRep_CardID 均有记录 | Lua 采样时正式关系图已完整解析 |
| 017 协议修复 | 新增选卡观察不再把未知字段写成 JSON null；actor/formal 采样已越过原先解析失败 | 后续设置读取也已完成 |
| 设置读取 | 原生完整值读取已启动，确切阻点为纹身图片软引用 `F_TattooValue.Img` | 可以跳过该字段后宣称完整 |

017 本轮冻结记录：3,328 行，1,652 对 pre/post，11 条 construction、5 对 native spawn、1 条选卡元数据和1次采样。记录有 388 条丢弃计数，不能宣称覆盖了全部调用。

六轮冻结 manifest SHA-256：`a84dbc74cf31d6365f0e30da2509b5349d9fb2bf9fbf67f19e20ed7d8ba9bd89`。该 manifest 的 17 个实际文件已核对；另记录 13 份安装 Lua 哈希。

## 尚未完成的技术点

1. **软引用只读支持。** 可达路径为 `CustomData/F_DataFemale.DoodleTattoo[]/F_TattooValueInfo.TattooValue.Img`，类型是 `SoftObjectProperty`。当前原生 reader 明确拒绝，没有输出完整设置。SDK 的 soft pointer `Get/IsValid/IsPending` 可能解析资源并修改缓存，不能用于本项目只读采集。需要证明当前游戏的布局，严格检查反射、元素尺寸及边界后再做宿主投影；不能直接套用 SDK 最大存储尺寸。
2. **拒绝响应协议。** 原生拒绝响应仍包含 `values:null`，旧 `value_json.lua` 因此再次拒绝，掩盖原生的 unsupported-leaf 原因。私有回放已证明仅省略该值可解决解码问题，但下一版还必须同步 Lua 拒绝分支保留原因/原文哈希，以及 collector 的拒绝归档契约。24 项分析检查已完成，修复尚未应用。不要放宽正常 ready 响应验证。
3. **正式关系路径。** 当前 Lua 在读取 `Room.ClientHManager` 与 `Room.HPerformer` 后提前返回 `no_existing_formal_relationship`。当前 usmap 确有这些属性及后续 `hManager/MyHPerformer/RoomxManager`，但没有 live offset、目标类或有效值。应拆分早期拒绝原因并核对解包正式路由。正式生成已经被捕获，不能归因于用户没有启动实验。
4. **换人条件与引擎调用。** 当前操作角色来源、原始主女性、局部拥有者以及异步生成归属需分别证明。原始 source slot 0 不能用成功生成列表顺序代替。引擎设置构造/生命周期/复制/应用 ABI 尚未验证，角色替换入口未实施。
5. **效果。** 换人后的动画、骨架兼容、接触位置、衣装、物理及 VR 均未测试。

## 本轮进房崩溃与隔离

安装 017 后曾出现桌面进房 Fatal Error。该次转储中**没有加载 `fd_pose_trace.dll`**，故本次未执行 017 的生成拦截、选卡序列化或完整设置读取。崩溃栈为 UE4SS Actor BeginPlayPost 回调中的 Lua userdata 成员查找。

从转储恢复的活跃 Lua 函数，定义于 104–113 行，40 条指令、160 字节，与衣装 Mod `events.lua` 内的 Actor 类型遍历函数逐字节一致，两位代理独立核对。该定位证明失败时正在执行哪项回调；Lua 状态此前为何损坏仍未知。

已用单文件隔离版关闭衣装 Mod 的 BeginPlay 自动查询，保留其 LoadMap 监听、按钮代理、既有轮询和原生衣装保护。用户进房稳定性测试反馈“没问题”，随后 017 实验诊断完成。只有这轮稳定结果，未证明长期稳定或消除了 Lua 损坏初因。用户停止姿势共享时保留此衣装修正。

## 停止与恢复工作

- 外部诊断采集器已停止，所有代理的新功能调查已停止。
- 游戏目录中的 `ue4ss/Mods/fd_pose_trace` 已整体移出；`FDPoseTrace-backups` 也移到游戏目录之外。移出的 132 个文件逐项核对一致，共享 `mods.txt` 和衣装修正未改。
- 当前仅把源码与进度记录提交到本地 Git，不发布、不推送、不再要求游戏测试。
- 恢复工作时先读本记录和六轮报告；完善软引用与拒绝响应协议，再核对正式关系和局部主位。完成可审查候选后才重新安装并安排测试，不能把此暂存快照当作可用的姿势共享 Mod。
