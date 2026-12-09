# All Set 幻化间 Beta

在 `/prep settings` 中开启「幻化间 Beta」，然后输入 `/prep mog` 或点击顶部的「幻化间 Beta」。试穿模型还需开启「3D 人物预览」。

## 使用

- **外观库**：左侧选择部位，右侧搜索名称或物品 ID；支持按**护甲/武器子类**、**仅本职业可用**和**外观状态（全部 / 未解锁 / 已解锁 / AH 缓存有售）**筛选，可自由浏览和试穿未获得的外观。相同 3D 模型自动合并并显示 `[同模型×N]` 与最低 AH 价格；右键可查看全部同款来源、搜 AH 或直接加入购物清单。右键左侧部位可隐藏或查同款。
- **试衣镜**：拖动旋转、滚轮缩放、一键重置视角与清空部位；实时显示当前穿搭解锁进度，“我的当前外观”读取角色展示的幻化。试穿只改变预览模型，不会解锁外观或替角色付费幻化。
- **NPC cos**：内置 12 位经典人形 NPC 预设（暴风城卫兵、暴风城皇家卫兵、奥格瑞玛步兵、吉安娜、莫格莱尼、怀特迈恩、赫洛德、血色防御者、范克里夫、伯瓦尔、弗丁、马库斯将军），并可通过 ForeverDB 搜索中英文名称、称号或 ID（按已缓存可拆解与人形 NPC 优先排序）。“读取目标NPC”读取当前选中 NPC。选中后右侧显示各部位候选，支持精确同模型与共用模型／纹理相近款（`≈`），逐件换款、一键“收藏并订阅”。
- **套装收藏**：左侧填写名称可“保存新套装”或“保存并订阅追踪”，支持覆盖更新已有套装。查看其他玩家时，检查窗口及玩家右键菜单（目标/焦点/小队/团队/好友/自己）提供“收藏幻化 · All Set”；已修复圣契/图腾/神像等无幻化槽导致的查看超时问题。收藏保存客户端返回的当前展示外观，保留隐藏部位、第二外观和武器幻象。
- **获取追踪**：套装列表行内一键“订阅/已订”，允许同时订阅多套，支持按订阅套装与来源类型（AH 可买 / 商人·任务 / 副本·掉落）筛选。相同模型的重复需求自动合并，当前角色可用的同模型已收藏来源会自动满足进度。
- **地图与 AH**：来源展示掉率百分比、商人售价、中文副本名、开箱及世界掉落，并按获取难度与掉率排序；点击设置地图导航（同时支持原生路径点与 TomTom）。“地图标记：开”将同坐标的多个订阅来源聚合到同一标点并按商人/任务/副本/掉落区分图标。“一键 AH 搜同模型”可批量拉起 Auctionator 扫货所有订阅缺失的同模型可交易装备，也可直接并入总购物清单。
- **收藏管理**：右键收藏可以更名、取消订阅或归档。归档保留数据；套装独立保存到账号级 `AllSetWardrobeDB`，不会随拍卖行缓存刷新而消失。

## 数据与限制

1. 外观索引来自 Blizzard **1.60.1.70959** 客户端表（通过 [wago.tools](https://wago.tools/) 导出），当前包含 **16,700 条物品外观来源**和 **9,064 个可拆分 NPC 服装模型**。这不是 NPC 数量，也不表示所有记录均可获得。以后客户端新增数据需要重新生成索引；生成工具和输入摘要在 `tools/`。
   索引约 1.4 MB，放在随插件发布的按需加载子插件 **AllSet_Wardrobe** 里（`## LoadOnDemand: 1`）。没开幻化间 Beta 时不会加载；开启后才由 All Set 自动载入。发布 ZIP 需要把 `AllSet_Wardrobe/` 作为与 `AllSet/` 并列的文件夹打进去；如果它缺失或在插件列表里被禁用，幻化间会在聊天框提示，并以空索引运行。
2. NPC 精确匹配链为 `CreatureDisplayInfo.ExtendedDisplayInfoID → NPCModelItemSlotDisplayInfo.NpcModelID → ItemDisplayInfoID → ItemAppearance/ItemModifiedAppearance`。不同服装编号也可能共用模型或纹理，所以另用 `ItemDisplayInfo` 和 `ItemDisplayInfoMaterialRes` 检索同一装备部位的共享资源，每个参考部位最多提供 8 种相近显示候选。不会根据相邻编号、相同空字段或物品名称推测相似度；相近款可能有配色、裁剪、头发隐藏等差异，需试穿确认。保存、订阅和 AH 查询使用选定玩家物品的真实外观，不把相近款当成精确同款。
   怀特迈恩的参考模型（2043）原先因服装编号不同，显示 0 个精确匹配；现在得到 5 个相近部位：主教之冠、深红丝质护肩、杜安法袍、灰布短裤、火焰远行之靴。衬衣、手套、战袍仍缺少同部位候选，不会把法袍塞进衬衣或战袍槽。
   NPC 名称和 NPC 模型 ID 不能互相代替；模型 ID 在游戏中读取。独立或烘焙模型可能没有可拆分的衣服；没有资源匹配的部位可手动搭配。这张服装表不包含 NPC 手持武器，武器可在外观库手动补齐。
3. **[ForeverDB](https://github.com/foreverfraddons/forever-db)** 和 `ForeverDB_Locales` 是独立的可选数据插件，需要另外安装。它们提供 NPC/物品中文名、掉落、商人、任务、位置；不包含在 AllSet 的发布 ZIP 中。来源合并了 Forever 记录及经典服补充数据，因此位置和获取途径标为参考；没有坐标的来源不会被编造地图点，副本入口与 Boss 站位会区分。制造、兑换和部分新任务尚无完整获取路径。
4. 批量地图点使用已安装 **HandyNotes** 提供的 HereBeDragons-Pins 库；没有它仍可点击单个来源使用原生导航。该开关不自动追踪其他玩家，也不会在聊天中发送收藏内容。
5. 模型数据未被客户端缓存时，NPC 可能暂时无法加载；选中游戏内的 NPC 后使用“目标 NPC”可以补充缓存。护甲、职业和种族限制仍以客户端为准，无法显示的试穿部位会提示。

## 验证状态

- 所有运行时 Lua 文件（含 `AllSet_Wardrobe`）通过 Lua 5.1 编译。
- 运行方式：`uv run --no-project --with lupa python tools/test_wardrobe.py`。最后一组真实数据库测试需要在仓库同级目录放 `ForeverDB` 和 `ForeverDB_Locales`。
- 自动验证：按需加载幻化索引及子插件缺失时的降级、保存/加载深拷贝、拍卖行缓存隔离、多套订阅去重、同模型但不同外观 ID、角色不可用外观、查看玩家 GUID 竞态、隐藏/第二外观/幻象字段、获取关系和坐标缩放、AH 同款排序、四个页面和菜单回调。新增资源相似匹配、空资源排除、装备槽隔离、相近款不误计精确收藏、候选换款及返回导航测试。
- 使用实际 ForeverDB 和中文名称数据验证已知物品来源、莫格莱尼服装映射，以及怀特迈恩 5 个相近部位和 3 个待补部位。
- 这些测试不代替游戏内渲染验证。真实模型加载、玩家查看和地图导航需要在游戏内确认。

## 游戏内验证顺序

1. 新增插件文件夹后需重新启动游戏，确认启用 AllSet、AllSet_Wardrobe、Auctionator、ForeverDB、ForeverDB_Locales；HandyNotes 用于批量地图点。
2. `/prep mog`：选未解锁外观，检查试衣镜、隐藏部位、主副手和旋转缩放。
3. NPC cos 搜索上述角色；怀特迈恩应显示“精确 0 · 相近 5 · 待补 3”。点“穿到我身上”，逐件“换款”并对照原貌；检查获取方式和“返回搭配”。使用“目标 NPC”补测一个身边 NPC。
4. 保存两套、同时订阅；检查缺失项目去重、收藏后进度更新，以及地图开关。
5. 右键查看一位玩家并收藏；迅速切换另一位玩家，确认不会保存错人。检查隐藏头盔、不同肩膀和武器幻象。
6. 打开 AH，扫描后对一个订阅外观搜索同款；核对职业限制、物品及当前挂单。`/reload` 后检查收藏和订阅仍在。

## 接口依据

- [Forever 幻化收藏接口](https://wowaddons.gg/forever-api/C_TransmogCollection)
- [Forever 试衣模型接口](https://github.com/Ketho/wow-ui-source-forever/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua)
- [NPC 服装表的外键定义](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/NPCModelItemSlotDisplayInfo.dbd)
- [服装模型与材质字段定义](https://github.com/wowdev/WoWDBDefs/blob/master/definitions/ItemDisplayInfo.dbd)
- [坐标转换 API](https://warcraft.wiki.gg/wiki/API:C_Map.GetMapPosFromWorldPos)
