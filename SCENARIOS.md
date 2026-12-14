# 场景配装的数据与换装规则

## 2026 年 12 月 14 日的本地核对

| 数据 | 读取方式 | 用途与边界 |
| --- | --- | --- |
| 游戏内的天赋栏和装备方案 | `C_SpecializationInfo.GetActiveSpecGroup`、`C_EquipmentSet` | 第 1、2 栏可分别绑定。切换后延迟重读，首登不替玩家换装。按物品实例保存的穿戴快照能区分同 ID 的不同附魔。 |
| Naowh Forever | `NaowhForever_BiS/BiS/UI/Window.lua` 的 Generate、LoadBisAuto、Auto.Fill 和 Auto.Build | 「生成 BiS 列表」会构造玩家清单。All Set 仅读取已安装的排名和来源，不运行生成命令，不改玩家的清单。 |
| Naowh 排名与手册 | `NaowhForever_BiSData/BiS.lua` 和 `NaowhForever_DungeonJournal/Data` | 排名包含 28 个专精，刺杀条目标记为 2026-11-03。手册中海加尔峰和深穴共有 213 个掉落 ID，212 件可装备，71 件进入过专精榜。手册还提供部分怪物特攻类型，类型编号本身不能证明数值。 |
| 无限副本手册 | `DF_NS.RaidSetData`、`DF_NS.LootToken`、副本和掉落表 | 补查兑换物、套装件数和掉落来源。当前本机 DungeonLootCoach 的 36 个副本表未覆盖这两个新团本。 |
| [ForeverDB](https://github.com/foreverfraddons/forever-db) 与语言包 | 按需读取物品、任务、法术、声望、配方和掉落表 | 32,289 个物品记录中有 19,374 条带装备类型，18,993 条对应战斗装备位。12,088 条带已知来源或条件。库中也可能含测试、历史或未开放物品。 |
| All Set 图鉴与实物 | `AllSet_Scenarios/Catalog.lua`，游戏角色和背包中的物品链接、属性与提示 | 内置 409 条，另含 32 套装备信息、98 个区域和 24 个首领 ID。全库同步还会分批核对客户端已缓存的提示，不批量请求服务器。 |

[官方开放公告](https://wow.blizzard.cn/news/24303009/index.html)列出了深穴、海加尔峰和奥妮克希亚的巢穴。深穴本机手册仍有三名首领缺掉落表。兑换任务可对照 [T1 来源与任务](https://www.method.gg/wow-forever/all-wow-forever-tier-one-raid-sets-sources-and-quests)，未核实的部位会保留待确认提示。

## 从任务奖励到换装建议

两栏天赋按各自的战斗配置读取主系名称、图标和加点。点击卡片名称只选择要编辑的绑定。点击图标或「启用天赋」按钮请求切换角色天赋，实际生效的天赋以游戏确认事件为准。预览另一栏时不能直接按当前天赋的命中和套装结论执行换装。停用的旧方案可以单独启用，保留原有装备记录。

已绑定的角色方案按原编号和名称读取最新图标。自定义方案使用[无限服角色面板](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua#L2551-L2599)相同的[图标来源](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_FrameXMLBase/IconDataProvider.lua#L78-L209)。图标顺序和重复项遵循客户端，关闭窗口后释放图标列表。

骑速和特攻装备栏的「升」只表示已知的目标词条存在提升空间，综合收益仍以实物、命中和套装检查为准。非叠加的单件骑速效果即使需要手动核实，已经穿在身上时也会作为比较基准。

特攻部位进度汇总内置图鉴、已识别词条和实物记录，按当前职业过滤。分母按已知部位去重，分子取穿戴与背包中可对应的部位数，戒指和饰品各最多占两个位置。不计银行和单独的附魔需求。任务名和首领名优先按同一编号的中文记录显示，未核实的来源保留类型、区域或编号，原名仍可检索。

天赋页展示实时穿戴，每个部位可直接换选。保存时按实际穿戴新建或更新角色装备管理中的方案，覆盖前核对目标方案和物品实例。读回核对成功后绑定并启用，也可导入已有方案。切天赋时按绑定换装，手动挡下同样生效。忽略位、空部位、衬衣和战袍不参与换装。

骑速、特攻和自定义方案仍需手动勾选启用。自动挡只在已保存且启用的方案之间选择，缺件或有风险时不会擅自拿预览装备补位。普通全身快照没有自动触发条件。

[银色复仇者 #13246](https://foreverdb.net/item/13246-argent-avenger) 来自东瘟疫之地任务「银色黎明宝箱」#5265。55 级可接，先查任务 #5264，奖励三选一。对亡灵常驻的 12 点攻击强度参与估分。触发后持续 10 秒的增益单独列出，不假设全程覆盖。同步资料后可在「全服装备」搜索中文名、英文名、物品 ID、技能名或任务 ID。

## 元素抗性

「元素抗性」提供五系筛选和 15 条首领与抗性组合。首领条目只用于备装参考，具体能否抵抗技能以及需要堆多少抗性，请按实战与团队要求判断。选择首领不会触发换装。启用抗性方案只会将它加入手动菜单。进入副本、切换目标或打开自动挡都不会自动套用抗性方案。手动穿上抗性套后，换地图也会保留。主动切到已绑定的另一栏天赋时，仍按该栏的天赋方案换装。

身上和背包按物品实例计算。优先读取物品的抗性属性，缺少该属性时再读取提示中独立的单系或全抗数值。合计不含临时增益与套装奖励。优先选择保住命中和套装的搭配。更高抗性但会损失这些属性的组合需要手动确认。

没有安装额外资料插件也能查看身上、背包和内置的获取线索。可选的 Naowh Forever 副本手册提供抗性类型和来源，本机核对到 216 个带抗性类型的装备 ID。同步资料还会查看已缓存的物品提示。缺少数值时只展示线索，未获取的装备不会参与换装。

首领技能参考包括 [奥妮克希亚](https://foreverdb.net/raids/onyxias-lair)、[深穴](https://foreverdb.net/dungeon/3052-the-barrow-deeps)、[海加尔峰迷时军团](https://mobalytics.gg/wow-forever/raids/time-lost-battalion-boss-guide)、[班达拉尔](https://mobalytics.gg/wow-forever/raids/bandalar-boss-guide)、[荆棘议会](https://mobalytics.gg/wow-forever/raids/council-of-thorns-boss-guide)、[深渊者加拉里斯](https://mobalytics.gg/wow-forever/raids/gharalis-the-abyssal-boss-guide)和[卡斯里斯](https://mobalytics.gg/wow-forever/profile/stoyven-enbj16/guides/kathris-the-haunted-boss-guide-wow-forever-hyjal-summit-20-man)。其他地下城技能参考本机副本手册与 ForeverDB。

## 决策范围

野外骑速、特攻配装和元素抗性分别读取当前角色的功能开关，第一次使用均为关闭状态，包括有旧方案的角色。关闭后，方案记录和首选设置仍保留。自动挡不再选用对应方案，已经自动穿上的临时装备按原有规则还原。手动穿上的抗性套仍可在「我的方案」点「还原原装」。

天赋穿戴、野外骑速、特攻配装、手动抗性与自定义方案分开管理。自动挡在收到装备确认后才会重算特攻，界面关闭时也会询问。确认前后比对天赋、场景、命中和逐件物品实例，条件改变会作废旧的选择。勾选免提示仅保存到当前角色，无法跳过命中、套装、绑定与重复装备检查。

简体客户端优先使用物品本身的中文名。场景模块按同一物品 ID 补入 990 个中文名，其中 976 个来自本机 zhCN 客户端 ItemSparse，14 个来自[新手盒子无限数据库](https://wowforever.wclbox.com/wupin/278488)。提取和来源记录在 `tools/build_scenario_names.py`。内置图鉴原有 64 个英文装备名均已核对，另外 13 个无可靠名称的记录保留物品 ID。检索仍可使用英文原名和物品 ID。

- 手动预览可以选择场景。自动挡只用实际识别出的条件。公共野外骑速套优先于特攻套，检查骑乘、区域、背包、锁定与绑定状态，跳过套装和命中。下马后先还原原来的物品实例。
- 特攻套的背包搜索结合 All Set 专精权重、可验证的条件增量、可选的专精排名与部位限制。按部位保留多条安全和有风险的候选，再尝试用一件其他来源的装备补足命中或套装件数。搜寻范围有限，不保证全局最优。专精目标装按特攻增益与排名筛选部位目标，未持有物品的完整面板、触发覆盖率和实战 DPS 仍需验证。
- 命中按角色当前加成和实际评级换算。若无法确认命中变化或套装门槛，留在手动确认。主动指定装备仍会执行相同检查。换装前重新验证计划，逐件比对 GUID 和附魔，未获客户端确认会停止。已被玩家手动更换的部位不再自动覆盖。
- 数据生成器只提取筛选后的物品事实。部分法术未公开说明，触发、叠加和旧版本效果需要实测。图鉴保留条件和来源供人工核对。第三方插件的代码、原始数据库与玩家存档不随 All Set 分发。

## 复核

使用本地安装的 ForeverDB、ForeverDB_Full 和 ForeverDB_Locales 复核图鉴。两个本地联调脚本需要对应资料插件，常规 `*_spec.lua` 测试可独立运行。

```text
python tools/build_scenario_catalog.py --check --audit
lua tools/scenarios_bis_local.lua ../../Interface/AddOns
lua tools/scenarios_world_local.lua ../../Interface/AddOns
python tools/package_release.py --check
```
