# Playtest 全目标实验绑定

Playtest 的实验进入和退出沿用旧版 `db4237a` 的 `local_player_action_gate.lua`：原生 `OnLocalPlayerActionChanged` 回调的第 3 个参数中，2／4 进入，0 退出，换世界清空状态。此逻辑未套用 Demo 的实验状态，也未改回动作名称识别。

2026-11-11 实机单人房确认当前关系为：`performer.Owner` → 本地 RoomManager → `ClientHManager.hManager` → `MyHPerformer`，并由 `controller.RoomxManager` 指回同一本地 RoomManager。`room.HPerformer` 和 `client.Room` 为空，不是必需的互指关系。此前额外要求这两个字段导致 `performer_not_current`、零参与者和桌面待机。

`performer.AnimInstanceList` 包含角色和同步道具。游戏的原生 `ItemCharacter == true` 标记明确道具：道具仍保留在当前场景成员表并检查有效实例、世界、Owner 和分类，但不读取骨骼、不要求角色主网格，也不发送为接触参与者。其他对象必须解析到已知角色的主身体，未知角色不能借用道具排除规则。道具或角色在读取期间换组同样使整个采样作废。

角色主网格、动画实例就绪、组件归属、网格身份、完整角色组、当前控制器、远程实例排除、换世界和退出门控继续保留。缺失的第三个角色仍会阻断采样；已明确标记的脚铐、手铐和家具不会阻断其余角色。

验证：71 项实际绑定器／检测器／采样器断言通过。Playtest Desktop 当前 Alet／MaleB 实验中，修复后进入 active，持续输出 Alet 35 骨和 MaleB 11 骨；桌面界面确认“数据流在线／动作运行中”。这不等于其他房间、VR、多人的所有情形或硬件已验证。临时关系和主身体诊断已从安装文件移除。

## 异种主身体绑定与骨架补查

此前新实例绑定器只给 Ghoul／TchoTcho 配了主组件名，其余多数异种虽然能按资源识别，却没有可供 `primary_components_from_actor()` 读取的字段，因此显示待机。当前从本版 UE5.7 映射补齐 18 类异种的准确原生 Actor 类型、普通／透明身体字段；骨架资源名称不再被当作组件字段名称猜测。`Guge`／`Mesh_Guge`、Drone／Shaggai、Tentacle／GreatRaceofYith 等别名也按准确的原生类绑定。DickCap 和 POV 不在主身体列表。

两个身体均存在时，由该组件自身当前的已知 AnimBP 实例消除歧义；两个都符合时继续等待，不靠可见性、距离或角色名称选择。真实 Catalog 与绑定器对 18 类异种、两种身体模式、辅助网格排除和双主身体歧义的集中检查通过；新异种绑定尚需更新后的游戏运行确认。

同时独立核对本版 18 类异种的 19 个原生网格和 10 类女性骨架。Hound 补入 Knot 参考段；Skorpios／Shantak 修正不存在的方向骨。10 类女性入口改为各自的外侧成对标记、内部 gen 接触段和原生刚性轴。Talon 左右编号反向，ADA 的侧向轴符号也独立处理。未按动作或阶段指定目标坐标；半径、释放时限及设备解锁状态均未改变。
