# 全目标采样的骨骼映射

`all_contact_sampling_enabled=true` 时，接触几何按游戏版本、角色骨架和附肢声明，不按动作 ID、动作分类或准备／正式／结束阶段选择骨骼、接触部位或固定坐标。

- `data/contact_reference_rig_catalog.lua`：独立的异形资源身份和参考骨链；Playtest 另保留已有的三个人形女性参考链。
- `data/target_frame_catalog.lua`：每类目标角色的接触表面骨骼及构造方式。
- `data/body_plane_catalog.lua`：参考身体的平面骨骼。
- `core/skeleton_catalog.lua`：版本内的角色资源匹配、主身体组件与动画实例绑定规则。
- `core/generic_hanime_probe.lua`：从当前实例逐帧读取骨骼变换。

Demo 的独立清单有 10 类异形、11 条参考骨链；Playtest 有 18 类、20 条。Hound 的尾部与舌部分别声明；Playtest Lloigor 的两条附肢分别声明。不能因为某条附肢在旧动作表里出现次数更多就只保留它。

Sylph 的 `Drill3 → Drill3_0` 约 8.0054 cm 只到伸缩杆关节，不能当作网格杆尖。Playtest 原生 Mesh_Sylph LOD0 的远端顶点由 `Drill3_0` 刚性加权，骨骼局部位置为 `(18.558635, 0.025395, 0.000028)` cm。采样端使用该骨骼当前世界变换和 Scale3D 计算杆尖，逐帧输出 `referenceTipPositionMeters`；缺少缩放时不以固定长度代替。原始骨骼位置保留。此参考仍仅声明 L0，不指定阴道或肛门目标；Demo 保留其独立定义。

全目标模式不再加载旧的非人动作输出表、Demo 动作校准表、Sylph 动作表或女性组合动作表。`all_contact_sampling_enabled=false` 的旧模式仍保留原来的按动作配置行为。配置模式切换沿用 Mod 完整重载流程。

Playtest Skorpios 使用 `Tail001_M → tail14` 的实时起末点确定直线参考轴。2026-12-01 的 Anya／Ghast／Skorpios 录制中，旧 `Tail001_M → Tail002_M` 根部短节与起末点方向相差 87.25–94.14°，会把参考段指向另一侧。仅替换方向骨后，同一 65 帧由全部 `outside_distance` 变为全部 `contact`；未扩大距离阈值。该结果是录制回放证据，不代表所有弯曲姿态或硬件验收已完成。

实验进入／退出、有效实例、同一实验中的参与者绑定、主身体组件和动画实例等门控保留。移除动作名依赖不代表可以采集实验外角色或使用辅助网格代替动画主身体。

## 证据范围

本次独立表迁移的是已有骨链声明，未重新判定每一条附肢的接触用途，未新增实机校准结论。清单的 `evidenceStatus` 明确保留待运行时校准状态。旧声明中仅有算法扫描依据的候选仍是候选，不因移入独立表而获得更高可信度。

本次本地可读取的 Demo Byakhee、DeepOne、Hound、Lloigor 导出骨架通过了骨名存在和参考起点／方向／末端的父子链核对。其余声明没有在本次重新获得导出骨架核对；Playtest 和 VR 也没有新增实机验证。

集中验证覆盖：旧动作表无法加载时两版清单仍可解析、未知动作和阶段下逐帧读取新位置、独立附肢保留、Sylph 长度与轴范围、迁移前后接触几何一致、旧模式动作配置可解析，以及原有实验生命周期门控。软件检查不代表真实画面接触、硬件运动或旋转校准通过。

## 转圈接触的有限通道

Demo Alet／Erika，以及已有相同外侧标记映射的 Playtest Alet，额外声明 `contactInteriorBone = "M_Gen"`。入口的外侧中点与内部目标骨共同构成有限接触段；MotionBridge 用该段与参考骨段的最短距离判断接触。L0、平移和旋转仍从原入口几何计算，不把信号位置替换成内部目标点。

该字段只描述骨架，不按动作名称启用。接触半径、最大距离、释放时限和实验门控未放宽。任一必需端点缺失时不回退到其他点。其他 Playtest 角色（包括 ADA）继续使用各自原有声明。

本次 Demo Erika 转圈采样的 2,822 帧回放中，原逻辑出现 287 次路由模式变化、38 帧释放；加入明确的内部目标骨声明后，全部保持阴道接触并继续输出测得动作。此结论仅覆盖该录制回放，尚无 Playtest／VR／硬件的新运行结论。

## 弯曲中心线、独立物理尺度与 RMF 局部坐标系（Playtest 0.19.0）

- **有限折线中心线（`referenceChainBones`）**：经解包 Playtest 骨架资产核对，全部 18 类非人类（含 `Hound` 3 条、`Lloigor` 2 条、`GreatRaceofYith` 4 条附肢）及人类男性（`MeshMaleB_Skeleton`：`Penis01 → Penis03 → Penis05 → Penis07 → Penis09`）已声明 4–5 节点有序中心线；`Sylph` 刚性钻头保留 `Drill3 → Drill3_0` 与实测末端偏移。任意可选中间节点缺失时，MotionBridge 自动退回 `origin → tip` 两点直线。
- **独立物理尺度与首帧 1:1 响应**：非人类附肢统一声明独立的 `referenceRadiusMeters`、`referenceAxialSpanMeters = 0.18` 与 `referenceLateralSpanMeters`（0.10–0.14 m），并切为 `normalization = "reference_length"`。接触检测仍使用完整折线弧长，L0 映射则以首次接触弧长点为锚点按 18 cm 固定物理跨度 1:1 响应（边界自动平滑平移，增益放大大权交还 UI 的偏好行程开关）。
- **RMF 旋转试点**：具备验证身体平面的 `DeepOne` 与 `Ghast` 试点启用 5 轴（`L0/L1/L2/R1/R2`），`R0` 保持关闭待实机标定。
- **Spool 轮换保活**：64 MiB spool 文件轮换时保留当前 `sessionId` 与递增 `frameSequence`，避免长时间实验途中触发重置。
